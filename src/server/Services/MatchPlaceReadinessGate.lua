--!strict
-- RUINED SEASON | MatchPlaceReadinessGate
-- Structural startup gate. Presence is necessary, not proof of runtime readiness.
-- Policy values, durable schemas and map content are never defaulted here.

local Gate = {}

local REQUIRED_MAP_IDS = table.freeze({
	"AshglassFoundry",
	"CinderlineRidge",
	"ForgottenValley",
	"HollowForest",
	"RookeryFairgrounds",
})

local REQUIRED_MODULES = table.freeze({
	"MatchRecordRepository",
	"RoleHistoryStore",
	"RoleService",
	"MapManifestCatalog",
	"MapManifestCompiler",
	"MapLoader",
	"MapHazardService",
	"WildfireSpreadService",
	"DisasterEffectCatalog",
	"MonsterEffectCatalog",
	"ObjectiveService",
	"InventoryService",
	"ResourceService",
	"CraftingService",
	"ShelterService",
	"ThreatAbilityCatalog",
	"ThreatAbilityConfigProvider",
	"ThreatAbilityRuntime",
	"ThreatAbilityTargetResolver",
	"ThreatMovementService",
	"CombatConfigProvider",
	"SurvivorStateConfigProvider",
	"GameplayCatalog",
	"MapResourceDefinitionCompiler",
	"ThreatService",
	"CombatService",
	"SurvivorStateService",
	"MonsterControllerService",
	"DisasterControllerService",
	"ObjectiveInteractionAdapter",
	"TrustedInteractionAdapter",
	"MovementValidator",
	"EscapeCoordinator",
	"RewardPolicy",
	"MatchOutcomeCoordinator",
	"MatchOutcomePolicyProvider",
	"MatchResultSnapshotBuilder",
	"ResultBuilder",
	"ResultValidator",
	"BoundedRetryScheduler",
	"MatchStartRetryScheduler",
	"ResultRetryScheduler",
	"RewardRetryScheduler",
	"ReturnDestinationPolicy",
	"ReturnDestinationPolicyAdapter",
	"PartyContinuityPolicy",
	"ReturnRetryScheduler",
	"DisconnectPolicy",
	"SurvivorVictoryPolicy",
	"RewardService",
	"MatchService",
	"MatchResultsRepository",
	"MatchResultsStoreProvider",
	"MatchResultsService",
	"ReturnTransferBackend",
	"ReturnTransferBackendAdapter",
	"ReturnArrivalRetryAdapter",
	"ReturnArrivalService",
	"ReturnToHubCoordinator",
	"ReturnFailurePolicy",
	"ShutdownCoordinator",
	"MatchRuntimeService",
	"MatchSnapshotPublisher",
	"MatchPlaceStartupCoordinator",
	"GameplayRuntimeFactory",
	"GameplayRuntimeService",
})

local function isModuleScript(value: any): boolean
	if value == nil or typeof(value.IsA) ~= "function" then return false end
	local ok, result = pcall(function() return value:IsA("ModuleScript") end)
	return ok and result == true
end

function Gate.GetRequiredModuleNames(): {string}
	return table.clone(REQUIRED_MODULES)
end

function Gate.GetRequiredMapIds(): {string}
	return table.clone(REQUIRED_MAP_IDS)
end

function Gate.Validate(serviceFolder: any, mapCatalog: any)
	local missingModules = {}
	local readyMapIds = {}
	local notReadyMapIds = {}
	local blockers = {}
	local missingRequiredMapIds = {}
	local unexpectedMapIds = {}

	if serviceFolder == nil or typeof(serviceFolder.FindFirstChild) ~= "function" then
		table.insert(blockers, "ServiceFolderUnavailable")
	else
		for _, moduleName in ipairs(REQUIRED_MODULES) do
			local ok, module = pcall(function() return serviceFolder:FindFirstChild(moduleName) end)
			if not ok or not isModuleScript(module) then
				table.insert(missingModules, moduleName)
			end
		end
	end

	if #missingModules > 0 then
		table.insert(blockers, "RequiredRuntimeModulesMissing")
	end

	if typeof(mapCatalog) ~= "table" or typeof(mapCatalog.GetIds) ~= "function"
		or typeof(mapCatalog.IsRuntimeReady) ~= "function" then
		table.insert(blockers, "MapCatalogUnavailable")
	else
		local ok, mapIds = pcall(function() return mapCatalog.GetIds() end)
		if not ok or typeof(mapIds) ~= "table" then
			table.insert(blockers, "MapCatalogUnavailable")
		else
			local requiredSet = {}
			for _, mapId in ipairs(REQUIRED_MAP_IDS) do requiredSet[mapId] = true end
			local catalogSet = {}
			for _, mapId in ipairs(mapIds) do
				if typeof(mapId) ~= "string" or mapId == "" or catalogSet[mapId] then
					table.insert(unexpectedMapIds, tostring(mapId))
				else
					catalogSet[mapId] = true
					if not requiredSet[mapId] then table.insert(unexpectedMapIds, mapId) end
				end
			end
			for _, mapId in ipairs(REQUIRED_MAP_IDS) do
				if not catalogSet[mapId] then table.insert(missingRequiredMapIds, mapId) end
			end
			if #missingRequiredMapIds > 0 or #unexpectedMapIds > 0 or #mapIds ~= #REQUIRED_MAP_IDS then
				table.insert(blockers, "RequiredFiveMapCatalogMismatch")
			end
			for _, mapId in ipairs(mapIds) do
				local readyOk, ready = pcall(function() return mapCatalog.IsRuntimeReady(mapId) end)
				if readyOk and ready == true then
					table.insert(readyMapIds, mapId)
				else
					table.insert(notReadyMapIds, mapId)
				end
			end
			if #readyMapIds == 0 then
				table.insert(blockers, "NoRuntimeReadyMaps")
			elseif #readyMapIds ~= #REQUIRED_MAP_IDS then
				table.insert(blockers, "RequiredMapRuntimeReadinessIncomplete")
			end
		end
	end

	return #blockers == 0, {
		MissingModules = missingModules,
		RequiredMapIds = table.clone(REQUIRED_MAP_IDS),
		MissingRequiredMapIds = missingRequiredMapIds,
		UnexpectedMapIds = unexpectedMapIds,
		RuntimeReadyMapIds = readyMapIds,
		NotRuntimeReadyMapIds = notReadyMapIds,
		Blockers = blockers,
	}, if #blockers == 0 then nil else "MatchPlaceReadinessBlocked"
end

return table.freeze(Gate)
