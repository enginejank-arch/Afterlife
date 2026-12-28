--!strict
-- AFTERLIFE | ResourceService
-- Server-owned, match-local resource node claims and idempotent inventory grants.
--
-- No yield, item yield, respawn interval, map coordinate or interaction tuning is
-- invented here. A compiled/approved ResourceManifest supplies those values.
-- The map-specific NodeResolver binds that manifest to live BaseParts in the
-- active server-owned Workspace map, not to the server-only template folder.

local ResourceService = {}
ResourceService.__index = ResourceService

local MAX_ID_LENGTH = 64
local MAX_OUTPUT_LINES = 8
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
		if not isInteger(key) or key < 1 or key > 128 then
			return nil, "InvalidStringArray"
		end
		count += 1
	end
	if count == 0 or count > 128 or #values ~= count then
		return nil, "InvalidStringArray"
	end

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

local function normalizeOutputs(outputs: any): ({any}?, string?)
	if typeof(outputs) ~= "table" then return nil, "InvalidResourceOutputs" end
	local count = 0
	for key in pairs(outputs) do
		if not isInteger(key) or key < 1 or key > MAX_OUTPUT_LINES then
			return nil, "InvalidResourceOutputs"
		end
		count += 1
	end
	if count == 0 or count > MAX_OUTPUT_LINES or #outputs ~= count then
		return nil, "InvalidResourceOutputs"
	end

	local aggregate: {[string]: number} = {}
	for _, line in ipairs(outputs) do
		if typeof(line) ~= "table" then return nil, "InvalidResourceOutputLine" end
		local itemId = line.ItemId
		local quantity = line.Quantity
		if typeof(itemId) ~= "string" or #itemId < 1 or #itemId > MAX_ID_LENGTH
			or not isInteger(quantity) or quantity <= 0 or quantity > MAX_TRANSACTION_QUANTITY then
			return nil, "InvalidResourceOutputLine"
		end
		aggregate[itemId] = (aggregate[itemId] or 0) + quantity
		if aggregate[itemId] > MAX_TRANSACTION_QUANTITY then
			return nil, "ResourceOutputQuantityTooLarge"
		end
	end

	local normalized = {}
	for itemId, quantity in pairs(aggregate) do
		table.insert(normalized, { ItemId = itemId, Quantity = quantity })
	end
	table.sort(normalized, function(a, b) return a.ItemId < b.ItemId end)
	return normalized, nil
end

