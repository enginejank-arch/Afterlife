--!strict
-- Server-side V1 map runtime-readiness contract test.
local ServerScriptService = game:GetService("ServerScriptService")
local MapCatalog = require(ServerScriptService:WaitForChild("RuinedSeasonServices"):WaitForChild("MapCatalog"))

local expected = {
	"HollowForest",
	"RookeryFairgrounds",
	"AshglassFoundry",
	"ForgottenValley",
	"CinderlineRidge",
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
end
print(string.format("MapCatalog runtime-readiness self-test: %d/%d V1 maps are explicitly not runtime-ready", #expected, #expected))
