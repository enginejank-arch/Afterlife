--!strict
-- RUINED SEASON | ReturnDestinationPolicy
-- V1 returns every participant to the public WaitingRoom place. Party continuity
-- is intentionally reset; the arrival adapter creates a fresh public lobby.

local Policy = {
	Version = "RS_PUBLIC_HUB_RETURN_V1",
	Deterministic = true,
}

function Policy:ResolveDestination(_matchRecord: any, _participant: any, _aggregate: any)
	return {
		Approved = true,
		PolicyVersion = self.Version,
		DestinationPlaceId = require(script.Parent:WaitForChild("MultiplayerConfig")).LobbyPlaceId,
		DestinationKind = "PublicLobby",
	}, nil
end

function Policy:ValidateArrival(context: any, entry: any, _aggregate: any)
	local config = require(script.Parent:WaitForChild("MultiplayerConfig"))
	return typeof(context) == "table" and typeof(entry) == "table"
		and context.DestinationPlaceId == config.LobbyPlaceId
		and entry.TargetDestinationPolicyVersion == self.Version
		and context.DestinationPolicyVersion == self.Version
end

return table.freeze(Policy)
