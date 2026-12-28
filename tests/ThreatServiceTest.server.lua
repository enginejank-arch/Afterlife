--!strict
-- ThreatService facade tests: five-map controller routing, role ownership and cleanup.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local ThreatService = require(Services:WaitForChild("ThreatService"))

local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end

local function fixture(mapId: string, runtimeReady: boolean?)
	local definitions = {
		HollowForest = {
			MapId = "HollowForest", MapVersion = "HF-V1",
			ControllerMode = "EmbodiedHunter", ThreatRole = "Warden",
		},
		ForgottenValley = {
			MapId = "ForgottenValley", MapVersion = "FV-V1",
			ControllerMode = "EnvironmentController", ThreatRole = "Tempest",
		},
		RookeryFairgrounds = {
			MapId = "RookeryFairgrounds", MapVersion = "RF-V1",
			ControllerMode = "EmbodiedHunter", ThreatRole = "Bellman",
		},
		AshglassFoundry = {
			MapId = "AshglassFoundry", MapVersion = "AF-V1",
			ControllerMode = "EmbodiedHunter", ThreatRole = "Breaker",
		},
		CinderlineRidge = {
			MapId = "CinderlineRidge", MapVersion = "CR-V1",
			ControllerMode = "EnvironmentController", ThreatRole = "Wildfire",
		},
	}
	local definition = definitions[mapId]
	local mapCatalog = {
		GetDefinition = function(id: string) return definitions[id] end,
		IsRuntimeReady = function(id: string) return id == mapId and runtimeReady ~= false end,
	}
	local assignments = {
		[1001] = { UserId = 1001, Role = "Threat", ThreatRole = definition and definition.ThreatRole },
		[2001] = { UserId = 2001, Role = "Survivor" },
	}
	local playerMatch = { [1001] = "match-threat-01", [2001] = "match-threat-01" }
	local playerRole = { [1001] = "Threat", [2001] = "Survivor" }
	local roleService = {
		GetAssignments = function(_, matchId: string)
			if matchId ~= "match-threat-01" then return nil, "AssignmentsNotFound" end
			return table.clone(assignments), nil
		end,
		GetPlayerMatchId = function(_, player: any) return playerMatch[player.UserId] end,
		GetPlayerRole = function(_, player: any) return playerRole[player.UserId] end,
	}
	local matchSnapshot = {
		MatchId = "match-threat-01", MapId = mapId,
		MapVersion = definition and definition.MapVersion or nil,
		Phase = "Active",
	}
	local matchService = {
		GetMatchSnapshot = function() return table.clone(matchSnapshot) end,
	}
	local function makeController(name: string)
		local controller = {
			Name = name,
			StartCalls = 0,
			InitializeCalls = 0,
			RequestCalls = 0,
			DestroyMatchCalls = 0,
			DestroyCalls = 0,
			DestroyMatchResult = true,
			DestroyResult = true,
		}
		function controller:Start()
			self.StartCalls += 1
			return true, nil
		end
		function controller:Initialize(context: any, mapContext: any)
			self.InitializeCalls += 1
			self.LastContext = context
			self.LastMapContext = mapContext
			return true, { Initialized = name }, nil
		end
		function controller:GetAbilityCatalog(_player: any)
			return {
				Status = "Ready",
				MapId = mapId,
				MapVersion = definition.MapVersion,
				ControllerMode = if name == "Monster" then "EmbodiedHunter" else "EnvironmentController",
				Abilities = {
					{ AbilityId = name .. "_ABILITY", AllowedRegions = { "REGION_A" } },
				},
			}
		end
		function controller:RequestAbility(_player: any, abilityId: string, regionId: string, requestId: string)
			self.RequestCalls += 1
			self.LastRequest = { AbilityId = abilityId, RegionId = regionId, RequestId = requestId }
			return { Status = "Accepted", Controller = name, RegionId = regionId }, nil
		end
		function controller:DestroyMatch(_matchId: string)
			self.DestroyMatchCalls += 1
			return self.DestroyMatchResult, if self.DestroyMatchResult then nil else "InjectedCleanupFailure"
		end
		function controller:Destroy()
			self.DestroyCalls += 1
			return self.DestroyResult, if self.DestroyResult then nil else "InjectedDestroyFailure"
		end
		return controller
	end
	local monster = makeController("Monster")
	local disaster = makeController("Disaster")
	local service = ThreatService.new({
		RoleService = roleService,
		MatchService = matchService,
		MapCatalog = mapCatalog,
		MonsterControllerService = monster,
		DisasterControllerService = disaster,
		IsPlayer = function(player: any) return typeof(player) == "table" and typeof(player.UserId) == "number" end,
	})
	local matchContext = {
		MatchId = "match-threat-01",
		MapId = mapId,
		MapVersion = definition and definition.MapVersion or "UNKNOWN",
		RosterRevision = 5,
	}
	return {
		Service = service, Definitions = definitions, Assignments = assignments,
		RoleService = roleService, MatchService = matchService, MatchSnapshot = matchSnapshot,
		Monster = monster, Disaster = disaster, MatchContext = matchContext,
		MapContext = { ThreatAbilityDefinitions = true },
		ThreatPlayer = { UserId = 1001 }, SurvivorPlayer = { UserId = 2001 },
	}
