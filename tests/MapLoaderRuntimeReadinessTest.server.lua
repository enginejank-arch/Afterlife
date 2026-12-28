--!strict
-- Deterministic MapLoader readiness-gate tests. No Roblox map instances are loaded.

local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MapLoader = require(Services:WaitForChild("MapLoader"))

local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual))) end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end

run("unready map is rejected before storage access", function()
	local storageCalls = 0
	local storage = { FindFirstChild = function() storageCalls += 1; return nil end }
	local loader = MapLoader.new({
		ServerStorage = storage,
		Workspace = {},
		IsMapRuntimeReady = function(_) return false end,
	})
	local ok, _, reason = loader:LoadMap("HollowForest", "MATCH_001")
	expect(ok, false, "load")
	expect(reason, "MapNotRuntimeReady", "reason")
	expect(storageCalls, 0, "storage calls")
	loader:Destroy()
end)

run("ready map continues to template validation", function()
	local storageCalls = 0
	local storage = { FindFirstChild = function() storageCalls += 1; return nil end }
	local loader = MapLoader.new({
		ServerStorage = storage,
		Workspace = {},
		IsMapRuntimeReady = function(_) return true end,
		CompileManifest = function(mapId, _options)
			return { MapId = mapId, RuntimeReady = true, PrototypeOnly = false }, nil
		end,
	})
	local ok, _, reason = loader:LoadMap("HollowForest", "MATCH_002")
	expect(ok, false, "load")
	expect(reason, "MapTemplatesMissing", "template gate")
	expect(storageCalls, 1, "storage calls")
	loader:Destroy()
end)

print(string.format("MapLoaderRuntimeReadiness self-test: %d/2 passed", passed))
