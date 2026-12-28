--!strict
-- RUINED SEASON | MatchPlaceReadinessGate
-- Structural startup gate. Presence is necessary, not proof of runtime readiness.
-- Policy values, durable schemas and map content are never defaulted here.

local Gate = {}

local REQUIRED_MODULES = table.freeze({
	"MatchRecordRepository",
	"RoleHistoryStore",
	"RoleService",
	"MapManifestCatalog",
	"MapManifestCompiler",
	"MapLoader",
	"MapHazardService",
	"WildfireSpreadService",
	"ObjectiveService",
	"InventoryService",
	"ResourceService",
	"CraftingService",
	"ShelterService",
	"ThreatAbilityCatalog",
	"ThreatAbilityConfigProvider",
	"ThreatAbilityRuntime",
	"ThreatAbilityTargetResolver",
	"ThreatService",
	"GameplayCatalog",
	"MapResourceDefinitionCompiler",
	"CombatService",
	"SurvivorStateService",
	"MonsterControllerService",
	"DisasterControllerService",
	"ObjectiveInteractionAdapter",
	"TrustedInteractionAdapter",
	"EscapeCoordinator",
	"RewardPolicy",
	"ResultBuilder",
	"ResultValidator",
	"ResultRetryScheduler",
	"RewardRetryScheduler",
	"ReturnDestinationPolicy",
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
	"ReturnArrivalService",
	"ReturnToHubCoordinator",
	"ReturnFailurePolicy",
	"ShutdownCoordinator",
	"MatchRuntimeService",
	"MatchStartRetryScheduler",
	"MatchRemoteProvisioner",
	"MatchSnapshotPublisher",
	"MatchPhaseSnapshotProvider",
	"MatchPlaceClientRuntime",
})

local function isModuleScript(value: any): boolean
	if value == nil or typeof(value.IsA) ~= "function" then return false end
	local ok, result = pcall(function() return value:IsA("ModuleScript") end)
	return ok and result == true
end

function Gate.GetRequiredModuleNames(): {string}
	return table.clone(REQUIRED_MODULES)
end

function Gate.Validate(serviceFolder: any, mapCatalog: any)
	local missingModules = {}
	local readyMapIds = {}
	local notReadyMapIds = {}
	local blockers = {}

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
			elseif #readyMapIds ~= #mapIds then
				-- V1 launch scope is the complete five-map catalog. A partial map
				-- rollout must not pass a gate that is meant to certify the release.
				table.insert(blockers, "RequiredMapRuntimeReadinessIncomplete")
			end
		end
	end

	return #blockers == 0, {
		MissingModules = missingModules,
		RuntimeReadyMapIds = readyMapIds,
		NotRuntimeReadyMapIds = notReadyMapIds,
		Blockers = blockers,
	}, if #blockers == 0 then nil else "MatchPlaceReadinessBlocked"
end

return table.freeze(Gate)
