--!strict
-- RUINED SEASON | GameplayRuntimeFactory
-- Builds the per-match gameplay graph only after durable match, roster and map
-- identity have been reconciled. All tuning and world policies are injected;
-- this module deliberately has no production defaults.

local Factory = {}
Factory.__index = Factory

local Runtime = {}
Runtime.__index = Runtime

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
		and value > 0 and value % 1 == 0
end

local function equalTables(left: any, right: any): boolean
	if typeof(left) ~= "table" or typeof(right) ~= "table" then return false end
	for key, value in pairs(left) do
		if typeof(value) == "table" then
			if not equalTables(value, right[key]) then return false end
		elseif right[key] ~= value then
			return false
		end
	end
	for key in pairs(right) do
		if left[key] == nil then return false end
	end
	return true
end

local function sameRoster(left: any, right: any): boolean
	if typeof(left) ~= "table" or typeof(right) ~= "table" or #left ~= #right then return false end
	local seen = {}
	for index, userId in ipairs(left) do
		if not positiveInteger(userId) or seen[userId] or right[index] ~= userId then return false end
		seen[userId] = true
	end
	return true
end

local function defaultIsPlayer(player: any, players: any): boolean
	return typeof(player) == "Instance" and player:IsA("Player") and player.Parent == players
end

local function acceptedBoolean(ok: any, reason: any, label: string)
	if ok ~= true then return false, label .. ":" .. tostring(reason or "Rejected") end
	return true, nil
end

local function acceptedStatus(status: any, reason: any, label: string)
	if status ~= "Succeeded" and status ~= "AlreadyApplied" then
		return false, label .. ":" .. tostring(reason or status or "Rejected")
	end
	return true, nil
end

local function requiredFunction(bindings: any, key: string): boolean
	return typeof(bindings[key]) == "function"
end

local function isModelTemplate(value: any): boolean
	if value == nil then return false end
	-- MapLoader is server-owned; the required contract is its Model class, not the emulator representation.
	local ok, isModel = pcall(function() return value:IsA("Model") end)
	return ok and isModel == true
end

local function requireReadiness(service: any, matchId: string, label: string): (boolean, string?)
	if typeof(service) ~= "table" or typeof(service.GetReadiness) ~= "function" then
		return false, label .. "ReadinessMethodMissing"
	end
	local ok, ready, reason = pcall(function()
		return service:GetReadiness(matchId)
	end)
	if not ok or ready ~= true then return false, label .. ":" .. tostring(reason or ready or "NotReady") end
	return true, nil
end

