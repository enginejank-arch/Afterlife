--!strict
-- RUINED_SEASON | MapCatalog
-- Canonical V1 identity and runtime-readiness registry. Five entries are in
-- scope; every entry remains unready until authored template/manifest evidence
-- and runtime validation are approved.

local definitions = {
	HollowForest = {
		MapId = "HollowForest",
		DisplayName = "The Hollow Forest",
		TemplateName = "HollowForest",
		MapVersion = "GREYBOX-1",
		Pillar = "MonsterSurvival",
		ThreatArchetypeId = "WARDEN",
		ThreatRole = "Warden",
		ControllerMode = "EmbodiedHunter",
		RuntimeReady = false,
		ManifestStatus = "DesignOnly",
	},
	RookeryFairgrounds = {
		MapId = "RookeryFairgrounds",
		DisplayName = "Rookery Fairgrounds",
		TemplateName = "RookeryFairgrounds",
		MapVersion = "GREYBOX-1",
		Pillar = "MonsterSurvival",
		ThreatArchetypeId = "BELLMAN",
		ThreatRole = "Bellman",
		ControllerMode = "EmbodiedHunter",
		RuntimeReady = false,
		ManifestStatus = "DesignOnly",
	},
	AshglassFoundry = {
		MapId = "AshglassFoundry",
		DisplayName = "Ashglass Foundry",
		TemplateName = "AshglassFoundry",
		MapVersion = "GREYBOX-1",
		Pillar = "MonsterSurvival",
		ThreatArchetypeId = "BREAKER",
		ThreatRole = "Breaker",
		ControllerMode = "EmbodiedHunter",
		RuntimeReady = false,
		ManifestStatus = "DesignOnly",
	},
	ForgottenValley = {
		MapId = "ForgottenValley",
		DisplayName = "The Forgotten Valley",
		TemplateName = "ForgottenValley",
		MapVersion = "GREYBOX-1",
		Pillar = "DisasterSurvival",
		ThreatArchetypeId = "TEMPEST",
		ThreatRole = "Tempest",
		ControllerMode = "EnvironmentalSystem",
		RuntimeReady = false,
		ManifestStatus = "DesignOnly",
	},
	CinderlineRidge = {
		MapId = "CinderlineRidge",
		DisplayName = "Cinderline Ridge",
		TemplateName = "CinderlineRidge",
		MapVersion = "GREYBOX-1",
		Pillar = "DisasterSurvival",
		ThreatArchetypeId = "WILDFIRE",
		ThreatRole = "Wildfire",
		ControllerMode = "EnvironmentalSystem",
		RuntimeReady = false,
		ManifestStatus = "DesignOnly",
	},
}

local ids = {
	"AshglassFoundry",
	"CinderlineRidge",
	"ForgottenValley",
	"HollowForest",
	"RookeryFairgrounds",
}

local MapCatalog = {}

function MapCatalog.Get(mapId: string)
	return definitions[mapId]
end

function MapCatalog.GetDefinition(mapId: string)
	return definitions[mapId]
end

function MapCatalog.IsKnown(mapId: string): boolean
	return definitions[mapId] ~= nil
end

function MapCatalog.IsSupportedMap(mapId: string): boolean
	return definitions[mapId] ~= nil
end

function MapCatalog.IsRuntimeReady(mapId: string): boolean
	local definition = definitions[mapId]
	return definition ~= nil and definition.RuntimeReady == true
end

function MapCatalog.GetThreatRole(mapId: string): string?
	local definition = definitions[mapId]
	return if definition ~= nil then definition.ThreatRole else nil
end

function MapCatalog.GetAll()
	return table.clone(definitions)
end

function MapCatalog.GetIds(): {string}
	return table.clone(ids)
end

function MapCatalog.GetAllMapIds(): {string}
	return table.clone(ids)
end

return table.freeze(MapCatalog)