local function validateNodeDefinition(definition: any, regions: {[string]: boolean}): (any?, string?)
	if typeof(definition) ~= "table" then return nil, "InvalidResourceNodeDefinition" end
	local nodeInstanceId = definition.NodeInstanceId
	local nodeId = definition.NodeId
	local regionId = definition.RegionId
	local radius = definition.InteractionRadius

	if typeof(nodeInstanceId) ~= "string" or #nodeInstanceId < 1 or #nodeInstanceId > MAX_ID_LENGTH
		or typeof(nodeId) ~= "string" or #nodeId < 1 or #nodeId > MAX_ID_LENGTH then
		return nil, "InvalidResourceNodeIdentity"
	end
	if typeof(regionId) ~= "string" or regions[regionId] ~= true then
		return nil, "InvalidResourceNodeRegion"
	end
	if not isFiniteNumber(radius) or radius <= 0 then
		return nil, "InvalidResourceInteractionRadius"
	end
	local phases, phaseReason = validateStringArray(definition.AllowedPhases, VALID_PHASES)
	if phases == nil then return nil, phaseReason or "InvalidResourcePhases" end
	local outputs, outputReason = normalizeOutputs(definition.Outputs)
	if outputs == nil then return nil, outputReason or "InvalidResourceOutputs" end

	local requiredToolId = definition.RequiredToolId
	if requiredToolId ~= nil and (typeof(requiredToolId) ~= "string"
		or #requiredToolId < 1 or #requiredToolId > MAX_ID_LENGTH) then
		return nil, "InvalidRequiredToolId"
	end

	return {
		NodeInstanceId = nodeInstanceId,
		NodeId = nodeId,
		RegionId = regionId,
		InteractionRadius = radius,
		AllowedPhases = table.freeze(phases),
		Outputs = table.freeze(outputs),
		RequiredToolId = requiredToolId,
	}, nil
end

local function validateNodeDefinitions(definitions: any, regionIds: any): (any?, string?)
	local regionsArray, regionReason = validateStringArray(regionIds)
	if regionsArray == nil then return nil, regionReason end
	local regions = {}
	for _, regionId in ipairs(regionsArray) do regions[regionId] = true end
	if typeof(definitions) ~= "table" then return nil, "ResourceNodesRequired" end
	local count = 0
	for key in pairs(definitions) do
		if not isInteger(key) or key < 1 or key > 512 then
			return nil, "InvalidResourceNodes"
		end
		count += 1
	end
	if count == 0 or count > 512 or #definitions ~= count then
		return nil, "InvalidResourceNodes"
	end
	local nodes = {}
	local seen = {}
	for _, rawDefinition in ipairs(definitions) do
		local definition, definitionReason = validateNodeDefinition(rawDefinition, regions)
		if definition == nil then return nil, definitionReason end
		if seen[definition.NodeInstanceId] then return nil, "DuplicateResourceNodeInstanceId" end
		seen[definition.NodeInstanceId] = true
		table.insert(nodes, definition)
	end
	table.sort(nodes, function(a, b) return a.NodeInstanceId < b.NodeInstanceId end)
	return {
		Regions = regions,
		RegionIds = regionsArray,
		Nodes = nodes,
	}, nil
end

local function validateProductionManifestHeader(matchContext: any, mapManifest: any): (boolean, string?)
	if typeof(matchContext) ~= "table" or typeof(mapManifest) ~= "table" then
		return false, "MatchContextAndManifestRequired"
	end
	if typeof(matchContext.MapId) ~= "string" or typeof(matchContext.MapVersion) ~= "number"
		or matchContext.MapVersion % 1 ~= 0 or matchContext.MapVersion < 1
		or mapManifest.MapId ~= matchContext.MapId
		or mapManifest.MapVersion ~= matchContext.MapVersion then
		return false, "ManifestIdentityMismatch"
	end
	if mapManifest.ManifestStatus ~= "Approved"
		or mapManifest.RuntimeReady ~= true
		or mapManifest.NumericTuningApproved ~= true
		or mapManifest.Purpose ~= "Production"
		or typeof(mapManifest.VersionBundle) ~= "table" then
		return false, "ResourceManifestNotProductionReady"
	end
	return true, nil
end

local function parseGeneration(part: BasePart): number?
	local generation = part:GetAttribute("AfterlifeCollectionGeneration")
	if not isInteger(generation) or generation < 1 then return nil end
	return generation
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

function ResourceService.ValidateNodeDefinition(definition: any, regionIds: any): (any?, string?)
	local regionsArray, regionReason = validateStringArray(regionIds)
	if regionsArray == nil then return nil, regionReason end
	local regions = {}
	for _, regionId in ipairs(regionsArray) do regions[regionId] = true end
	return validateNodeDefinition(definition, regions)
end

function ResourceService.NormalizeOutputs(outputs: any): ({any}?, string?)
	return normalizeOutputs(outputs)
end

function ResourceService.ValidateNodeDefinitions(definitions: any, regionIds: any): (any?, string?)
	return validateNodeDefinitions(definitions, regionIds)
end

function ResourceService.ValidateProductionManifestHeader(matchContext: any, mapManifest: any): (boolean, string?)
	return validateProductionManifestHeader(matchContext, mapManifest)
end

function ResourceService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.Workspace ~= nil, "WorkspaceRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	assert(dependencies.MapLoader ~= nil, "MapLoaderRequired")
	assert(dependencies.InventoryService ~= nil, "InventoryServiceRequired")
	assert(dependencies.MovementValidator ~= nil, "MovementValidatorRequired")
	assert(typeof(dependencies.GetPlayerContext) == "function", "GetPlayerContextRequired")
	assert(typeof(dependencies.CanCollect) == "function", "CanCollectPolicyRequired")
	assert(typeof(dependencies.ConsumeRateLimit) == "function", "ConsumeRateLimitRequired")
	assert(typeof(dependencies.ResolveNodePart) == "function", "ResolveNodePartRequired")
	assert(typeof(dependencies.EmitResourceCollected) == "function", "EmitResourceCollectedRequired")
	assert(typeof(dependencies.MapLoader.GetLoadedMap) == "function", "MapLoaderInterfaceRequired")
	assert(typeof(dependencies.InventoryService.GetInventorySnapshot) == "function", "InventorySnapshotInterfaceRequired")
	assert(typeof(dependencies.InventoryService.ApplyInventoryTransaction) == "function", "InventoryTransactionInterfaceRequired")
	assert(typeof(dependencies.InventoryService.GetTransactionStatus) == "function", "InventoryStatusInterfaceRequired")
	assert(typeof(dependencies.MovementValidator.IsTrusted) == "function", "MovementTrustInterfaceRequired")
	assert(typeof(dependencies.Players.GetPlayerByUserId) == "function", "PlayerLookupInterfaceRequired")
	assert(typeof(dependencies.Workspace.Raycast) == "function", "WorldRaycastInterfaceRequired")

	local policy = dependencies.Policy
	assert(typeof(policy) == "table", "ResourcePolicyRequired")
	assert(isInteger(policy.MaxClientRequestIdLength)
		and policy.MaxClientRequestIdLength >= 1 and policy.MaxClientRequestIdLength <= 128,
		"InvalidMaxClientRequestIdLength")
	assert(isInteger(policy.MaxRequestsPerPlayer) and policy.MaxRequestsPerPlayer >= 1,
		"InvalidMaxRequestsPerPlayer")
	assert(isInteger(policy.MaxRevisionRetries) and policy.MaxRevisionRetries >= 0,
		"InvalidMaxRevisionRetries")

	local self = setmetatable({}, ResourceService)
	self._players = dependencies.Players
	self._workspace = dependencies.Workspace
	self._http = dependencies.HttpService
	self._mapLoader = dependencies.MapLoader
	self._inventory = dependencies.InventoryService
	self._movement = dependencies.MovementValidator
	self._getPlayerContext = dependencies.GetPlayerContext
	self._canCollect = dependencies.CanCollect
	self._consumeRateLimit = dependencies.ConsumeRateLimit
	self._resolveNodePart = dependencies.ResolveNodePart
	self._emitResourceCollected = dependencies.EmitResourceCollected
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

function ResourceService:_log(eventName: string, reason: string?)
	if typeof(self._logger) == "function" then
		task.defer(function()
			pcall(self._logger, eventName, reason)
		end)
	end
end

function ResourceService:_getContext(player: Player): (any?, string?)
	local ok, context = pcall(self._getPlayerContext, player)
	if not ok or typeof(context) ~= "table" then return nil, "PlayerContextUnavailable" end
	if context.UserId ~= player.UserId or context.InMatch ~= true
		or typeof(context.MatchId) ~= "string"
		or typeof(context.MapId) ~= "string"
		or not isInteger(context.MapVersion)
		or typeof(context.Phase) ~= "string"
		or typeof(context.Role) ~= "string" then
		return nil, "InvalidPlayerContext"
	end
	return context, nil
end

function ResourceService:_matchNode(context: any, nodeInstanceId: string): (any?, string?)
	local active = self._active
	if active == nil then return nil, "ResourceServiceNotInitialized" end
	if context.MatchId ~= active.MatchId or context.MapId ~= active.MapId
		or context.MapVersion ~= active.MapVersion then
		return nil, "MatchContextMismatch"
	end
	local node = active.Nodes[nodeInstanceId]
	if node == nil then return nil, "ResourceNodeNotFound" end
	return node, nil
end

function ResourceService:_validateNodePart(node: any): (boolean, string?)
	local part = node.Part
	local active = self._active
	if active == nil or part == nil or not part:IsA("BasePart")
		or not part:IsDescendantOf(active.MapModel) then
		return false, "ResourceNodeUnavailable"
	end
	if part.Anchored ~= true or part.CanQuery ~= true then
		return false, "ResourceNodeMustBeAnchoredAndQueryable"
	end
	if part:GetAttribute("AfterlifeNodeInstanceId") ~= node.Definition.NodeInstanceId
		or part:GetAttribute("AfterlifeResourceNodeId") ~= node.Definition.NodeId
		or part:GetAttribute("AfterlifeResourceRegionId") ~= node.Definition.RegionId then
		return false, "ResourceNodeMarkerMismatch"
	end
	if parseGeneration(part) ~= node.Generation then
		return false, "ResourceNodeGenerationMismatch"
	end
	return true, nil
end

function ResourceService:Initialize(matchContext: any, mapManifest: any)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if self._active ~= nil then return "Conflict", nil, "AlreadyInitialized" end
	if typeof(matchContext) ~= "table" or typeof(mapManifest) ~= "table" then
		return "Rejected", nil, "MatchContextAndManifestRequired"
	end
	if typeof(matchContext.MatchId) ~= "string" or #matchContext.MatchId < 1
		or #matchContext.MatchId > MAX_ID_LENGTH
		or typeof(matchContext.MapId) ~= "string" or #matchContext.MapId < 1
		or #matchContext.MapId > MAX_ID_LENGTH
		or not isInteger(matchContext.MapVersion) or matchContext.MapVersion < 1 then
		return "Rejected", nil, "InvalidMatchContext"
	end
	local headerValid, headerReason = validateProductionManifestHeader(matchContext, mapManifest)
	if not headerValid then
		local status = if headerReason == "ManifestIdentityMismatch" then "Rejected" else "Unavailable"
		return status, nil, headerReason
	end
	local validatedManifest, manifestReason = validateNodeDefinitions(
		mapManifest.ResourceNodes,
		mapManifest.ResourceRegions
	)
	if validatedManifest == nil then
		return "Rejected", nil, manifestReason or "InvalidResourceManifest"
	end
	local regionLookup = validatedManifest.Regions
	local definitions = validatedManifest.Nodes
	local nodeCount = #definitions

	local mapModel, mapReason = self._mapLoader:GetLoadedMap(matchContext.MatchId)
	if mapModel == nil or not mapModel:IsA("Model") then
		return "Unavailable", nil, mapReason or "LoadedMapUnavailable"
	end

	local nodes = {}
	for _, definition in ipairs(definitions) do
		local resolveOk, part = pcall(
			self._resolveNodePart,
			matchContext.MatchId,
			matchContext.MapVersion,
			mapModel,
			definition
		)
		if not resolveOk or part == nil or typeof(part) ~= "Instance" or not part:IsA("BasePart") then
			return "Unavailable", nil, "ResourceNodeResolutionFailed:" .. definition.NodeInstanceId
		end
		if not part:IsDescendantOf(mapModel) or part.Anchored ~= true or part.CanQuery ~= true then
			return "Rejected", nil, "InvalidResourceNodePart:" .. definition.NodeInstanceId
		end
		if part:GetAttribute("AfterlifeNodeInstanceId") ~= definition.NodeInstanceId
			or part:GetAttribute("AfterlifeResourceNodeId") ~= definition.NodeId
			or part:GetAttribute("AfterlifeResourceRegionId") ~= definition.RegionId then
			return "Rejected", nil, "ResourceNodeMarkerMismatch:" .. definition.NodeInstanceId
		end
		local generation = parseGeneration(part)
		if generation == nil then
			return "Rejected", nil, "ResourceNodeGenerationMissing:" .. definition.NodeInstanceId
		end

		nodes[definition.NodeInstanceId] = {
			Definition = definition,
			Part = part,
			Generation = generation,
			State = "Available",
			ClaimOperationId = nil,
			LastOperationId = nil,
		}
	end

	self._active = {
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = matchContext.MapVersion,
		MapModel = mapModel,
		Regions = table.freeze(regionLookup),
		Nodes = nodes,
		NodeCount = nodeCount,
	}
	local readinessStatus, readinessSnapshot, readinessReason = self:GetReadiness(matchContext.MatchId)
	if readinessStatus ~= "Ready" then
		self._active = nil
		return "Unavailable", nil, readinessReason or "ResourceReadinessFailed"
	end
	return "Ready", readinessSnapshot, nil
end

function ResourceService:_snapshotNode(node: any)
	return table.freeze({
		NodeInstanceId = node.Definition.NodeInstanceId,
		NodeId = node.Definition.NodeId,
		RegionId = node.Definition.RegionId,
		MatchId = self._active.MatchId,
		MapId = self._active.MapId,
		MapVersion = self._active.MapVersion,
		CollectionGeneration = node.Generation,
		State = node.State,
		ClaimOperationId = node.ClaimOperationId,
		LastOperationId = node.LastOperationId,
		Outputs = safeCopy(node.Definition.Outputs),
	})
end

function ResourceService:GetNodeSnapshot(matchId: string, mapVersion: number, nodeInstanceId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	local active = self._active
	if active == nil then return "Unavailable", nil, "ResourceServiceNotInitialized" end
	if matchId ~= active.MatchId or mapVersion ~= active.MapVersion then
		return "Rejected", nil, "MatchContextMismatch"
	end
	if typeof(nodeInstanceId) ~= "string" then return "Rejected", nil, "InvalidNodeInstanceId" end
	local node = active.Nodes[nodeInstanceId]
	if node == nil then return "Rejected", nil, "ResourceNodeNotFound" end
	local valid, reason = self:_validateNodePart(node)
	if not valid then return "Unavailable", self:_snapshotNode(node), reason end
	return "Succeeded", self:_snapshotNode(node), nil
end

function ResourceService:GetRegionSnapshot(matchId: string, mapVersion: number, regionId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	local active = self._active
	if active == nil then return "Unavailable", nil, "ResourceServiceNotInitialized" end
	if matchId ~= active.MatchId or mapVersion ~= active.MapVersion then
		return "Rejected", nil, "MatchContextMismatch"
	end
	if typeof(regionId) ~= "string" or active.Regions[regionId] ~= true then
		return "Rejected", nil, "ResourceRegionNotFound"
	end
	local counts = { Available = 0, Claimed = 0, Depleted = 0 }
	local snapshots = {}
	for nodeId, node in pairs(active.Nodes) do
		if node.Definition.RegionId == regionId then
			counts[node.State] += 1
			table.insert(snapshots, self:_snapshotNode(node))
		end
	end
	table.sort(snapshots, function(a, b) return a.NodeInstanceId < b.NodeInstanceId end)
	return "Succeeded", table.freeze({
		MatchId = active.MatchId,
		MapId = active.MapId,
		MapVersion = active.MapVersion,
		RegionId = regionId,
		Counts = table.freeze(counts),
		Nodes = table.freeze(snapshots),
	}), nil
end

function ResourceService:_operationSnapshot(operation: any)
	return table.freeze({
		CollectionOperationId = operation.CollectionOperationId,
		ClientRequestId = operation.ClientRequestId,
		UserId = operation.UserId,
		MatchId = operation.MatchId,
		MapId = operation.MapId,
		MapVersion = operation.MapVersion,
		NodeInstanceId = operation.NodeInstanceId,
		NodeId = operation.NodeId,
		RegionId = operation.RegionId,
		CollectionGeneration = operation.CollectionGeneration,
		Outputs = safeCopy(operation.Outputs),
		Status = operation.Status,
		InventoryStatus = operation.InventoryStatus,
		EventStatus = operation.EventStatus,
		CreatedAt = operation.CreatedAt,
		CompletedAt = operation.CompletedAt,
		Reason = operation.Reason,
	})
end

function ResourceService:_releaseClaim(operation: any)
	local active = self._active
	if active == nil then return end
	local node = active.Nodes[operation.NodeInstanceId]
	if node ~= nil and node.Generation == operation.CollectionGeneration
		and node.ClaimOperationId == operation.CollectionOperationId then
		node.State = "Available"
		node.ClaimOperationId = nil
	end
end

function ResourceService:_emitCommittedEvent(operation: any, node: any): boolean
	if operation.EventStatus == "Emitted" then return true end
	local payload = table.freeze({
		EventId = operation.CollectionOperationId,
		CollectionOperationId = operation.CollectionOperationId,
		MatchId = operation.MatchId,
		MapId = operation.MapId,
		MapVersion = operation.MapVersion,
		UserId = operation.UserId,
		NodeInstanceId = operation.NodeInstanceId,
		NodeId = operation.NodeId,
		RegionId = operation.RegionId,
		CollectionGeneration = operation.CollectionGeneration,
		Outputs = safeCopy(operation.Outputs),
		InventoryRevision = operation.InventoryRevision,
	})
	local ok, emitted, reason = pcall(self._emitResourceCollected, payload)
	if ok and emitted == true then
		operation.EventStatus = "Emitted"
		return true
	end
	operation.EventStatus = "Pending"
	operation.Reason = if ok then tostring(reason or "ResourceEventPending") else "ResourceEventHandlerError"
	self:_log("ResourceCollectedEventPending", operation.Reason)
	return false
end

function ResourceService:_completeInventoryCommit(operation: any, snapshot: any): (string, any?, string?)
	local active = self._active
	local node = if active ~= nil then active.Nodes[operation.NodeInstanceId] else nil
	if node == nil or node.Generation ~= operation.CollectionGeneration
		or node.ClaimOperationId ~= operation.CollectionOperationId then
		operation.Status = "Pending"
		operation.InventoryStatus = "Succeeded"
		operation.Reason = "CommittedInventoryButNodeClaimLost"
		return "Pending", self:_operationSnapshot(operation), operation.Reason
	end

	operation.InventoryStatus = "Succeeded"
	operation.InventoryRevision = if typeof(snapshot) == "table" then snapshot.Revision else nil
	operation.CompletedAt = self._clock()
	node.State = "Depleted"
	node.LastOperationId = operation.CollectionOperationId
	node.ClaimOperationId = nil
	if self:_emitCommittedEvent(operation, node) then
		operation.Status = "Succeeded"
		operation.Reason = nil
		return "Succeeded", self:_operationSnapshot(operation), nil
	end
	operation.Status = "Pending"
	return "Pending", self:_operationSnapshot(operation), operation.Reason
end

function ResourceService:_markDefinitiveFailure(operation: any, status: string, reason: string?): (string, any?, string?)
	operation.Status = status
	operation.InventoryStatus = status
	operation.Reason = reason
	self:_releaseClaim(operation)
	return status, self:_operationSnapshot(operation), reason
end

function ResourceService:_applyInventory(operation: any, player: Player): (string, any?, string?)
	for attempt = 0, self._policy.MaxRevisionRetries do
		local snapshotCallOk, inventoryStatus, inventorySnapshot, inventoryReason = pcall(
			self._inventory.GetInventorySnapshot,
			self._inventory,
			player
		)
		if not snapshotCallOk then
			operation.Status = "Pending"
			operation.InventoryStatus = "Unavailable"
			operation.Reason = "InventorySnapshotCallFailed"
			return "Pending", self:_operationSnapshot(operation), operation.Reason
		end
		if inventoryStatus ~= "Succeeded" or typeof(inventorySnapshot) ~= "table"
			or not isInteger(inventorySnapshot.Revision) then
			operation.Status = "Pending"
			operation.InventoryStatus = "Unavailable"
			operation.Reason = tostring(inventoryReason or "InventorySnapshotUnavailable")
			return "Pending", self:_operationSnapshot(operation), operation.Reason
		end

		local applyCallOk, status, updatedSnapshot, resultOrReason = pcall(
			self._inventory.ApplyInventoryTransaction,
			self._inventory,
			player,
			operation.CollectionOperationId,
			inventorySnapshot.Revision,
			{},
			operation.Outputs,
			"ResourceService",
			{
				NodeInstanceId = operation.NodeInstanceId,
				CollectionGeneration = operation.CollectionGeneration,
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
			if attempt < self._policy.MaxRevisionRetries then
				continue
			end
			operation.Status = "Pending"
			operation.Reason = "InventoryRevisionRetryBudgetExhausted"
			return "Pending", self:_operationSnapshot(operation), operation.Reason
		end
		if status == "Rejected" then
			local reason = if typeof(resultOrReason) == "table"
				then tostring(resultOrReason.Reason or "InventoryTransactionRejected")
				else tostring(resultOrReason or "InventoryTransactionRejected")
			return self:_markDefinitiveFailure(operation, "Rejected", reason)
		end
		if status == "Conflict" then
			return self:_markDefinitiveFailure(operation, "Conflict", tostring(resultOrReason or "InventoryConflict"))
		end

		-- Pending/Unavailable, thrown calls or unknown statuses preserve the node
		-- claim. A retry must reuse this CollectionOperationId and exact payload.
		operation.Status = "Pending"
		operation.Reason = tostring(resultOrReason or inventoryStatus or "InventoryOutcomeUnknown")
		return "Pending", self:_operationSnapshot(operation), operation.Reason
	end

	operation.Status = "Pending"
	operation.Reason = "InventoryRevisionRetryBudgetExhausted"
	return "Pending", self:_operationSnapshot(operation), operation.Reason
end

function ResourceService:_deliverPendingEvent(operation: any): (string, any?, string?)
	if operation.InventoryStatus == "Succeeded" and operation.EventStatus ~= "Emitted" then
		local active = self._active
		local node = if active ~= nil then active.Nodes[operation.NodeInstanceId] else nil
		if node ~= nil and node.Generation == operation.CollectionGeneration then
			if self:_emitCommittedEvent(operation, node) then
				operation.Status = "Succeeded"
				operation.Reason = nil
				return "Succeeded", self:_operationSnapshot(operation), nil
			end
		end
	end
	return "Pending", self:_operationSnapshot(operation), operation.Reason or "CollectionPending"
end

function ResourceService:_reconcile(operation: any): (string, any?, string?)
	if operation.Status == "Succeeded" or operation.Status == "Rejected" or operation.Status == "Conflict" then
		return operation.Status, self:_operationSnapshot(operation), operation.Reason
	end
	if operation.InventoryStatus == "Succeeded" then
		return self:_deliverPendingEvent(operation)
	end

	local player = self._players:GetPlayerByUserId(operation.UserId)
	if player == nil then
		return "Pending", self:_operationSnapshot(operation), "PlayerUnavailableForInventoryReconciliation"
	end
	local statusCallOk, status, snapshot, resultOrReason = pcall(
		self._inventory.GetTransactionStatus,
		self._inventory,
		player,
		operation.CollectionOperationId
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
		-- Safe retry: same operation ID and fingerprint. InventoryService checks
		-- its ledger before revision and therefore cannot grant the item twice.
		return self:_applyInventory(operation, player)
	end
	if status == "Rejected" then
		return self:_markDefinitiveFailure(
			operation,
			"Rejected",
			if typeof(resultOrReason) == "table"
				then tostring(resultOrReason.Reason or "InventoryTransactionRejected")
				else tostring(resultOrReason or "InventoryTransactionRejected")
		)
	end
	if status == "Conflict" then
		return self:_markDefinitiveFailure(operation, "Conflict", tostring(resultOrReason or "InventoryConflict"))
	end

	operation.Status = "Pending"
	operation.Reason = tostring(resultOrReason or status or "InventoryOutcomeUnknown")
	return "Pending", self:_operationSnapshot(operation), operation.Reason
end

function ResourceService:_authorize(player: Player, context: any, node: any): (boolean, string?)
	if not node.Definition.AllowedPhases[context.Phase] then return false, "PhaseNotAllowed" end
	local policyOk, allowed, policyReason = pcall(self._canCollect, player, context, node.Definition)
	if not policyOk or allowed ~= true then
		return false, if policyOk then tostring(policyReason or "CollectionNotAllowed") else "CollectionPolicyError"
	end

	local movementOk, trusted, movementReason = pcall(self._movement.IsTrusted, self._movement, player)
	if not movementOk or trusted ~= true then
		return false, if movementOk then tostring(movementReason or "MovementUntrusted") else "MovementValidatorError"
	end

	local valid, partReason = self:_validateNodePart(node)
	if not valid then return false, partReason end
	local character, root, humanoid = getCharacterParts(player)
	if character == nil or root == nil or humanoid == nil or humanoid.Health <= 0 then
		return false, "CharacterUnavailable"
	end
	local distance = (root.Position - node.Part.Position).Magnitude
	if distance > node.Definition.InteractionRadius then return false, "OutOfRange" end

	local direction = node.Part.Position - root.Position
	if direction.Magnitude > 0 then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		params.IgnoreWater = true
		local raycast = self._workspace:Raycast(root.Position, direction, params)
		if raycast == nil or raycast.Instance ~= node.Part then return false, "LineOfSightBlocked" end
	end

	local now = self._clock()
	local rateOk, rateAllowed, rateReason = pcall(self._consumeRateLimit, player, context, now)
	if not rateOk or rateAllowed ~= true then
		return false, if rateOk then tostring(rateReason or "RateLimited") else "RateLimitUnavailable"
	end
	return true, nil
end

function ResourceService:CollectResource(player: any, nodeInstanceId: string, clientRequestId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return "Rejected", nil, "InvalidPlayer"
	end
	if typeof(nodeInstanceId) ~= "string" or #nodeInstanceId < 1 or #nodeInstanceId > MAX_ID_LENGTH
		or typeof(clientRequestId) ~= "string" or #clientRequestId < 1
		or #clientRequestId > self._policy.MaxClientRequestIdLength then
		return "Rejected", nil, "InvalidCollectionRequest"
	end

	local context, contextReason = self:_getContext(player)
	if context == nil then return "Rejected", nil, contextReason end
	local node, nodeReason = self:_matchNode(context, nodeInstanceId)
	if node == nil then return "Rejected", nil, nodeReason end
	local fingerprint = context.MatchId .. "|" .. nodeInstanceId .. "|" .. tostring(node.Generation)
	local previous = self._requestsByPlayer[player.UserId]
	local previousRequest = if previous ~= nil then previous[clientRequestId] else nil
	if previousRequest ~= nil then
		if previousRequest.Fingerprint ~= fingerprint then
			return "Conflict", nil, "ClientRequestPayloadConflict"
		end
		local operation = self._operationsById[previousRequest.CollectionOperationId]
		if operation == nil then return "Unavailable", nil, "CollectionOperationRecordMissing" end
		local status, snapshot, reason = self:_reconcile(operation)
		return status, snapshot, operation.CollectionOperationId
	end

	local count = self._requestCounts[player.UserId] or 0
	if count >= self._policy.MaxRequestsPerPlayer then
		return "Unavailable", nil, "CollectionRequestLedgerFull"
	end
	if node.State == "Depleted" then return "Rejected", self:_snapshotNode(node), "ResourceNodeDepleted" end
	if node.State == "Claimed" then return "Pending", self:_snapshotNode(node), "ResourceNodeClaimed" end

	local allowed, authorizationReason = self:_authorize(player, context, node)
	if not allowed then return "Rejected", self:_snapshotNode(node), authorizationReason end
	-- Authorization callbacks are injected. Recheck the claimable state after
	-- them so a yielding policy cannot allow two callers to overwrite a claim.
	if node.State == "Depleted" then
		return "Rejected", self:_snapshotNode(node), "ResourceNodeDepleted"
	end
	if node.State == "Claimed" then
		return "Pending", self:_snapshotNode(node), "ResourceNodeClaimed"
	end
	local markerStillValid, markerReason = self:_validateNodePart(node)
	if not markerStillValid then
		return "Unavailable", self:_snapshotNode(node), markerReason
	end

	local guidOk, guid = pcall(self._http.GenerateGUID, self._http, false)
	if not guidOk or typeof(guid) ~= "string" or #guid == 0 then
		return "Unavailable", nil, "CollectionOperationIdUnavailable"
	end
	-- InventoryService limits operation IDs to 128 characters. The GUID is
	-- unique within this match-local inventory ledger; match/node identity lives
	-- in the immutable transaction fingerprint and RelatedContext.
	local operationId = "resource:" .. guid

	local operation = {
		CollectionOperationId = operationId,
		ClientRequestId = clientRequestId,
		UserId = player.UserId,
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		NodeInstanceId = nodeInstanceId,
		NodeId = node.Definition.NodeId,
		RegionId = node.Definition.RegionId,
		CollectionGeneration = node.Generation,
		Outputs = safeCopy(node.Definition.Outputs),
		Status = "Pending",
		InventoryStatus = "NotStarted",
		EventStatus = "NotEmitted",
		CreatedAt = self._clock(),
		CompletedAt = nil,
		Reason = nil,
	}
	-- Claim and request-index before the first dependency call. All dependency
	-- callbacks are required to be non-yielding; uncertainty retains this claim.
	node.State = "Claimed"
	node.ClaimOperationId = operationId
	self._operationsById[operationId] = operation
	if previous == nil then
		previous = {}
		self._requestsByPlayer[player.UserId] = previous
	end
	previous[clientRequestId] = {
		Fingerprint = fingerprint,
		CollectionOperationId = operationId,
	}
	self._requestCounts[player.UserId] = count + 1

	local status, snapshot, reason = self:_applyInventory(operation, player)
	return status, snapshot, operationId
end

function ResourceService:GetCollectionStatus(matchId: string, userId: number, collectionOperationId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(matchId) ~= "string" or not isInteger(userId) or userId <= 0
		or typeof(collectionOperationId) ~= "string" then
		return "Rejected", nil, "InvalidCollectionStatusQuery"
	end
	local operation = self._operationsById[collectionOperationId]
	if operation == nil then return "Rejected", nil, "CollectionOperationNotFound" end
	if operation.MatchId ~= matchId or operation.UserId ~= userId then
		return "Rejected", nil, "CollectionOperationIdentityMismatch"
	end
	local status, snapshot, reason = self:_reconcile(operation)
	return status, snapshot, reason
end

function ResourceService:GetReadiness(matchId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	local active = self._active
	if active == nil then return "Unavailable", nil, "ResourceServiceNotInitialized" end
	if matchId ~= active.MatchId then return "Rejected", nil, "MatchContextMismatch" end
	local available = 0
	local claimed = 0
	local depleted = 0
	for _, node in pairs(active.Nodes) do
		local valid = self:_validateNodePart(node)
		if not valid then return "Unavailable", nil, "ResourceNodeInvalid:" .. node.Definition.NodeInstanceId end
		if node.State == "Available" then available += 1
		elseif node.State == "Claimed" then claimed += 1
		elseif node.State == "Depleted" then depleted += 1
		else return "Unavailable", nil, "InvalidResourceNodeState" end
	end
	return "Ready", table.freeze({
		MatchId = active.MatchId,
		MapId = active.MapId,
		MapVersion = active.MapVersion,
		NodeCount = active.NodeCount,
		AvailableCount = available,
		ClaimedCount = claimed,
		DepletedCount = depleted,
	}), nil
end

function ResourceService:DestroyMatch(matchId: string, reason: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(matchId) ~= "string" or typeof(reason) ~= "string" or #reason < 1 or #reason > 64 then
		return "Rejected", nil, "InvalidDestroyRequest"
	end
	if self._active == nil then return "Succeeded", { Destroyed = false }, nil end
	if self._active.MatchId ~= matchId then return "Rejected", nil, "MatchContextMismatch" end

	local pending = 0
	for _, operation in pairs(self._operationsById) do
		if operation.MatchId == matchId and operation.Status == "Pending" then
			pending += 1
		end
	end
	if pending > 0 then
		return "Pending", table.freeze({ PendingCollections = pending }), "CollectionReconciliationRequired"
	end

	local summary = {
		MatchId = matchId,
		NodeCount = self._active.NodeCount,
		CompletedCollections = 0,
		Reason = reason,
	}
	for _, operation in pairs(self._operationsById) do
		if operation.MatchId == matchId and operation.Status == "Succeeded" then
			summary.CompletedCollections += 1
		end
	end
	self._active = nil
	table.clear(self._requestsByPlayer)
	table.clear(self._requestCounts)
	table.clear(self._operationsById)
	return "Succeeded", table.freeze(summary), nil
end

function ResourceService:Destroy()
	if self._destroyed then return true, nil end
	if self._active ~= nil then
		local status, _, reason = self:DestroyMatch(self._active.MatchId, "ServiceDestroy")
		if status ~= "Succeeded" then return false, reason or status end
	end
	self._destroyed = true
	return true, nil
end

return ResourceService
