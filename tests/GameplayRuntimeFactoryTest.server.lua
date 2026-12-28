--!strict
-- GameplayRuntimeFactory identity-fencing tests.
-- These tests exercise preflight rejection only; they do not claim a live Roblox runtime.

local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Factory = require(Services:WaitForChild("GameplayRuntimeFactory"))

local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local function fixture()
	local snapshot = {
		MatchId = "MATCH_A",
		MapId = "HollowForest",
		MapVersion = "MAP_V1",
		Phase = "Lobby",
		PhaseRevision = 1,
		RosterRevision = 1,
		ThreatUserId = 100,
		RosterUserIds = { 100, 200 },
		Assignments = {
			[100] = { UserId = 100, Role = "Threat", ThreatRole = "Warden" },
			[200] = { UserId = 200, Role = "Survivor" },
		},
	}
	local matchService = {
		GetMatchSnapshot = function() return table.clone(snapshot) end,
	}
	local mapLoader = {
		GetLoadedMapData = function()
			return {
				MatchId = "MATCH_A", MapId = "HollowForest", MapVersion = "MAP_V1",
				VersionBundle = { MapVersion = "MAP_V1", ItemCatalogVersion = "ITEM_V1" },
				Manifest = { MapId = "HollowForest", MapVersion = "MAP_V1" },
			}, nil
		end,
	}
	local factory = Factory.new({
		Modules = {},
		BindingsProvider = function() return "Ready", {} end,
		Players = { GetPlayerByUserId = function() return nil end },
		Workspace = {},
		MapLoader = mapLoader,
		RoleService = {},
		MapHazardService = {},
		ObjectiveService = {},
	})
	local record = {
		MatchId = "MATCH_A",
		MapId = "HollowForest",
		MapVersion = "MAP_V1",
		RosterRevision = 1,
		RosterUserIds = { 100, 200 },
		MapVersionBundle = { MapVersion = "MAP_V1", ItemCatalogVersion = "ITEM_V1" },
	}
	return factory, record, matchService, snapshot, mapLoader
end

local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end

run("missing durable MapVersionBundle fails closed", function()
	local factory, record, service, snapshot = fixture()
	record.MapVersionBundle = nil
	local runtime, reason = factory:CreateRuntime(record, service, snapshot)
	expect(runtime, nil, "runtime")
	expect(reason, "InvalidDurableGameplayContext", "reason")
end)

run("missing durable MapVersion fails closed", function()
	local factory, record, service, snapshot = fixture()
	record.MapVersion = nil
	local runtime, reason = factory:CreateRuntime(record, service, snapshot)
	expect(runtime, nil, "runtime")
	expect(reason, "InvalidDurableGameplayContext", "reason")
end)

run("missing durable RosterRevision fails closed", function()
	local factory, record, service, snapshot = fixture()
	record.RosterRevision = nil
	local runtime, reason = factory:CreateRuntime(record, service, snapshot)
	expect(runtime, nil, "runtime")
	expect(reason, "InvalidDurableGameplayContext", "reason")
end)

run("roster identity mismatch fails closed", function()
	local factory, record, service, snapshot = fixture()
	record.RosterUserIds = { 100, 300 }
	local runtime, reason = factory:CreateRuntime(record, service, snapshot)
	expect(runtime, nil, "runtime")
	expect(reason, "InvalidDurableGameplayContext", "reason")
end)

run("roster order mismatch fails closed", function()
	local factory, record, service, snapshot = fixture()
	record.RosterUserIds = { 200, 100 }
	local runtime, reason = factory:CreateRuntime(record, service, snapshot)
	expect(runtime, nil, "runtime")
	expect(reason, "InvalidDurableGameplayContext", "reason")
end)

run("stale authoritative phase revision fails closed", function()
	local factory, record, service, snapshot = fixture()
	service.GetMatchSnapshot = function()
		local stale = table.clone(snapshot)
		stale.PhaseRevision = 2
		return stale
	end
	local runtime, reason = factory:CreateRuntime(record, service, snapshot)
	expect(runtime, nil, "runtime")
	expect(reason, "AuthoritativeMatchSnapshotChanged", "reason")
end)

run("loaded map version mismatch fails closed", function()
	local factory, record, service, snapshot, mapLoader = fixture()
	mapLoader.GetLoadedMapData = function()
		return {
			MatchId = "MATCH_A", MapId = "HollowForest", MapVersion = "MAP_V2",
			VersionBundle = { MapVersion = "MAP_V1", ItemCatalogVersion = "ITEM_V1" },
			Manifest = { MapId = "HollowForest", MapVersion = "MAP_V2" },
		}, nil
	end
	local runtime, reason = factory:CreateRuntime(record, service, snapshot)
	expect(runtime, nil, "runtime")
	expect(reason, "ExactCompiledMapVersionBundleUnavailable", "reason")
end)

run("catalog bundle mismatch fails closed even when map version matches", function()
	local factory, record, service, snapshot, mapLoader = fixture()
	mapLoader.GetLoadedMapData = function()
		return {
			MatchId = "MATCH_A", MapId = "HollowForest", MapVersion = "MAP_V1",
			VersionBundle = { MapVersion = "MAP_V1", ItemCatalogVersion = "ITEM_V2" },
			Manifest = { MapId = "HollowForest", MapVersion = "MAP_V1" },
		}, nil
	end
	local runtime, reason = factory:CreateRuntime(record, service, snapshot)
	expect(runtime, nil, "runtime")
	expect(reason, "ExactCompiledMapVersionBundleUnavailable", "reason")
end)

run("duplicate roster identity fails closed", function()
	local factory, record, service, snapshot = fixture()
	record.RosterUserIds = { 100, 100 }
	snapshot.RosterUserIds = { 100, 100 }
	local runtime, reason = factory:CreateRuntime(record, service, snapshot)
	expect(runtime, nil, "runtime")
	expect(reason, "InvalidDurableGameplayContext", "reason")
end)

print(string.format("GameplayRuntimeFactory identity tests: %d/9 passed", passed))
