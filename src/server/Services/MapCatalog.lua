--!strict
-- RUINED SEASON | V1 Map Catalog
-- Canonical map-to-pillar and map-to-controller identity registry.
-- This catalog contains scope/identity only; it does not imply authored map assets exist.

local definitions = {
	HollowForest = table.freeze({
		MapId = "HollowForest",
		DisplayName = "Hollow Forest",
		Pillar = "Monster",
		ControllerMode = "EmbodiedMonster",
		ThreatId = "Warden",
		ThreatRole = "Warden",
	}),
	ForgottenValley = table.freeze({
		MapId = "ForgottenValley",
		DisplayName = "Forgotten Valley",
		Pillar = "Disaster",
		ControllerMode = "EnvironmentController",
		ThreatId = "Tempest",
		ThreatRole = "Tempest",
	}),
	RookeryFairgrounds = table.freeze({
		MapId = "RookeryFairgrounds",
		DisplayName = "Rookery Fairgrounds",
		Pillar = "Monster",
		ControllerMode = "EmbodiedMonster",
		ThreatId = "Bellman",
		ThreatRole = "Bellman",
	}),
	AshglassFoundry = table.freeze({
		MapId = "AshglassFoundry",
		DisplayName = "Ashglass Foundry",
		Pillar = "Monster",
		ControllerMode = "EmbodiedMonster",
		ThreatId = "Breaker",
		ThreatRole = "Breaker",
	}),
	CinderlineRidge = table.freeze({
		MapId = "CinderlineRidge",
		DisplayName = "Cinderline Ridge",
		Pillar = "Disaster",
		ControllerMode = "EnvironmentController",
		ThreatId = "Wildfire",
		ThreatRole = "Wildfire",
	}),
}

local MapCatalog = {}

function MapCatalog.GetDefinition(mapId: string)
	return definitions[mapId]
end

function MapCatalog.IsSupportedMap(mapId: string): boolean
	return typeof(mapId) == "string" and definitions[mapId] ~= nil
end

function MapCatalog.GetThreatRole(mapId: string): string?
	local definition = definitions[mapId]
	return definition and definition.ThreatRole or nil
end

function MapCatalog.GetAllMapIds(): {string}
	local result = {}
	for mapId in pairs(definitions) do
		table.insert(result, mapId)
	end
	table.sort(result)
	return result
end

return table.freeze(MapCatalog)
