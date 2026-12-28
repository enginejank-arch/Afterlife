--!strict
-- Production policy provider must refuse candidate/unapproved policy versions.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Provider = require(Services:WaitForChild("MatchOutcomePolicyProvider"))

local function config()
	return {
		ApprovalStatus = "Approved",
		PolicyRevision = "TEST_OWNER_POLICY_REVISION",
		SurvivorVictoryPolicyVersion = "RS_SVP_OWNER_APPROVED_TEST_V1",
		DisconnectPolicyVersion = "RS_DISCONNECT_OWNER_APPROVED_TEST_V1",
		ResultDefinitionVersion = "RS_RESULT_OWNER_APPROVED_TEST_V1",
		DisconnectGraceSeconds = 30,
		MapId = "HollowForest",
		MapVersion = "HF_TEST_VERSION",
	}
end

local candidateVictory = config()
candidateVictory.SurvivorVictoryPolicyVersion = "RS_SVP_AT_LEAST_ONE_ESCAPED_CANDIDATE_V1"
local status1, policies1, reason1 = Provider.new(candidateVictory):GetPolicies("HollowForest", "HF_TEST_VERSION")
assert(status1 == "Unavailable" and policies1 == nil and reason1 == "OwnerApprovedOutcomePoliciesRequired",
	"Candidate Survivor victory threshold must remain blocked")

local candidateDisconnect = config()
candidateDisconnect.DisconnectPolicyVersion = "RS_DISCONNECT_CANDIDATE_V1"
local status2, policies2, reason2 = Provider.new(candidateDisconnect):GetPolicies("HollowForest", "HF_TEST_VERSION")
assert(status2 == "Unavailable" and policies2 == nil and reason2 == "OwnerApprovedOutcomePoliciesRequired",
	"Candidate disconnect policy must remain blocked")

local missingGrace = config()
missingGrace.DisconnectGraceSeconds = nil
local status3 = Provider.new(missingGrace):GetPolicies("HollowForest", "HF_TEST_VERSION")
assert(status3 == "Unavailable", "Missing grace configuration must fail closed")

local mismatchedMap = config()
local status4, _, reason4 = Provider.new(mismatchedMap):GetPolicies("ForgottenValley", "HF_TEST_VERSION")
assert(status4 == "Rejected" and reason4 == "OutcomePolicyMapMismatch", "Map mismatch must be rejected")

local mismatchedVersion = config()
local status5, _, reason5 = Provider.new(mismatchedVersion):GetPolicies("HollowForest", "STALE_VERSION")
assert(status5 == "Rejected" and reason5 == "OutcomePolicyMapVersionMismatch",
	"Map version mismatch must be rejected")

local provider = Provider.new(config())
local status6, policies6, reason6 = provider:GetPolicies("HollowForest", "HF_TEST_VERSION")
assert(status6 == "Found" and policies6 ~= nil and reason6 == nil, "Complete explicitly approved test config should resolve")
assert(policies6.DisconnectGraceSeconds == 30, "Injected test grace must be preserved without a hidden default")
assert(provider:Destroy() == true, "Provider destruction should succeed")
local status7 = provider:GetPolicies("HollowForest", "HF_TEST_VERSION")
assert(status7 == "Unavailable", "Destroyed provider must fail closed")

print("MatchOutcomePolicyProviderTest: candidate policies and incomplete configs fail closed")
