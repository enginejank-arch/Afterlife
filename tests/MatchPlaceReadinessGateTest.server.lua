--!strict
-- Deterministic structural tests for MatchPlaceReadinessGate.
-- These tests verify blocker reporting, not live service readiness.

local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Gate = require(Services:WaitForChild("MatchPlaceReadinessGate"))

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
local function fixture(readyMapIds: {string}?, catalogMapIds: {string}?)
	local modules = {}
	for _, name in ipairs(Gate.GetRequiredModuleNames()) do
		modules[name] = { IsA = function(_, className) return className == "ModuleScript" end }
	end
	local folder = {
		FindFirstChild = function(_, name) return modules[name] end,
	}
	local ready = {}
	for _, mapId in ipairs(readyMapIds or {}) do ready[mapId] = true end
	local catalog = {
		GetIds = function()
			return table.clone(catalogMapIds or {
				"AshglassFoundry",
				"CinderlineRidge",
				"ForgottenValley",
				"HollowForest",
				"RookeryFairgrounds",
			})
		end,
		IsRuntimeReady = function(mapId) return ready[mapId] == true end,
	}
	return folder, catalog, modules
end

run("complete dependency inventory and all five ready maps pass", function()
	local folder, catalog = fixture({
		"AshglassFoundry", "CinderlineRidge", "ForgottenValley",
		"HollowForest", "RookeryFairgrounds",
	})
	local ready, report, reason = Gate.Validate(folder, catalog)
	expect(ready, true, "readiness")
	expect(#report.MissingModules, 0, "missing modules")
	expect(#report.RuntimeReadyMapIds, 5, "ready map count")
	expect(reason, nil, "reason")
end)

run("partial map rollout blocks the five-map launch", function()
	local folder, catalog = fixture({ "HollowForest", "ForgottenValley", "RookeryFairgrounds", "AshglassFoundry" })
	local ready, report = Gate.Validate(folder, catalog)
	expect(ready, false, "readiness")
	expect(#report.RuntimeReadyMapIds, 4, "ready map count")
	expect(#report.NotRuntimeReadyMapIds, 1, "blocked map count")
	expect(report.Blockers[1], "RequiredMapRuntimeReadinessIncomplete", "map scope blocker")
end)

run("missing runtime modules are reported by exact name", function()
	local folder, catalog, modules = fixture({ "ForgottenValley" })
	modules.MatchResultsRepository = nil
	modules.ReturnToHubCoordinator = nil
	local ready, report, reason = Gate.Validate(folder, catalog)
	expect(ready, false, "readiness")
	expect(#report.MissingModules, 2, "missing module count")
	expect(report.Blockers[1], "RequiredRuntimeModulesMissing", "module blocker")
	expect(reason, "MatchPlaceReadinessBlocked", "reason")
end)

run("no runtime-ready map blocks admission", function()
	local folder, catalog = fixture({})
	local ready, report = Gate.Validate(folder, catalog)
	expect(ready, false, "readiness")
	expect(report.Blockers[1], "NoRuntimeReadyMaps", "map blocker")
	expect(#report.NotRuntimeReadyMapIds, 5, "not-ready map inventory")
end)

run("wrong instance class does not satisfy a required module", function()
	local folder, catalog, modules = fixture({ "HollowForest" })
	modules.RoleService = { IsA = function() return false end }
	local ready, report = Gate.Validate(folder, catalog)
	expect(ready, false, "readiness")
	expect(report.MissingModules[1], "RoleService", "module class")
end)

run("unavailable service folder blocks startup", function()
	local ready, report = Gate.Validate(nil, nil)
	expect(ready, false, "readiness")
	expect(report.Blockers[1], "ServiceFolderUnavailable", "service folder")
end)

run("four ready maps cannot masquerade as the complete launch catalog", function()
	local ids = { "AshglassFoundry", "CinderlineRidge", "ForgottenValley", "HollowForest" }
	local folder, catalog = fixture(ids, ids)
	local ready, report = Gate.Validate(folder, catalog)
	expect(ready, false, "readiness")
	expect(report.Blockers[1], "RequiredFiveMapCatalogMismatch", "catalog blocker")
	expect(#report.MissingRequiredMapIds, 1, "missing canonical map")
	expect(report.MissingRequiredMapIds[1], "RookeryFairgrounds", "missing map identity")
end)

run("unexpected map cannot expand the canonical V1 launch catalog", function()
	local ids = {
		"AshglassFoundry", "CinderlineRidge", "ForgottenValley",
		"HollowForest", "RookeryFairgrounds", "PrototypeMap",
	}
	local folder, catalog = fixture(ids, ids)
	local ready, report = Gate.Validate(folder, catalog)
	expect(ready, false, "readiness")
	expect(report.Blockers[1], "RequiredFiveMapCatalogMismatch", "catalog blocker")
	expect(#report.UnexpectedMapIds, 1, "unexpected map count")
	expect(report.UnexpectedMapIds[1], "PrototypeMap", "unexpected map identity")
end)

print(string.format("MatchPlaceReadinessGate self-test: %d/8 passed", passed))
