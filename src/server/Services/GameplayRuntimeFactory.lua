--!strict
-- AFTERLIFE | GameplayRuntimeFactory
-- Creates the per-match survivor economy/runtime layer only after MatchService
-- owns a validated roster, map version and authoritative phase snapshot.
--
-- All gameplay tuning and authority callbacks are injected from the private
-- ServerStorage runtime-binding ModuleScript. This factory never supplies
-- economic values, movement thresholds, placement rules or action permissions.

local Factory = {}
Factory.__index = Factory

local Runtime = {}
Runtime.__index = Runtime

local function nonEmpty(value: any, maximum: number?): boolean
	return typeof(value) == "string" and #value > 0 and #value <= (maximum or 128)
end

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value < math.huge and value % 1 == 0
end

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function sameMap(left: any, right: any): boolean
	if typeof(left) ~= "table" or typeof(right) ~= "table" then return false end
	for key, value in pairs(left) do
		if right[key] ~= value then return false end
	end
	for key, value in pairs(right) do
		if left[key] ~= value then return false end
	end
	return true
end

local function sameRoster(left: any, right: any): boolean
	if typeof(left) ~= "table" or typeof(right) ~= "table" or #left ~= #right then
		return false
	end
	local seen = {}
	for index, userId in ipairs(left) do
		if not positiveInteger(userId) or userId ~= right[index] or seen[userId] then
			return false
		end
		seen[userId] = true
	end
	return true
end

local function copyMap(source: any): any
	local result = {}
	for key, value in pairs(source) do result[key] = value end
	return result
end

local function readiness(service: any, matchId: string, label: string): (boolean, string?)
	if typeof(service) ~= "table" or typeof(service.GetReadiness) ~= "function" then
		return false, label .. "ReadinessMethodMissing"
	end
	local ok, first, second, third = pcall(service.GetReadiness, service, matchId)
	if not ok then return false, label .. "ReadinessCallFailed" end
	if first == true then return true, nil end
	if first == "Ready" or first == "Succeeded" then return true, nil end
	if typeof(first) == "table" and first.Ready == true then return true, nil end
	return false, tostring(third or second or first or (label .. "NotReady"))
end

local function addCatalogVersion(definitions: any, catalogVersion: string): any
	if typeof(definitions) ~= "table" or not nonEmpty(catalogVersion) then
		error("InvalidCompiledInventoryCatalog")
	end
	local catalog = {}
	for itemId, definition in pairs(definitions) do
		if typeof(itemId) ~= "string" or typeof(definition) ~= "table" then
			error("InvalidCompiledInventoryDefinition")
		end
		catalog[itemId] = {
			MaxStack = definition.StackLimit,
			Weight = definition.Weight,
			AllowedMaps = table.clone(definition.AllowedMaps),
		}
	end
	-- CatalogVersion is metadata exposed through __index so pairs(catalog)
	-- enumerates only item definitions in InventoryService.new().
	setmetatable(catalog, { __index = { CatalogVersion = catalogVersion } })
	return table.freeze(catalog)
end

