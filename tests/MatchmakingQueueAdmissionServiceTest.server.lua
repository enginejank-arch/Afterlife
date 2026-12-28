--!strict
-- Deterministic contract tests for MatchmakingQueueAdmissionService.
-- These doubles verify admission behavior only; they do not simulate live Roblox servers.

local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Admission = require(Services:WaitForChild("MatchmakingQueueAdmissionService"))

local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end

local function fixture(dispatchReady: boolean?)
	local player = { UserId = 101 }
	local ticket = {
		GroupId = "PARTY_A", GroupKind = "Party", GroupGeneration = 2, GroupRevision = 4,
		RoleEligibility = "SurvivorOnly", LobbyId = "LOBBY_A", LobbyRevision = 7,
		MapId = "HollowForest", SourcePlaceId = 100, SourceJobId = "JOB_A", QueuedAt = 1000,
		Members = {
			{ UserId = 101, JoinOrder = 1, JoinedAt = 900 },
			{ UserId = 102, JoinOrder = 2, JoinedAt = 901 },
		},
	}
	local players = {}
	function players:GetPlayerByUserId(userId) return if userId == player.UserId then player else nil end
	local lobbies = {}
	function lobbies:GetPlayerLobbyId(_) return "LOBBY_A" end
	local partyEvent = { Callback = nil }
	function partyEvent:Connect(callback)
		self.Callback = callback
		return { Disconnect = function() partyEvent.Callback = nil end }
	end
	local parties = {
		Queued = false, Ticket = ticket, UnqueueCalls = 0, QueueGroupCalls = 0, LeaderUserId = 101,
		PartyChanged = { Event = partyEvent },
	}
	function parties:FireChange(changeType, snapshot, groupId, queueStatus)
		if partyEvent.Callback then
			partyEvent.Callback(changeType, "LOBBY_A", nil, snapshot, groupId, queueStatus)
		end
	end
	function parties:QueueGroup(_)
		self.QueueGroupCalls += 1
		if self.Queued then return false, nil, "AlreadyQueued" end
		self.Queued = true
		return true, self.Ticket, nil
	end
	function parties:GetQueuedGroups(_)
		return if self.Queued then { self.Ticket } else {}, nil
	end
	function parties:GetPartySnapshot(_)
		return { LeaderUserId = self.LeaderUserId }, nil
	end
	function parties:UnqueueGroup(_)
		self.UnqueueCalls += 1
		self.Queued = false
		return true, { GroupId = self.Ticket.GroupId, Queued = false }, nil
	end
	local repository = {
		Groups = {}, Reservations = {}, EnqueueResult = nil, RemoveResult = nil,
		EnqueueCalls = 0, RemoveCalls = 0, ReadPending = false, EnqueueHook = nil,
	}
	function repository:EnqueueGroup(group)
		self.EnqueueCalls += 1
		if self.EnqueueHook ~= nil then self.EnqueueHook() end
		if self.EnqueueResult ~= nil then
			if self.EnqueueResult[1] then table.insert(self.Groups, group) end
			return table.unpack(self.EnqueueResult, 1, self.EnqueueResult.n)
		end
		table.insert(self.Groups, group)
		return true, group, nil
	end
	function repository:Read()
		if self.ReadPending then return nil, "Pending" end
		return { Groups = self.Groups, Reservations = self.Reservations }, nil
	end
	function repository:RemoveQueuedGroup(groupId, expectedLobbyRevision)
		self.RemoveCalls += 1
		if self.RemoveResult ~= nil then return table.unpack(self.RemoveResult) end
		for index, group in ipairs(self.Groups) do
			if group.GroupId == groupId and group.LobbyRevision == expectedLobbyRevision then
				table.remove(self.Groups, index)
				return true, nil
			end
		end
		return false, "QueueGroupNotFoundOrRevisionChanged"
	end
	local service = Admission.new({
		Players = players, LobbyService = lobbies, PartyService = parties, Repository = repository,
		DispatchConsumerReady = function() return dispatchReady ~= false end,
	})
	return service, player, ticket, parties, repository
end

