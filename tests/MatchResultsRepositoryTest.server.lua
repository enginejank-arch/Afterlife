--!strict
-- Deterministic service-double tests for MatchResultsRepository.
-- These validate the aggregate contract only; they do not exercise live DataStore behavior.

local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Repository = require(Services:WaitForChild("MatchResultsRepository"))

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
local function clone(value: any): any
	if typeof(value) ~= "table" then return value end
	local result = {}
	for key, child in pairs(value) do result[key] = clone(child) end
	return result
end
local function syncSignal()
	local signal = {}
	signal.Event = signal
	function signal:Connect(_callback) return { Disconnect = function() end } end
	function signal:Fire() end
	function signal:Destroy() end
	function signal:Wait() end
	return signal
end

local function fixture()
	local data = {}
	local store = { FailRead = false, FailUpdate = false, FailAfterUpdate = false, LastGetOptions = nil }
	function store:GetAsync(key, options)
		self.LastGetOptions = options
		if self.FailRead then error("ReadUnavailable") end
		return clone(data[key])
	end
	function store:UpdateAsync(key, transform)
		if self.FailUpdate then error("WriteUnavailable") end
		local nextValue = transform(clone(data[key]))
		if nextValue ~= nil then data[key] = clone(nextValue) end
		local result = clone(data[key])
		if self.FailAfterUpdate then error("ResponseLostAfterCommit") end
		return result
	end
	local repository = Repository.new({
		Store = store,
		KeyBuilder = function(matchId) return "RESULT:" .. matchId end,
		SchemaVersion = "test-schema-v1",
		GetOptions = { UseCache = false },
		CreateSignal = syncSignal,
		Spawn = function(callback) callback() end,
		ClaimLeaseSeconds = 30,
		Clock = function() return 1000 end,
		ReturnFailurePolicy = function(failureClass)
			return failureClass == "Transient"
		end,
	})
	local candidate = {
		MatchId = "MATCH_001",
		ResultId = "RESULT_001",
		ResultDefinitionVersion = "result-v1",
		ResultRevision = 1,
		ResultFingerprint = "result-fingerprint-1",
		RosterRevision = 1,
		Outcome = "SurvivorVictory",
		MapId = "HollowForest",
		MapVersion = "HF_TEST_V1",
		ThreatArchetypeId = "WARDEN",
		ControllerMode = "EmbodiedHunter",
		ReachedActive = true,
		Participants = {
			{ UserId = 101, Role = "Survivor", Outcome = "Escaped" },
			{ UserId = 202, Role = "Threat", Outcome = "ThreatVictory" },
		},
	}
	local plan = {
		RewardPlanId = "PLAN_001",
		RewardDefinitionVersion = "reward-v1",
		MatchId = candidate.MatchId,
		ResultId = candidate.ResultId,
		ResultRevision = candidate.ResultRevision,
		ResultFingerprint = candidate.ResultFingerprint,
		Fingerprint = "plan-fingerprint-1",
		Grants = {
			{
				GrantId = "GRANT_101", UserId = 101,
				RewardDefinitionVersion = "reward-v1", ResultId = candidate.ResultId, ResultRevision = candidate.ResultRevision,
				PayloadFingerprint = "grant-fp-101",
				Payload = { MatchId = candidate.MatchId, ResultId = candidate.ResultId,
					ResultRevision = candidate.ResultRevision, ResultFingerprint = candidate.ResultFingerprint,
					UserId = 101, Role = "Survivor", Currency = 10 },
			},
			{
				GrantId = "GRANT_202", UserId = 202,
				RewardDefinitionVersion = "reward-v1", ResultId = candidate.ResultId, ResultRevision = candidate.ResultRevision,
				PayloadFingerprint = "grant-fp-202",
				Payload = { MatchId = candidate.MatchId, ResultId = candidate.ResultId,
					ResultRevision = candidate.ResultRevision, ResultFingerprint = candidate.ResultFingerprint,
					UserId = 202, Role = "Threat", Currency = 5 },
			},
		},
	}
	return repository, store, data, candidate, plan
end

