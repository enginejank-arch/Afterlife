--!strict
-- AFTERLIFE | CraftingService
-- V1 crafting is an immediate, atomic inventory transaction. BeginCraft is a
-- read-only preview; CommitCraft performs the only inventory mutation.
-- Timed crafting and ingredient reservations are deliberately not implemented.

local CraftingService = {}
CraftingService.__index = CraftingService

local MAX_ID_LENGTH = 64
local MAX_CATALOG_RECIPES = 256
local MAX_ITEM_LINES = 16
local MAX_TRANSACTION_QUANTITY = 100000
local VALID_PHASES = table.freeze({
	Preparation = true,
	Active = true,
	Escalation = true,
	FinalObjective = true,
})

local function isInteger(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and value % 1 == 0
end

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function safeCopy(value: any): any
	if typeof(value) ~= "table" then return value end
	local result = {}
	for key, nested in pairs(value) do
		result[key] = safeCopy(nested)
	end
	return result
end

local function validateStringArray(values: any, allowed: {[string]: boolean}?): ({string}?, string?)
	if typeof(values) ~= "table" then return nil, "InvalidStringArray" end
	local count = 0
	for key in pairs(values) do
		if not isInteger(key) or key < 1 or key > 128 then return nil, "InvalidStringArray" end
		count += 1
	end
	if count == 0 or count > 128 or #values ~= count then return nil, "InvalidStringArray" end
	local output = {}
	local seen = {}
	for _, value in ipairs(values) do
		if typeof(value) ~= "string" or #value < 1 or #value > MAX_ID_LENGTH then
			return nil, "InvalidStringArrayValue"
		end
		if seen[value] then return nil, "DuplicateStringArrayValue" end
		if allowed ~= nil and allowed[value] ~= true then return nil, "UnsupportedValue" end
		seen[value] = true
		table.insert(output, value)
	end
	table.sort(output)
	return output, nil
end

local function normalizeItemLines(lines: any): ({any}?, string?)
	if typeof(lines) ~= "table" then return nil, "InvalidRecipeItemLines" end
	local count = 0
	for key in pairs(lines) do
		if not isInteger(key) or key < 1 or key > MAX_ITEM_LINES then
			return nil, "InvalidRecipeItemLines"
		end
		count += 1
	end
	if count == 0 or count > MAX_ITEM_LINES or #lines ~= count then
		return nil, "InvalidRecipeItemLines"
	end
	local aggregate: {[string]: number} = {}
	for _, line in ipairs(lines) do
		if typeof(line) ~= "table" then return nil, "InvalidRecipeItemLine" end
		local itemId = line.ItemId
		local quantity = line.Quantity
		if typeof(itemId) ~= "string" or #itemId < 1 or #itemId > MAX_ID_LENGTH
			or not isInteger(quantity) or quantity <= 0 or quantity > MAX_TRANSACTION_QUANTITY then
			return nil, "InvalidRecipeItemLine"
		end
		aggregate[itemId] = (aggregate[itemId] or 0) + quantity
		if aggregate[itemId] > MAX_TRANSACTION_QUANTITY then
			return nil, "RecipeItemQuantityTooLarge"
		end
	end
	local normalized = {}
	for itemId, quantity in pairs(aggregate) do
		table.insert(normalized, { ItemId = itemId, Quantity = quantity })
	end
	table.sort(normalized, function(a, b) return a.ItemId < b.ItemId end)
	return normalized, nil
end

local function validateRecipeDefinition(definition: any, catalogVersion: string): (any?, string?)
	if typeof(definition) ~= "table" then return nil, "InvalidRecipeDefinition" end
	local recipeId = definition.RecipeId
	local recipeVersion = definition.RecipeVersion
	local stationType = definition.StationType
	if typeof(recipeId) ~= "string" or #recipeId < 1 or #recipeId > MAX_ID_LENGTH
		or typeof(recipeVersion) ~= "string" or #recipeVersion < 1 or #recipeVersion > MAX_ID_LENGTH
		or typeof(stationType) ~= "string" or #stationType < 1 or #stationType > MAX_ID_LENGTH then
		return nil, "InvalidRecipeIdentity"
	end
	if definition.OperationSchemaVersion ~= 1 then
		return nil, "UnsupportedOperationSchemaVersion"
	end
	if definition.CraftMode ~= "InstantAtomic" then
		return nil, "UnsupportedCraftMode"
	end

	local phases, phaseReason = validateStringArray(definition.AllowedPhases, VALID_PHASES)
	if phases == nil then return nil, phaseReason or "InvalidRecipePhases" end
	local roles, roleReason = validateStringArray(definition.AllowedRoles)
	if roles == nil then return nil, roleReason or "InvalidRecipeRoles" end
	local maps, mapReason = validateStringArray(definition.AllowedMaps)
	if maps == nil then return nil, mapReason or "InvalidRecipeMaps" end
	local inputs, inputReason = normalizeItemLines(definition.Inputs)
	if inputs == nil then return nil, inputReason or "InvalidRecipeInputs" end
	local outputs, outputReason = normalizeItemLines(definition.Outputs)
	if outputs == nil then return nil, outputReason or "InvalidRecipeOutputs" end

	return table.freeze({
		RecipeId = recipeId,
		RecipeVersion = recipeVersion,
		CatalogVersion = catalogVersion,
		OperationSchemaVersion = definition.OperationSchemaVersion,
		CraftMode = definition.CraftMode,
		StationType = stationType,
		AllowedPhases = table.freeze(phases),
		AllowedRoles = table.freeze(roles),
		AllowedMaps = table.freeze(maps),
		Inputs = table.freeze(inputs),
		Outputs = table.freeze(outputs),
	}), nil
end

local function mapsEqual(left: any, right: any): boolean
	if typeof(left) ~= "table" or typeof(right) ~= "table" then return false end
	for key, value in pairs(left) do if right[key] ~= value then return false end end
	for key, value in pairs(right) do if left[key] ~= value then return false end end
	return true
end

local function validateProductionManifestHeader(matchContext: any, recipeManifest: any): (boolean, string?)
	if typeof(matchContext) ~= "table" or typeof(recipeManifest) ~= "table" then
		return false, "MatchContextAndRecipeManifestRequired"
	end
	if typeof(matchContext.MapId) ~= "string"
		or typeof(matchContext.MapVersion) ~= "string" or matchContext.MapVersion == ""
		or typeof(matchContext.MapVersionBundle) ~= "table"
		or recipeManifest.MapId ~= matchContext.MapId
		or recipeManifest.MapVersion ~= matchContext.MapVersion
		or not mapsEqual(recipeManifest.VersionBundle, matchContext.MapVersionBundle)
		or recipeManifest.CatalogVersion ~= matchContext.MapVersionBundle.RecipeCatalogVersion then
		return false, "RecipeManifestIdentityMismatch"
	end
	if recipeManifest.CatalogStatus ~= "Approved"
		or recipeManifest.RuntimeReady ~= true
		or recipeManifest.NumericTuningApproved ~= true
		or recipeManifest.Purpose ~= "Production"
		or not isInteger(recipeManifest.SchemaVersion) or recipeManifest.SchemaVersion < 1
		or typeof(recipeManifest.CatalogVersion) ~= "string"
		or #recipeManifest.CatalogVersion < 1 or #recipeManifest.CatalogVersion > MAX_ID_LENGTH
		or typeof(recipeManifest.VersionBundle) ~= "table" then
		return false, "RecipeCatalogNotProductionReady"
	end
	return true, nil
end

local function validateRecipeCatalog(recipeManifest: any): ({[string]: any}?, string?)
	local source = recipeManifest.Recipes
	if typeof(source) ~= "table" then return nil, "RecipeCatalogMissing" end
	local count = 0
	for key in pairs(source) do
		if not isInteger(key) or key < 1 or key > MAX_CATALOG_RECIPES then
			return nil, "InvalidRecipeCatalog"
		end
		count += 1
	end
	if count == 0 or count > MAX_CATALOG_RECIPES or #source ~= count then
		return nil, "InvalidRecipeCatalog"
	end
	local recipes = {}
	for _, rawRecipe in ipairs(source) do
		local recipe, reason = validateRecipeDefinition(rawRecipe, recipeManifest.CatalogVersion)
		if recipe == nil then return nil, reason end
		if recipes[recipe.RecipeId] ~= nil then return nil, "DuplicateRecipeId" end
		recipes[recipe.RecipeId] = recipe
	end
	return recipes, nil
end

local function getCharacterParts(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if character == nil or not character:IsA("Model") then return nil, nil, nil end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil then
		return character, nil, humanoid
	end
	return character, root, humanoid
end

function CraftingService.NormalizeItemLines(lines: any): ({any}?, string?)
	return normalizeItemLines(lines)
end

function CraftingService.ValidateRecipeDefinition(definition: any, catalogVersion: string): (any?, string?)
	return validateRecipeDefinition(definition, catalogVersion)
end

function CraftingService.ValidateRecipeCatalog(recipeManifest: any): ({[string]: any}?, string?)
	return validateRecipeCatalog(recipeManifest)
end

function CraftingService.ValidateProductionManifestHeader(matchContext: any, recipeManifest: any): (boolean, string?)
	return validateProductionManifestHeader(matchContext, recipeManifest)
end

function CraftingService.GetNonReconcileStatus(operationStatus: string): string?
	if operationStatus == "Ready" then return "Ready" end
	if operationStatus == "Succeeded" then return "AlreadyApplied" end
	if operationStatus == "Rejected" or operationStatus == "Conflict" or operationStatus == "Cancelled" then
		return operationStatus
	end
	return nil
end


function CraftingService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.Workspace ~= nil, "WorkspaceRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	assert(dependencies.MapLoader ~= nil, "MapLoaderRequired")
	assert(dependencies.InventoryService ~= nil, "InventoryServiceRequired")
	assert(dependencies.MovementValidator ~= nil, "MovementValidatorRequired")
	assert(typeof(dependencies.GetPlayerContext) == "function", "GetPlayerContextRequired")
	assert(typeof(dependencies.CanCraft) == "function", "CanCraftPolicyRequired")
	assert(typeof(dependencies.ResolveStation) == "function", "ResolveStationRequired")
	assert(typeof(dependencies.ConsumeRateLimit) == "function", "ConsumeRateLimitRequired")
	assert(typeof(dependencies.EmitCraftCommitted) == "function", "EmitCraftCommittedRequired")
	assert(typeof(dependencies.MapLoader.GetLoadedMap) == "function", "MapLoaderInterfaceRequired")
	assert(typeof(dependencies.InventoryService.GetInventorySnapshot) == "function", "InventorySnapshotInterfaceRequired")
	assert(typeof(dependencies.InventoryService.PreviewInventoryTransaction) == "function", "InventoryPreviewInterfaceRequired")
	assert(typeof(dependencies.InventoryService.ApplyInventoryTransaction) == "function", "InventoryTransactionInterfaceRequired")
	assert(typeof(dependencies.InventoryService.GetTransactionStatus) == "function", "InventoryStatusInterfaceRequired")
	assert(typeof(dependencies.MovementValidator.IsTrusted) == "function", "MovementTrustInterfaceRequired")
	assert(typeof(dependencies.Players.GetPlayerByUserId) == "function", "PlayerLookupInterfaceRequired")
	assert(typeof(dependencies.Workspace.Raycast) == "function", "WorldRaycastInterfaceRequired")

	local policy = dependencies.Policy
	assert(typeof(policy) == "table", "CraftingPolicyRequired")
	assert(isInteger(policy.MaxClientRequestIdLength)
		and policy.MaxClientRequestIdLength >= 1 and policy.MaxClientRequestIdLength <= 128,
		"InvalidMaxClientRequestIdLength")
	assert(isInteger(policy.MaxOperationsPerPlayer) and policy.MaxOperationsPerPlayer >= 1,
		"InvalidMaxOperationsPerPlayer")
	assert(isInteger(policy.MaxRevisionRetries) and policy.MaxRevisionRetries >= 0,
		"InvalidMaxRevisionRetries")

	local self = setmetatable({}, CraftingService)
	self._players = dependencies.Players
	self._workspace = dependencies.Workspace
	self._http = dependencies.HttpService
	self._mapLoader = dependencies.MapLoader
	self._inventory = dependencies.InventoryService
	self._movement = dependencies.MovementValidator
	self._getPlayerContext = dependencies.GetPlayerContext
	self._canCraft = dependencies.CanCraft
	self._resolveStation = dependencies.ResolveStation
	self._consumeRateLimit = dependencies.ConsumeRateLimit
	self._emitCraftCommitted = dependencies.EmitCraftCommitted
	self._policy = table.freeze(table.clone(policy))
	self._clock = dependencies.Clock or os.clock
	assert(typeof(self._clock) == "function", "InvalidClock")
	self._logger = dependencies.Logger
	assert(self._logger == nil or typeof(self._logger) == "function", "InvalidLogger")
	self._active = nil
	self._requestsByPlayer = {}
	self._requestCounts = {}
	self._operationsById = {}
	self._destroyed = false
	return self
end

function CraftingService:_log(eventName: string, reason: string?)
	if typeof(self._logger) == "function" then
		task.defer(function() pcall(self._logger, eventName, reason) end)
	end
end

function CraftingService:_getContext(player: Player): (any?, string?)
	local ok, context = pcall(self._getPlayerContext, player)
	if not ok or typeof(context) ~= "table" then return nil, "PlayerContextUnavailable" end
	if context.UserId ~= player.UserId or context.InMatch ~= true
		or typeof(context.MatchId) ~= "string"
		or typeof(context.MapId) ~= "string"
		or typeof(context.MapVersion) ~= "string" or context.MapVersion == ""
		or typeof(context.MapVersionBundle) ~= "table"
		or typeof(context.Phase) ~= "string"
		or typeof(context.Role) ~= "string" then
		return nil, "InvalidPlayerContext"
	end
	return context, nil
end

function CraftingService:Initialize(matchContext: any, recipeManifest: any)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if self._active ~= nil then return "Conflict", nil, "AlreadyInitialized" end
	if typeof(matchContext) ~= "table" or typeof(matchContext.MatchId) ~= "string"
		or #matchContext.MatchId < 1 or #matchContext.MatchId > MAX_ID_LENGTH then
		return "Rejected", nil, "InvalidMatchContext"
	end
	local headerValid, headerReason = validateProductionManifestHeader(matchContext, recipeManifest)
	if not headerValid then
		return if headerReason == "RecipeManifestIdentityMismatch" then "Rejected" else "Unavailable",
			nil, headerReason
	end
	local recipes, catalogReason = validateRecipeCatalog(recipeManifest)
	if recipes == nil then return "Rejected", nil, catalogReason end
	local mapModel, mapReason = self._mapLoader:GetLoadedMap(matchContext.MatchId)
	if mapModel == nil or not mapModel:IsA("Model") then
		return "Unavailable", nil, mapReason or "LoadedMapUnavailable"
	end
	self._active = {
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = matchContext.MapVersion,
		MapModel = mapModel,
		CatalogVersion = recipeManifest.CatalogVersion,
		SchemaVersion = recipeManifest.SchemaVersion,
		Recipes = recipes,
		RecipeCount = 0,
	}
	for _ in pairs(recipes) do self._active.RecipeCount += 1 end
	local readinessStatus, readinessSnapshot, readinessReason = self:GetReadiness(matchContext.MatchId)
	if readinessStatus ~= "Ready" then
		self._active = nil
		return "Unavailable", nil, readinessReason or "CraftingReadinessFailed"
	end
	return "Ready", readinessSnapshot, nil
end

function CraftingService:GetReadiness(matchId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	local active = self._active
	if active == nil then return "Unavailable", nil, "CraftingServiceNotInitialized" end
	if matchId ~= active.MatchId then return "Rejected", nil, "MatchContextMismatch" end
	if active.MapModel.Parent == nil then return "Unavailable", nil, "ActiveMapUnavailable" end
	return "Ready", table.freeze({
		MatchId = active.MatchId,
		MapId = active.MapId,
		MapVersion = active.MapVersion,
		CatalogVersion = active.CatalogVersion,
		RecipeCount = active.RecipeCount,
		CraftMode = "InstantAtomic",
	}), nil
end

function CraftingService:_resolveStation(context: any, recipe: any, stationRef: any): (any?, string?)
	if recipe.StationType == "None" then
		if stationRef ~= nil and stationRef ~= "" then return nil, "UnexpectedStationReference" end
		return { StationRef = "", StationId = "", StationType = "None", Part = nil, Radius = 0 }, nil
	end
	if typeof(stationRef) ~= "string" or #stationRef < 1 or #stationRef > MAX_ID_LENGTH then
		return nil, "InvalidStationReference"
	end
	local active = self._active
	if active == nil then return nil, "CraftingServiceNotInitialized" end
	local ok, part = pcall(
		self._resolveStation,
		context.MatchId,
		context.MapVersion,
		active.MapModel,
		stationRef,
		recipe
	)
	if not ok or part == nil or typeof(part) ~= "Instance" or not part:IsA("BasePart") then
		return nil, "CraftStationUnavailable"
	end
	if not part:IsDescendantOf(active.MapModel) or part.Anchored ~= true or part.CanQuery ~= true then
		return nil, "InvalidCraftStationPart"
	end
	if part:GetAttribute("AfterlifeCraftStationId") ~= stationRef
		or part:GetAttribute("AfterlifeCraftStationType") ~= recipe.StationType then
		return nil, "CraftStationMarkerMismatch"
	end
	local radius = part:GetAttribute("AfterlifeCraftInteractionRadius")
	if not isFiniteNumber(radius) or radius <= 0 then return nil, "CraftStationInteractionRadiusMissing" end
	return {
		StationRef = stationRef,
		StationId = stationRef,
		StationType = recipe.StationType,
		Part = part,
		Radius = radius,
	}, nil
end

function CraftingService:_authorize(
	player: Player,
	context: any,
	recipe: any,
	stationRef: any,
	consumeRateLimit: boolean
): (any?, string?)
	local active = self._active
	if active == nil or context.MatchId ~= active.MatchId
		or context.MapId ~= active.MapId or context.MapVersion ~= active.MapVersion then
		return nil, "MatchContextMismatch"
	end
	if not table.find(recipe.AllowedMaps, context.MapId) then return nil, "RecipeNotAllowedOnMap" end
	if not table.find(recipe.AllowedPhases, context.Phase) then return nil, "RecipeNotAllowedInPhase" end
	if not table.find(recipe.AllowedRoles, context.Role) then return nil, "RecipeNotAllowedForRole" end

	local policyOk, allowed, policyReason = pcall(self._canCraft, player, context, recipe)
	if not policyOk or allowed ~= true then
		return nil, if policyOk then tostring(policyReason or "CraftingNotAllowed") else "CraftPolicyError"
	end
	local movementOk, trusted, movementReason = pcall(self._movement.IsTrusted, self._movement, player)
	if not movementOk or trusted ~= true then
		return nil, if movementOk then tostring(movementReason or "MovementUntrusted") else "MovementValidatorError"
	end

	local character, root, humanoid = getCharacterParts(player)
	if character == nil or root == nil or humanoid == nil or humanoid.Health <= 0 then
		return nil, "CharacterUnavailable"
	end
	local station, stationReason = self:_resolveStation(context, recipe, stationRef)
	if station == nil then return nil, stationReason end
	if station.Part ~= nil then
		local distance = (root.Position - station.Part.Position).Magnitude
		if distance > station.Radius then return nil, "OutOfRange" end
		local direction = station.Part.Position - root.Position
		if direction.Magnitude > 0 then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { character }
			params.IgnoreWater = true
			local raycast = self._workspace:Raycast(root.Position, direction, params)
			if raycast == nil or raycast.Instance ~= station.Part then return nil, "LineOfSightBlocked" end
		end
	end

	if consumeRateLimit then
		local rateOk, rateAllowed, rateReason = pcall(self._consumeRateLimit, player, context, self._clock())
		if not rateOk or rateAllowed ~= true then
			return nil, if rateOk then tostring(rateReason or "RateLimited") else "RateLimitUnavailable"
		end
	end
	return station, nil
end

function CraftingService:_operationSnapshot(operation: any)
	return table.freeze({
		CraftOperationId = operation.CraftOperationId,
		ClientRequestId = operation.ClientRequestId,
		UserId = operation.UserId,
		MatchId = operation.MatchId,
		MapId = operation.MapId,
		MapVersion = operation.MapVersion,
		RecipeId = operation.RecipeId,
		RecipeVersion = operation.RecipeVersion,
		CatalogVersion = operation.CatalogVersion,
		OperationSchemaVersion = operation.OperationSchemaVersion,
		StationRef = operation.StationRef,
		StationType = operation.StationType,
		Inputs = safeCopy(operation.Inputs),
		Outputs = safeCopy(operation.Outputs),
		Status = operation.Status,
		InventoryStatus = operation.InventoryStatus,
		EventStatus = operation.EventStatus,
		Preview = safeCopy(operation.Preview),
		CraftResult = safeCopy(operation.CraftResult),
		CreatedAt = operation.CreatedAt,
		CompletedAt = operation.CompletedAt,
		Reason = operation.Reason,
	})
end

function CraftingService:_markFailure(operation: any, status: string, reason: string?): (string, any?, string?)
	operation.Status = status
	operation.InventoryStatus = status
	operation.Reason = reason
	return status, self:_operationSnapshot(operation), reason
end

function CraftingService:_emitCraftCommitted(operation: any): boolean
	if operation.EventStatus == "Emitted" then return true end
	local payload = table.freeze({
		EventId = operation.CraftOperationId,
		CraftOperationId = operation.CraftOperationId,
		MatchId = operation.MatchId,
		MapId = operation.MapId,
		MapVersion = operation.MapVersion,
		UserId = operation.UserId,
		RecipeId = operation.RecipeId,
		RecipeVersion = operation.RecipeVersion,
		CatalogVersion = operation.CatalogVersion,
		OperationSchemaVersion = operation.OperationSchemaVersion,
		StationRef = operation.StationRef,
		Inputs = safeCopy(operation.Inputs),
		Outputs = safeCopy(operation.Outputs),
		InventoryRevision = operation.InventoryRevision,
	})
	local ok, emitted, reason = pcall(self._emitCraftCommitted, payload)
	if ok and emitted == true then
		operation.EventStatus = "Emitted"
		return true
	end
	operation.EventStatus = "Pending"
	operation.Reason = if ok then tostring(reason or "CraftCommittedEventPending") else "CraftCommittedEventHandlerError"
	self:_log("CraftCommittedEventPending", operation.Reason)
	return false
end

function CraftingService:_completeInventoryCommit(operation: any, snapshot: any): (string, any?, string?)
	operation.InventoryStatus = "Succeeded"
	operation.InventoryRevision = if typeof(snapshot) == "table" then snapshot.Revision else nil
	operation.CompletedAt = self._clock()
	operation.CraftResult = table.freeze({
		CraftOperationId = operation.CraftOperationId,
		RecipeId = operation.RecipeId,
		RecipeVersion = operation.RecipeVersion,
		Inputs = safeCopy(operation.Inputs),
		Outputs = safeCopy(operation.Outputs),
		StationRef = operation.StationRef,
		InventoryRevision = operation.InventoryRevision,
	})
	if self:_emitCraftCommitted(operation) then
		operation.Status = "Succeeded"
		operation.Reason = nil
		return "Succeeded", self:_operationSnapshot(operation), nil
	end
	operation.Status = "Pending"
	return "Pending", self:_operationSnapshot(operation), operation.Reason
end

function CraftingService:_applyInventory(operation: any, player: Player): (string, any?, string?)
	for attempt = 0, self._policy.MaxRevisionRetries do
		local snapshotCallOk, inventoryStatus, inventorySnapshot, inventoryReason = pcall(
			self._inventory.GetInventorySnapshot,
			self._inventory,
			player
		)
		if not snapshotCallOk or inventoryStatus ~= "Succeeded"
			or typeof(inventorySnapshot) ~= "table" or not isInteger(inventorySnapshot.Revision) then
			operation.Status = "Pending"
			operation.InventoryStatus = "Unavailable"
			operation.Reason = if snapshotCallOk then tostring(inventoryReason or "InventorySnapshotUnavailable")
				else "InventorySnapshotCallFailed"
			return "Pending", self:_operationSnapshot(operation), operation.Reason
		end

		local applyCallOk, status, updatedSnapshot, resultOrReason = pcall(
			self._inventory.ApplyInventoryTransaction,
			self._inventory,
			player,
			operation.CraftOperationId,
			inventorySnapshot.Revision,
			operation.Inputs,
			operation.Outputs,
			"CraftingService",
			{
				RecipeId = operation.RecipeId,
				RecipeVersion = operation.RecipeVersion,
				CatalogVersion = operation.CatalogVersion,
				StationRef = operation.StationRef,
				OperationSchemaVersion = operation.OperationSchemaVersion,
			}
		)
		if not applyCallOk then
			operation.Status = "Pending"
			operation.InventoryStatus = "Unavailable"
			operation.Reason = "InventoryTransactionCallFailed"
			return "Pending", self:_operationSnapshot(operation), operation.Reason
		end
		operation.InventoryStatus = status
		if status == "Succeeded" or status == "AlreadyApplied" then
			return self:_completeInventoryCommit(operation, updatedSnapshot)
		end
		if status == "Conflict" and resultOrReason == "InventoryRevisionConflict" then
			if attempt < self._policy.MaxRevisionRetries then continue end
			operation.Status = "Pending"
			operation.Reason = "InventoryRevisionRetryBudgetExhausted"
			return "Pending", self:_operationSnapshot(operation), operation.Reason
		end
		if status == "Rejected" then
			local reason = if typeof(resultOrReason) == "table"
				then tostring(resultOrReason.Reason or "InventoryTransactionRejected")
				else tostring(resultOrReason or "InventoryTransactionRejected")
			return self:_markFailure(operation, "Rejected", reason)
		end
		if status == "Conflict" then
			return self:_markFailure(operation, "Conflict", tostring(resultOrReason or "InventoryConflict"))
		end
		operation.Status = "Pending"
		operation.Reason = tostring(resultOrReason or status or "InventoryOutcomeUnknown")
		return "Pending", self:_operationSnapshot(operation), operation.Reason
	end
	operation.Status = "Pending"
	operation.Reason = "InventoryRevisionRetryBudgetExhausted"
	return "Pending", self:_operationSnapshot(operation), operation.Reason
end

function CraftingService:_deliverPendingEvent(operation: any): (string, any?, string?)
	if operation.InventoryStatus == "Succeeded" and operation.EventStatus ~= "Emitted" then
		if self:_emitCraftCommitted(operation) then
			operation.Status = "Succeeded"
			operation.Reason = nil
			return "Succeeded", self:_operationSnapshot(operation), nil
		end
	end
	return "Pending", self:_operationSnapshot(operation), operation.Reason or "CraftPending"
end

function CraftingService:_reconcile(operation: any): (string, any?, string?)
	local nonReconcileStatus = CraftingService.GetNonReconcileStatus(operation.Status)
	if nonReconcileStatus ~= nil then
		return nonReconcileStatus, self:_operationSnapshot(operation), operation.Reason
	end
	if operation.InventoryStatus == "Succeeded" then
		return self:_deliverPendingEvent(operation)
	end
	local player = self._players:GetPlayerByUserId(operation.UserId)
	if player == nil then return "Pending", self:_operationSnapshot(operation), "PlayerUnavailableForInventoryReconciliation" end

	local statusCallOk, status, snapshot, resultOrReason = pcall(
		self._inventory.GetTransactionStatus,
		self._inventory,
		player,
		operation.CraftOperationId
	)
	if not statusCallOk then
		operation.Status = "Pending"
		operation.Reason = "InventoryStatusCallFailed"
		return "Pending", self:_operationSnapshot(operation), operation.Reason
	end
	if status == "Succeeded" or status == "AlreadyApplied" then
		return self:_completeInventoryCommit(operation, snapshot)
	end
	if status == "Rejected" and resultOrReason == "NotFound" then
		return self:_applyInventory(operation, player)
	end
	if status == "Rejected" then
		return self:_markFailure(
			operation,
			"Rejected",
			if typeof(resultOrReason) == "table"
				then tostring(resultOrReason.Reason or "InventoryTransactionRejected")
				else tostring(resultOrReason or "InventoryTransactionRejected")
		)
	end
	if status == "Conflict" then
		return self:_markFailure(operation, "Conflict", tostring(resultOrReason or "InventoryConflict"))
	end
	operation.Status = "Pending"
	operation.Reason = tostring(resultOrReason or status or "InventoryOutcomeUnknown")
	return "Pending", self:_operationSnapshot(operation), operation.Reason
end

function CraftingService:BeginCraft(player: any, recipeId: string, stationRef: any, clientRequestId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return "Rejected", nil, "InvalidPlayer"
	end
	if typeof(recipeId) ~= "string" or #recipeId < 1 or #recipeId > MAX_ID_LENGTH
		or typeof(clientRequestId) ~= "string" or #clientRequestId < 1
		or #clientRequestId > self._policy.MaxClientRequestIdLength then
		return "Rejected", nil, "InvalidCraftRequest"
	end
	local context, contextReason = self:_getContext(player)
	if context == nil then return "Rejected", nil, contextReason end
	local active = self._active
	if active == nil then return "Unavailable", nil, "CraftingServiceNotInitialized" end
	if context.MatchId ~= active.MatchId or context.MapId ~= active.MapId
		or context.MapVersion ~= active.MapVersion then
		return "Rejected", nil, "MatchContextMismatch"
	end
	local recipe = active.Recipes[recipeId]
	if recipe == nil then return "Rejected", nil, "RecipeNotFound" end
	local normalizedStationRef = if stationRef == nil then "" else stationRef
	if typeof(normalizedStationRef) ~= "string" then return "Rejected", nil, "InvalidStationReference" end
	local fingerprint = table.concat({
		context.MatchId,
		context.MapId,
		tostring(context.MapVersion),
		recipe.RecipeId,
		recipe.RecipeVersion,
		recipe.CatalogVersion,
		normalizedStationRef,
	}, "|")
	local requests = self._requestsByPlayer[player.UserId]
	local previousRequest = if requests ~= nil then requests[clientRequestId] else nil
	if previousRequest ~= nil then
		if previousRequest.Fingerprint ~= fingerprint then return "Conflict", nil, "ClientRequestPayloadConflict" end
		local existing = self._operationsById[previousRequest.CraftOperationId]
		if existing == nil then return "Unavailable", nil, "CraftOperationRecordMissing" end
		if existing.Status == "Ready" then return "AlreadyReady", self:_operationSnapshot(existing), nil end
		if existing.Status == "Pending" or existing.Status == "Committing" then
			local status, snapshot, reason = self:_reconcile(existing)
			return status, snapshot, reason
		end
		if existing.Status == "Succeeded" then return "AlreadyReady", self:_operationSnapshot(existing), nil end
		return "Conflict", self:_operationSnapshot(existing), existing.Reason or "CraftRequestNotReusable"
	end

	local count = self._requestCounts[player.UserId] or 0
	if count >= self._policy.MaxOperationsPerPlayer then
		return "Unavailable", nil, "CraftOperationLedgerFull"
	end
	local station, stationReason = self:_authorize(player, context, recipe, normalizedStationRef, true)
	if station == nil then return "Rejected", nil, stationReason end

	local preview = nil
	for attempt = 0, self._policy.MaxRevisionRetries do
		local snapshotCallOk, status, snapshot, reason = pcall(
			self._inventory.GetInventorySnapshot,
			self._inventory,
			player
		)
		if not snapshotCallOk or status ~= "Succeeded" or typeof(snapshot) ~= "table"
			or not isInteger(snapshot.Revision) then
			return "Unavailable", nil, if snapshotCallOk then tostring(reason or "InventorySnapshotUnavailable")
				else "InventorySnapshotCallFailed"
		end
		local previewCallOk, previewStatus, previewResult, previewReason = pcall(
			self._inventory.PreviewInventoryTransaction,
			self._inventory,
			player,
			snapshot.Revision,
			recipe.Inputs,
			recipe.Outputs
		)
		if not previewCallOk then return "Unavailable", nil, "InventoryPreviewCallFailed" end
		if previewStatus == "Succeeded" then
			preview = previewResult
			break
		end
		if previewStatus == "Conflict" and previewReason == "InventoryRevisionConflict"
			and attempt < self._policy.MaxRevisionRetries then
			continue
		end
		if previewStatus == "Conflict" then return "Conflict", nil, tostring(previewReason or "InventoryPreviewConflict") end
		if previewStatus == "Rejected" then return "Rejected", nil, tostring(previewReason or "InventoryPreviewRejected") end
		return "Unavailable", nil, tostring(previewReason or "InventoryPreviewUnavailable")
	end
	if preview == nil then return "Conflict", nil, "InventoryPreviewRetryBudgetExhausted" end

	-- An injected authorization callback may yield. Recheck the request key and
	-- operation capacity immediately before writing the new operation so two
	-- concurrent retries cannot create separate CraftOperationIds.
	local latestRequests = self._requestsByPlayer[player.UserId]
	local racedRequest = if latestRequests ~= nil then latestRequests[clientRequestId] else nil
	if racedRequest ~= nil then
		if racedRequest.Fingerprint ~= fingerprint then
			return "Conflict", nil, "ClientRequestPayloadConflict"
		end
		local racedOperation = self._operationsById[racedRequest.CraftOperationId]
		if racedOperation == nil then return "Unavailable", nil, "CraftOperationRecordMissing" end
		local racedStatus = CraftingService.GetNonReconcileStatus(racedOperation.Status)
		if racedStatus == "Ready" then
			return "AlreadyReady", self:_operationSnapshot(racedOperation), nil
		end
		if racedStatus == "AlreadyApplied" then
			return "AlreadyReady", self:_operationSnapshot(racedOperation), nil
		end
		if racedStatus ~= nil then
			return "Conflict", self:_operationSnapshot(racedOperation), racedOperation.Reason or "CraftRequestNotReusable"
		end
		return self:_reconcile(racedOperation)
	end
	local latestCount = self._requestCounts[player.UserId] or 0
	if latestCount >= self._policy.MaxOperationsPerPlayer then
		return "Unavailable", nil, "CraftOperationLedgerFull"
	end

	local guidOk, guid = pcall(self._http.GenerateGUID, self._http, false)
	if not guidOk or typeof(guid) ~= "string" or #guid == 0 then
		return "Unavailable", nil, "CraftOperationIdUnavailable"
	end
	local operationId = "craft:" .. guid
	local operation = {
		CraftOperationId = operationId,
		ClientRequestId = clientRequestId,
		UserId = player.UserId,
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		RecipeId = recipe.RecipeId,
		RecipeVersion = recipe.RecipeVersion,
		CatalogVersion = recipe.CatalogVersion,
		OperationSchemaVersion = recipe.OperationSchemaVersion,
		StationRef = station.StationRef,
		StationType = station.StationType,
		Inputs = safeCopy(recipe.Inputs),
		Outputs = safeCopy(recipe.Outputs),
		Preview = safeCopy(preview),
		Status = "Ready",
		InventoryStatus = "NotStarted",
		EventStatus = "NotEmitted",
		CraftResult = nil,
		CreatedAt = self._clock(),
		CompletedAt = nil,
		Reason = nil,
	}
	self._operationsById[operationId] = operation
	if requests == nil then
		requests = {}
		self._requestsByPlayer[player.UserId] = requests
	end
	requests[clientRequestId] = {
		Fingerprint = fingerprint,
		CraftOperationId = operationId,
	}
	self._requestCounts[player.UserId] = count + 1
	return "Ready", self:_operationSnapshot(operation), nil
end

function CraftingService:CommitCraft(player: any, craftOperationId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return "Rejected", nil, "InvalidPlayer"
	end
	local operation = self._operationsById[craftOperationId]
	if operation == nil then return "Rejected", nil, "CraftOperationNotFound" end
	if operation.UserId ~= player.UserId then return "Rejected", nil, "CraftOperationOwnerMismatch" end
	if operation.Status == "Succeeded" then return "AlreadyApplied", self:_operationSnapshot(operation), nil end
	if operation.Status == "Cancelled" then return "Rejected", self:_operationSnapshot(operation), "CraftCancelled" end
	if operation.Status == "Rejected" or operation.Status == "Conflict" then
		return operation.Status, self:_operationSnapshot(operation), operation.Reason
	end
	if operation.Status == "Pending" or operation.Status == "Committing"
		or operation.InventoryStatus == "Succeeded" then
		return self:_reconcile(operation)
	end
	if operation.Status ~= "Ready" then return "Conflict", self:_operationSnapshot(operation), "CraftNotReady" end

	local context, contextReason = self:_getContext(player)
	if context == nil then return "Rejected", nil, contextReason end
	local active = self._active
	local recipe = if active ~= nil then active.Recipes[operation.RecipeId] else nil
	if recipe == nil or context.MatchId ~= operation.MatchId
		or context.MapId ~= operation.MapId or context.MapVersion ~= operation.MapVersion
		or recipe.RecipeVersion ~= operation.RecipeVersion
		or recipe.CatalogVersion ~= operation.CatalogVersion then
		return self:_markFailure(operation, "Rejected", "CraftContextOrRecipeChanged")
	end
	local station, stationReason = self:_authorize(player, context, recipe, operation.StationRef, false)
	if station == nil then return self:_markFailure(operation, "Rejected", stationReason) end
	-- A cancellation may have won while an injected authorization policy yielded.
	if operation.Status ~= "Ready" then
		if operation.Status == "Cancelled" then return "Rejected", self:_operationSnapshot(operation), "CraftCancelled" end
		return "Pending", self:_operationSnapshot(operation), "CraftStateChangedDuringAuthorization"
	end
	operation.Status = "Committing"
	return self:_applyInventory(operation, player)
end

function CraftingService:GetCraftStatus(matchId: string, userId: number, craftOperationId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(matchId) ~= "string" or not isInteger(userId) or userId <= 0
		or typeof(craftOperationId) ~= "string" then
		return "Rejected", nil, "InvalidCraftStatusQuery"
	end
	local operation = self._operationsById[craftOperationId]
	if operation == nil then return "Rejected", nil, "CraftOperationNotFound" end
	if operation.MatchId ~= matchId or operation.UserId ~= userId then
		return "Rejected", nil, "CraftOperationIdentityMismatch"
	end
	return self:_reconcile(operation)
end

function CraftingService:CancelCraft(player: any, craftOperationId: string, reason: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return "Rejected", nil, "InvalidPlayer"
	end
	if typeof(reason) ~= "string" or #reason < 1 or #reason > MAX_ID_LENGTH then
		return "Rejected", nil, "InvalidCancellationReason"
	end
	local operation = self._operationsById[craftOperationId]
	if operation == nil then return "Rejected", nil, "CraftOperationNotFound" end
	if operation.UserId ~= player.UserId then return "Rejected", nil, "CraftOperationOwnerMismatch" end
	if operation.Status == "Cancelled" then return "AlreadyCancelled", self:_operationSnapshot(operation), nil end
	if operation.Status == "Succeeded" or operation.InventoryStatus == "Succeeded" then
		return "Conflict", self:_operationSnapshot(operation), "CraftAlreadyCommitted"
	end
	if operation.Status == "Pending" or operation.Status == "Committing" then
		return "Pending", self:_operationSnapshot(operation), "CraftOutcomeMustBeReconciled"
	end
	if operation.Status ~= "Ready" then
		return "Rejected", self:_operationSnapshot(operation), operation.Reason or "CraftNotCancellable"
	end
	operation.Status = "Cancelled"
	operation.Reason = reason
	return "Cancelled", self:_operationSnapshot(operation), nil
end

function CraftingService:GetReadinessSnapshot(matchId: string)
	return self:GetReadiness(matchId)
end

function CraftingService:DestroyMatch(matchId: string, reason: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(matchId) ~= "string" or typeof(reason) ~= "string" or #reason < 1 or #reason > MAX_ID_LENGTH then
		return "Rejected", nil, "InvalidDestroyRequest"
	end
	if self._active == nil then return "Succeeded", { Destroyed = false }, nil end
	if self._active.MatchId ~= matchId then return "Rejected", nil, "MatchContextMismatch" end
	local pending = 0
	local cancelled = 0
	local completed = 0
	for _, operation in pairs(self._operationsById) do
		if operation.MatchId == matchId then
			if operation.Status == "Pending" or operation.Status == "Committing"
				or operation.InventoryStatus == "Succeeded" and operation.EventStatus ~= "Emitted" then
				pending += 1
			elseif operation.Status == "Ready" then
				operation.Status = "Cancelled"
				operation.Reason = reason
				cancelled += 1
			elseif operation.Status == "Succeeded" then
				completed += 1
			end
		end
	end
	if pending > 0 then
		return "Pending", table.freeze({ PendingCrafts = pending }), "CraftReconciliationRequired"
	end
	local summary = table.freeze({
		MatchId = matchId,
		RecipeCount = self._active.RecipeCount,
		CompletedCrafts = completed,
		CancelledPreviews = cancelled,
		Reason = reason,
	})
	self._active = nil
	table.clear(self._requestsByPlayer)
	table.clear(self._requestCounts)
	table.clear(self._operationsById)
	return "Succeeded", summary, nil
end

function CraftingService:Destroy()
	if self._destroyed then return true, nil end
	if self._active ~= nil then
		local status, _, reason = self:DestroyMatch(self._active.MatchId, "ServiceDestroy")
		if status ~= "Succeeded" then return false, reason or status end
	end
	self._destroyed = true
	return true, nil
end

return CraftingService
