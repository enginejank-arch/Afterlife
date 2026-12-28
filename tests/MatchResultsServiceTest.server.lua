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
	local rewardReady = false

	local repository = {}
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
		durable = {
			Result = candidate,
			RewardPlan = plan,
			FinalizeOperationId = operationId,
		}
		return "Finalized", durable, nil
	end
	function repository:GetResult(_matchId: string)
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

	return {
		Service = service,
		Repository = repository,
		RewardPolicy = rewardPolicy,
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
	expect(operationCalls, 0, "operation identity must wait for complete plan")
	expect(repositoryCalls, 0, "persistence must wait for complete plan")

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
	expect(repositoryCalls, 1, "single persistence call")
	f.Service:Destroy()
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
	expect(operationCalls, 0, "conflicting retry must not create operation")
	expect(repositoryCalls, 0, "conflicting retry must not persist")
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