run("durable verification reads bypass local GetAsync cache", function()
	local repository, store, _, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	local status = repository:GetResult(candidate.MatchId)
	expect(status, "Found", "result read")
	expect(store.LastGetOptions ~= nil, true, "GetAsync options supplied")
	expect(store.LastGetOptions.UseCache, false, "fresh backend read required")
	repository:Destroy()
end)

run("terminal intent survives repository restart and upgrades atomically to result plus reward plan", function()
	local repository, store, _, candidate, plan = fixture()
	local stored, intent = repository:StoreFinalizationIntent(candidate, "OP_FINALIZE_1")
	expect(stored, "IntentStored", "store intent")
	expect(intent.FinalizationIntent.Candidate.ResultFingerprint, candidate.ResultFingerprint, "intent candidate fingerprint")
	expect(intent.FinalizationIntent.OperationId, "OP_FINALIZE_1", "intent operation identity")

	local resultStatus, _, resultReason = repository:GetResult(candidate.MatchId)
	expect(resultStatus, "Pending", "unfinalized result status")
	expect(resultReason, "FinalizationIntentPending", "unfinalized result reason")
	local intentStatus, recoveredIntent = repository:GetFinalizationIntent(candidate.MatchId)
	expect(intentStatus, "Found", "intent read")
	expect(recoveredIntent.Candidate.ResultFingerprint, candidate.ResultFingerprint, "recovered candidate fingerprint")

	expect(repository:Destroy(), true, "first repository shutdown")
	local restarted = Repository.new({
		Store = store,
		KeyBuilder = function(matchId) return "RESULT:" .. matchId end,
		SchemaVersion = "test-schema-v1",
		GetOptions = { UseCache = false },
		CreateSignal = syncSignal,
		Spawn = function(callback) callback() end,
		ClaimLeaseSeconds = 30,
		Clock = function() return 1001 end,
		ReturnFailurePolicy = function(failureClass) return failureClass == "Transient" end,
	})
	local restartStatus, restartIntent = restarted:GetFinalizationIntent(candidate.MatchId)
	expect(restartStatus, "Found", "restart intent status")
	expect(restartIntent.OperationId, "OP_FINALIZE_1", "restart operation identity")
	local finalized, aggregate = restarted:FinalizeResult(candidate, plan, restartIntent.OperationId, 0)
	expect(finalized, "Finalized", "result and plan commit after restart")
	expect(aggregate.FinalizationIntent, nil, "intent cleared only on atomic result commit")
	expect(aggregate.Result.ResultFingerprint, candidate.ResultFingerprint, "finalized result")
	expect(aggregate.RewardPlan.Fingerprint, plan.Fingerprint, "finalized reward plan")
	expect(restarted:GetResult(candidate.MatchId), "Found", "durable result read")
	restarted:Destroy()
end)

run("terminal intent is immutable and cannot be replaced by a different candidate", function()
	local repository, _, _, candidate = fixture()
	expect(repository:StoreFinalizationIntent(candidate, "OP_FINALIZE_1"), "IntentStored", "initial intent")
	local changed = clone(candidate)
	changed.ResultFingerprint = "different-terminal-result"
	local status, _, reason = repository:StoreFinalizationIntent(changed, "OP_FINALIZE_2")
	expect(status, "Conflict", "replacement intent status")
	expect(reason, "FinalizationIntentIdentityConflict", "replacement intent reason")
	local readStatus, intent = repository:GetFinalizationIntent(candidate.MatchId)
	expect(readStatus, "Found", "original intent remains")
	expect(intent.Candidate.ResultFingerprint, candidate.ResultFingerprint, "original candidate retained")
	repository:Destroy()
end)

run("unknown terminal intent write is reconciled by reading the durable value", function()
	local repository, store, _, candidate = fixture()
	store.FailAfterUpdate = true
	local status, _, reason = repository:StoreFinalizationIntent(candidate, "OP_FINALIZE_1")
	expect(status, "Pending", "unknown write status")
	expect(reason, "StoreWriteUnavailable", "unknown write reason")
	store.FailAfterUpdate = false
	local readStatus, intent = repository:GetFinalizationIntent(candidate.MatchId)
	expect(readStatus, "Found", "read-after-unknown status")
	expect(intent.Candidate.ResultFingerprint, candidate.ResultFingerprint, "read-after-unknown candidate")
	repository:Destroy()
end)

