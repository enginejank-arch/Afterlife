--!strict
-- Deterministic MapLoader tests. No production map template or live Player instances are required.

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
	local requestedFolder: string? = nil
	local storage = { FindFirstChild = function(name) storageCalls += 1; requestedFolder = name; return nil end }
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
	local ok, _, reason = loader:LoadMap("HollowForest", "MATCH-002")
	expect(ok, false, "load")
	expect(reason, "MapTemplatesMissing", "template gate")
	expect(storageCalls, 1, "storage calls")
	expect(requestedFolder, "AfterlifeMaps", "canonical template folder")
	loader:Destroy()
end)

local cframeOperationsAvailable = pcall(function()
	local frame = CFrame.new(12, 7, -4)
	local look = frame.LookVector
	local up = frame.UpVector
	assert(typeof(look.Dot) == "function" and typeof(up.Dot) == "function")
	local translated = frame * CFrame.new(0, 3, 0)
	assert(typeof((translated.Position - frame.Position).Magnitude) == "number")
end)
if not cframeOperationsAvailable then
	print("LUNE_TEST_BLOCKED: CFrame multiplication, orientation dot products or vector magnitude are unavailable in this emulator")
else
	run("spawn placement preserves marker orientation", function()
		local spawnPart = Instance.new("Part")
		spawnPart.CFrame = CFrame.new(12, 7, -4)
		local actual = MapLoader.ComputeCharacterSpawnPivot(spawnPart)
		local expected = spawnPart.CFrame * CFrame.new(0, 3, 0)
		expect((actual.Position - expected.Position).Magnitude < 1e-5, true, "spawn position offset")
		expect(actual.LookVector:Dot(spawnPart.CFrame.LookVector) > 0.99999, true, "spawn forward direction")
		expect(actual.UpVector:Dot(spawnPart.CFrame.UpVector) > 0.99999, true, "spawn up direction")
		spawnPart:Destroy()
	end)
end

print(string.format("MapLoaderRuntimeReadiness self-test: %d/3 passed", passed))
