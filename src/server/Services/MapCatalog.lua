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
		MapVersion = "TBD",
		Pillar = "Monster",
		SurvivalPillar = "MonsterSurvival",
		ThreatArchetypeId = "WARDEN",
		ThreatRole = "Warden",
		ControllerMode = "EmbodiedHunter",
		RuntimeReady = false,
		ManifestStatus = "DesignOnly",
		ContentRevision = "TBD",
		ObjectiveGraphVersion = "TBD",
		ItemCatalogVersion = "TBD",
		ResourceNodeSetVersion = "TBD",
		RecipeCatalogVersion = "TBD",
		ShelterRegionSetVersion = "TBD",
		ThreatAbilityCatalogVersion = "TBD",
		AccessibilityProfileVersion = "TBD",
	},
	RookeryFairgrounds = {
		MapId = "RookeryFairgrounds",
		DisplayName = "Rookery Fairgrounds",
		TemplateName = "RookeryFairgrounds",
		MapVersion = "TBD",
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
		MapVersion = "TBD",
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
		MapVersion = "TBD",
		Pillar = "Disaster",
		SurvivalPillar = "DisasterSurvival",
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
		MapVersion = "TBD",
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
	return MapCatalog.IsVersionBundleReady(mapId)
end

function MapCatalog.GetThreatRole(mapId: string): string?
	local definition = definitions[mapId]
	return if definition ~= nil then definition.ThreatRole else nil
end

function MapCatalog.IsVersionBundleReady(mapId: string): boolean
	local definition = definitions[mapId]
	if definition == nil or definition.RuntimeReady ~= true then return false end
	for _, key in ipairs({
		"MapVersion", "ContentRevision", "ObjectiveGraphVersion", "ItemCatalogVersion",
		"ResourceNodeSetVersion", "RecipeCatalogVersion", "ShelterRegionSetVersion",
		"ThreatAbilityCatalogVersion", "AccessibilityProfileVersion",
	}) do
		local value = definition[key]
		if typeof(value) ~= "string" or value == "" or value == "TBD" then return false end
	end
	return true
end

function MapCatalog.GetVersionBundle(mapId: string)
	local definition = definitions[mapId]
	if definition == nil then return nil end
	return {
		MapVersion = definition.MapVersion,
		ContentRevision = definition.ContentRevision,
		ObjectiveGraphVersion = definition.ObjectiveGraphVersion,
		ItemCatalogVersion = definition.ItemCatalogVersion,
		ResourceNodeSetVersion = definition.ResourceNodeSetVersion,
		RecipeCatalogVersion = definition.RecipeCatalogVersion,
		ShelterRegionSetVersion = definition.ShelterRegionSetVersion,
		ThreatAbilityCatalogVersion = definition.ThreatAbilityCatalogVersion,
		AccessibilityProfileVersion = definition.AccessibilityProfileVersion,
	}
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