run("finalization atomically stores immutable result plan and grant ledger", function()
	local repository, _, data, candidate, plan = fixture()
	local status, aggregate = repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	expect(status, "Finalized", "status")
	expect(aggregate.RecordRevision, 1, "record revision")
	expect(aggregate.Result.ResultFingerprint, candidate.ResultFingerprint, "result fingerprint")
	expect(aggregate.RewardPlan.Fingerprint, plan.Fingerprint, "plan fingerprint")
	expect(aggregate.GrantDeliveryLedger.GRANT_101.State, "Pending", "grant state")
	expect(data["RESULT:MATCH_001"] ~= nil, true, "durable aggregate")
	repository:Destroy()
end)

run("sparse participant arrays and reward grant arrays are rejected", function()
	local repository, _, _, candidate, plan = fixture()
	local sparseCandidate = clone(candidate)
	sparseCandidate.Participants[3] = sparseCandidate.Participants[2]
	sparseCandidate.Participants[2] = nil
	local participantStatus, _, participantReason = repository:FinalizeResult(
		sparseCandidate, plan, "OP_SPARSE_PARTICIPANTS", 0
	)
	expect(participantStatus, "Invalid", "sparse participant status")
	expect(participantReason, "InvalidResultParticipants", "sparse participant reason")

	local sparsePlan = clone(plan)
	sparsePlan.Grants[3] = sparsePlan.Grants[2]
	sparsePlan.Grants[2] = nil
	local grantStatus, _, grantReason = repository:FinalizeResult(
		candidate, sparsePlan, "OP_SPARSE_GRANTS", 0
	)
	expect(grantStatus, "Invalid", "sparse grant status")
	expect(grantReason, "InvalidRewardPlan", "sparse grant reason")
	repository:Destroy()
end)

run("same finalization fingerprints are idempotent", function()
	local repository, _, _, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	local status, aggregate = repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	expect(status, "AlreadyFinalized", "status")
	expect(aggregate.RecordRevision, 1, "revision unchanged")
	repository:Destroy()
end)

run("different result fingerprint conflicts with immutable result", function()
	local repository, _, _, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	local changed = clone(candidate)
	changed.ResultFingerprint = "different-result"
	local changedPlan = clone(plan)
	changedPlan.ResultFingerprint = changed.ResultFingerprint
	for _, grant in ipairs(changedPlan.Grants) do
		grant.Payload.ResultFingerprint = changed.ResultFingerprint
	end
	local status, _, reason = repository:FinalizeResult(changed, changedPlan, "OP_FINALIZE_2", 0)
	expect(status, "Conflict", "status")
	expect(reason, "ImmutableResultConflict", "reason")
	repository:Destroy()
end)

run("incorrect expected revision blocks finalization", function()
	local repository, _, _, candidate, plan = fixture()
	local status, _, reason = repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 2)
	expect(status, "Conflict", "status")
	expect(reason, "RevisionMismatch", "reason")
	repository:Destroy()
end)

run("claim and profile confirmation advance the grant ledger", function()
	local repository, _, _, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	local status, aggregate = repository:ClaimGrant(candidate.MatchId, "GRANT_101", "WORKER_A", 1)
	expect(status, "Claimed", "claim")
	expect(aggregate.GrantDeliveryLedger.GRANT_101.State, "Claimed", "claim state")
	local applied, result = repository:MarkGrantApplied(candidate.MatchId, "GRANT_101", "WORKER_A", 8, 2)
	expect(applied, "Applied", "apply")
	expect(result.GrantDeliveryLedger.GRANT_101.ProfileRevision, 8, "profile revision")
	repository:Destroy()
end)

