--!strict
-- Deterministic allowlisted return destination policy tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Policy = require(Services:WaitForChild("ReturnDestinationPolicy"))

local policy = Policy.new({ LobbyPlaceId = 12345, MatchPlaceId = 54321 })
assert(policy.Version == "RS_RETURN_DESTINATION_V1", "Policy version missing")
assert(policy.Deterministic == true and table.isfrozen(policy), "Policy must be deterministic and immutable")

local record = { MatchId = "match-return-01" }
local participant = { UserId = 1001 }
local aggregate = { Result = { MatchId = "match-return-01" } }
local destination, reason = policy:ResolveDestination(record, participant, aggregate)
assert(reason == nil and destination ~= nil, "Valid return context rejected")
assert(destination.DestinationPlaceId == 12345, "Destination must be configured LobbyPlaceId")
assert(destination.PolicyVersion == policy.Version, "Destination policy version mismatch")

local unapprovedRecord = { MatchId = "match-return-01", LobbyPlaceId = 99999 }
local unapproved, unapprovedReason = policy:ResolveDestination(unapprovedRecord, participant, aggregate)
assert(unapproved == nil and unapprovedReason == "ReturnDestinationNotAllowlisted", "Unapproved lobby destination must be rejected")

local wrongSourceRecord = { MatchId = "match-return-01", MatchPlaceId = 99999 }
local wrongSource, wrongSourceReason = policy:ResolveDestination(wrongSourceRecord, participant, aggregate)
assert(wrongSource == nil and wrongSourceReason == "ReturnSourcePlaceMismatch", "Wrong MatchPlace source must be rejected")

local mismatchAggregate = { Result = { MatchId = "different-match" } }
local invalid, invalidReason = policy:ResolveDestination(record, participant, mismatchAggregate)
assert(invalid == nil and invalidReason == "InvalidReturnDestinationContext", "Mismatched result context must be rejected")

local invalidConfigOk = pcall(function()
	Policy.new({ LobbyPlaceId = 12345, MatchPlaceId = 12345 })
end)
assert(invalidConfigOk == false, "Lobby and Match place IDs must differ")

print("ReturnDestinationPolicy self-test: passed")
