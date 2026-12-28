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
				"AshglassFoundry", "CinderlineRidge", "ForgottenValley",
				"HollowForest", "RookeryFairgrounds",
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
		local gameplayFactoryRequired = false
		local threatRuntimeRequired = false
		local threatResolverRequired = false
		local threatConfigRequired = false
		local movementRequired = false
		local movementValidatorRequired = false
		local survivorConfigRequired = false
		local combatConfigRequired = false
		local gameplayCatalogRequired = false
		local resourceCompilerRequired = false
		for _, moduleName in ipairs(Gate.GetRequiredModuleNames()) do
			if moduleName == "GameplayRuntimeService" then gameplayRuntimeRequired = true end
			if moduleName == "GameplayRuntimeFactory" then gameplayFactoryRequired = true end
			if moduleName == "ThreatAbilityRuntime" then threatRuntimeRequired = true end
			if moduleName == "ThreatAbilityTargetResolver" then threatResolverRequired = true end
			if moduleName == "ThreatAbilityConfigProvider" then threatConfigRequired = true end
			if moduleName == "ThreatMovementService" then movementRequired = true end
			if moduleName == "MovementValidator" then movementValidatorRequired = true end
			if moduleName == "SurvivorStateConfigProvider" then survivorConfigRequired = true end
			if moduleName == "CombatConfigProvider" then combatConfigRequired = true end
			if moduleName == "GameplayCatalog" then gameplayCatalogRequired = true end
			if moduleName == "MapResourceDefinitionCompiler" then resourceCompilerRequired = true end
		end
		expect(gameplayRuntimeRequired, true, "per-match gameplay runtime owner is a required module")
		expect(gameplayFactoryRequired, true, "concrete per-match gameplay factory is required")
		expect(threatRuntimeRequired, true, "ThreatAbilityRuntime is required")
		expect(threatResolverRequired, true, "ThreatAbilityTargetResolver is required")
		expect(threatConfigRequired, true, "ThreatAbilityConfigProvider is required")
		expect(movementRequired, true, "ThreatMovementService is required")
		expect(movementValidatorRequired, true, "MovementValidator is required for proximity-sensitive actions")
		expect(survivorConfigRequired, true, "SurvivorStateConfigProvider is required")
		expect(combatConfigRequired, true, "CombatConfigProvider is required")
		expect(gameplayCatalogRequired, true, "GameplayCatalog is required")
		expect(resourceCompilerRequired, true, "MapResourceDefinitionCompiler is required")
		local outcomeCoordinatorRequired, outcomePolicyRequired, snapshotBuilderRequired = false, false, false
		local destinationAdapterRequired, transferAdapterRequired, arrivalRetryAdapterRequired = false, false, false
		local monsterEffectsRequired, disasterEffectsRequired = false, false
		for _, moduleName in ipairs(Gate.GetRequiredModuleNames()) do
			if moduleName == "MatchOutcomeCoordinator" then outcomeCoordinatorRequired = true end
			if moduleName == "MatchOutcomePolicyProvider" then outcomePolicyRequired = true end
			if moduleName == "MatchResultSnapshotBuilder" then snapshotBuilderRequired = true end
			if moduleName == "ReturnDestinationPolicyAdapter" then destinationAdapterRequired = true end
			if moduleName == "ReturnTransferBackendAdapter" then transferAdapterRequired = true end
			if moduleName == "ReturnArrivalRetryAdapter" then arrivalRetryAdapterRequired = true end
			if moduleName == "MonsterEffectCatalog" then monsterEffectsRequired = true end
			if moduleName == "DisasterEffectCatalog" then disasterEffectsRequired = true end
		end
		expect(outcomeCoordinatorRequired, true, "MatchOutcomeCoordinator is required")
		expect(outcomePolicyRequired, true, "MatchOutcomePolicyProvider is required")
		expect(snapshotBuilderRequired, true, "MatchResultSnapshotBuilder is required")
		expect(destinationAdapterRequired, true, "ReturnDestinationPolicyAdapter is required")
		expect(transferAdapterRequired, true, "ReturnTransferBackendAdapter is required")
		expect(arrivalRetryAdapterRequired, true, "ReturnArrivalRetryAdapter is required")
		expect(monsterEffectsRequired, true, "MonsterEffectCatalog is required")
		expect(disasterEffectsRequired, true, "DisasterEffectCatalog is required")
	expect(#report.RuntimeReadyMapIds, 5, "ready map count")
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


run("four ready maps block the complete V1 launch", function()
	local folder, catalog = fixture({
		"AshglassFoundry", "CinderlineRidge", "ForgottenValley", "HollowForest",
	})
	local ready, report = Gate.Validate(folder, catalog)
	expect(ready, false, "readiness")
	expect(report.Blockers[1], "RequiredMapRuntimeReadinessIncomplete", "map readiness blocker")
	expect(#report.NotRuntimeReadyMapIds, 1, "one map remains blocked")
end)

run("missing canonical map blocks the launch catalog", function()
	local ids = { "AshglassFoundry", "CinderlineRidge", "ForgottenValley", "HollowForest" }
	local folder, catalog = fixture(ids, ids)
	local ready, report = Gate.Validate(folder, catalog)
	expect(ready, false, "readiness")
	expect(report.Blockers[1], "RequiredFiveMapCatalogMismatch", "catalog blocker")
	expect(report.MissingRequiredMapIds[1], "RookeryFairgrounds", "missing map id")
end)

run("unexpected prototype map blocks the launch catalog", function()
	local ids = {
		"AshglassFoundry", "CinderlineRidge", "ForgottenValley",
		"HollowForest", "RookeryFairgrounds", "PrototypeMap",
	}
	local folder, catalog = fixture(ids, ids)
	local ready, report = Gate.Validate(folder, catalog)
	expect(ready, false, "readiness")
	expect(report.Blockers[1], "RequiredFiveMapCatalogMismatch", "catalog blocker")
	expect(report.UnexpectedMapIds[1], "PrototypeMap", "unexpected map id")
end)

print(string.format("MatchPlaceReadinessGate self-test: %d/8 passed", passed))