run("active grant claim cannot be stolen by another worker", function()
	local repository, _, _, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	repository:ClaimGrant(candidate.MatchId, "GRANT_101", "WORKER_A", 1)
	local status, aggregate = repository:ClaimGrant(candidate.MatchId, "GRANT_101", "WORKER_B", 2)
	expect(status, "AlreadyClaimed", "claim status")
	expect(aggregate.GrantDeliveryLedger.GRANT_101.ClaimIdentity, "WORKER_A", "claim owner")
	repository:Destroy()
end)

run("reward claim can be released only by its matching claim identity", function()
	local repository, _, _, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	local claimed, aggregate = repository:ClaimGrant(candidate.MatchId, "GRANT_101", "WORKER_A", 1)
	expect(claimed, "Claimed", "claim")
	local released, pending = repository:ReleaseGrantClaim(candidate.MatchId, "GRANT_101", "WORKER_A", "PersistencePending", aggregate.RecordRevision)
	expect(released, "Released", "release")
	expect(pending.GrantDeliveryLedger.GRANT_101.State, "Pending", "pending state")
	expect(pending.GrantDeliveryLedger.GRANT_101.ClaimIdentity, nil, "claim cleared")
	expect(pending.GrantDeliveryLedger.GRANT_101.AttemptCount, 1, "attempt retained")
	local wrong, _, wrongReason = repository:ReleaseGrantClaim(candidate.MatchId, "GRANT_101", "WORKER_B", "Stale", pending.RecordRevision)
	expect(wrong, "Conflict", "wrong owner")
	expect(wrongReason, "GrantClaimMismatch", "wrong owner reason")
	repository:Destroy()
end)

run("return obligations are per participant and idempotent", function()
	local repository, _, _, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	local status, aggregate = repository:CreateReturnObligations(candidate.MatchId, "return-policy-v1", 1)
	expect(status, "Created", "create")
	expect(aggregate.ReturnLedger["101"].State, "Pending", "survivor return")
	expect(aggregate.ReturnLedger["202"].State, "Pending", "threat return")
	local repeated = repository:CreateReturnObligations(candidate.MatchId, "return-policy-v1", 1)
	expect(repeated, "AlreadyCreated", "idempotency")
	repository:Destroy()
end)

run("return claim and verified arrival complete one participant", function()
	local repository, _, _, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	repository:CreateReturnObligations(candidate.MatchId, "return-policy-v1", 1)
	local claimed, aggregate = repository:ClaimReturn(candidate.MatchId, 101, "RETURN_ATTEMPT_1", "WORKER_A", 2)
	expect(claimed, "Claimed", "claim")
	local entry = aggregate.ReturnLedger["101"]
	local arrived, completed = repository:RecordReturnArrival(candidate.MatchId, 101, "RETURN_ATTEMPT_1", {
		ReturnId = entry.ReturnId, ResultId = entry.ResultId, MatchId = candidate.MatchId,
		UserId = 101, ReturnAttemptId = "RETURN_ATTEMPT_1",
		DestinationPlaceId = 100, DestinationJobId = "HUB_JOB",
	}, 3)
	expect(arrived, "Completed", "arrival")
	expect(completed.ReturnLedger["101"].State, "Completed", "return state")
	expect(completed.ReturnLedger["202"].State, "Pending", "other participant independent")
	repository:Destroy()
end)

run("return failure uses injected retry policy rather than a default", function()
	local repository, _, _, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	repository:CreateReturnObligations(candidate.MatchId, "return-policy-v1", 1)
	repository:ClaimReturn(candidate.MatchId, 101, "RETURN_ATTEMPT_1", "WORKER_A", 2)
	local status, aggregate = repository:RecordReturnFailure(candidate.MatchId, 101, "RETURN_ATTEMPT_1", "Transient", 3)
	expect(status, "RetryEligible", "failure status")
	expect(aggregate.ReturnLedger["101"].State, "RetryEligible", "retry state")
	repository:Destroy()
end)

run("missing aggregate is distinct from read uncertainty", function()
	local repository, store = fixture()
	local status = repository:GetResult("MATCH_MISSING")
	expect(status, "NotFound", "missing")
	store.FailRead = true
	local pending = repository:GetResult("MATCH_MISSING")
	expect(pending, "Pending", "read uncertainty")
	repository:Destroy()
end)

