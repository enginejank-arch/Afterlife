--!strict
-- TransferAttemptCorrelation deterministic failure-injection contract tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Correlation = require(Services:WaitForChild("TransferAttemptCorrelation"))

local function makeRecord()
	return {
		MatchId = "match-01",
		LobbyId = "lobby-01",
		StartToken = "start-token-01",
		PlaceId = 12345,
		LaunchAttempts = 2,
		State = "Launched",
		RosterUserIds = { 101, 202 },
		RetryAttempts = {
			["101"] = 0,
			["202"] = 1,
		},
		RetryingUserIds = {
			["202"] = {
				Attempt = 1,
				LeaseUntil = 500,
			},
		},
		Arrivals = {},
		FailedUserIds = {},
	}
end

local record = makeRecord()
local launchData = Correlation.BuildTeleportData(record, "Launch")
assert(launchData ~= nil, "Launch attempt data should be built from a persisted record")
assert(Correlation.MatchesFailure(record, launchData, 101), "Current launch failure should correlate")
assert(Correlation.MatchesFailure(record, launchData, 202), "Launch correlation should preserve the current per-player counter")
assert(Correlation.MatchesArrival(record, launchData, 101), "Current launch arrival should correlate")

local staleLaunch = table.clone(launchData)
staleLaunch.LaunchAttemptNumber -= 1
assert(not Correlation.MatchesFailure(record, staleLaunch, 101), "Previous full-launch attempt must be rejected")

local wrongStart = table.clone(launchData)
wrongStart.StartToken = "different-start-token"
assert(not Correlation.MatchesFailure(record, wrongStart, 101), "Different start token must be rejected")

local wrongMatch = table.clone(launchData)
wrongMatch.MatchId = "different-match"
assert(not Correlation.MatchesFailure(record, wrongMatch, 101), "Different match must be rejected")

assert(not Correlation.MatchesFailure(record, launchData, 999), "Non-roster player must be rejected")

local retryRecord = makeRecord()
retryRecord.RetryAttempts["202"] = 2
retryRecord.RetryingUserIds["202"] = {
	Attempt = 2,
	LeaseUntil = 600,
}
local retryData = Correlation.BuildTeleportData(retryRecord, "Retry")
assert(retryData ~= nil, "Retry attempt data should be built after durable claim")
assert(Correlation.MatchesFailure(retryRecord, retryData, 202), "Current retry failure should correlate")
assert(Correlation.MatchesArrival(retryRecord, retryData, 202), "Current retry arrival should correlate")

local staleRetry = table.clone(retryData)
staleRetry.PlayerAttemptNumbers = table.clone(retryData.PlayerAttemptNumbers)
staleRetry.PlayerAttemptNumbers["202"] = 1
assert(not Correlation.MatchesFailure(retryRecord, staleRetry, 202), "Previous player retry attempt must be rejected")

local leaseExpiredOrReclaimed = table.clone(retryRecord)
leaseExpiredOrReclaimed.RetryingUserIds = {}
assert(not Correlation.MatchesFailure(leaseExpiredOrReclaimed, retryData, 202), "Retry event without the exact durable retry claim must be rejected")

local afterArrival = table.clone(retryRecord)
afterArrival.Arrivals = { ["202"] = true }
afterArrival.RetryingUserIds = {}
assert(not Correlation.MatchesFailure(afterArrival, retryData, 202), "Arrival must dominate a delayed failure event")
assert(Correlation.MatchesArrival(afterArrival, retryData, 202), "Duplicate verified arrival must remain idempotent")
local terminalRecord = table.clone(retryRecord)
terminalRecord.State = "Completed"
terminalRecord.Arrivals = {}
assert(not Correlation.MatchesFailure(terminalRecord, retryData, 202), "Terminal match must ignore delayed failure events")

local afterNewFullLaunch = table.clone(retryRecord)
afterNewFullLaunch.LaunchAttempts += 1
assert(not Correlation.MatchesFailure(afterNewFullLaunch, retryData, 202), "Prior launch/retry event must not mutate a newer launch")

assert(Correlation.BuildTeleportData(record, "Unknown") == nil, "Unknown transfer kind must fail closed")
assert(Correlation.BuildTeleportData({ MatchId = "bad" }, "Launch") == nil, "Incomplete durable record must fail closed")

print("TransferAttemptCorrelation self-test: passed")
