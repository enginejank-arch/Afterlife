--!strict
-- AFTERLIFE | InventoryService
-- Match-local inventory authority. All multi-item mutations are planned in full,
-- validated, then committed without yielding in one service-owned critical section.
-- Persistent currency/XP/profile data belongs to PlayerDataService, not this module.

local InventoryService = {}
InventoryService.__index = InventoryService

local MAX_OPERATION_ID_LENGTH = 128
local MAX_ITEM_ID_LENGTH = 64
local MAX_SOURCE_LENGTH = 48
local MAX_RELATED_CONTEXT_FIELDS = 16
local MAX_RELATED_CONTEXT_VALUE_LENGTH = 128
local MAX_TRANSACTION_LINES = 64
local MAX_TRANSACTION_QUANTITY = 100000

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

local function copyMap(source: {[string]: number}): {[string]: number}
	local result = {}
	for key, value in pairs(source) do result[key] = value end
	return result
end

local function normalizeLines(lines: any): ({any}?, string?)
	if typeof(lines) ~= "table" then return nil, "InvalidTransactionLines" end
	local count = 0
	for key in pairs(lines) do
		if not isInteger(key) or key < 1 or key > MAX_TRANSACTION_LINES then
			return nil, "InvalidTransactionLines"
		end
		count += 1
	end
	if count > MAX_TRANSACTION_LINES or #lines ~= count then
		return nil, "InvalidTransactionLines"
	end

	local aggregate: {[string]: number} = {}
	for _, line in ipairs(lines) do
		if typeof(line) ~= "table" then return nil, "InvalidTransactionLine" end
		local itemId = line.ItemId
		local quantity = line.Quantity
		if typeof(itemId) ~= "string" or #itemId < 1 or #itemId > MAX_ITEM_ID_LENGTH
			or not isInteger(quantity) or quantity <= 0 or quantity > MAX_TRANSACTION_QUANTITY then
			return nil, "InvalidTransactionLine"
		end
		aggregate[itemId] = (aggregate[itemId] or 0) + quantity
		if aggregate[itemId] > MAX_TRANSACTION_QUANTITY then
			return nil, "TransactionQuantityTooLarge"
		end
	end

	local normalized = {}
	for itemId, quantity in pairs(aggregate) do
		table.insert(normalized, { ItemId = itemId, Quantity = quantity })
	end
	table.sort(normalized, function(a, b) return a.ItemId < b.ItemId end)
	return normalized, nil
end