run("unsupported aggregate schema is not treated as a valid result", function()
	local repository, _, data, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	data["RESULT:MATCH_001"].SchemaVersion = "older-schema"
	local status, _, reason = repository:GetResult(candidate.MatchId)
	expect(status, "UnsupportedSchema", "schema status")
	expect(reason, "UnsupportedSchema", "schema reason")
	repository:Destroy()
end)

run("unsupported schema blocks ledger mutation", function()
	local repository, _, data, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	data["RESULT:MATCH_001"].SchemaVersion = "older-schema"
	local status = repository:ClaimGrant(candidate.MatchId, "GRANT_101", "WORKER_A", 1)
	expect(status, "UnsupportedSchema", "mutation schema guard")
	repository:Destroy()
end)

run("return failure replay is idempotent", function()
	local repository, _, _, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	repository:CreateReturnObligations(candidate.MatchId, "return-policy-v1", 1)
	repository:ClaimReturn(candidate.MatchId, 101, "RETURN_ATTEMPT_1", "WORKER_A", 2)
	local first, aggregate = repository:RecordReturnFailure(candidate.MatchId, 101, "RETURN_ATTEMPT_1", "Transient", 3)
	expect(first, "RetryEligible", "first failure")
	local revision = aggregate.RecordRevision
	local second, replay = repository:RecordReturnFailure(candidate.MatchId, 101, "RETURN_ATTEMPT_1", "Transient", revision)
	expect(second, "RetryEligible", "failure replay")
	expect(replay.RecordRevision, revision, "replay revision unchanged")
	repository:Destroy()
end)

run("unknown update result remains pending", function()
	local repository, store, _, candidate, plan = fixture()
	store.FailUpdate = true
	local status = repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	expect(status, "Pending", "unknown write")
	repository:Destroy()
end)

run("reconciliation validates grant and return ledgers", function()
	local repository, _, _, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	repository:CreateReturnObligations(candidate.MatchId, "return-policy-v1", 1)
	local status, summary = repository:ReconcileAggregate(candidate.MatchId)
	expect(status, "Reconciled", "reconcile")
	expect(summary.GrantCount, 2, "grant count")
	expect(summary.ReturnCount, 2, "return count")
	repository:Destroy()
end)

run("reconciliation rejects unknown ledger states", function()
	local repository, _, data, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	data["RESULT:MATCH_001"].GrantDeliveryLedger.GRANT_101.State = "UnknownState"
	local status, _, reason = repository:ReconcileAggregate(candidate.MatchId)
	expect(status, "RecoveryRequired", "reconcile")
	expect(reason, "GrantLedgerStateInvalid", "reason")
	repository:Destroy()
end)

run("reads and mutations reject mismatched durable grant identities", function()
	local repository, _, data, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	data["RESULT:MATCH_001"].GrantDeliveryLedger.GRANT_101.PayloadFingerprint = "WRONG_FINGERPRINT"
	local readStatus, _, readReason = repository:GetResult(candidate.MatchId)
	expect(readStatus, "RecoveryRequired", "read status")
	expect(readReason, "GrantLedgerMismatch", "read reason")
	local claimStatus, _, claimReason = repository:ClaimGrant(candidate.MatchId, "GRANT_101", "WORKER_A", 1)
	expect(claimStatus, "RecoveryRequired", "claim status")
	expect(claimReason, "GrantLedgerMismatch", "claim reason")
	repository:Destroy()
end)

run("reads reject a reward plan bound to a different result", function()
	local repository, _, data, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	data["RESULT:MATCH_001"].RewardPlan.ResultFingerprint = "WRONG_RESULT_FINGERPRINT"
	local status, _, reason = repository:GetResult(candidate.MatchId)
	expect(status, "RecoveryRequired", "read status")
	expect(reason, "RewardPlanResultIdentityMismatch", "read reason")
	repository:Destroy()
end)

