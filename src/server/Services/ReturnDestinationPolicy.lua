--!strict
-- RUINED SEASON | Deterministic, allowlisted return destination policy.
-- Only the configured LobbyPlace is eligible. Client-supplied destinations are never accepted.

local MultiplayerConfig = require(script.Parent:WaitForChild("MultiplayerConfig"))

local Policy = {}
Policy.Version = "RS_RETURN_DESTINATION_V1"
Policy.Deterministic = true

local function isPositiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

function Policy.new(config: any?)
	local resolved = config or MultiplayerConfig
	local lobbyPlaceId = resolved.LobbyPlaceId
	local matchPlaceId = resolved.MatchPlaceId
	assert(isPositiveInteger(lobbyPlaceId), "LobbyPlaceIdMustBeConfigured")
	assert(isPositiveInteger(matchPlaceId), "MatchPlaceIdMustBeConfigured")
	assert(lobbyPlaceId ~= matchPlaceId, "LobbyAndMatchPlacesMustDiffer")

	local instance = {
		Version = Policy.Version,
		Deterministic = true,
		_LobbyPlaceId = lobbyPlaceId,
		_MatchPlaceId = matchPlaceId,
	}
	function instance:ResolveDestination(matchRecord: any, participant: any, aggregate: any)
		if typeof(matchRecord) ~= "table" or typeof(matchRecord.MatchId) ~= "string" or matchRecord.MatchId == ""
			or typeof(participant) ~= "table" or not isPositiveInteger(participant.UserId)
			or typeof(aggregate) ~= "table" or typeof(aggregate.Result) ~= "table"
			or aggregate.Result.MatchId ~= matchRecord.MatchId then
			return nil, "InvalidReturnDestinationContext"
		end
		if matchRecord.LobbyPlaceId ~= nil and matchRecord.LobbyPlaceId ~= self._LobbyPlaceId then
			return nil, "ReturnDestinationNotAllowlisted"
		end
		if matchRecord.MatchPlaceId ~= nil and matchRecord.MatchPlaceId ~= self._MatchPlaceId then
			return nil, "ReturnSourcePlaceMismatch"
		end
		return {
			DestinationPlaceId = self._LobbyPlaceId,
			PolicyVersion = self.Version,
		}, nil
	end
	return table.freeze(instance)
end

return table.freeze(Policy)