run("admission persists an intact party ticket", function()
	local service, player, ticket, parties, repository = fixture()
	local ok, saved, reason = service:Enqueue(player)
	expect(ok, true, "enqueue")
	expect(saved.GroupId, ticket.GroupId, "group identity")
	expect(reason, nil, "reason")
	expect(#repository.Groups, 1, "durable group count")
	expect(#repository.Groups[1].Members, 2, "intact party member count")
	expect(parties.Queued, true, "source queue state")
	service:Destroy()
end)

run("unknown durable write remains pending and retries the same ticket", function()
	local service, player, ticket, parties, repository = fixture()
	repository.EnqueueResult = { n = 3, [1] = false, [3] = "Pending" }
	local firstOk, firstTicket, firstReason = service:Enqueue(player)
	expect(firstOk, true, "first enqueue")
	expect(firstTicket.GroupId, ticket.GroupId, "first ticket")
	expect(firstReason, "QueuePersistencePending", "pending result")
	repository.EnqueueResult = nil
	local secondOk, secondTicket = service:Enqueue(player)
	expect(secondOk, true, "retry enqueue")
	expect(secondTicket.GroupId, ticket.GroupId, "same ticket replayed")
	expect(repository.EnqueueCalls, 2, "enqueue attempts")
	expect(parties.UnqueueCalls, 0, "no unsafe rollback")
	service:Destroy()
end)

run("definitively rejected ticket rolls back source queue state", function()
	local service, player, _, parties, repository = fixture()
	repository.EnqueueResult = { n = 3, [1] = false, [3] = "GroupAlreadyQueuedOrReservedOrCapacityReached" }
	local ok, _, reason = service:Enqueue(player)
	expect(ok, false, "enqueue")
	expect(reason, "QueueCapacityReached", "capacity rejection")
	expect(parties.UnqueueCalls, 1, "source rollback")
	expect(#repository.Groups, 0, "no durable ticket")
	service:Destroy()
end)

run("reservation discovered after an uncertain enqueue is not rolled back", function()
	local service, player, ticket, parties, repository = fixture()
	repository.EnqueueResult = { false, nil, "GroupAlreadyQueuedOrReservedOrCapacityReached" }
	repository.Reservations.RES_A = { State = "Reserving", SelectedGroups = { ticket } }
	local ok, saved, reason = service:Enqueue(player)
	expect(ok, true, "enqueue remains accepted")
	expect(saved.GroupId, ticket.GroupId, "reserved ticket")
	expect(reason, "QueueAlreadyReserved", "reservation reason")
	expect(parties.UnqueueCalls, 0, "no rollback")
	service:Destroy()
end)

run("leader can durably cancel a queued party", function()
	local service, player, ticket, parties, repository = fixture()
	parties.Queued = true
	table.insert(repository.Groups, ticket)
	local ok, result, reason = service:Cancel(player)
	expect(ok, true, "cancel")
	expect(result.Queued, false, "cancelled state")
	expect(reason, nil, "reason")
	expect(#repository.Groups, 0, "durable group removed")
	expect(parties.Queued, false, "source state removed")
	service:Destroy()
end)

run("party member cannot cancel the leader-owned queue ticket", function()
	local service, player, ticket, parties, repository = fixture()
	parties.Queued = true
	parties.LeaderUserId = 202
	table.insert(repository.Groups, ticket)
	local ok, _, reason = service:Cancel(player)
	expect(ok, false, "cancel")
	expect(reason, "PartyNotLeader", "leader authorization")
	expect(repository.RemoveCalls, 0, "repository untouched")
	service:Destroy()
end)

run("reserved party cannot be cancelled as a queued ticket", function()
	local service, player, ticket, parties, repository = fixture()
	parties.Queued = true
	repository.Reservations.RES_A = { State = "Reserving", SelectedGroups = { ticket } }
	local ok, _, reason = service:Cancel(player)
	expect(ok, false, "cancel")
	expect(reason, "QueueAlreadyReserved", "reservation fence")
	expect(parties.UnqueueCalls, 0, "source state retained")
	service:Destroy()
end)

run("unreserved party invalidation removes its durable queued ticket", function()
	local service, player, ticket, parties, repository = fixture()
	local ok = service:Enqueue(player)
	expect(ok, true, "enqueue")
	parties.Queued = false
	parties:FireChange("PartyInvalidated", { PartyId = ticket.GroupId, QueueStatus = nil }, ticket.GroupId, nil)
	task.wait()
	expect(#repository.Groups, 0, "invalidated durable group removed")
	service:Destroy()
end)

run("reserved invalidation is left to reservation unlock recovery", function()
	local service, player, ticket, parties, repository = fixture()
	local ok = service:Enqueue(player)
	expect(ok, true, "enqueue")
	table.clear(repository.Groups)
	repository.Reservations.RES_A = { State = "Reserving", SelectedGroups = { ticket } }
	local removeCalls = repository.RemoveCalls
	parties:FireChange("PartyInvalidated", { PartyId = ticket.GroupId, QueueStatus = "Invalidated" }, ticket.GroupId, "Invalidated")
	task.wait()
	expect(repository.RemoveCalls, removeCalls, "reserved group not removed")
	service:Destroy()
end)

run("invalidation racing a durable enqueue removes the late ticket", function()
	local service, player, ticket, parties, repository = fixture()
	repository.EnqueueHook = function()
		parties.Queued = false
		parties:FireChange("PartyInvalidated", { PartyId = ticket.GroupId, QueueStatus = nil }, ticket.GroupId, nil)
	end
	local ok, _, reason = service:Enqueue(player)
	expect(ok, false, "enqueue")
	expect(reason, "QueueInvalidated", "invalidation result")
	expect(#repository.Groups, 0, "late durable ticket removed")
	service:Destroy()
end)

run("repository read uncertainty preserves source state", function()
	local service, player, _, parties, repository = fixture()
	repository.EnqueueResult = { false, nil, "GroupAlreadyQueuedOrReservedOrCapacityReached" }
	repository.ReadPending = true
	local ok, _, reason = service:Enqueue(player)
	expect(ok, true, "enqueue remains pending")
	expect(reason, "QueuePersistencePending", "read uncertainty")
	expect(parties.UnqueueCalls, 0, "source state retained")
	service:Destroy()
end)


run("queue admission fails closed when no dispatch consumer is ready", function()
	local service, player, _, parties, repository = fixture(false)
	local ok, _, reason = service:Enqueue(player)
	expect(ok, false, "enqueue")
	expect(reason, "MatchmakingDispatchUnavailable", "dispatch readiness reason")
	expect(parties.QueueGroupCalls, 0, "source party queue untouched")
	expect(repository.EnqueueCalls, 0, "durable queue untouched")
	service:Destroy()
end)

print(string.format("MatchmakingQueueAdmissionService self-test: %d/12 passed", passed))