run("reconciliation detects a missing per-player return obligation", function()
	local repository, _, data, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	repository:CreateReturnObligations(candidate.MatchId, "return-policy-v1", 1)
	data["RESULT:MATCH_001"].ReturnLedger["202"] = nil
	local status, _, reason = repository:ReconcileAggregate(candidate.MatchId)
	expect(status, "RecoveryRequired", "reconcile")
	expect(reason, "ReturnLedgerCountMismatch", "missing return obligation ledger count reason")
	repository:Destroy()
end)

run("reconciliation detects an unexpected grant ledger entry", function()
	local repository, _, data, candidate, plan = fixture()
	repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	data["RESULT:MATCH_001"].GrantDeliveryLedger.EXTRA = {
		GrantId = "EXTRA", PayloadFingerprint = "unexpected", State = "Pending",
	}
	local status, _, reason = repository:ReconcileAggregate(candidate.MatchId)
	expect(status, "RecoveryRequired", "reconcile")
	expect(reason, "GrantLedgerSetMismatch", "unexpected grant ledger set reason")
	repository:Destroy()
end)

run("repository requires explicit store key and retry policy dependencies", function()
	local ok = pcall(function()
		Repository.new({
			Store = { GetAsync = function() end, UpdateAsync = function() end },
			KeyBuilder = function(matchId) return "RESULT:" .. matchId end,
			SchemaVersion = "schema-v1",
			ClaimLeaseSeconds = 30,
		})
	end)
	expect(ok, false, "missing return failure policy")
end)

run("invalid key builder output is rejected without storage access", function()
	local repository, _, _, candidate, plan = fixture()
	repository._keyBuilder = function(_) return "" end
	local status, _, reason = repository:FinalizeResult(candidate, plan, "OP_FINALIZE_1", 0)
	expect(status, "Invalid", "status")
	expect(reason, "InvalidAggregateKey", "reason")
	repository:Destroy()
end)

run("reward plan must bind to the exact immutable result identity", function()
	local repository, _, data, candidate, plan = fixture()
	local changed = clone(plan)
	changed.ResultFingerprint = "different-result-fingerprint"
	local status, _, reason = repository:FinalizeResult(candidate, changed, "OP_FINALIZE_1", 0)
	expect(status, "Invalid", "identity mismatch status")
	expect(reason, "RewardPlanResultIdentityMismatch", "identity mismatch reason")
	expect(data["RESULT:MATCH_001"], nil, "mismatched plan is not persisted")
	repository:Destroy()
end)

run("grant payload must bind to the exact result participant", function()
	local repository, _, data, candidate, plan = fixture()
	local changed = clone(plan)
	changed.Grants[1].Payload.ResultFingerprint = "different-result-fingerprint"
	local status, _, reason = repository:FinalizeResult(candidate, changed, "OP_FINALIZE_1", 0)
	expect(status, "Invalid", "grant identity mismatch status")
	expect(reason, "RewardGrantResultIdentityMismatch", "grant identity mismatch reason")
	expect(data["RESULT:MATCH_001"], nil, "mismatched grant is not persisted")
	repository:Destroy()
end)

run("terminal roster must contain exactly one Threat and at least one Survivor", function()
	local repository, _, data, candidate, plan = fixture()
	local changed = clone(candidate)
	changed.Participants[2].Role = "Survivor"
	local status, _, reason = repository:FinalizeResult(changed, plan, "OP_FINALIZE_1", 0)
	expect(status, "Invalid", "invalid roster status")
	expect(reason, "InvalidResultParticipants", "invalid roster reason")
	expect(data["RESULT:MATCH_001"], nil, "invalid roster is not persisted")
	repository:Destroy()
end)

run("invalid result and reward plan are rejected before storage", function()
	local repository, _, data, candidate, plan = fixture()
	local changed = clone(candidate)
	changed.ResultFingerprint = ""
	local status = repository:FinalizeResult(changed, plan, "OP_FINALIZE_1", 0)
	expect(status, "Invalid", "invalid status")
	expect(data["RESULT:MATCH_001"], nil, "no write")
	repository:Destroy()
end)

print(string.format("MatchResultsRepository self-test: %d/25 passed", passed))
