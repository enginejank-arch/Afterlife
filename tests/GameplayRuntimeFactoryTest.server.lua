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
		RunService = { IsServer = function(_self) return true end },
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


run("constructs only auxiliary gameplay services after MatchService core readiness", function()
	local rosterPlayers = {
		[100] = { UserId = 100 },
		[200] = { UserId = 200 },
	}
	local players = {}
	function players:GetPlayerByUserId(userId)
		local player = rosterPlayers[userId]
		if player then player.Parent = self end
		return player
	end
	local snapshot = {
		MatchId = "MATCH_READY", MapId = "HollowForest", MapVersion = "MAP_V1",
		Phase = "Lobby", PhaseRevision = 3, RosterRevision = 7,
		ThreatUserId = 100, RosterUserIds = { 100, 200 },
		Assignments = {
			[100] = { UserId = 100, Role = "Threat", ThreatRole = "Warden" },
			[200] = { UserId = 200, Role = "Survivor" },
		},
	}
	local matchService = {
		GetMatchSnapshot = function() return table.clone(snapshot) end,
		BindMovementValidator = function() return true, nil end,
	}
	local template = Instance.new("Model")
	local mapData = {
		MatchId = "MATCH_READY", MapId = "HollowForest", MapVersion = "MAP_V1",
		VersionBundle = { MapVersion = "MAP_V1", ItemCatalogVersion = "ITEM_V1" },
		Manifest = { MapId = "HollowForest", MapVersion = "MAP_V1" },
		ControllerMode = "EmbodiedHunter",
	}
	local mapLoader = {
		GetLoadedMapData = function() return mapData, nil end,
		GetTemplate = function() return template, nil end,
	}
	local hazards = { GetReadiness = function() return true, nil end }
	local objectives = { GetOutcomeSnapshot = function() return {} end }
	local constructedCore = 0
	local destroyed = {}
	local function auxiliaryModule(name, initializeMethod)
		return {
			new = function()
				return {
					CreateInventory = function() return true end,
					Initialize = function() return true, nil, nil end,
					GetReadiness = function() return true, nil end,
					Destroy = function() table.insert(destroyed, name) return true end,
				}
			end,
		}
	end
	local modules = {
		GameplayCatalog = {
			GetReadiness = function() return { Ready = true } end,
			CompileInventoryDefinitions = function() return {} end,
			CompileRecipeCatalog = function() return {} end,
			CompileBuildableDefinitions = function() return {} end,
		},
		MapResourceDefinitionCompiler = {
			Compile = function(_, manifest)
				return { RuntimeReady = true, MapId = manifest.MapId, MapVersion = manifest.MapVersion, Definitions = {} }
			end,
		},
		InventoryService = auxiliaryModule("InventoryService"),
		ResourceService = auxiliaryModule("ResourceService"),
		CraftingService = auxiliaryModule("CraftingService"),
		ShelterService = auxiliaryModule("ShelterService"),
		TrustedInteractionAdapter = auxiliaryModule("TrustedInteractionAdapter"),
		MovementValidator = { new = function()
			return {
				Start = function() return true, nil end,
				GetReadiness = function() return true, nil end,
				Destroy = function() table.insert(destroyed, "MovementValidator") return true end,
			}
		end },
		SurvivorStateService = { new = function() constructedCore += 1 error("DuplicateSurvivorStateService") end },
		CombatService = { new = function() constructedCore += 1 error("DuplicateCombatService") end },
		ThreatService = { new = function() constructedCore += 1 error("DuplicateThreatService") end },
		ThreatAbilityRuntime = { new = function() constructedCore += 1 error("DuplicateThreatAbilityRuntime") end },
		ThreatMovementService = { new = function() constructedCore += 1 error("DuplicateThreatMovementService") end },
	}
	local bindings = {
		InventoryConfig = {}, GameplayCatalogApproval = {},
		TrustedInteractionPolicy = {
			AllowRequest = function() return true end,
			RateConfig = {},
			MovementConfig = { SampleIntervalSeconds = 0.1, MaxSampleGapSeconds = 1, MaxExemptionSeconds = 2 },
			GetMovementPolicy = function() return { MaxHorizontalSpeed = 0, BurstAllowanceStuds = 0, BurstRefillStudsPerSecond = 0 } end,
			OnMovementViolation = function() return true end,
		},
		IsInventoryEligible = function() return true end,
		ValidateResourceCollector = function() return true end,
		ValidateCraftingPlayer = function() return true end,
		ValidateCraftingStation = function() return true end,
		ValidateShelterPlayer = function() return true end,
		ValidateShelterPlacement = function() return true end,
		SpawnStructure = function() return true end,
		Clock = function() return os.clock() end,
		GetPhase = function() return "Lobby" end,
		ResolveInteractionManifest = function() return { Interactions = {} } end,
	}
	local factory = Factory.new({
		Modules = modules, BindingsProvider = function() return "Ready", bindings end,
		Players = players, Workspace = workspace, RunService = { IsServer = function(_self) return true end }, MapLoader = mapLoader,
		IsInstance = function(value) return typeof(value) == "Instance" or (typeof(value) == "table" and value.ClassName ~= nil) end,
		RoleService = {}, MapHazardService = hazards, ObjectiveService = objectives,
	})
	local record = {
		MatchId = "MATCH_READY", MapId = "HollowForest", MapVersion = "MAP_V1",
		MapVersionBundle = table.clone(mapData.VersionBundle), RosterRevision = 7,
		RosterUserIds = { 100, 200 },
	}
	local runtime, reason = factory:CreateRuntime(record, matchService, snapshot)
	assert(runtime ~= nil, "Runtime creation failed: " .. tostring(reason))
	local started, readiness, startReason = runtime:Start()
	assert(started == true, "Runtime start failed: " .. tostring(startReason))
	assert(readiness.Domains.CoreMatchService == true and readiness.Domains.TrustedInteraction == true,
		"Readiness must include core and auxiliary domains")
	assert(constructedCore == 0, "Factory must not duplicate MatchService-owned core services")
	local destroyedOk = runtime:Destroy()
	assert(destroyedOk == true, "Auxiliary runtime cleanup failed")
	assert(#destroyed == 6, "All five gameplay services and MovementValidator must be destroyed")
	template:Destroy()
	factory:Destroy()
end)

print(string.format("GameplayRuntimeFactory identity tests: %d/10 passed", passed))
