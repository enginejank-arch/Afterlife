--!strict
-- MatchResultsService must retain a validated terminal candidate while reward
-- policy/configuration is temporarily unavailable, and reject changed retries.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MatchResultsService = require(Services:WaitForChild("MatchResultsService"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local function clone(value: any): any
	if typeof(value) ~= "table" then return value end
	local result = {}
	for key, child in pairs(value) do result[key] = clone(child) end
	return result
end

local function fixture()
	local builderCalls = 0
	local validationCalls = 0
	local planCalls = 0
	local operationCalls = 0
	local repositoryCalls = 0
	local durable = nil
	local intent = nil
	local rewardReady = false

	local repository = {}
	function repository:StoreFinalizationIntent(candidate: any, operationId: string)
		repositoryCalls += 1
		if durable ~= nil then
			if durable.Result.ResultFingerprint == candidate.ResultFingerprint then
				return "AlreadyFinalized", durable, nil
			end
			return "Conflict", nil, "ImmutableResultConflict"
		end
		if intent ~= nil then
			if intent.Candidate.ResultFingerprint == candidate.ResultFingerprint
				and intent.OperationId == operationId then
				return "AlreadyStored", intent, nil
			end
			return "Conflict", nil, "FinalizationIntentIdentityConflict"
		end
		intent = { Candidate = clone(candidate), OperationId = operationId, StoredAt = 100 }
		return "IntentStored", intent, nil
	end
	function repository:GetFinalizationIntent(_matchId: string)
		if durable ~= nil then return "AlreadyFinalized", durable, nil end
		if intent == nil then return "NotFound", nil, nil end
		return "Found", clone(intent), nil
	end
	function repository:FinalizeResult(candidate: any, plan: any, operationId: string, expectedRevision: number)
		repositoryCalls += 1
		expect(expectedRevision, 0, "initial result revision")
		expect(operationId, "M1:RESULT:FINALIZE", "stable operation id")
		if durable ~= nil then
			if durable.Result.ResultFingerprint == candidate.ResultFingerprint
				and durable.RewardPlan.Fingerprint == plan.Fingerprint then
				return "AlreadyFinalized", durable, nil
			end
			return "Conflict", nil, "ImmutableResultConflict"
		end
		if intent == nil or intent.OperationId ~= operationId
			or intent.Candidate.ResultFingerprint ~= candidate.ResultFingerprint then
			return "Conflict", nil, "FinalizationIntentIdentityConflict"
		end
		durable = {
			Result = candidate,
			RewardPlan = plan,
			FinalizeOperationId = operationId,
		}
		intent = nil
		return "Finalized", durable, nil
	end
	function repository:GetResult(_matchId: string)
		if durable == nil and intent ~= nil then return "Pending", nil, "FinalizationIntentPending" end
		if durable == nil then return "NotFound", nil, nil end
		return "Found", durable, nil
	end

	local rewardPolicy = {}
	function rewardPolicy:BuildRewardPlan(candidate: any)
		planCalls += 1
		if not rewardReady then return nil, "RewardDefinitionNotReady", "Pending" end
		return {
			RewardPlanId = candidate.MatchId .. ":PLAN:V1",
			RewardDefinitionVersion = "TEST_ONLY_V1",
			MatchId = candidate.MatchId,
			ResultId = candidate.ResultId,
			ResultRevision = candidate.ResultRevision,
			ResultFingerprint = candidate.ResultFingerprint,
			Fingerprint = "PLAN_FINGERPRINT_V1",
			Grants = {},
		}, nil, "Calculated"
	end

	local service = MatchResultsService.new({
		Repository = repository,
		BuildCandidate = function(record: any, outcome: string, terminal: any)
			builderCalls += 1
			return {
				MatchId = record.MatchId,
				MapId = record.MapId,
				Outcome = outcome,
				ResultId = "M1:RESULT:1",
				ResultFingerprint = terminal.Marker,
				ResultDefinitionVersion = "TEST_ONLY_RESULT_V1",
				ResultRevision = 1,
				RosterRevision = record.RosterRevision,
				Participants = {},
			}
		end,
		ValidateCandidate = function(candidate: any, record: any, outcome: string)
			validationCalls += 1
			return candidate.MatchId == record.MatchId and candidate.Outcome == outcome, "InvalidTestCandidate"
		end,
		RewardPolicy = rewardPolicy,
		OperationIdFactory = function()
			operationCalls += 1
			return "M1:RESULT:FINALIZE"
		end,
	})
	local function newService()
		return MatchResultsService.new({
			Repository = repository,
			BuildCandidate = function(record: any, outcome: string, terminal: any)
				builderCalls += 1
				return {
					MatchId = record.MatchId,
					MapId = record.MapId,
					Outcome = outcome,
					ResultId = "M1:RESULT:1",
					ResultFingerprint = terminal.Marker,
					ResultDefinitionVersion = "TEST_ONLY_RESULT_V1",
					ResultRevision = 1,
					RosterRevision = record.RosterRevision,
					Participants = {},
				}
			end,
			ValidateCandidate = function(candidate: any, record: any, outcome: string)
				validationCalls += 1
				return candidate.MatchId == record.MatchId and candidate.Outcome == outcome, "InvalidTestCandidate"
			end,
			RewardPolicy = rewardPolicy,
			OperationIdFactory = function()
				operationCalls += 1
				return "M1:RESULT:FINALIZE"
			end,
		})
	end

	return {
		Service = service,
		Repository = repository,
		RewardPolicy = rewardPolicy,
		NewService = newService,
		SetRewardReady = function(value: boolean) rewardReady = value end,
		GetCounts = function()
			return builderCalls, validationCalls, planCalls, operationCalls, repositoryCalls
		end,
		GetDurable = function() return durable end,
	}
end

local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	print("PASS " .. name)
end

run("candidate is retained while reward policy is pending", function()
	local f = fixture()
	local record = {
		MatchId = "M1",
		MapId = "HollowForest",
		RosterRevision = 4,
		RosterUserIds = { 1001, 2001 },
	}
	local terminal = { Marker = "IMMUTABLE_TERMINAL_FACTS_A" }

	local status, aggregate, reason = f.Service:FinalizeMatch(record, "SurvivorVictory", terminal)
	expect(status, "Pending", "first status")
	expect(aggregate, nil, "first aggregate")
	expect(reason, "RewardDefinitionNotReady", "first reason")
	local builderCalls, validationCalls, planCalls, operationCalls, repositoryCalls = f.GetCounts()
	expect(builderCalls, 1, "candidate build count")
	expect(validationCalls, 1, "candidate validation count")
	expect(planCalls, 1, "first policy count")
	expect(operationCalls, 1, "operation identity must be pinned before reward planning")
	expect(repositoryCalls, 1, "terminal intent must be durable before reward planning")

	-- A semantically identical fresh table must reuse the retained candidate.
	f.SetRewardReady(true)
	local sameRecord = {
		RosterUserIds = { 1001, 2001 },
		RosterRevision = 4,
		MapId = "HollowForest",
		MatchId = "M1",
	}
	local sameTerminal = { Marker = "IMMUTABLE_TERMINAL_FACTS_A" }
	local retryStatus, durable = f.Service:FinalizeMatch(sameRecord, "SurvivorVictory", sameTerminal)
	expect(retryStatus, "Finalized", "retry status")
	expect(durable.Result.ResultFingerprint, "IMMUTABLE_TERMINAL_FACTS_A", "persisted terminal fingerprint")
	builderCalls, validationCalls, planCalls, operationCalls, repositoryCalls = f.GetCounts()
	expect(builderCalls, 1, "candidate must not be rebuilt")
	expect(validationCalls, 1, "candidate must not be revalidated against changed inputs")
	expect(planCalls, 2, "reward policy retry count")
	expect(operationCalls, 1, "operation identity created once")
	expect(repositoryCalls, 2, "intent write and final aggregate commit")
	f.Service:Destroy()
end)

run("new service resumes exact durable intent after process restart", function()
	local f = fixture()
	local record = {
		MatchId = "M1",
		MapId = "HollowForest",
		RosterRevision = 4,
		RosterUserIds = { 1001, 2001 },
	}
	local firstStatus, _, firstReason = f.Service:FinalizeMatch(
		record, "SurvivorVictory", { Marker = "DURABLE_TERMINAL_FACTS_A" }
	)
	expect(firstStatus, "Pending", "first process status")
	expect(firstReason, "RewardDefinitionNotReady", "first process reason")
	f.Service:Destroy()

	-- A new service instance has no in-memory candidate. It must recover from
	-- the repository intent and must not call BuildCandidate again.
	f.SetRewardReady(true)
	local restarted = f.NewService()
	local status, aggregate = restarted:ResumeFinalization(record)
	expect(status, "Finalized", "restart recovery status")
	expect(aggregate.Result.ResultFingerprint, "DURABLE_TERMINAL_FACTS_A", "recovered result fingerprint")
	local builderCalls, validationCalls, planCalls, operationCalls, repositoryCalls = f.GetCounts()
	expect(builderCalls, 1, "recovery must not rebuild candidate")
	expect(validationCalls, 2, "recovered candidate context revalidated")
	expect(planCalls, 2, "reward policy retried with stored candidate")
	expect(operationCalls, 1, "operation identity restored from intent")
	expect(repositoryCalls, 2, "one intent write and one result commit")
	restarted:Destroy()
end)

run("changed result facts or outcome are rejected after candidate capture", function()
	local f = fixture()
	local record = {
		MatchId = "M1",
		MapId = "HollowForest",
		RosterRevision = 4,
		RosterUserIds = { 1001, 2001 },
	}
	local terminal = { Marker = "IMMUTABLE_TERMINAL_FACTS_A" }
	expect(f.Service:FinalizeMatch(record, "SurvivorVictory", terminal), "Pending", "initial pending")

	local changedTerminal = { Marker = "MUTATED_TERMINAL_FACTS_B" }
	local changedStatus, _, changedReason = f.Service:FinalizeMatch(record, "SurvivorVictory", changedTerminal)
	expect(changedStatus, "Conflict", "changed terminal status")
	expect(changedReason, "FinalizationRequestIdentityConflict", "changed terminal reason")

	local changedRecord = clone(record)
	changedRecord.MapId = "ForgottenValley"
	local recordStatus, _, recordReason = f.Service:FinalizeMatch(changedRecord, "SurvivorVictory", terminal)
	expect(recordStatus, "Conflict", "changed match record status")
	expect(recordReason, "FinalizationRequestIdentityConflict", "changed match record reason")

	local changedOutcomeStatus, _, outcomeReason = f.Service:FinalizeMatch(record, "ThreatVictory", terminal)
	expect(changedOutcomeStatus, "Conflict", "changed outcome status")
	expect(outcomeReason, "FinalizationRequestIdentityConflict", "changed outcome reason")

	local builderCalls, validationCalls, planCalls, operationCalls, repositoryCalls = f.GetCounts()
	expect(builderCalls, 1, "conflicting retry must not rebuild candidate")
	expect(validationCalls, 1, "conflicting retry must not revalidate candidate")
	expect(planCalls, 1, "conflicting retry must not recalculate rewards")
	expect(operationCalls, 1, "conflicting retry must not create another operation")
	expect(repositoryCalls, 1, "conflicting retry must not rewrite the durable intent")
	f.Service:Destroy()
end)

run("unsupported values and cyclic snapshots fail closed", function()
	local f = fixture()
	local invalid = {
		MatchId = "M2",
		MapId = "HollowForest",
		RosterRevision = 1,
	}
	local instanceSnapshot = { Result = Instance.new("Folder") }
	local instanceStatus, _, instanceReason = f.Service:FinalizeMatch(invalid, "SurvivorVictory", instanceSnapshot)
	expect(instanceStatus, "Invalid", "unsupported value status")
	expect(instanceReason, "InvalidFinalizationRequestSnapshot", "unsupported value reason")

	local cyclic = { Marker = "CYCLE" }
	cyclic.Self = cyclic
	local cycleStatus, _, cycleReason = f.Service:FinalizeMatch(invalid, "SurvivorVictory", cyclic)
	expect(cycleStatus, "Invalid", "cycle status")
	expect(cycleReason, "InvalidFinalizationRequestSnapshot", "cycle reason")
	local builderCalls = f.GetCounts()
	expect(builderCalls, 0, "invalid snapshots must not reach candidate builder")
	f.Service:Destroy()
end)

print("MatchResultsServiceTest: terminal candidate retention and immutable retry fencing passed")