end

local function initialized(mapId: string)
	local f = fixture(mapId)
	local started, startReason = f.Service:Start()
	assert(started, tostring(startReason))
	local ok, _, reason = f.Service:Initialize(f.MatchContext, f.MapContext, f.Assignments)
	assert(ok, tostring(reason))
	return f
end

run("start subscribes both controller adapters once", function()
	local f = fixture("HollowForest")
	local ok = f.Service:Start()
	expect(ok, true, "start")
	expect(f.Monster.StartCalls, 1, "monster start")
	expect(f.Disaster.StartCalls, 1, "disaster start")
	local again, reason = f.Service:Start()
	expect(again, false, "second start")
	expect(reason, "AlreadyStarted", "second start reason")
end)

run("Hollow Forest routes exclusively to embodied Monster controller", function()
	local f = initialized("HollowForest")
	local archetype, reason = f.Service:GetArchetype("match-threat-01")
	expect(reason, nil, "reason")
	expect(archetype.ControllerMode, "EmbodiedHunter", "controller mode")
	expect(archetype.ThreatRole, "Warden", "threat role")
	expect(f.Monster.InitializeCalls, 1, "monster initialized")
	expect(f.Disaster.InitializeCalls, 0, "disaster not initialized")
end)

run("Forgotten Valley routes exclusively to environment Disaster controller", function()
	local f = initialized("ForgottenValley")
	local archetype, reason = f.Service:GetArchetype("match-threat-01")
	expect(reason, nil, "reason")
	expect(archetype.ControllerMode, "EnvironmentController", "controller mode")
	expect(archetype.ThreatRole, "Tempest", "threat role")
	expect(f.Disaster.InitializeCalls, 1, "disaster initialized")
	expect(f.Monster.InitializeCalls, 0, "monster not initialized")
end)

run("Rookery, Ashglass and Cinderline preserve their distinct threat pairings", function()
	for _, entry in ipairs({
		{ "RookeryFairgrounds", "Bellman", "EmbodiedHunter" },
		{ "AshglassFoundry", "Breaker", "EmbodiedHunter" },
		{ "CinderlineRidge", "Wildfire", "EnvironmentController" },
	}) do
		local f = initialized(entry[1])
		local archetype = f.Service:GetArchetype("match-threat-01")
		expect(archetype.ThreatRole, entry[2], entry[1] .. " role")
		expect(archetype.ControllerMode, entry[3], entry[1] .. " mode")
	end
end)

run("map readiness is fail-closed before controller initialization", function()
	local f = fixture("HollowForest", false)
	f.Service:Start()
	local ok, _, reason = f.Service:Initialize(f.MatchContext, f.MapContext, f.Assignments)
	expect(ok, false, "initialize")
	expect(reason, "MapNotRuntimeReady", "reason")
	expect(f.Monster.InitializeCalls, 0, "controller not initialized")
end)

run("map version mismatch is rejected", function()
	local f = fixture("HollowForest")
	f.Service:Start()
	f.MatchContext.MapVersion = "OLD-VERSION"
	local ok, _, reason = f.Service:Initialize(f.MatchContext, f.MapContext, f.Assignments)
	expect(ok, false, "initialize")
	expect(reason, "MapVersionMismatch", "reason")
end)

run("invalid multi-threat roster is rejected", function()
	local f = fixture("HollowForest")
	f.Service:Start()
	f.Assignments[2001] = { UserId = 2001, Role = "Threat", ThreatRole = "Warden" }
	local ok, _, reason = f.Service:Initialize(f.MatchContext, f.MapContext, f.Assignments)
	expect(ok, false, "initialize")
	expect(reason, "InvalidThreatRoster", "reason")
end)

