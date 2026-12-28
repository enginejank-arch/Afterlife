--!strict
-- PlayerDataService legacy reward transaction idempotency tests.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local PlayerDataService = require(Services:WaitForChild("PlayerDataService"))

local store = {}
local players = {}
local http = {}
function http:GenerateGUID(_) return "TEST_GUID" end
local service = PlayerDataService.new({
	DataStoreService = {
		GetDataStore = function(_, name)
			assert(name == "AFTERLIFE_PlayerProfiles_v1", "Profile store identity changed")
			return store
		end,
	},
	Players = players,
	HttpService = http,
	JobId = "PERSISTENCE_TEST_JOB",
	Clock = function() return 100 end,
})

local profile = {
	SchemaVersion = 2,
	Revision = 0,
	Currency = 100,
	Experience = 20,
	Level = 1,
	Stats = {
		MatchesPlayed = 0,
		SurvivorWins = 0,
		ThreatWins = 0,
		ThreatAssignments = 0,
		Escapes = 0,
		Rescues = 0,
		ObjectivesCompleted = 0,
	},
	OwnedCosmetics = {},
	EquippedCosmetics = {},
	RewardTransactions = {},
	DurableRewardGrants = {},
	Receipts = {},
	LastUpdatedAt = 100,
}
function service:_updateOwnedSession(userId, transform)
	assert(userId == 101, "Unexpected test user")
	local updated = transform(profile)
	profile = updated
	return profile, nil
end

local storeAttempts = 0
service._store = {
	UpdateAsync = function(_, key, transform)
		assert(key == "U_101", "unexpected profile key")
		storeAttempts += 1
		if storeAttempts < 3 then error("InjectedDataStoreUnavailable") end
		return transform(nil)
	end,
}
local retriedProfile, retryReason = service:_updateUnqueued(101, function(current)
	current.Currency += 1
	current.Revision += 1
	return current
end)
assert(retryReason == nil and retriedProfile ~= nil, "profile write should recover within the bounded retry count")
assert(storeAttempts == 3, "profile write should stop after the configured three attempts")
assert(retriedProfile.Currency == 1, "profile transform should commit once after the injected failures")

local originalGrant = {
	Currency = 10,
	Experience = 5,
	Stats = { MatchesPlayed = 1, Escapes = 1 },
}
local firstOk, firstReason = service:GrantRewardTransaction(101, "MATCH_1:101", originalGrant)
assert(firstOk == true and firstReason == nil, "First reward grant should apply")
assert(profile.Currency == 110 and profile.Experience == 25, "First reward delta should be applied exactly once")
assert(profile.Stats.MatchesPlayed == 1 and profile.Stats.Escapes == 1, "Reward stats should be applied")
assert(profile.RewardTransactions["MATCH_1:101"].Payload ~= nil, "Reward tombstone must retain payload evidence")

local replayOk = service:GrantRewardTransaction(101, "MATCH_1:101", table.clone(originalGrant))
assert(replayOk == true, "Exact replay must be idempotently accepted")
assert(profile.Currency == 110 and profile.Experience == 25, "Exact replay must not apply the delta again")
assert(profile.Revision == 1, "Exact replay must not advance the profile revision")

local changedGrant = table.clone(originalGrant)
changedGrant.Currency = 999
local changedOk, changedReason = service:GrantRewardTransaction(101, "MATCH_1:101", changedGrant)
assert(changedOk == false and changedReason == "TransactionConflict",
	"Reused transaction ID with a changed payload must fail closed")
assert(profile.Currency == 110 and profile.Experience == 25, "Conflicting replay must not change profile balances")
assert(profile.Revision == 1, "Conflicting replay must not advance the profile revision")

profile.RewardTransactions["LEGACY_TX"] = { Type = "Reward", AppliedAt = 50 }
local legacyOk, legacyReason = service:GrantRewardTransaction(101, "LEGACY_TX", originalGrant)
assert(legacyOk == false and legacyReason == "TransactionConflict",
	"Legacy reward tombstone without payload evidence must not be assumed equivalent")
assert(profile.Currency == 110, "Legacy ambiguous replay must not duplicate currency")

service:Destroy()
print("PlayerDataServiceRewardIdempotency self-test: passed")
