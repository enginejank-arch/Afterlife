--!strict
-- Deterministic service-double tests; no live teleport or Roblox multiplayer execution.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Coordinator = require(Services:WaitForChild("ReturnToHubCoordinator"))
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
local function fixture(participantCount: number?)
	local participants = {}
	local ledger = {}
	for userId = 1, participantCount or 1 do
		table.insert(participants, { UserId = userId, Role = if userId == 1 then "Threat" else "Survivor" })
		ledger[tostring(userId)] = { ReturnId = "M1:return:" .. tostring(userId), ResultId = "R1", MatchId = "M1",
			UserId = userId, TargetDestinationPolicyVersion = "POLICY_1", State = "Pending", AttemptCount = 0 }
	end
	local aggregate = { RecordRevision = 1, Result = { MatchId = "M1", ResultId = "R1", Participants = participants },
		RewardPlan = { Grants = {} }, ReturnLedger = {}, ReturnPolicyVersion = nil }
	local repository = {}
	function repository:GetResult(_) return "Found", aggregate, nil end
	function repository:CreateReturnObligations(_, version, expectedRevision)
		if aggregate.ReturnObligationsCreatedAt then return "AlreadyCreated", aggregate, nil end
		if expectedRevision ~= aggregate.RecordRevision then return "Conflict", nil, "RevisionMismatch" end
		aggregate.ReturnLedger = ledger
		aggregate.ReturnPolicyVersion = version
		aggregate.ReturnObligationsCreatedAt = 1
		aggregate.RecordRevision += 1
		return "Created", aggregate, nil
	end
	function repository:ClaimReturn(_, userId, attemptId, claimId, expectedRevision)
		if expectedRevision ~= aggregate.RecordRevision then return "Conflict", nil, "RevisionMismatch" end
		local entry = aggregate.ReturnLedger[tostring(userId)]
		if entry.State == "Completed" then return "Completed", aggregate, nil end
		if entry.State == "Claimed" or entry.State == "TeleportRequested" then return "AlreadyClaimed", aggregate, nil end
		entry.State = "Claimed"; entry.ReturnAttemptId = attemptId; entry.ClaimIdentity = claimId
		entry.AttemptCount += 1; aggregate.RecordRevision += 1
		return "Claimed", aggregate, nil
	end
	function repository:MarkReturnTeleportRequested(_, userId, attemptId, claimId, _expectedRevision)
		local entry = aggregate.ReturnLedger[tostring(userId)]
		if entry.ReturnAttemptId ~= attemptId or entry.ClaimIdentity ~= claimId then return "Conflict", nil, "ClaimMismatch" end
		if entry.State == "TeleportRequested" then return "AlreadyRequested", aggregate, nil end
		entry.State = "TeleportRequested"; entry.TeleportRequestedAt = 1
		aggregate.RecordRevision += 1
		return "Requested", aggregate, nil
	end
	function repository:RecordReturnArrival(_, userId, attemptId, context, expectedRevision)
		if expectedRevision ~= aggregate.RecordRevision then return "Conflict", nil, "RevisionMismatch" end
		local entry = aggregate.ReturnLedger[tostring(userId)]
		if entry.ReturnAttemptId ~= attemptId or context.ReturnAttemptId ~= attemptId
			or entry.ClaimIdentity ~= context.ClaimIdentity
			or context.DestinationPolicyVersion ~= entry.TargetDestinationPolicyVersion then return "Conflict", nil, "ReturnAttemptMismatch" end
		if entry.State == "Completed" then return "AlreadyCompleted", aggregate, nil end
		entry.State = "Completed"; entry.DestinationPlaceId = context.DestinationPlaceId
		entry.DestinationJobId = context.DestinationJobId; aggregate.RecordRevision += 1
		return "Completed", aggregate, nil
	end
	function repository:RecordReturnFailure(_, userId, attemptId, failureClass, expectedRevision)
		if expectedRevision ~= aggregate.RecordRevision then return "Conflict", nil, "RevisionMismatch" end
		local entry = aggregate.ReturnLedger[tostring(userId)]
		entry.State = "RetryEligible"; entry.LastFailureClass = failureClass; aggregate.RecordRevision += 1
		return "RetryEligible", aggregate, nil
	end
	local players = { Available = { [1] = { UserId = 1, Parent = true } } }
	function players:GetPlayerByUserId(userId) return self.Available[userId] end
	local calls = { Launch = 0, Reconcile = 0, Scheduled = 0 }
	local backend = {}
	function backend:LaunchReturn(player, context) calls.Launch += 1; calls.LastContext = context; return "Accepted", nil end
	function backend:ReconcileReturnAttempt(context) calls.Reconcile += 1; return calls.ReconcileStatus or "Unknown" end
	local http = { nextId = 0 }
	function http:GenerateGUID(_) self.nextId += 1; return "ID_" .. tostring(self.nextId) end
	local policy = { Version = "POLICY_1", Deterministic = true }
	function policy:ResolveDestination(_, participant)
		return { Approved = true, PolicyVersion = self.Version, DestinationPlaceId = 2000 + participant.UserId }, nil
	end
	local coordinator = Coordinator.new({
		Repository = repository, Players = players, HttpService = http, DestinationPolicy = policy,
		TransferBackend = backend, ScheduleRetry = function() calls.Scheduled += 1; return true end,
	})
	return coordinator, aggregate, repository, players, calls, policy
