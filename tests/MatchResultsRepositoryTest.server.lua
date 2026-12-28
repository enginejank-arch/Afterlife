--!strict
-- MatchResultsRepository aggregate, claim, arrival and recovery contract tests.
-- All persistence uses isolated in-memory DataStore doubles.

local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Repository = require(Services:WaitForChild("MatchResultsRepository"))

local stores = {}
local dataStoreService = {}
function dataStoreService:GetDataStore(name: string)
	if stores[name] == nil then
		local data = {}
		local store = {}
		function store:GetAsync(key: string) return data[key] end
		function store:UpdateAsync(key: string, transform: (any) -> any)
			local value = transform(data[key])
			data[key] = value
			return value
		end
		stores[name] = store
	end
	return stores[name]
end

local now = 100
local repository = Repository.new({ DataStoreService = dataStoreService, AllowedReturnPlaceId = 2001, Clock = function() return now end })
local result = {
	MatchId = "MATCH_A", ResultId = "MATCH_A_RESULT_V1", ResultFingerprint = "RESULT_FINGERPRINT_A",
	Participants = { { UserId = 1001, Role = "Threat" }, { UserId = 1002, Role = "Survivor" } },
}
local plan = {
	Version = "RS_REWARD_V1", Fingerprint = "PLAN_FINGERPRINT_A",
	Grants = {
		{ GrantId = "MATCH_A_G_1001", UserId = 1001, Payload = { Currency = 35, Experience = 175 }, PayloadFingerprint = "35_175_" },
		{ GrantId = "MATCH_A_G_1002", UserId = 1002, Payload = { Currency = 40, Experience = 200 }, PayloadFingerprint = "40_200_" },
	},
}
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

run("result and complete reward plan commit atomically", function()
	local status, aggregate = repository:FinalizeResult(result, plan, "MATCH_A_FINALIZE_V1", nil)
	expect(status, "Finalized", "finalization status")
	expect(aggregate.Result.ResultId, result.ResultId, "immutable result")
	expect(aggregate.RewardPlan.Fingerprint, plan.Fingerprint, "immutable reward plan")
	expect(aggregate.RecordRevision, 1, "initial revision")
	local pending = repository:GetPendingGrantMatchIds(1001)
	expect(#pending, 1, "user grant index")
	expect(pending[1], "MATCH_A", "indexed match")
end)

run("same result fingerprint is idempotent and changed result conflicts", function()
	local status = repository:FinalizeResult(result, plan, "MATCH_A_FINALIZE_V1", nil)
	expect(status, "AlreadyFinalized", "idempotent finalize")
	local changed = table.clone(result)
	changed.ResultFingerprint = "RESULT_FINGERPRINT_B"
	local conflict = repository:FinalizeResult(changed, plan, "MATCH_A_FINALIZE_V1", nil)
	expect(conflict, "Conflict", "immutable result conflict")
end)

run("grant claims are fenced and successful application removes recovery index", function()
	local _, aggregate = repository:GetResult("MATCH_A")
	local claimStatus, claim = repository:ClaimGrant("MATCH_A", "MATCH_A_G_1001", "CLAIM_A", aggregate.RecordRevision)
	expect(claimStatus, "Claimed", "grant claim")
	local applied = repository:MarkGrantApplied("MATCH_A", "MATCH_A_G_1001", "CLAIM_A", 9, claim.Aggregate.RecordRevision)
	expect(applied, "Applied", "grant acknowledgement")
	local pending = repository:GetPendingGrantMatchIds(1001)
	expect(#pending, 0, "grant recovery index removed")
end)

run("return obligations are created for every participant and teleport intent is durable", function()
	local _, aggregate = repository:GetResult("MATCH_A")
	local status, updated = repository:CreateReturnObligations("MATCH_A", "RS_PUBLIC_HUB_RETURN_V1", aggregate.RecordRevision)
	expect(status, "Created", "return obligation creation")
	expect(updated.ReturnLedger["1001"].State, "Pending", "threat return")
	expect(updated.ReturnLedger["1002"].State, "Pending", "survivor return")
	local pending = repository:GetPendingReturnMatchIds(1002)
	expect(#pending, 1, "return recovery index")
	local claimStatus, claimed = repository:ClaimReturn("MATCH_A", 1002, "RETURN_ATTEMPT_A", "RETURN_CLAIM_A", updated.RecordRevision)
	expect(claimStatus, "Claimed", "return claim")
	local requested = repository:MarkReturnTeleportRequested("MATCH_A", 1002, "RETURN_ATTEMPT_A", "RETURN_CLAIM_A", claimed.RecordRevision)
	expect(requested, "Requested", "teleport intent")
end)

run("verified return arrival requires exact attempt and claim identity", function()
	local _, aggregate = repository:GetResult("MATCH_A")
	local entry = aggregate.ReturnLedger["1002"]
	local status = repository:RecordReturnArrival("MATCH_A", 1002, entry.ReturnAttemptId, {
		MatchId = "MATCH_A", ResultId = "MATCH_A_RESULT_V1", ReturnId = entry.ReturnId,
		UserId = 1002, ReturnAttemptId = entry.ReturnAttemptId, ClaimIdentity = entry.ClaimIdentity,
		DestinationPolicyVersion = "RS_PUBLIC_HUB_RETURN_V1",
		DestinationPlaceId = 2001, DestinationJobId = "HUB_JOB",
	}, aggregate.RecordRevision)
	expect(status, "Completed", "verified return")
	local pending = repository:GetPendingReturnMatchIds(1002)
	expect(#pending, 0, "return recovery index removed")
end)

run("rejoined destination recovery rejects any non-hub place", function()
	local status = repository:CompleteReturnAtDestination("MATCH_A", 1001, 2002, "BAD_JOB")
	expect(status, "Invalid", "wrong destination place")
end)

run("rejoined destination recovers offline return without a teleport", function()
	local status = repository:CompleteReturnAtDestination("MATCH_A", 1001, 2001, "HUB_JOB_2")
	expect(status, "Completed", "offline participant return recovery")
	local _, aggregate = repository:GetResult("MATCH_A")
	expect(aggregate.ReturnLedger["1001"].ArrivalMode, "RejoinedDestination", "recovery mode")
	local summaryStatus, summary = repository:ReconcileAggregate("MATCH_A")
	expect(summaryStatus, "Reconciled", "aggregate reconciliation")
	expect(summary.Returns.Completed, 2, "all participants returned")
end)

run("InvalidMatch result permits a zero-grant plan", function()
	local invalidResult = {
		MatchId = "MATCH_INVALID", ResultId = "MATCH_INVALID_RESULT_V1",
		ResultFingerprint = "INVALID_RESULT_FINGERPRINT",
		Outcome = "InvalidMatch",
		Participants = { { UserId = 3001, Role = "Unassigned" }, { UserId = 3002, Role = "Unassigned" } },
	}
	local noRewards = { Version = "RS_REWARD_V1", Fingerprint = "NO_REWARD_PLAN", Grants = {} }
	local status, aggregate = repository:FinalizeResult(invalidResult, noRewards, "MATCH_INVALID_FINALIZE_V1", nil)
	expect(status, "Finalized", "invalid match result")
	expect(#aggregate.GrantDeliveryLedger, 0, "no reward grants")
end)

repository:Destroy()
print(string.format("MatchResultsRepository self-test: %d/7 passed", passed))
