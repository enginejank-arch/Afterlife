--!strict
-- RUINED SEASON | V1 Map Catalog
-- Canonical map-to-pillar and map-to-controller identity registry.
-- This catalog contains scope/identity only; it does not imply authored map assets exist.

local definitions = {
	HollowForest = table.freeze({
		MapId = "HollowForest",
		TemplateName = "HollowForest",
				MapVersion = "TBD",
				ContentRevision = "TBD",
				ObjectiveGraphVersion = "TBD",
				ItemCatalogVersion = "TBD",
				ResourceNodeSetVersion = "TBD",
				RecipeCatalogVersion = "TBD",
				ShelterRegionSetVersion = "TBD",
				ThreatAbilityCatalogVersion = "TBD",
				AccessibilityProfileVersion = "TBD",
				ThreatArchetypeId = "WARDEN",
				SurvivalPillar = "MonsterSurvival",
				RuntimeReady = false,
				ManifestStatus = "DesignOnly",
		DisplayName = "Hollow Forest",
		Pillar = "Monster",
		ControllerMode = "EmbodiedMonster",
		ThreatId = "Warden",
		ThreatRole = "Warden",
	}),
	ForgottenValley = table.freeze({
		MapId = "ForgottenValley",
		TemplateName = "ForgottenValley",
				MapVersion = "TBD",
				ContentRevision = "TBD",
				ObjectiveGraphVersion = "TBD",
				ItemCatalogVersion = "TBD",
				ResourceNodeSetVersion = "TBD",
				RecipeCatalogVersion = "TBD",
				ShelterRegionSetVersion = "TBD",
				ThreatAbilityCatalogVersion = "TBD",
				AccessibilityProfileVersion = "TBD",
				ThreatArchetypeId = "TEMPEST",
				SurvivalPillar = "DisasterSurvival",
				RuntimeReady = false,
				ManifestStatus = "DesignOnly",
		DisplayName = "Forgotten Valley",
		Pillar = "Disaster",
		ControllerMode = "EnvironmentController",
		ThreatId = "Tempest",
		ThreatRole = "Tempest",
	}),
	RookeryFairgrounds = table.freeze({
		MapId = "RookeryFairgrounds",
		TemplateName = "RookeryFairgrounds",
				MapVersion = "TBD",
				ContentRevision = "TBD",
				ObjectiveGraphVersion = "TBD",
				ItemCatalogVersion = "TBD",
				ResourceNodeSetVersion = "TBD",
				RecipeCatalogVersion = "TBD",
				ShelterRegionSetVersion = "TBD",
				ThreatAbilityCatalogVersion = "TBD",
				AccessibilityProfileVersion = "TBD",
				ThreatArchetypeId = "BELLMAN",
				SurvivalPillar = "MonsterSurvival",
				RuntimeReady = false,
				ManifestStatus = "DesignOnly",
		DisplayName = "Rookery Fairgrounds",
		Pillar = "Monster",
		ControllerMode = "EmbodiedMonster",
		ThreatId = "Bellman",
		ThreatRole = "Bellman",
	}),
	AshglassFoundry = table.freeze({
		MapId = "AshglassFoundry",
		TemplateName = "AshglassFoundry",
				MapVersion = "TBD",
				ContentRevision = "TBD",
				ObjectiveGraphVersion = "TBD",
				ItemCatalogVersion = "TBD",
				ResourceNodeSetVersion = "TBD",
				RecipeCatalogVersion = "TBD",
				ShelterRegionSetVersion = "TBD",
				ThreatAbilityCatalogVersion = "TBD",
				AccessibilityProfileVersion = "TBD",
				ThreatArchetypeId = "BREAKER",
				SurvivalPillar = "MonsterSurvival",
				RuntimeReady = false,
				ManifestStatus = "DesignOnly",
		DisplayName = "Ashglass Foundry",
		Pillar = "Monster",
		ControllerMode = "EmbodiedMonster",
		ThreatId = "Breaker",
		ThreatRole = "Breaker",
	}),
	CinderlineRidge = table.freeze({
		MapId = "CinderlineRidge",
		TemplateName = "CinderlineRidge",
				MapVersion = "TBD",
				ContentRevision = "TBD",
				ObjectiveGraphVersion = "TBD",
				ItemCatalogVersion = "TBD",
				ResourceNodeSetVersion = "TBD",
				RecipeCatalogVersion = "TBD",
				ShelterRegionSetVersion = "TBD",
				ThreatAbilityCatalogVersion = "TBD",
				AccessibilityProfileVersion = "TBD",
				ThreatArchetypeId = "WILDFIRE",
				SurvivalPillar = "DisasterSurvival",
				RuntimeReady = false,
				ManifestStatus = "DesignOnly",
		DisplayName = "Cinderline Ridge",
		Pillar = "Disaster",
		ControllerMode = "EnvironmentController",
		ThreatId = "Wildfire",
		ThreatRole = "Wildfire",
	}),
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

function MapCatalog.IsKnown(mapId: string): boolean
	return definitions[mapId] ~= nil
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

function MapCatalog.IsRuntimeReady(mapId: string): boolean
	return MapCatalog.IsVersionBundleReady(mapId)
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
	return table.clone(ids)
end

return table.freeze(MapCatalog)
