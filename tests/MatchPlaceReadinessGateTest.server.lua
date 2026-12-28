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
local function fixture(readyMapIds: {string}?)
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
		GetIds = function() return Gate.GetRequiredMapIds() end,
		IsRuntimeReady = function(mapId) return ready[mapId] == true end,
	}
	return folder, catalog, modules
end

run("complete dependency inventory and all five V1 maps pass", function()
	local folder, catalog = fixture(Gate.GetRequiredMapIds())
	local ready, report, reason = Gate.Validate(folder, catalog)
	expect(ready, true, "readiness")
	expect(#report.MissingModules, 0, "missing modules")
		local publisherRequired = false
		for _, moduleName in ipairs(Gate.GetRequiredModuleNames()) do
			if moduleName == "MatchSnapshotPublisher" then publisherRequired = true end
		end
		expect(publisherRequired, true, "snapshot publisher is a required runtime module")
		local boundedRetryRequired = false
		local matchStartRetryRequired = false
		for _, moduleName in ipairs(Gate.GetRequiredModuleNames()) do
			if moduleName == "BoundedRetryScheduler" then boundedRetryRequired = true end
			if moduleName == "MatchStartRetryScheduler" then matchStartRetryRequired = true end
		end
		expect(boundedRetryRequired, true, "bounded retry core is a required runtime module")
		expect(matchStartRetryRequired, true, "match start retry adapter is a required runtime module")
		local threatCatalogRequired = false
		for _, moduleName in ipairs(Gate.GetRequiredModuleNames()) do
			if moduleName == "ThreatAbilityCatalog" then threatCatalogRequired = true end
		end
		expect(threatCatalogRequired, true, "threat ability catalog is a required runtime module")
		local startupCoordinatorRequired = false
		for _, moduleName in ipairs(Gate.GetRequiredModuleNames()) do
			if moduleName == "MatchPlaceStartupCoordinator" then startupCoordinatorRequired = true end
		end
		expect(startupCoordinatorRequired, true, "startup coordinator is a required runtime module")
		local gameplayRuntimeRequired = false
		for _, moduleName in ipairs(Gate.GetRequiredModuleNames()) do
			if moduleName == "GameplayRuntimeService" then gameplayRuntimeRequired = true end
		end
		expect(gameplayRuntimeRequired, true, "per-match gameplay runtime owner is a required module")
	expect(#report.RuntimeReadyMapIds, 5, "all five runtime-ready maps")
	expect(reason, nil, "reason")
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
	expect(report.Blockers[1], "V1MapRuntimeReadinessIncomplete", "map blocker")
	expect(#report.NotRuntimeReadyMapIds, 5, "not-ready map inventory")
end)

run("one ready map is insufficient for five-map launch", function()
	local folder, catalog = fixture({ "HollowForest" })
	local ready, report = Gate.Validate(folder, catalog)
	expect(ready, false, "readiness")
	expect(report.Blockers[1], "V1MapRuntimeReadinessIncomplete", "five-map blocker")
	expect(#report.RuntimeReadyMapIds, 1, "only one ready map")
	expect(#report.NotRuntimeReadyMapIds, 4, "four maps remain blocked")
end)

run("map catalog must expose the exact canonical five-map scope", function()
	local folder, catalog = fixture(Gate.GetRequiredMapIds())
	catalog.GetIds = function() return { "HollowForest", "ForgottenValley" } end
	local ready, report = Gate.Validate(folder, catalog)
	expect(ready, false, "readiness")
	local found = false
	for _, blocker in ipairs(report.Blockers) do if blocker == "MapCatalogScopeMismatch" then found = true end end
	expect(found, true, "map catalog scope blocker")
end)

run("wrong instance class does not satisfy a required module", function()
	local folder, catalog, modules = fixture(Gate.GetRequiredMapIds())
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

print(string.format("MatchPlaceReadinessGate self-test: %d/7 passed", passed))
