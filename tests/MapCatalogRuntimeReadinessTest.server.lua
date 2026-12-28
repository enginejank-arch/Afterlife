--!strict
-- Server-side V1 map runtime-readiness contract test.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local MapCatalog = require(Services:WaitForChild("MapCatalog"))
local MapVoteService = require(Services:WaitForChild("MapVoteService"))

local expected = {
	"HollowForest",
	"RookeryFairgrounds",
	"AshglassFoundry",
	"ForgottenValley",
	"CinderlineRidge",
}
local expectedDefinitions = {
	HollowForest = { DisplayName = "The Hollow Forest", Pillar = "Monster", ThreatArchetypeId = "WARDEN", ControllerMode = "EmbodiedMonster", ThreatRole = "Warden" },
	ForgottenValley = { DisplayName = "The Forgotten Valley", Pillar = "Disaster", ThreatArchetypeId = "TEMPEST", ControllerMode = "EnvironmentController", ThreatRole = "Tempest" },
	RookeryFairgrounds = { DisplayName = "Rookery Fairgrounds", Pillar = "Monster", ThreatArchetypeId = "BELLMAN", ControllerMode = "EmbodiedMonster", ThreatRole = "Bellman" },
	AshglassFoundry = { DisplayName = "Ashglass Foundry", Pillar = "Monster", ThreatArchetypeId = "BREAKER", ControllerMode = "EmbodiedMonster", ThreatRole = "Breaker" },
	CinderlineRidge = { DisplayName = "Cinderline Ridge", Pillar = "Disaster", ThreatArchetypeId = "WILDFIRE", ControllerMode = "EnvironmentController", ThreatRole = "Wildfire" },
}
local all = MapCatalog.GetAll()
local count = 0
for mapId in pairs(all) do count += 1 end
if count ~= #expected then
	error(string.format("Expected exactly %d V1 maps, found %d", #expected, count))
end
for _, mapId in ipairs(expected) do
	local definition = MapCatalog.Get(mapId)
	if definition == nil then error("Missing V1 map: " .. mapId) end
	if definition.RuntimeReady ~= false then
		error("V1 map unexpectedly runtime-ready in this source baseline: " .. mapId)
	end
	local expectedDefinition = expectedDefinitions[mapId]
	for field, expectedValue in pairs(expectedDefinition) do
		if definition[field] ~= expectedValue then
			error(string.format("%s.%s mismatch: expected %s, got %s", mapId, field, expectedValue, tostring(definition[field])))
		end
	end
end
local voteService = MapVoteService.new({
	Players = {},
	LobbyService = {},
})
local voteStarted, _, voteReason = voteService:StartVote("READINESS_TEST", 30)
if voteStarted ~= false or voteReason ~= "MapNotRuntimeReady" then
	error("MapVoteService must reject voting when no V1 map is runtime-ready")
end
voteService:Destroy()

print(string.format("MapCatalog runtime-readiness self-test: %d/%d V1 maps are not ready; map voting is fail-closed", #expected, #expected))
