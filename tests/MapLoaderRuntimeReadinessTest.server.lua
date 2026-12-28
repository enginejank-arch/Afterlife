--!strict
-- MapLoader must never admit a map whose canonical content/version bundle is unready.
-- Run with test.project.json in Roblox Studio; no production templates are modified.

local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local MapCatalog = require(services:WaitForChild("MapCatalog"))
local MapLoader = require(services:WaitForChild("MapLoader"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local loader = MapLoader.new({
	ServerStorage = ServerStorage,
	Workspace = Workspace,
	TemplateFolderName = "MapLoaderReadinessTestTemplates",
})

local ids = MapCatalog.GetIds()
expect(#ids, 5, "five V1 catalog entries")

for _, mapId in ipairs(ids) do
	expect(MapCatalog.IsRuntimeReady(mapId), false, mapId .. " must remain unready before authoring approval")
	local loaded, mapData, reason = loader:LoadMap(mapId, "readiness-" .. mapId)
	expect(loaded, false, mapId .. " must fail closed")
	expect(mapData, nil, mapId .. " must not return loaded map data")
	expect(reason, "MapNotRuntimeReady", mapId .. " readiness rejection reason")
end

local invalidLoaded, invalidData, invalidReason = loader:LoadMap("NotAV1Map", "readiness-invalid")
expect(invalidLoaded, false, "unknown map must be rejected")
expect(invalidData, nil, "unknown map must not return map data")
expect(invalidReason, "InvalidMap", "unknown map rejection reason")

loader:Destroy()
print("PASS MapLoader runtime readiness gates for all five V1 maps")