run("role assignment argument must match canonical RoleService snapshot", function()
	local f = fixture("HollowForest")
	f.Service:Start()
	local changed = table.clone(f.Assignments)
	changed[1001] = { UserId = 1001, Role = "Threat", ThreatRole = "Breaker" }
	local ok, _, reason = f.Service:Initialize(f.MatchContext, f.MapContext, changed)
	expect(ok, false, "initialize")
	expect(reason, "ThreatRoleMapMismatch", "reason")
end)

run("survivor cannot read the threat ability catalog or request an ability", function()
	local f = initialized("HollowForest")
	local snapshot = f.Service:GetAbilitySnapshot(f.SurvivorPlayer)
	expect(snapshot.Status, "Forbidden", "catalog status")
	local result, reason = f.Service:RequestAbility(f.SurvivorPlayer, "WARDEN_POUNCE", "request-1", { RegionId = "REGION_A" })
	expect(result, nil, "request result")
	expect(reason, "ThreatRoleRequired", "request reason")
	expect(f.Monster.RequestCalls, 0, "controller request count")
end)

run("authorized threat request passes only region intent to map controller", function()
	local f = initialized("HollowForest")
	local result, reason = f.Service:RequestAbility(
		f.ThreatPlayer, "WARDEN_POUNCE", "request-2",
		{ RegionId = "REGION_A", TargetUserId = 2001, Damage = 999999 }
	)
	expect(reason, nil, "request reason")
	expect(result.Status, "Accepted", "request status")
	expect(f.Monster.RequestCalls, 1, "monster request count")
	expect(f.Disaster.RequestCalls, 0, "disaster request count")
	expect(f.Monster.LastRequest.RegionId, "REGION_A", "region intent")
	expect(f.Monster.LastRequest.RequestId, "request-2", "request id")
end)

run("ability catalog is copied and tied to exact map controller", function()
	local f = initialized("CinderlineRidge")
	local snapshot = f.Service:GetAbilitySnapshot(f.ThreatPlayer)
	expect(snapshot.Status, "Ready", "catalog status")
	expect(snapshot.ControllerMode, "EnvironmentController", "catalog mode")
	snapshot.Abilities[1].AbilityId = "FORGED"
	local second = f.Service:GetAbilitySnapshot(f.ThreatPlayer)
	expect(second.Abilities[1].AbilityId, "Disaster_ABILITY", "defensive copy")
end)

run("phase acknowledgement is checked against MatchService and revisioned", function()
	local f = initialized("HollowForest")
	local ok, reason = f.Service:ApplyMatchPhase("match-threat-01", "Active", 3)
	expect(ok, true, "phase acknowledgement")
	expect(reason, nil, "phase reason")
	local stale, staleReason = f.Service:ApplyMatchPhase("match-threat-01", "Active", 2)
	expect(stale, false, "stale phase")
	expect(staleReason, "StalePhaseRevision", "stale reason")
	local mismatch, mismatchReason = f.Service:ApplyMatchPhase("match-threat-01", "Results", 4)
	expect(mismatch, false, "non-authoritative phase")
	expect(mismatchReason, "MatchPhaseNotAuthoritative", "phase mismatch reason")
end)

run("failed match cleanup retains context so the owner can retry", function()
	local f = initialized("HollowForest")
	f.Monster.DestroyMatchResult = false
	local first, reason = f.Service:DestroyMatch("match-threat-01")
	expect(first, false, "first cleanup")
	expect(reason, "InjectedCleanupFailure", "failure reason")
	local readiness = f.Service:GetReadiness("match-threat-01")
	expect(readiness, true, "context retained")
	f.Monster.DestroyMatchResult = true
	local second = f.Service:DestroyMatch("match-threat-01")
	expect(second, true, "retry cleanup")
	local third, thirdReason = f.Service:GetReadiness("match-threat-01")
	expect(third, false, "context cleared")
	expect(thirdReason, "ThreatContextNotInitialized", "cleared reason")
end)

run("destroy remains retryable after a controller cleanup failure", function()
	local f = initialized("HollowForest")
	f.Monster.DestroyResult = false
	local first, reason = f.Service:Destroy()
	expect(first, false, "first destroy")
	expect(reason, "MonsterControllerService:InjectedDestroyFailure", "destroy reason")
	f.Monster.DestroyResult = true
	local second = f.Service:Destroy()
	expect(second, true, "destroy retry")
	local third, thirdReason = f.Service:Destroy()
	expect(third, true, "idempotent destroy")
	expect(thirdReason, nil, "idempotent reason")
end)

print(string.format("ThreatService self-test: %d/14 passed", passed))