function Factory.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.Modules) == "table", "GameplayRuntimeModulesRequired")
	assert(typeof(dependencies.BindingsProvider) == "function", "GameplayRuntimeBindingsProviderRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.Workspace ~= nil and typeof(dependencies.Workspace.Raycast) == "function", "WorkspaceRaycastRequired")
	assert(dependencies.RunService ~= nil and dependencies.RunService:IsServer() == true, "ServerRunServiceRequired")
	assert(dependencies.MapLoader ~= nil, "MapLoaderRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(dependencies.MapHazardService ~= nil, "MapHazardServiceRequired")
	assert(dependencies.ObjectiveService ~= nil, "ObjectiveServiceRequired")
	assert(dependencies.HttpService ~= nil and typeof(dependencies.HttpService.GenerateGUID) == "function", "HttpServiceRequired")
	assert(typeof(dependencies.Clock) == "function", "ApprovedMonotonicClockRequired")
	assert(dependencies.MatchService ~= nil and typeof(dependencies.MatchService.GetMatchSnapshot) == "function",
		"MatchServiceRequired")
	return setmetatable({
		_modules = dependencies.Modules,
		_bindingsProvider = dependencies.BindingsProvider,
		_players = dependencies.Players,
		_http = dependencies.HttpService,
		_workspace = dependencies.Workspace,
		_runService = dependencies.RunService,
		_mapLoader = dependencies.MapLoader,
		_roles = dependencies.RoleService,
		_hazards = dependencies.MapHazardService,
		_objectives = dependencies.ObjectiveService,
		_matchService = dependencies.MatchService,
		_clock = dependencies.Clock,
		_logger = dependencies.Logger,
		_destroyed = false,
	}, Factory)
end

function Factory:_getBindings(matchRecord: any, snapshot: any, mapData: any)
	local ok, status, bindings, reason = pcall(
		self._bindingsProvider, matchRecord, snapshot, mapData
	)
	if not ok then return nil, "RuntimeBindingsProviderError" end
	if status ~= "Ready" or typeof(bindings) ~= "table" then
		return nil, reason or "OwnerApprovedGameplayBindingsUnavailable"
	end
	local policy = bindings.TrustedInteractionPolicy
	if typeof(bindings.GameplayCatalogApproval) ~= "table"
		or typeof(bindings.InventoryRules) ~= "table"
		or typeof(bindings.InitialInventories) ~= "table"
		or typeof(bindings.ValidateResourceCollector) ~= "function"
		or typeof(bindings.Crafting) ~= "table"
		or typeof(bindings.Shelter) ~= "table"
		or typeof(bindings.ResolveInteractionManifest) ~= "function"
		or typeof(policy) ~= "table"
		or typeof(policy.AllowRequest) ~= "function"
		or typeof(policy.RateConfig) ~= "table"
		or typeof(policy.MovementConfig) ~= "table"
		or typeof(policy.GetMovementPolicy) ~= "function"
		or typeof(policy.OnMovementViolation) ~= "function" then
		return nil, "ApprovedRuntimeConfigurationIncomplete"
	end
	local crafting = bindings.Crafting
	for _, key in ipairs({
		"Policy", "CanCraft", "ResolveStation", "ConsumeRateLimit",
		"EmitCraftCommitted", "BuildRecipeManifest",
	}) do
		if typeof(crafting[key]) ~= (if key == "Policy" then "table" else "function") then
			return nil, "CraftingBindingMissing:" .. key
		end
	end
	local shelter = bindings.Shelter
	for _, key in ipairs({
		"Policy", "CanPlaceBuildable", "CanRepairStructure", "EvaluatePlacement",
		"CreateStructure", "GetStructureByPlacementRequest", "ApplyStructureState",
		"ConsumeRateLimit", "ValidateDamageSource", "BuildBuildableManifest",
	}) do
		if typeof(shelter[key]) ~= (if key == "Policy" then "table" else "function") then
			return nil, "ShelterBindingMissing:" .. key
		end
	end
	local movementConfig = policy.MovementConfig
	for _, key in ipairs({ "SampleIntervalSeconds", "MaxSampleGapSeconds", "MaxExemptionSeconds" }) do
		if not finite(movementConfig[key]) or movementConfig[key] <= 0 then
			return nil, "MovementConfigurationMissing:" .. key
		end
	end
	return bindings, nil
end

function Factory:CreateRuntime(matchRecord: any, matchService: any, snapshot: any)
	if self._destroyed then return nil, "FactoryUnavailable" end
	if typeof(matchRecord) ~= "table" or typeof(snapshot) ~= "table"
		or typeof(matchService) ~= "table" or typeof(matchService.GetMatchSnapshot) ~= "function"
		or not nonEmpty(matchRecord.MatchId, 64) or not nonEmpty(matchRecord.MapId, 64)
		or not nonEmpty(matchRecord.MapVersion, 64)
		or not positiveInteger(matchRecord.RosterRevision)
		or typeof(matchRecord.MapVersionBundle) ~= "table"
		or matchRecord.MapVersionBundle.MapVersion ~= matchRecord.MapVersion
		or snapshot.MatchId ~= matchRecord.MatchId or snapshot.MapId ~= matchRecord.MapId
		or snapshot.MapVersion ~= matchRecord.MapVersion
		or not sameMap(snapshot.MapVersionBundle, matchRecord.MapVersionBundle)
		or snapshot.RosterRevision ~= matchRecord.RosterRevision
		or snapshot.Phase ~= "Lobby" or not positiveInteger(snapshot.PhaseRevision)
		or typeof(snapshot.RosterUserIds) ~= "table"
		or typeof(snapshot.Assignments) ~= "table"
		or not sameRoster(matchRecord.RosterUserIds, snapshot.RosterUserIds) then
		return nil, "InvalidDurableGameplayContext"
	end

	local authoritativeOk, authoritative = pcall(function()
		return matchService:GetMatchSnapshot()
	end)
	if not authoritativeOk or typeof(authoritative) ~= "table"
		or authoritative.MatchId ~= snapshot.MatchId
		or authoritative.MapId ~= snapshot.MapId
		or authoritative.MapVersion ~= snapshot.MapVersion
		or authoritative.RosterRevision ~= snapshot.RosterRevision
		or authoritative.Phase ~= "Lobby"
		or authoritative.PhaseRevision ~= snapshot.PhaseRevision
		or not sameRoster(authoritative.RosterUserIds, snapshot.RosterUserIds) then
		return nil, "AuthoritativeMatchSnapshotChanged"
	end
	for _, userId in ipairs(authoritative.RosterUserIds) do
		local assignment = authoritative.Assignments[userId]
		if typeof(assignment) ~= "table" or assignment.UserId ~= userId
			or (assignment.Role ~= "Threat" and assignment.Role ~= "Survivor") then
			return nil, "AuthoritativeRosterAssignmentMismatch"
		end
	end

	local mapData, mapReason = self._mapLoader:GetLoadedMapData(matchRecord.MatchId)
	if typeof(mapData) ~= "table" or mapData.MapId ~= matchRecord.MapId
		or mapData.MapVersion ~= matchRecord.MapVersion
		or not sameMap(matchRecord.MapVersionBundle, mapData.VersionBundle)
		or typeof(mapData.Manifest) ~= "table"
		or mapData.Manifest.MapId ~= mapData.MapId
		or mapData.Manifest.MapVersion ~= mapData.MapVersion then
		return nil, mapReason or "ExactCompiledMapVersionBundleUnavailable"
	end
	local roster = {}
	for _, userId in ipairs(authoritative.RosterUserIds) do
		local player = self._players:GetPlayerByUserId(userId)
		if player == nil or player.Parent ~= self._players then
			return nil, "MatchRosterPlayerUnavailable"
		end
		table.insert(roster, player)
	end
	local template, templateReason = self._mapLoader:GetTemplate(matchRecord.MapId)
	if typeof(template) ~= "Instance" or not template:IsA("Model") then
		return nil, templateReason or "MapTemplateUnavailableForResourceCompilation"
	end

	local bindings, bindingReason = self:_getBindings(matchRecord, authoritative, mapData)
	if bindings == nil then return nil, bindingReason end
	local modules = self._modules
	local catalogReady = modules.GameplayCatalog.GetReadiness()
	if typeof(catalogReady) ~= "table" or catalogReady.Ready ~= true then
		return nil, "GameplayCatalogNotProductionReady"
	end

	local itemDefinitions, itemReason = modules.GameplayCatalog.CompileInventoryDefinitions(bindings.GameplayCatalogApproval)
	if itemDefinitions == nil then return nil, itemReason or "ApprovedInventoryDefinitionsUnavailable" end
	local recipeCatalog, recipeReason = modules.GameplayCatalog.CompileRecipeCatalog(
		bindings.GameplayCatalogApproval, matchRecord.MapId
	)
	if recipeCatalog == nil then return nil, recipeReason or "ApprovedRecipeCatalogUnavailable" end
	local buildableDefinitions, buildableReason = modules.GameplayCatalog.CompileBuildableDefinitions(
		bindings.GameplayCatalogApproval, matchRecord.MapId
	)
	if buildableDefinitions == nil then return nil, buildableReason or "ApprovedBuildableDefinitionsUnavailable" end

	local resourceCompileContext = table.clone(mapData)
	resourceCompileContext.Model = template
	local resourceCompilation, resourceReason = modules.MapResourceDefinitionCompiler.Compile(
		resourceCompileContext, mapData.Manifest, { Purpose = "Runtime" }
	)
	if typeof(resourceCompilation) ~= "table" or resourceCompilation.RuntimeReady ~= true
		or typeof(resourceCompilation.Definitions) ~= "table" then
		return nil, resourceReason or "ApprovedMapResourceDefinitionsUnavailable"
	end

	local context = {
		MatchId = authoritative.MatchId,
		MapId = authoritative.MapId,
		MapVersion = authoritative.MapVersion,
		MapVersionBundle = table.clone(mapData.VersionBundle),
		RosterUserIds = table.clone(authoritative.RosterUserIds),
		RosterRevision = authoritative.RosterRevision,
		Phase = authoritative.Phase,
		PhaseRevision = authoritative.PhaseRevision,
		ControllerMode = authoritative.ControllerMode or mapData.ControllerMode,
		ThreatUserId = authoritative.ThreatUserId,
	}
	local recipeManifestOk, recipeManifest = pcall(
		bindings.Crafting.BuildRecipeManifest, context, mapData, recipeCatalog
	)
	if not recipeManifestOk or typeof(recipeManifest) ~= "table" then
		return nil, "ApprovedRecipeManifestUnavailable"
	end
	local buildableManifestOk, buildableManifest = pcall(
		bindings.Shelter.BuildBuildableManifest, context, mapData, buildableDefinitions
	)
	if not buildableManifestOk or typeof(buildableManifest) ~= "table" then
		return nil, "ApprovedBuildableManifestUnavailable"
	end

	return setmetatable({
		_factory = self,
		_modules = modules,
		_bindings = bindings,
		_context = context,
		_matchRecord = matchRecord,
		_matchService = matchService,
		_roster = roster,
		_mapData = mapData,
		_itemCatalog = addCatalogVersion(itemDefinitions, context.MapVersionBundle.ItemCatalogVersion),
		_recipeManifest = recipeManifest,
		_buildableManifest = buildableManifest,
		_resourceDefinitions = resourceCompilation.Definitions,
		_objectiveService = self._objectives,
		_players = self._players,
		_workspace = self._workspace,
		_runService = self._runService,
		_clock = self._clock,
		_logger = self._logger,
		_services = {},
		_movementValidator = nil,
		_movementValidatorBound = false,
		_started = false,
		_destroyed = false,
	}, Runtime), nil
end

function Runtime:_own(name: string, service: any)
	self._services[name] = service
	return service
end

function Runtime:_matchContextForPlayer(player: any)
	if typeof(player) ~= "Instance" or not player:IsA("Player")
		or player.Parent ~= self._players then
		return nil, "InvalidPlayer"
	end
	local ok, snapshot = pcall(function()
		return self._matchService:GetMatchSnapshot()
	end)
	local c = self._context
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
	if not inRoster or typeof(assignment) ~= "table" or assignment.UserId ~= player.UserId then
		return {
			UserId = player.UserId, MatchId = snapshot.MatchId, MapId = snapshot.MapId,
			MapVersion = snapshot.MapVersion, MapVersionBundle = table.clone(c.MapVersionBundle),
			Phase = snapshot.Phase, PhaseRevision = snapshot.PhaseRevision,
			Role = nil, InRoster = false, InMatch = false,
		}, nil
	end
	return {
		UserId = player.UserId,
		MatchId = snapshot.MatchId,
		MapId = snapshot.MapId,
		MapVersion = snapshot.MapVersion,
		MapVersionBundle = table.clone(c.MapVersionBundle),
		Phase = snapshot.Phase,
		PhaseRevision = snapshot.PhaseRevision,
		Role = assignment.Role,
		InRoster = true,
		InMatch = true,
	}, nil
end

function Runtime:_startInternal(): (boolean, any?, string?)
	if self._destroyed then return false, nil, "RuntimeUnavailable" end
	if self._started then return false, nil, "RuntimeAlreadyStarted" end
	local c, b, m = self._context, self._bindings, self._modules

	local authoritative = self._matchService:GetMatchSnapshot()
	if typeof(authoritative) ~= "table" or authoritative.MatchId ~= c.MatchId
		or authoritative.MapId ~= c.MapId or authoritative.MapVersion ~= c.MapVersion
		or authoritative.RosterRevision ~= c.RosterRevision or authoritative.Phase ~= "Lobby"
		or authoritative.PhaseRevision ~= c.PhaseRevision
		or not sameRoster(authoritative.RosterUserIds, c.RosterUserIds) then
		return false, nil, "AuthoritativeMatchSnapshotChangedBeforeGameplay"
	end
	local hazardOk, hazardsReady, _, hazardReason = pcall(function()
		return self._factory._hazards:GetReadiness(c.MatchId)
	end)
	if not hazardOk or hazardsReady ~= true then
		return false, nil, "MapHazardRuntimeNotReady:" .. tostring(hazardReason or hazardsReady)
	end
	local objectiveSnapshot = self._objectiveService:GetOutcomeSnapshot(c.MatchId)
	if typeof(objectiveSnapshot) ~= "table" then return false, nil, "ObjectiveRuntimeNotReady" end

	local movementPolicy = b.TrustedInteractionPolicy
	local movementValidator
	movementValidator = self:_own("MovementValidator", m.MovementValidator.new({
		Players = self._players,
		RunService = self._runService,
		MatchId = c.MatchId,
		SampleIntervalSeconds = movementPolicy.MovementConfig.SampleIntervalSeconds,
		MaxSampleGapSeconds = movementPolicy.MovementConfig.MaxSampleGapSeconds,
		MaxExemptionSeconds = movementPolicy.MovementConfig.MaxExemptionSeconds,
		Clock = self._clock,
		PolicyProvider = function(player, character)
			local playerContext = self:_matchContextForPlayer(player)
			if playerContext == nil then return nil, "PlayerNotInActiveMatch" end
			if playerContext.InRoster ~= true then return nil, "PlayerNotInActiveMatch" end
			local ok, policy = pcall(
				movementPolicy.GetMovementPolicy, player, character, playerContext
			)
			if not ok or typeof(policy) ~= "table" then return nil end
			if policy.MatchId ~= nil and policy.MatchId ~= c.MatchId then return nil end
			local pinned = table.clone(policy)
			pinned.MatchId = c.MatchId
			return pinned
		end,
		OnViolation = function(player, evidence)
			local playerContext = self:_matchContextForPlayer(player)
			return movementPolicy.OnMovementViolation(player, evidence, playerContext, movementValidator)
		end,
		Logger = self._logger,
	}))
	local movementStarted, movementStartReason = movementValidator:Start()
	if movementStarted ~= true then
		return false, nil, "MovementValidatorStart:" .. tostring(movementStartReason)
	end
	local bindOk, bound, bindReason = pcall(function()
		return self._matchService:BindMovementValidator(movementValidator)
	end)
	if not bindOk or bound ~= true then
		return false, nil, "ProximityInteractionMovementBinding:" .. tostring(bindReason or bound)
	end
	self._movementValidatorBound = true

	local inventory = self:_own("InventoryService", m.InventoryService.new({
		Players = self._players,
		MatchContext = c,
		ItemCatalog = self._itemCatalog,
		Rules = b.InventoryRules,
		InitialInventories = b.InitialInventories,
	}))
	for _, player in ipairs(self._roster) do
		-- The constructor provisions exactly one empty/profile-seeded ledger per
		-- locked roster identity. No client or test inventory is synthesized here.
		local status, snapshot, reason = inventory:GetInventorySnapshot(player)
		if status ~= "Succeeded" or typeof(snapshot) ~= "table" then
			return false, nil, "InventoryRosterInitialization:" .. tostring(reason or status)
		end
	end

	local resource = self:_own("ResourceService", m.ResourceService.new({
		Players = self._players,
		InventoryService = inventory,
		ValidateCollector = b.ValidateResourceCollector,
		MatchId = c.MatchId,
		Clock = b.Clock or self._clock,
	}))
	local resourceOk, _, resourceReason = resource:Initialize(c, self._mapData, self._resourceDefinitions)
	if resourceOk ~= true then return false, nil, resourceReason or "ResourceInitializationFailed" end

	local craftingBindings = b.Crafting
	local crafting = self:_own("CraftingService", m.CraftingService.new({
		Players = self._players,
		Workspace = self._workspace,
		HttpService = self._factory._http,
		MapLoader = self._factory._mapLoader,
		InventoryService = inventory,
		MovementValidator = movementValidator,
		GetPlayerContext = function(player) return self:_matchContextForPlayer(player) end,
		CanCraft = craftingBindings.CanCraft,
		ResolveStation = craftingBindings.ResolveStation,
		ConsumeRateLimit = craftingBindings.ConsumeRateLimit,
		EmitCraftCommitted = craftingBindings.EmitCraftCommitted,
		Policy = craftingBindings.Policy,
		Clock = self._clock,
		Logger = self._logger,
	}))
	local craftStatus, _, craftReason = crafting:Initialize(c, self._recipeManifest)
	if craftStatus ~= "Ready" then return false, nil, craftReason or "CraftingInitializationFailed" end

	local shelterBindings = b.Shelter
	local shelter = self:_own("ShelterService", m.ShelterService.new({
		RunService = self._runService,
		Players = self._players,
		Workspace = self._workspace,
		HttpService = self._factory._http,
		MapLoader = self._factory._mapLoader,
		InventoryService = inventory,
		CraftingService = crafting,
		MovementValidator = movementValidator,
		GetPlayerContext = function(player) return self:_matchContextForPlayer(player) end,
		CanPlaceBuildable = shelterBindings.CanPlaceBuildable,
		CanRepairStructure = shelterBindings.CanRepairStructure,
		EvaluatePlacement = shelterBindings.EvaluatePlacement,
		CreateStructure = shelterBindings.CreateStructure,
		GetStructureByPlacementRequest = shelterBindings.GetStructureByPlacementRequest,
		ApplyStructureState = shelterBindings.ApplyStructureState,
		ConsumeRateLimit = shelterBindings.ConsumeRateLimit,
		ValidateDamageSource = shelterBindings.ValidateDamageSource,
		Policy = shelterBindings.Policy,
		Clock = self._clock,
		Logger = self._logger,
	}))
	local shelterStatus, _, shelterReason = shelter:Initialize(c, self._buildableManifest)
	if shelterStatus ~= "Ready" then return false, nil, shelterReason or "ShelterInitializationFailed" end

	local interactionManifestOk, interactionManifest = pcall(
		b.ResolveInteractionManifest, c, self._mapData, resource, crafting, shelter
	)
	if not interactionManifestOk or typeof(interactionManifest) ~= "table" then
		return false, nil, "ApprovedInteractionManifestUnavailable"
	end
	local trusted = self:_own("TrustedInteractionAdapter", m.TrustedInteractionAdapter.new({
		Players = self._players,
		Workspace = self._workspace,
		MovementValidator = movementValidator,
		AllowRequest = movementPolicy.AllowRequest,
		GetMatchContext = function(player) return self:_matchContextForPlayer(player) end,
		Clock = self._clock,
		RateConfig = movementPolicy.RateConfig,
	}))
	local interactionOk, _, interactionReason = trusted:Initialize(
		c, self._mapData, interactionManifest, self._objectiveService, resource, crafting, shelter
	)
	if interactionOk ~= true then
		return false, nil, interactionReason or "TrustedInteractionInitializationFailed"
	end

	for _, entry in ipairs({
		{ "MovementValidator", movementValidator },
		{ "ResourceService", resource },
		{ "CraftingService", crafting },
		{ "ShelterService", shelter },
		{ "TrustedInteractionAdapter", trusted },
	}) do
		local ready, reason = readiness(entry[2], c.MatchId, entry[1])
		if not ready then return false, nil, reason end
	end
	for _, player in ipairs(self._roster) do
		local status = inventory:GetInventorySnapshot(player)
		if status ~= "Succeeded" then return false, nil, "InventoryReadinessFailed" end
	end

	local result = {
		MatchId = c.MatchId, MapId = c.MapId, MapVersion = c.MapVersion,
		RosterRevision = c.RosterRevision, ControllerMode = c.ControllerMode,
		Domains = {
			CoreMatchService = true,
			MapHazards = true,
			Objectives = true,
			MovementValidation = true,
			Inventory = true,
			Resource = true,
			Crafting = true,
			Shelter = true,
			TrustedInteraction = true,
		},
	}
	self._started = true
	return true, table.freeze(result), nil
end

function Runtime:Start()
	if self._destroyed then return false, nil, "RuntimeUnavailable" end
	if self._started then return false, nil, "RuntimeAlreadyStarted" end
	local ok, started, readinessSnapshot, reason = pcall(function()
		return self:_startInternal()
	end)
	if not ok then
		local destroyed, destroyReason = self:Destroy()
		return false, nil, "GameplayRuntimeStartupException:" .. tostring(started)
			.. (if destroyed then "" else (":Cleanup:" .. tostring(destroyReason)))
	end
	if started ~= true then
		local destroyed, destroyReason = self:Destroy()
		return false, nil, reason or ("GameplayRuntimeStartupFailed"
			.. (if destroyed then "" else (":Cleanup:" .. tostring(destroyReason))))
	end
	return true, readinessSnapshot, nil
end

function Runtime:GetReadiness(matchId: string)
	if self._destroyed or not self._started or matchId ~= self._context.MatchId then
		return false, "RuntimeNotReady"
	end
	return true, nil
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
		local ok, unbound, reason = pcall(function()
			return self._matchService:BindMovementValidator(nil)
		end)
		if not ok or unbound ~= true then
			table.insert(failures, "MovementValidatorUnbind:" .. tostring(reason or unbound))
		else
			self._movementValidatorBound = false
		end
	end
	for _, name in ipairs({
		"TrustedInteractionAdapter",
		"ShelterService",
		"CraftingService",
		"ResourceService",
		"InventoryService",
		"MovementValidator",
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