function Factory.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.Modules) == "table", "RuntimeModulesRequired")
	assert(typeof(dependencies.BindingsProvider) == "function", "RuntimeBindingsProviderRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.Workspace ~= nil, "WorkspaceRequired")
	assert(dependencies.RunService ~= nil and dependencies.RunService:IsServer() == true, "ServerRunServiceRequired")
	assert(dependencies.MapLoader ~= nil, "MapLoaderRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(dependencies.MapHazardService ~= nil, "MapHazardServiceRequired")
	assert(dependencies.ObjectiveService ~= nil, "ObjectiveServiceRequired")
	return setmetatable({
		_modules = dependencies.Modules,
		_bindingsProvider = dependencies.BindingsProvider,
		_players = dependencies.Players,
		_isPlayer = dependencies.IsPlayer or function(player)
			return defaultIsPlayer(player, dependencies.Players)
		end,
		_workspace = dependencies.Workspace,
		_runService = dependencies.RunService,
		_mapLoader = dependencies.MapLoader,
		_roles = dependencies.RoleService,
		_hazards = dependencies.MapHazardService,
		_objectives = dependencies.ObjectiveService,
		_destroyed = false,
	}, Factory)
end

function Factory:CreateRuntime(matchRecord: any, matchService: any, snapshot: any)
	if self._destroyed then return nil, "FactoryUnavailable" end
	if typeof(matchRecord) ~= "table" or typeof(snapshot) ~= "table"
		or typeof(matchService) ~= "table"
		or typeof(matchService.GetMatchSnapshot) ~= "function"
		or not nonEmpty(matchRecord.MatchId) or not nonEmpty(matchRecord.MapId)
		or not nonEmpty(matchRecord.MapVersion)
		or not positiveInteger(matchRecord.RosterRevision)
		or snapshot.RosterRevision ~= matchRecord.RosterRevision
		or typeof(matchRecord.MapVersionBundle) ~= "table"
		or not sameRoster(matchRecord.RosterUserIds, snapshot.RosterUserIds)
		or snapshot.MatchId ~= matchRecord.MatchId or snapshot.MapId ~= matchRecord.MapId
		or snapshot.Phase ~= "Lobby" or not positiveInteger(snapshot.PhaseRevision)
		or not positiveInteger(snapshot.ThreatUserId) or typeof(snapshot.Assignments) ~= "table" then
		return nil, "InvalidDurableGameplayContext"
	end

	local authoritativeOk, authoritative = pcall(function()
		return matchService:GetMatchSnapshot()
	end)
	if not authoritativeOk or typeof(authoritative) ~= "table"
		or authoritative.MatchId ~= snapshot.MatchId
		or authoritative.MapId ~= snapshot.MapId
		or authoritative.MapVersion ~= snapshot.MapVersion
		or authoritative.Phase ~= "Lobby"
		or authoritative.PhaseRevision ~= snapshot.PhaseRevision
		or not sameRoster(authoritative.RosterUserIds, snapshot.RosterUserIds) then
		return nil, "AuthoritativeMatchSnapshotChanged"
	end

	local mapData, mapReason = self._mapLoader:GetLoadedMapData(matchRecord.MatchId)
	if typeof(mapData) ~= "table" or mapData.MapId ~= matchRecord.MapId
		or mapData.MapVersion ~= authoritative.MapVersion
		or mapData.MapVersion ~= matchRecord.MapVersion
		or not equalTables(matchRecord.MapVersionBundle, mapData.VersionBundle)
		or typeof(mapData.Manifest) ~= "table"
		or mapData.Manifest.MapId ~= matchRecord.MapId
		or mapData.Manifest.MapVersion ~= mapData.MapVersion then
		return nil, mapReason or "ExactCompiledMapVersionBundleUnavailable"
	end

	local bindingOk, bindingStatus, bindings, bindingReason = pcall(
		self._bindingsProvider, matchRecord, authoritative, mapData
	)
	if not bindingOk then return nil, "RuntimeBindingsProviderError" end
	if bindingStatus ~= "Ready" or typeof(bindings) ~= "table" then
		return nil, bindingReason or "OwnerApprovedRuntimeBindingsUnavailable"
	end

	local requiredFunctions = {
		"IsInventoryEligible", "ValidateResourceCollector", "ValidateCraftingPlayer",
		"ValidateCraftingStation", "ValidateShelterPlayer", "ValidateShelterPlacement",
		"SpawnStructure", "Clock", "GetPhase", "ResolveInteractionManifest",
	}
	for _, key in ipairs(requiredFunctions) do
		if not requiredFunction(bindings, key) then return nil, "RuntimeBindingMissing:" .. key end
	end
	if typeof(bindings.InventoryConfig) ~= "table"
		or typeof(bindings.GameplayCatalogApproval) ~= "table"
		or typeof(bindings.TrustedInteractionPolicy) ~= "table"
		or typeof(bindings.TrustedInteractionPolicy.AllowRequest) ~= "function"
		or typeof(bindings.TrustedInteractionPolicy.RateConfig) ~= "table"
		or typeof(bindings.TrustedInteractionPolicy.GetMovementPolicy) ~= "function"
		or typeof(bindings.TrustedInteractionPolicy.OnMovementViolation) ~= "function"
		or typeof(bindings.TrustedInteractionPolicy.MovementConfig) ~= "table" then
		return nil, "ApprovedRuntimeConfigurationIncomplete"
	end

	local modules = self._modules
	local catalogReady = modules.GameplayCatalog.GetReadiness()
	if typeof(catalogReady) ~= "table" or catalogReady.Ready ~= true then
		return nil, "GameplayCatalogNotProductionReady"
	end
	local itemDefinitions, itemReason = modules.GameplayCatalog.CompileInventoryDefinitions(bindings.GameplayCatalogApproval)
	if itemDefinitions == nil then return nil, itemReason or "ApprovedInventoryDefinitionsUnavailable" end
	local recipeCatalog, recipeReason = modules.GameplayCatalog.CompileRecipeCatalog(bindings.GameplayCatalogApproval, matchRecord.MapId)
	if recipeCatalog == nil then return nil, recipeReason or "ApprovedRecipeCatalogUnavailable" end
	local buildableDefinitions, buildableReason = modules.GameplayCatalog.CompileBuildableDefinitions(bindings.GameplayCatalogApproval, matchRecord.MapId)
	if buildableDefinitions == nil then return nil, buildableReason or "ApprovedBuildableDefinitionsUnavailable" end
	local template, templateReason = self._mapLoader:GetTemplate(matchRecord.MapId)
	if not isModelTemplate(template) then
		return nil, templateReason or "MapTemplateUnavailableForResourceCompilation"
	end
	-- ResourceSpawns and ProtectedVolumes are intentionally server-only folders
	-- retained from the immutable ServerStorage template. The active map clone is
	-- the gameplay world, not the source of those authored definitions.
	local resourceCompileContext = table.clone(mapData)
	resourceCompileContext.Model = template
	local resourceCompilation, resourceReason = modules.MapResourceDefinitionCompiler.Compile(
		resourceCompileContext, mapData.Manifest, { Purpose = "Runtime" }
	)
	if typeof(resourceCompilation) ~= "table" or resourceCompilation.RuntimeReady ~= true
		or resourceCompilation.MapId ~= matchRecord.MapId
		or resourceCompilation.MapVersion ~= mapData.MapVersion then
		return nil, resourceReason or "CompiledResourceDefinitionsUnavailable"
	end

	local interactionManifestOk, interactionManifest, interactionManifestReason = pcall(
		bindings.ResolveInteractionManifest, mapData, mapData.Manifest
	)
	if not interactionManifestOk or typeof(interactionManifest) ~= "table"
		or typeof(interactionManifest.Interactions) ~= "table" then
		return nil, interactionManifestReason or "ResolvedInteractionManifestUnavailable"
	end

	local roster = {}
	for _, userId in ipairs(authoritative.RosterUserIds) do
		local player = self._players:GetPlayerByUserId(userId)
		if player == nil or player.Parent ~= self._players then return nil, "RosterPlayerUnavailable:" .. tostring(userId) end
		table.insert(roster, player)
	end

	local context = {
		MatchId = matchRecord.MatchId,
		MapId = matchRecord.MapId,
		MapVersion = mapData.MapVersion,
		MapVersionBundle = table.clone(matchRecord.MapVersionBundle),
		RosterRevision = matchRecord.RosterRevision,
		RosterUserIds = table.clone(authoritative.RosterUserIds),
		Phase = authoritative.Phase,
		PhaseRevision = authoritative.PhaseRevision,
		ThreatUserId = authoritative.ThreatUserId,
		ControllerMode = mapData.ControllerMode,
		RegisteredDamageSources = bindings.RegisteredDamageSources,
	}
	return setmetatable({
		_modules = modules,
		_bindings = bindings,
		_players = self._players,
		_workspace = self._workspace,
		_roles = self._roles,
		_hazards = self._hazards,
		_matchService = matchService,
		_objectives = self._objectives,
		_mapData = mapData,
		_context = context,
		_roster = roster,
		_assignments = authoritative.Assignments,
		_itemDefinitions = itemDefinitions,
		_recipeCatalog = recipeCatalog,
		_buildableDefinitions = buildableDefinitions,
		_resourceDefinitions = resourceCompilation.Definitions,
		_interactionManifest = interactionManifest,
		_services = {},
		_started = false,
		_destroyed = false,
	}, Runtime), nil
end

function Runtime:_own(name: string, service: any)
	self._services[name] = service
	return service
end

function Runtime:_initializeBoolean(service: any, methodName: string, label: string, ...: any)
	local args = table.pack(...)
	local ok, ready, _, reason = pcall(function()
		return service[methodName](service, table.unpack(args, 1, args.n))
	end)
	if not ok then return false, label .. ":Exception" end
	return acceptedBoolean(ready, reason, label)
end

function Runtime:Start()
	if self._destroyed then return false, nil, "RuntimeUnavailable" end
	if self._started then return false, nil, "RuntimeAlreadyStarted" end
	local m, b, c = self._modules, self._bindings, self._context

	-- MatchService.InitializeMatch owns the core role/combat/survivor/threat/
	-- objective/hazard graph. This factory owns only the remaining survivor
	-- inventory, resource, crafting, shelter and trusted-interaction graph.
	local snapshotOk, authoritative = pcall(function()
		return self._matchService:GetMatchSnapshot()
	end)
	if not snapshotOk or typeof(authoritative) ~= "table"
		or authoritative.MatchId ~= c.MatchId or authoritative.MapId ~= c.MapId
		or authoritative.MapVersion ~= c.MapVersion
		or authoritative.RosterRevision ~= c.RosterRevision
		or authoritative.Phase ~= "Lobby" or authoritative.PhaseRevision ~= c.PhaseRevision
		or not sameRoster(authoritative.RosterUserIds, c.RosterUserIds) then
		return false, nil, "AuthoritativeMatchSnapshotChangedBeforeGameplay"
	end

	local hazardOk, hazardsReady, hazardReason = pcall(function()
		return self._hazards:GetReadiness(c.MatchId)
	end)
	if not hazardOk or hazardsReady ~= true then
		return false, nil, "MapHazardRuntimeNotReady:" .. tostring(hazardReason or hazardsReady)
	end
	local objectiveOk, objectiveSnapshot = pcall(function()
		return self._objectives:GetOutcomeSnapshot(c.MatchId)
	end)
	if not objectiveOk or typeof(objectiveSnapshot) ~= "table" then
		return false, nil, "ObjectiveRuntimeNotReady"
	end

	local threatCount, survivorCount = 0, 0
	for _, userId in ipairs(authoritative.RosterUserIds) do
		local assignment = authoritative.Assignments[userId]
		if typeof(assignment) ~= "table" or assignment.UserId ~= userId then
			return false, nil, "RosterRoleAssignmentMismatch"
		end
		if assignment.Role == "Threat" then
			threatCount += 1
			if userId ~= authoritative.ThreatUserId then return false, nil, "ThreatIdentityMismatch" end
		elseif assignment.Role == "Survivor" then
			survivorCount += 1
		else
			return false, nil, "InvalidRoleAssignment"
		end
	end
	if threatCount ~= 1 or survivorCount < 1 or survivorCount > 11
		or #authoritative.RosterUserIds < 2 or #authoritative.RosterUserIds > 12 then
		return false, nil, "InvalidMatchRoleComposition"
	end

	local interactionPolicy = b.TrustedInteractionPolicy

	local function getPlayerMatchContext(player: any)
		if not self._isPlayer(player) then
			return nil, "InvalidPlayer"
		end
		local ok, snapshot = pcall(function()
			return self._matchService:GetMatchSnapshot()
		end)
		if not ok or typeof(snapshot) ~= "table"
			or snapshot.MatchId ~= c.MatchId or snapshot.MapId ~= c.MapId
			or snapshot.MapVersion ~= c.MapVersion
			or typeof(snapshot.RosterUserIds) ~= "table"
			or typeof(snapshot.Assignments) ~= "table" then
			return nil, "AuthoritativeMatchContextUnavailable"
		end
		local inRoster = false
		for _, userId in ipairs(snapshot.RosterUserIds) do
			if userId == player.UserId then inRoster = true break end
		end
		local assignment = snapshot.Assignments[player.UserId]
		return {
			MatchId = snapshot.MatchId,
			MapId = snapshot.MapId,
			MapVersion = snapshot.MapVersion,
			Phase = snapshot.Phase,
			PhaseRevision = snapshot.PhaseRevision,
			Role = if typeof(assignment) == "table" then assignment.Role else nil,
			InRoster = inRoster and typeof(assignment) == "table",
			UserId = player.UserId,
		}, nil
	end

	local movementValidator
	movementValidator = self:_own("MovementValidator", m.MovementValidator.new({
		Players = self._players,
		RunService = self._runService,
		MatchId = c.MatchId,
		SampleIntervalSeconds = interactionPolicy.MovementConfig.SampleIntervalSeconds,
		MaxSampleGapSeconds = interactionPolicy.MovementConfig.MaxSampleGapSeconds,
		MaxExemptionSeconds = interactionPolicy.MovementConfig.MaxExemptionSeconds,
		Clock = b.Clock,
		PolicyProvider = function(player, character)
			local context = getPlayerMatchContext(player)
			if context == nil or context.InRoster ~= true then return nil end
			local policyOk, policy = pcall(
				interactionPolicy.GetMovementPolicy, player, character, context
			)
			if not policyOk or typeof(policy) ~= "table" then return nil end
			local result = table.clone(policy)
			result.MatchId = c.MatchId
			return result
		end,
		OnViolation = function(player, evidence)
			local context = getPlayerMatchContext(player)
			return interactionPolicy.OnMovementViolation(player, evidence, context, movementValidator)
		end,
		Logger = b.Logger,
	}))
	local movementStarted, movementStartReason = movementValidator:Start()
	if movementStarted ~= true then
		return false, nil, "MovementValidatorStart:" .. tostring(movementStartReason)
	end
	local movementBoundOk, movementBound, movementBindReason = pcall(function()
		return self._matchService:BindMovementValidator(movementValidator)
	end)
	if not movementBoundOk or movementBound ~= true then
		return false, nil, "ObjectiveInteractionMovementBinding:" .. tostring(movementBindReason or movementBound)
	end
	self._movementValidatorBound = true

	local inventory = self:_own("InventoryService", m.InventoryService.new({
		Players = self._players, Config = b.InventoryConfig,
		ItemDefinitions = self._itemDefinitions, IsEligible = b.IsInventoryEligible, MatchId = c.MatchId,
	}))
	for _, player in ipairs(self._roster) do
		local assignment = authoritative.Assignments[player.UserId]
		if assignment.Role == "Survivor" then
			local created, _, createReason = inventory:CreateInventory(player)
			if created ~= true then return false, nil, "InventoryInitialization:" .. tostring(createReason) end
		end
	end

	local resource = self:_own("ResourceService", m.ResourceService.new({
		Players = self._players, InventoryService = inventory,
		ValidateCollector = b.ValidateResourceCollector, MatchId = c.MatchId, Clock = b.Clock,
	}))
	local resourceOk, resourceReason = self:_initializeBoolean(
		resource, "Initialize", "ResourceInitialization", c, self._mapData, self._resourceDefinitions
	)
	if not resourceOk then return false, nil, resourceReason end

	local crafting = self:_own("CraftingService", m.CraftingService.new({
		Players = self._players, InventoryService = inventory, MatchId = c.MatchId,
		ValidatePlayer = b.ValidateCraftingPlayer, ValidateStation = b.ValidateCraftingStation,
		GetPhase = function() return self._bindings.GetPhase(self._context.MatchId) end,
		Clock = b.Clock,
	}))
	local craftingOk, craftingReason = self:_initializeBoolean(
		crafting, "Initialize", "CraftingInitialization", c, self._recipeCatalog
	)
	if not craftingOk then return false, nil, craftingReason end

	local shelter = self:_own("ShelterService", m.ShelterService.new({
		Players = self._players, InventoryService = inventory, CraftingService = crafting,
		ValidatePlayer = b.ValidateShelterPlayer, ValidatePlacement = b.ValidateShelterPlacement,
		SpawnStructure = b.SpawnStructure, MatchId = c.MatchId, Clock = b.Clock,
	}))
	local shelterOk, shelterReason = self:_initializeBoolean(
		shelter, "Initialize", "ShelterInitialization", c, self._mapData, self._buildableDefinitions
	)
	if not shelterOk then return false, nil, shelterReason end

	local trusted = self:_own("TrustedInteractionAdapter", m.TrustedInteractionAdapter.new({
		Players = self._players,
		Workspace = self._workspace,
		MovementValidator = movementValidator,
		AllowRequest = interactionPolicy.AllowRequest,
		GetMatchContext = getPlayerMatchContext,
		Clock = b.Clock,
		RateConfig = interactionPolicy.RateConfig,
	}))
	local interactionOk, interactionReason = self:_initializeBoolean(
		trusted, "Initialize", "TrustedInteractionInitialization",
		c, self._mapData, self._interactionManifest, self._objectives, resource, crafting, shelter
	)
	if not interactionOk then return false, nil, interactionReason end

	for _, entry in ipairs({
		{ "MovementValidator", movementValidator },
		{ "Inventory", inventory }, { "Resource", resource },
		{ "Crafting", crafting }, { "Shelter", shelter },
		{ "TrustedInteraction", trusted },
	}) do
		local ready, reason = requireReadiness(entry[2], c.MatchId, entry[1])
		if not ready then return false, nil, reason end
	end

	local readiness = {
		MatchId = c.MatchId, MapId = c.MapId, MapVersion = c.MapVersion,
		RosterRevision = c.RosterRevision, ControllerMode = c.ControllerMode,
		Domains = {
			CoreMatchService = true, MapHazards = true, Objectives = true,
			Inventory = true, Resource = true, Crafting = true,
			Shelter = true, TrustedInteraction = true, MovementValidation = true,
		},
	}
	self._started = true
	return true, table.freeze(readiness), nil
end

function Runtime:GetService(name: string)
	if self._destroyed or not self._started then return nil, "RuntimeUnavailable" end
	if typeof(name) ~= "string" or name == "" then return nil, "InvalidServiceName" end
	local service = self._services[name]
	if service == nil then return nil, "RuntimeServiceUnavailable:" .. name end
	return service, nil
end

function Runtime:Destroy()
	if self._destroyed then return true, nil end
	local failures = {}
	if self._movementValidatorBound then
		local bindOk, unbound, bindReason = pcall(function()
			return self._matchService:BindMovementValidator(nil)
		end)
		if not bindOk or unbound ~= true then
			table.insert(failures, "ObjectiveInteractionMovementUnbind:" .. tostring(bindReason or unbound))
		else
			self._movementValidatorBound = false
		end
	end
	for _, name in ipairs({
		"TrustedInteractionAdapter", "ShelterService", "CraftingService",
		"ResourceService", "InventoryService", "MovementValidator",
	}) do
		local service = self._services[name]
		if service ~= nil and typeof(service.Destroy) == "function" then
			local ok, destroyed, reason = pcall(function() return service:Destroy() end)
			if not ok or destroyed == false then
				table.insert(failures, name .. ":" .. tostring(reason or destroyed))
			end
		end
	end
	if #failures > 0 then return false, table.concat(failures, ";") end
	self._destroyed = true
	return true, nil
end

function Factory:Destroy()
	if self._destroyed then return true, nil end
	self._destroyed = true
	return true, nil
end

return Factory
