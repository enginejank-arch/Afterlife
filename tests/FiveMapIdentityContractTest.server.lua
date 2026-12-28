--!strict
-- Server-side canonical five-map identity and readiness contract.
local ServerScriptService = game:GetService("ServerScriptService")
local MapCatalog = require(ServerScriptService:WaitForChild("RuinedSeasonServices"):WaitForChild("MapCatalog"))

local expected = {
	HollowForest = { ThreatArchetypeId = "WARDEN", ThreatRole = "Warden", Pillar = "Monster", SurvivalPillar = "MonsterSurvival", ControllerMode = "EmbodiedHunter" },
	ForgottenValley = { ThreatArchetypeId = "TEMPEST", ThreatRole = "Tempest", Pillar = "Disaster", SurvivalPillar = "DisasterSurvival", ControllerMode = "EnvironmentController" },
	RookeryFairgrounds = { ThreatArchetypeId = "BELLMAN", ThreatRole = "Bellman", Pillar = "Monster", SurvivalPillar = "MonsterSurvival", ControllerMode = "EmbodiedHunter" },
	AshglassFoundry = { ThreatArchetypeId = "BREAKER", ThreatRole = "Breaker", Pillar = "Monster", SurvivalPillar = "MonsterSurvival", ControllerMode = "EmbodiedHunter" },
	CinderlineRidge = { ThreatArchetypeId = "WILDFIRE", ThreatRole = "Wildfire", Pillar = "Disaster", SurvivalPillar = "DisasterSurvival", ControllerMode = "EnvironmentController" },
}

local all = MapCatalog.GetAll()
local count = 0
for mapId in pairs(all) do
	count += 1
	if expected[mapId] == nil then error("UnexpectedV1Map:" .. tostring(mapId)) end
end
if count ~= 5 then error("ExpectedExactlyFiveV1Maps:" .. tostring(count)) end

for mapId, contract in pairs(expected) do
	local definition = MapCatalog.Get(mapId)
	if definition == nil then error("MissingMap:" .. mapId) end
	for field, expectedValue in pairs(contract) do
		if definition[field] ~= expectedValue then
			error(string.format("%s.%s expected %s, got %s", mapId, field, expectedValue, tostring(definition[field])))
		end
	end
	if definition.RuntimeReady ~= false then error("DesignOnlyMapMustRemainClosed:" .. mapId) end
	if MapCatalog.IsRuntimeReady(mapId) then error("IncompleteMapCannotBeRuntimeReady:" .. mapId) end
	if MapCatalog.IsVersionBundleReady(mapId) then error("TBDVersionBundleCannotBeReady:" .. mapId) end
	local bundle = MapCatalog.GetVersionBundle(mapId)
	for _, field in ipairs({
		"MapVersion", "ContentRevision", "ObjectiveGraphVersion", "ItemCatalogVersion",
		"ResourceNodeSetVersion", "RecipeCatalogVersion", "ShelterRegionSetVersion",
		"ThreatAbilityCatalogVersion", "AccessibilityProfileVersion",
	}) do
		if bundle[field] ~= "TBD" then error(string.format("%s.%s must remain TBD", mapId, field)) end
	end
end

print("FiveMapIdentityContract self-test: 5/5 identities aligned; readiness remains fail-closed")