end
run("return obligations are durable before independent player dispatch", function()
	local service, aggregate, _, _, calls = fixture(2)
	local began, summary = service:BeginReturn({ MatchId = "M1" }, aggregate)
	expect(began, true, "begin")
	expect(aggregate.ReturnObligationsCreatedAt, 1, "obligations created")
	expect(calls.Launch, 1, "online launch count")
	expect(aggregate.ReturnLedger["1"].State, "TeleportRequested", "player one state")
	expect(aggregate.ReturnLedger["2"].State, "Pending", "player two state")
	expect(calls.Scheduled > 0, true, "retry scheduled for offline participant")
	service:Destroy()
end)
run("ambiguous launch is reconciled and never blindly relaunched", function()
	local service, aggregate, _, _, calls = fixture()
	service:BeginReturn({ MatchId = "M1" }, aggregate)
	service:ReconcileReturn("M1")
	expect(calls.Launch, 1, "single launch")
	expect(calls.Reconcile > 0, true, "reconciliation attempted")
	service:Destroy()
end)
run("unapproved destination blocks transport", function()
	local service, aggregate, _, _, calls, policy = fixture()
	function policy:ResolveDestination() return { Approved = false }, "OwnerPolicyRequired" end
	service:BeginReturn({ MatchId = "M1" }, aggregate)
	expect(calls.Launch, 0, "no transport")
	expect(aggregate.ReturnLedger["1"].State, "Pending", "ledger unchanged")
	service:Destroy()
end)
run("verified arrival completes only its participant obligation", function()
	local service, aggregate, _, players, calls = fixture(2)
	service:BeginReturn({ MatchId = "M1" }, aggregate)
	local attempt = aggregate.ReturnLedger["1"].ReturnAttemptId
	local status = service:HandleVerifiedArrival({
		MatchId = "M1", ResultId = "R1", ReturnId = "M1:return:1", UserId = 1,
		ReturnAttemptId = attempt, ClaimIdentity = aggregate.ReturnLedger["1"].ClaimIdentity,
		DestinationPolicyVersion = "POLICY_1", DestinationPlaceId = 2001, DestinationJobId = "LOBBY_JOB",
	})
	expect(status, "Completed", "arrival")
	expect(aggregate.ReturnLedger["1"].State, "Completed", "player one")
	expect(aggregate.ReturnLedger["2"].State, "Pending", "player two")
	players.Available[2] = { UserId = 2, Parent = true }
	service:ReconcileReturn("M1")
	expect(calls.Launch, 2, "independent second launch")
	service:Destroy()
end)
run("return completion event fires only after every participant arrives", function()
	local service, aggregate, _, players, calls = fixture(2)
	local completed = 0
	service.ReturnCompleted.Event:Connect(function(matchId) if matchId == "M1" then completed += 1 end end)
	service:BeginReturn({ MatchId = "M1" }, aggregate)
	local a1 = aggregate.ReturnLedger["1"].ReturnAttemptId
	service:HandleVerifiedArrival({ MatchId = "M1", ResultId = "R1", ReturnId = "M1:return:1", UserId = 1,
		ReturnAttemptId = a1, ClaimIdentity = aggregate.ReturnLedger["1"].ClaimIdentity,
		DestinationPolicyVersion = "POLICY_1", DestinationPlaceId = 2001, DestinationJobId = "JOB" })
	-- Bring the second participant online only after the first arrival.
	players.Available[2] = { UserId = 2, Parent = true }
	service:ReconcileReturn("M1")
	local a2New = aggregate.ReturnLedger["2"].ReturnAttemptId
	service:HandleVerifiedArrival({ MatchId = "M1", ResultId = "R1", ReturnId = "M1:return:2", UserId = 2,
		ReturnAttemptId = a2New, ClaimIdentity = aggregate.ReturnLedger["2"].ClaimIdentity,
		DestinationPolicyVersion = "POLICY_1", DestinationPlaceId = 2002, DestinationJobId = "JOB" })
	expect(completed, 1, "completion event count")
	service:Destroy()
end)
print(string.format("ReturnToHubCoordinator self-test: %d/5 passed", passed))