local function packFingerprintPart(value: string): string
	return tostring(#value) .. ":" .. value
end

local function normalizeContext(context: any): (string?, string?)
	if context == nil then return "", nil end
	if typeof(context) ~= "table" then return nil, "InvalidRelatedContext" end
	local keys = {}
	for key in pairs(context) do
		if typeof(key) ~= "string" or #key < 1 or #key > 64 then
			return nil, "InvalidRelatedContext"
		end
		table.insert(keys, key)
	end
	if #keys > MAX_RELATED_CONTEXT_FIELDS then return nil, "RelatedContextTooLarge" end
	table.sort(keys)
	local parts = {}
	for _, key in ipairs(keys) do
		local value = context[key]
		local encoded
		if typeof(value) == "string" then
			if #value > MAX_RELATED_CONTEXT_VALUE_LENGTH then return nil, "InvalidRelatedContext" end
			encoded = "s:" .. value
		elseif typeof(value) == "number" and isFiniteNumber(value) then
			encoded = "n:" .. string.format("%.17g", value)
		elseif typeof(value) == "boolean" then
			encoded = if value then "b:1" else "b:0"
		else
			return nil, "InvalidRelatedContext"
		end
		table.insert(parts, packFingerprintPart(key) .. packFingerprintPart(encoded))
	end
	return table.concat(parts), nil
end

local function encodeLines(lines: {any}): string
	local parts = {}
	for _, line in ipairs(lines) do
		table.insert(parts, packFingerprintPart(line.ItemId) .. packFingerprintPart(tostring(line.Quantity)))
	end
	return table.concat(parts)
end

local function safeCopyResult(value: any): any
	if typeof(value) ~= "table" then return value end
	local copy = {}
	for key, nestedValue in pairs(value) do
		copy[key] = safeCopyResult(nestedValue)
	end
	return copy
end

function InventoryService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(typeof(dependencies.MatchContext) == "table", "MatchContextRequired")
	assert(typeof(dependencies.ItemCatalog) == "table", "ItemCatalogRequired")
	assert(typeof(dependencies.Rules) == "table", "InventoryRulesRequired")

	local context = dependencies.MatchContext
	assert(typeof(context.MatchId) == "string" and #context.MatchId > 0 and #context.MatchId <= 64, "InvalidMatchId")
	assert(typeof(context.MapId) == "string" and #context.MapId > 0 and #context.MapId <= 64, "InvalidMapId")
	assert(typeof(context.MapVersion) == "string" and #context.MapVersion > 0 and #context.MapVersion <= 64, "InvalidMapVersion")
	assert(typeof(context.MapVersionBundle) == "table"
		and context.MapVersionBundle.MapVersion == context.MapVersion, "MapVersionBundleRequired")
	assert(typeof(dependencies.ItemCatalog.CatalogVersion) == "string"
		and dependencies.ItemCatalog.CatalogVersion == context.MapVersionBundle.ItemCatalogVersion,
		"ItemCatalogVersionMismatch")

	local rules = dependencies.Rules
	assert(isInteger(rules.MaxSlots) and rules.MaxSlots >= 1, "InvalidMaxSlots")
	assert(isFiniteNumber(rules.MaxWeight) and rules.MaxWeight > 0, "InvalidMaxWeight")
	assert(isInteger(rules.MaxOperationsPerPlayer) and rules.MaxOperationsPerPlayer >= 1, "InvalidOperationLedgerLimit")
	assert(isInteger(rules.MaxTransferOperations) and rules.MaxTransferOperations >= 1, "InvalidTransferLedgerLimit")

	local roster = {}
	local seen = {}
	assert(typeof(context.RosterUserIds) == "table" and #context.RosterUserIds > 0, "RosterRequired")
	for _, userId in ipairs(context.RosterUserIds) do
		assert(isInteger(userId) and userId > 0 and not seen[userId], "InvalidRoster")
		seen[userId] = true
		roster[userId] = true
	end

	local self = setmetatable({}, InventoryService)
	self._players = dependencies.Players
	self._matchId = context.MatchId
	self._mapId = context.MapId
	self._mapVersion = context.MapVersion
	self._mapVersionBundle = table.clone(context.MapVersionBundle)
	self._roster = table.freeze(roster)

	local catalogCopy = {}
	for itemId, definition in pairs(dependencies.ItemCatalog) do
		assert(typeof(itemId) == "string" and #itemId >= 1 and #itemId <= MAX_ITEM_ID_LENGTH, "InvalidCatalogItemId")
		assert(typeof(definition) == "table", "InvalidItemDefinition")
		assert(isInteger(definition.MaxStack) and definition.MaxStack >= 1, "InvalidItemStackLimit")
		assert(isFiniteNumber(definition.Weight) and definition.Weight >= 0, "InvalidItemWeight")
		local safeDefinition = {
			MaxStack = definition.MaxStack,
			Weight = definition.Weight,
		}
		if definition.AllowedMaps ~= nil then
			assert(typeof(definition.AllowedMaps) == "table", "InvalidItemMapAllowlist")
			local allowedMaps = {}
			for mapId, allowed in pairs(definition.AllowedMaps) do
				assert(typeof(mapId) == "string" and typeof(allowed) == "boolean", "InvalidItemMapAllowlist")
				if allowed then allowedMaps[mapId] = true end
			end
			safeDefinition.AllowedMaps = table.freeze(allowedMaps)
		end
		catalogCopy[itemId] = table.freeze(safeDefinition)
	end
	self._catalog = table.freeze(catalogCopy)
	self._rules = table.freeze(table.clone(rules))
	self._inventories = {}
	self._transferLedger = {}
	self._transferLedgerCount = 0
	self._destroyed = false
	self._acceptingMutations = true

	for userId in pairs(roster) do
		self._inventories[userId] = {
			Items = {},
			Revision = 0,
			Ledger = {},
			LedgerCount = 0,
		}
	end

	local initial = dependencies.InitialInventories
	if initial ~= nil then
		assert(typeof(initial) == "table", "InvalidInitialInventories")
		for userId, lines in pairs(initial) do
			assert(roster[userId] == true, "InitialInventoryUserNotInRoster")
			local normalized, reason = normalizeLines(lines)
			assert(normalized ~= nil, reason or "InvalidInitialInventory")
			local candidate = {}
			for _, line in ipairs(normalized) do candidate[line.ItemId] = line.Quantity end
			local valid, validationReason = self:_validateCandidate(candidate)
			assert(valid, validationReason or "InvalidInitialInventory")
			self._inventories[userId].Items = candidate
		end
	end
	return self
end

function InventoryService:_validatePlayer(player: any): (number?, string?)
	if self._destroyed then return nil, "Unavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return nil, "InvalidPlayer"
	end
	if self._roster[player.UserId] ~= true then return nil, "PlayerNotInMatch" end
	return player.UserId, nil
end

function InventoryService:_validateItem(itemId: string): (any?, string?)
	local definition = self._catalog[itemId]
	if typeof(definition) ~= "table" then return nil, "UnknownItem" end
	if not isInteger(definition.MaxStack) or definition.MaxStack < 1
		or not isFiniteNumber(definition.Weight) or definition.Weight < 0 then
		return nil, "InvalidItemDefinition"
	end
	if definition.AllowedMaps ~= nil then
		if typeof(definition.AllowedMaps) ~= "table" or definition.AllowedMaps[self._mapId] ~= true then
			return nil, "ItemNotAllowedOnMap"
		end
	end
	return definition, nil
end

function InventoryService:_validateCandidate(items: {[string]: number}): (boolean, string?)
	local slots = 0
	local weight = 0
	for itemId, quantity in pairs(items) do
		if typeof(itemId) ~= "string" or not isInteger(quantity) or quantity <= 0 then
			return false, "InvalidInventoryState"
		end
		local definition, reason = self:_validateItem(itemId)
		if definition == nil then return false, reason end
		if quantity > definition.MaxStack then return false, "StackLimitExceeded" end
		slots += 1
		weight += definition.Weight * quantity
	end
	if slots > self._rules.MaxSlots then return false, "InventorySlotLimitExceeded" end
	if weight > self._rules.MaxWeight then return false, "InventoryWeightLimitExceeded" end
	return true, nil
end

function InventoryService:_snapshot(userId: number, itemsOverride: {[string]: number}?)
	local state = self._inventories[userId]
	if state == nil then return nil end
	local items = itemsOverride or state.Items
	local rows = {}
	for itemId, quantity in pairs(items) do
		table.insert(rows, {
			ItemId = itemId,
			Quantity = quantity,
		})
	end
	table.sort(rows, function(a, b) return a.ItemId < b.ItemId end)
	return {
		MatchId = self._matchId,
		MapId = self._mapId,
		MapVersion = self._mapVersion,
		UserId = userId,
		Revision = state.Revision,
		SlotsUsed = #rows,
		Items = rows,
	}
end

function InventoryService:_fingerprint(userId: number, inputs: {any}, outputs: {any}, sourceService: string, context: string): string
	return table.concat({
		packFingerprintPart(self._matchId),
		packFingerprintPart(tostring(self._mapVersion)),
		packFingerprintPart(tostring(userId)),
		packFingerprintPart(sourceService),
		packFingerprintPart(encodeLines(inputs)),
		packFingerprintPart(encodeLines(outputs)),
		packFingerprintPart(context),
	})
end

function InventoryService:_buildCandidate(current: {[string]: number}, inputs: {any}, outputs: {any}): ({[string]: number}?, string?)
	local candidate = copyMap(current)
	for _, line in ipairs(inputs) do
		local definition, reason = self:_validateItem(line.ItemId)
		if definition == nil then return nil, reason end
		local available = candidate[line.ItemId] or 0
		if available < line.Quantity then return nil, "InsufficientItems" end
		local remaining = available - line.Quantity
		if remaining == 0 then candidate[line.ItemId] = nil else candidate[line.ItemId] = remaining end
	end
	for _, line in ipairs(outputs) do
		local definition, reason = self:_validateItem(line.ItemId)
		if definition == nil then return nil, reason end
		local nextQuantity = (candidate[line.ItemId] or 0) + line.Quantity
		if nextQuantity > definition.MaxStack then return nil, "StackLimitExceeded" end
		candidate[line.ItemId] = nextQuantity
	end
	local valid, validationReason = self:_validateCandidate(candidate)
	if not valid then return nil, validationReason end
	return candidate, nil
end

function InventoryService:GetInventorySnapshot(player: any)
	local userId, reason = self:_validatePlayer(player)
	if userId == nil then
		local status = if reason == "Unavailable" then "Unavailable" else "Rejected"
		return status, nil, reason
	end
	return "Succeeded", self:_snapshot(userId), nil
end

function InventoryService:HasItem(player: any, itemId: string, quantity: number)
	local userId, reason = self:_validatePlayer(player)
	if userId == nil then
		local status = if reason == "Unavailable" then "Unavailable" else "Rejected"
		return status, nil, reason
	end
	if typeof(itemId) ~= "string" or not isInteger(quantity) or quantity <= 0 then
		return "Rejected", nil, "InvalidItemQuery"
	end
	local definition, itemReason = self:_validateItem(itemId)
	if definition == nil then return "Rejected", nil, itemReason end
	return "Succeeded", (self._inventories[userId].Items[itemId] or 0) >= quantity, nil
end

-- Read-only transaction preview. Uses the exact same normalization, item
-- definitions, weight/slot limits and candidate builder as the commit path.
-- It does not reserve items or mutate revision/ledger state.
function InventoryService:PreviewInventoryTransaction(player: any, expectedRevision: number, inputs: any, outputs: any)
	local userId, playerReason = self:_validatePlayer(player)
	if userId == nil then
		local status = if playerReason == "Unavailable" then "Unavailable" else "Rejected"
		return status, nil, playerReason
	end
	if not isInteger(expectedRevision) or expectedRevision < 0 then
		return "Rejected", self:_snapshot(userId), "InvalidExpectedRevision"
	end

	local normalizedInputs, inputReason = normalizeLines(inputs)
	if normalizedInputs == nil then return "Rejected", self:_snapshot(userId), inputReason end
	local normalizedOutputs, outputReason = normalizeLines(outputs)
	if normalizedOutputs == nil then return "Rejected", self:_snapshot(userId), outputReason end
	if #normalizedInputs == 0 or #normalizedOutputs == 0 then
		return "Rejected", self:_snapshot(userId), "CraftTransactionRequiresInputsAndOutputs"
	end

	local state = self._inventories[userId]
	local currentSnapshot = self:_snapshot(userId)
	if state.Revision ~= expectedRevision then
		return "Conflict", currentSnapshot, "InventoryRevisionConflict"
	end
	local candidate, candidateReason = self:_buildCandidate(state.Items, normalizedInputs, normalizedOutputs)
	if candidate == nil then
		return "Rejected", currentSnapshot, candidateReason
	end

	local currentWeight = 0
	for itemId, quantity in pairs(state.Items) do
		local definition = self._catalog[itemId]
		if definition == nil then return "Unavailable", currentSnapshot, "InventoryCatalogInconsistent" end
		currentWeight += definition.Weight * quantity
	end
	local projectedWeight = 0
	for itemId, quantity in pairs(candidate) do
		local definition = self._catalog[itemId]
		if definition == nil then return "Unavailable", currentSnapshot, "PreviewCatalogInconsistent" end
		projectedWeight += definition.Weight * quantity
	end
	local projectedSnapshot = self:_snapshot(userId, candidate)
	return "Succeeded", table.freeze({
		MatchId = self._matchId,
		MapId = self._mapId,
		MapVersion = self._mapVersion,
		UserId = userId,
		CurrentRevision = state.Revision,
		CurrentSnapshot = currentSnapshot,
		ProjectedSnapshot = projectedSnapshot,
		CurrentWeight = currentWeight,
		ProjectedWeight = projectedWeight,
		WeightDelta = projectedWeight - currentWeight,
		SlotDelta = projectedSnapshot.SlotsUsed - currentSnapshot.SlotsUsed,
		Inputs = safeCopyResult(normalizedInputs),
		Outputs = safeCopyResult(normalizedOutputs),
	}), nil
end

function InventoryService:ApplyInventoryTransaction(player: any, operationId: string, expectedRevision: number, inputs: any, outputs: any, sourceService: string, relatedContext: any)
	local userId, playerReason = self:_validatePlayer(player)
	if userId == nil then
		local status = if playerReason == "Unavailable" then "Unavailable" else "Rejected"
		return status, nil, playerReason
	end
	if not self._acceptingMutations then return "Unavailable", self:_snapshot(userId), "MutationsClosed" end
	if typeof(operationId) ~= "string" or #operationId < 1 or #operationId > MAX_OPERATION_ID_LENGTH
		or not isInteger(expectedRevision) or expectedRevision < 0
		or typeof(sourceService) ~= "string" or #sourceService < 1 or #sourceService > MAX_SOURCE_LENGTH then
		return "Rejected", self:_snapshot(userId), "InvalidTransactionEnvelope"
	end
	local normalizedInputs, inputReason = normalizeLines(inputs)
	if normalizedInputs == nil then return "Rejected", self:_snapshot(userId), inputReason end
	local normalizedOutputs, outputReason = normalizeLines(outputs)
	if normalizedOutputs == nil then return "Rejected", self:_snapshot(userId), outputReason end
	if #normalizedInputs == 0 and #normalizedOutputs == 0 then
		return "Rejected", self:_snapshot(userId), "EmptyTransaction"
	end
	local context, contextReason = normalizeContext(relatedContext)
	if context == nil then return "Rejected", self:_snapshot(userId), contextReason end

	local state = self._inventories[userId]
	local fingerprint = self:_fingerprint(userId, normalizedInputs, normalizedOutputs, sourceService, context)
	local previous = state.Ledger[operationId]
	if previous ~= nil then
		if previous.Fingerprint ~= fingerprint then return "Conflict", self:_snapshot(userId), "OperationIdPayloadConflict" end
		return previous.Status, self:_snapshot(userId), safeCopyResult(previous.Result)
	end
	if state.LedgerCount >= self._rules.MaxOperationsPerPlayer then
		return "Unavailable", self:_snapshot(userId), "OperationLedgerFull"
	end
	if state.Revision ~= expectedRevision then
		return "Conflict", self:_snapshot(userId), "InventoryRevisionConflict"
	end

	local candidate, candidateReason = self:_buildCandidate(state.Items, normalizedInputs, normalizedOutputs)
	if candidate == nil then
		local result = { OperationId = operationId, Reason = candidateReason }
		state.Ledger[operationId] = { Fingerprint = fingerprint, Status = "Rejected", Result = result }
		state.LedgerCount += 1
		return "Rejected", self:_snapshot(userId), safeCopyResult(result)
	end

	-- No yields or external calls between validation and commit.
	local nextRevision = state.Revision + 1
	local result = {
		OperationId = operationId,
		Revision = nextRevision,
		Inputs = normalizedInputs,
		Outputs = normalizedOutputs,
		SourceService = sourceService,
	}
	state.Items = candidate
	state.Revision = nextRevision
	state.Ledger[operationId] = { Fingerprint = fingerprint, Status = "Succeeded", Result = result }
	state.LedgerCount += 1
	return "Succeeded", self:_snapshot(userId), safeCopyResult(result)
end

function InventoryService:GetTransactionStatus(player: any, operationId: string)
	local userId, reason = self:_validatePlayer(player)
	if userId == nil then
		local status = if reason == "Unavailable" then "Unavailable" else "Rejected"
		return status, nil, reason
	end
	if typeof(operationId) ~= "string" or #operationId < 1 or #operationId > MAX_OPERATION_ID_LENGTH then
		return "Rejected", self:_snapshot(userId), "InvalidOperationId"
	end
	local entry = self._inventories[userId].Ledger[operationId]
	if entry == nil then return "Rejected", self:_snapshot(userId), "NotFound" end
	return entry.Status, self:_snapshot(userId), safeCopyResult(entry.Result)
end

function InventoryService:TransferItems(sourcePlayer: any, targetPlayer: any, operationId: string, sourceExpectedRevision: number, targetExpectedRevision: number, inputs: any, sourceService: string, relatedContext: any)
	local sourceUserId, sourceReason = self:_validatePlayer(sourcePlayer)
	local targetUserId, targetReason = self:_validatePlayer(targetPlayer)
	if sourceUserId == nil or targetUserId == nil then
		local reason = sourceReason or targetReason
		local status = if reason == "Unavailable" then "Unavailable" else "Rejected"
		return status, nil, reason
	end
	if sourceUserId == targetUserId then return "Rejected", nil, "SameTransferParticipant" end
	if not self._acceptingMutations then return "Unavailable", nil, "MutationsClosed" end
	if typeof(operationId) ~= "string" or #operationId < 1 or #operationId > MAX_OPERATION_ID_LENGTH
		or not isInteger(sourceExpectedRevision) or sourceExpectedRevision < 0
		or not isInteger(targetExpectedRevision) or targetExpectedRevision < 0
		or typeof(sourceService) ~= "string" or #sourceService < 1 or #sourceService > MAX_SOURCE_LENGTH then
		return "Rejected", nil, "InvalidTransferEnvelope"
	end
	local normalizedInputs, inputReason = normalizeLines(inputs)
	if normalizedInputs == nil or #normalizedInputs == 0 then return "Rejected", nil, inputReason or "EmptyTransfer" end
	local context, contextReason = normalizeContext(relatedContext)
	if context == nil then return "Rejected", nil, contextReason end

	local sourceState = self._inventories[sourceUserId]
	local targetState = self._inventories[targetUserId]
	local fingerprint = table.concat({
		packFingerprintPart(self._matchId),
		packFingerprintPart(tostring(self._mapVersion)),
		packFingerprintPart(tostring(sourceUserId)),
		packFingerprintPart(tostring(targetUserId)),
		packFingerprintPart(sourceService),
		packFingerprintPart(encodeLines(normalizedInputs)),
		packFingerprintPart(context),
	})
	local previous = self._transferLedger[operationId]
	if previous ~= nil then
		if previous.Fingerprint ~= fingerprint then return "Conflict", nil, "OperationIdPayloadConflict" end
		return previous.Status, {
			Source = self:_snapshot(sourceUserId),
			Target = self:_snapshot(targetUserId),
		}, safeCopyResult(previous.Result)
	end
	if self._transferLedgerCount >= self._rules.MaxTransferOperations then
		return "Unavailable", nil, "TransferLedgerFull"
	end
	if sourceState.Revision ~= sourceExpectedRevision or targetState.Revision ~= targetExpectedRevision then
		return "Conflict", {
			Source = self:_snapshot(sourceUserId),
			Target = self:_snapshot(targetUserId),
		}, "InventoryRevisionConflict"
	end

	local function recordTransferRejection(reason: string)
		local result = { OperationId = operationId, SourceUserId = sourceUserId, TargetUserId = targetUserId, Reason = reason }
		self._transferLedger[operationId] = { Fingerprint = fingerprint, Status = "Rejected", Result = result }
		self._transferLedgerCount += 1
		return "Rejected", nil, safeCopyResult(result)
	end
	local sourceCandidate, removeReason = self:_buildCandidate(sourceState.Items, normalizedInputs, {})
	if sourceCandidate == nil then return recordTransferRejection(removeReason or "TransferRejected") end
	local targetCandidate, addReason = self:_buildCandidate(targetState.Items, {}, normalizedInputs)
	if targetCandidate == nil then return recordTransferRejection(addReason or "TransferRejected") end

	-- Both inventories are committed in one non-yielding critical section.
	local sourceRevision = sourceState.Revision + 1
	local targetRevision = targetState.Revision + 1
	local result = {
		OperationId = operationId,
		SourceUserId = sourceUserId,
		TargetUserId = targetUserId,
		SourceRevision = sourceRevision,
		TargetRevision = targetRevision,
		Items = normalizedInputs,
		SourceService = sourceService,
	}
	sourceState.Items = sourceCandidate
	sourceState.Revision = sourceRevision
	targetState.Items = targetCandidate
	targetState.Revision = targetRevision
	self._transferLedger[operationId] = { Fingerprint = fingerprint, Status = "Succeeded", Result = result }
	self._transferLedgerCount += 1
	return "Succeeded", {
		Source = self:_snapshot(sourceUserId),
		Target = self:_snapshot(targetUserId),
	}, safeCopyResult(result)
end

function InventoryService:GetTransferStatus(player: any, operationId: string)
	local userId, reason = self:_validatePlayer(player)
	if userId == nil then
		local status = if reason == "Unavailable" then "Unavailable" else "Rejected"
		return status, nil, reason
	end
	if typeof(operationId) ~= "string" or #operationId < 1 or #operationId > MAX_OPERATION_ID_LENGTH then
		return "Rejected", nil, "InvalidOperationId"
	end
	local entry = self._transferLedger[operationId]
	if entry == nil then return "Rejected", nil, "NotFound" end
	local result = entry.Result
	if result.SourceUserId ~= userId and result.TargetUserId ~= userId then
		return "Rejected", nil, "NotTransferParticipant"
	end
	return entry.Status, {
		Source = self:_snapshot(result.SourceUserId),
		Target = self:_snapshot(result.TargetUserId),
	}, safeCopyResult(result)
end

function InventoryService:GetReadiness()
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	local players = 0
	for _ in pairs(self._inventories) do players += 1 end
	return "Succeeded", {
		MatchId = self._matchId,
		MapId = self._mapId,
		MapVersion = self._mapVersion,
		RosterSize = players,
		AcceptingMutations = self._acceptingMutations,
	}, nil
end

function InventoryService:StopMutations()
	if self._destroyed then return false, "ServiceUnavailable" end
	self._acceptingMutations = false
	return true, nil
end

function InventoryService:Destroy()
	if self._destroyed then return true end
	self._acceptingMutations = false
	self._destroyed = true
	table.clear(self._inventories)
	table.clear(self._transferLedger)
	self._transferLedgerCount = 0
	return true
end

return InventoryService
