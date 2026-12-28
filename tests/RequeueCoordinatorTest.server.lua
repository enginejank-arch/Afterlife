--!strict
-- Deterministic service-double tests; no live lobby/queue/Roblox multiplayer execution.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local RequeueCoordinator = require(Services:WaitForChild("RequeueCoordinator"))
local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual))) end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end
local function fixture(party: any?)
	local player = { UserId = 10 }
	local players = {}; function players:GetPlayerByUserId(userId) return if userId == 10 then player else nil end
	local aggregate = {
		Result = { MatchId = "M1", ResultId = "R1", Participants = {
			{ UserId = 10, Role = "Survivor", GroupId = if party then "P1" else "SOLO_10" },
			{ UserId = 11, Role = "Survivor", GroupId = "P1" },
		} },
		ReturnLedger = {
			["10"] = { State = "Completed", ReturnId = "M1:return:10" },
			["11"] = { State = "Completed", ReturnId = "M1:return:11" },
		},
	}
	local repository = {}; function repository:GetResult(_) return "Found", aggregate, nil end
	local parties = {}
	function parties:GetPartySnapshot(_) return party, if party then nil else "NotInParty" end
	local queue = { Calls = 0, Result = true, Ticket = { GroupId = "P1", Members = { 10, 11 } }, Reason = nil }
	function queue:Enqueue(_) self.Calls += 1; return self.Result, self.Ticket, self.Reason end
	local policy = { Version = "CONTINUITY_V1", Deterministic = true, Approved = true, Calls = 0 }
	function policy.ValidateRequeue(_, result, snapshot, current, memberIds)
		policy.Calls += 1
		return policy.Approved and result.ResultId == "R1" and current.ReturnLedger["10"].State == "Completed", nil
	end
	local service = RequeueCoordinator.new({
		Players = players, Repository = repository, PartyService = parties,
		QueueAdmissionService = queue, PartyContinuityPolicy = policy,
	})
	return service, player, aggregate, queue, policy
end
run("solo participant may explicitly requeue after verified return", function()
	local service, player, _, queue, policy = fixture(nil)
	local ok, ticket = service:Requeue(player, "M1", "R1")
	expect(ok, true, "requeue")
	expect(ticket.GroupId, "P1", "queue ticket")
	expect(queue.Calls, 1, "queue calls")
	expect(policy.Calls, 1, "policy calls")
	service:Destroy()
end)
run("party leader requeues the intact whole party without new invites", function()
	local party = { PartyId = "P1", Generation = 4, Revision = 9, LeaderUserId = 10,
		Members = { { UserId = 10 }, { UserId = 11 } } }
	local service, player, _, queue = fixture(party)
	local ok, ticket = service:Requeue(player, "M1", "R1")
	expect(ok, true, "requeue")
	expect(#ticket.Members, 2, "whole party members")
	expect(queue.Calls, 1, "queue calls")
	service:Destroy()
end)
run("non-leader cannot requeue a party", function()
	local party = { PartyId = "P1", Generation = 4, Revision = 9, LeaderUserId = 11,
		Members = { { UserId = 10 }, { UserId = 11 } } }
	local service, player, _, queue = fixture(party)
	local ok, _, reason = service:Requeue(player, "M1", "R1")
	expect(ok, false, "requeue")
	expect(reason, "PartyNotLeader", "reason")
	expect(queue.Calls, 0, "queue untouched")
	service:Destroy()
end)
run("party member absent from the result cannot be silently added", function()
	local party = { PartyId = "P1", Generation = 4, Revision = 9, LeaderUserId = 10,
		Members = { { UserId = 10 }, { UserId = 12 } } }
	local service, player, _, queue = fixture(party)
	local ok, _, reason = service:Requeue(player, "M1", "R1")
	expect(ok, false, "requeue")
	expect(reason, "PartyRosterDoesNotMatchResult", "reason")
	expect(queue.Calls, 0, "queue untouched")
	service:Destroy()
end)
run("party cannot requeue before every member has verified return", function()
	local party = { PartyId = "P1", Generation = 4, Revision = 9, LeaderUserId = 10,
		Members = { { UserId = 10 }, { UserId = 11 } } }
	local service, player, aggregate, queue = fixture(party)
	aggregate.ReturnLedger["11"].State = "Claimed"
	local ok, _, reason = service:Requeue(player, "M1", "R1")
	expect(ok, false, "requeue")
	expect(reason, "PartyReturnNotComplete", "reason")
	expect(queue.Calls, 0, "queue untouched")
	service:Destroy()
end)
run("changed party continuity requires explicit policy approval", function()
	local party = { PartyId = "P1", Generation = 5, Revision = 10, LeaderUserId = 10,
		Members = { { UserId = 10 }, { UserId = 11 } } }
	local service, player, _, queue, policy = fixture(party)
	policy.Approved = false
	local ok, _, reason = service:Requeue(player, "M1", "R1")
	expect(ok, false, "requeue")
	expect(reason, "PartyContinuityNotApproved", "reason")
	expect(queue.Calls, 0, "queue untouched")
	service:Destroy()
end)
run("queue persistence pending preserves accepted requeue identity", function()
	local service, player, _, queue = fixture(nil)
	queue.Reason = "QueuePersistencePending"
	local ok, ticket, reason = service:Requeue(player, "M1", "R1")
	expect(ok, true, "requeue")
	expect(ticket.GroupId, "P1", "ticket identity")
	expect(reason, "QueuePersistencePending", "pending reason")
	service:Destroy()
end)
run("duplicate requeue delegates idempotency to durable queue admission", function()
	local service, player, _, queue = fixture(nil)
	queue.Reason = "QueueAlreadyReserved"
	local ok, _, reason = service:Requeue(player, "M1", "R1")
	expect(ok, true, "requeue")
	expect(reason, "QueueAlreadyReserved", "reservation reason")
	expect(queue.Calls, 1, "queue calls")
	service:Destroy()
end)
print(string.format("RequeueCoordinator self-test: %d/8 passed", passed))
