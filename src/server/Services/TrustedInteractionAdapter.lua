--!strict
-- AFTERLIFE | TrustedInteractionAdapter
-- Client input is intent only. The server owns target resolution, eligibility,
-- distance/visibility checks, rate limits, operation identity and mutations.

local TrustedInteractionAdapter = {}
TrustedInteractionAdapter.__index = TrustedInteractionAdapter

local MAX_REQUEST_ID = 40
local MAX_TARGET_ID = 128
local MAX_ENTITY_ID = 128
local MAX_OPERATIONS = 4096

local ALLOWED_ENVELOPE_FIELDS = table.freeze({
	RequestId = true,
	TargetStableId = true,
	IntentType = true,
	Placement = true,
	ReservationId = true,
	CraftRequestId = true,
	StructureId = true,
	RepairRequestId = true,
})

local function copy(value: any, depth: number?): any
	local level = depth or 0
	if level > 12 or typeof(value) ~= "table" then return value end
	local result = {}
	for key, child in pairs(value) do result[key] = copy(child, level + 1) end
	return result
end

local function canonical(value: any, depth: number?): string?
	local level = depth or 0
	if level > 8 then return nil end
	if value == nil then return "nil" end
	local valueType = typeof(value)
	if valueType == "Vector3" or valueType == "CFrame" then
		return valueType .. ":" .. tostring(value)
	end
	if valueType ~= "table" then
		if valueType == "string" then return "s" .. #value .. ":" .. value end
		if valueType == "number" and value == value and value ~= math.huge and value ~= -math.huge then
			return "n" .. string.format("%.17g", value)
		end
		if valueType == "boolean" then return if value then "b1" else "b0" end
		return nil
	end
	local keys = {}
	for key in pairs(value) do
		if typeof(key) ~= "string" then return nil end
		table.insert(keys, key)
		if #keys > 64 then return nil end
	end
	table.sort(keys)
	local parts = {}
	for _, key in ipairs(keys) do
		local child = canonical(value[key], level + 1)
		if child == nil then return nil end
		table.insert(parts, key .. "=" .. child)
	end
	return "{" .. table.concat(parts, ";") .. "}"
end

local function validToken(value: any, maxLength: number): boolean
	return typeof(value) == "string" and #value > 0 and #value <= maxLength
		and string.match(value, "^[%w_%-:%.]+$") ~= nil
end

local function hasOnlyEnvelopeFields(value: any): boolean
	if typeof(value) ~= "table" then return false end
	for key in pairs(value) do
		if typeof(key) ~= "string" or ALLOWED_ENVELOPE_FIELDS[key] ~= true then
			return false
		end
	end
	return true
end

local function isDefaultPlayer(value: any, players: any): boolean
	return typeof(value) == "Instance" and value:IsA("Player") and value.Parent == players
end

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

function TrustedInteractionAdapter.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.MovementValidator ~= nil, "MovementValidatorRequired")
	assert(typeof(dependencies.MovementValidator.IsTrusted) == "function", "MovementTrustMethodRequired")
	assert(typeof(dependencies.AllowRequest) == "function", "InteractionPolicyRequired")
	assert(typeof(dependencies.GetMatchContext) == "function", "MatchContextProviderRequired")
	assert(typeof(dependencies.Clock or os.clock) == "function", "InvalidClock")

	local self = setmetatable({}, TrustedInteractionAdapter)
	self._players = dependencies.Players
	self._workspace = dependencies.Workspace or workspace
	self._allowRequest = dependencies.AllowRequest
	self._clock = dependencies.Clock or os.clock
	self._getContext = dependencies.GetMatchContext
	self._isPlayer = dependencies.IsPlayer or function(player)
		return isDefaultPlayer(player, self._players)
	end
	self._movementValidator = dependencies.MovementValidator
	self._registry = {}
	self._services = {}
	self._operations = {}
	self._lastAction = {}
	self._rateConfig = dependencies.RateConfig or {}
	self._initialized = false
	self._destroyed = false
	self.ActionChanged = Instance.new("BindableEvent")
	return self
end

function TrustedInteractionAdapter:Initialize(matchContext: any, mapContext: any, manifest: any,
	objectiveService: any, resourceService: any, craftingService: any, shelterService: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if self._initialized then return false, nil, "AlreadyInitialized" end
	if typeof(matchContext) ~= "table"
		or not validToken(matchContext.MatchId, 128)
		or not validToken(matchContext.MapId, 64)
		or not validToken(matchContext.MapVersion, 64)
		or typeof(mapContext) ~= "table"
		or typeof(mapContext.Model) ~= "Instance"
		or not mapContext.Model:IsA("Model")
		or mapContext.MapId ~= matchContext.MapId
		or mapContext.MapVersion ~= matchContext.MapVersion
		or typeof(manifest) ~= "table"
		or manifest.MapId ~= matchContext.MapId
		or manifest.MapVersion ~= matchContext.MapVersion
		or typeof(manifest.Interactions) ~= "table" then
		return false, nil, "InvalidInteractionContext"
	end
	if typeof(self._movementValidator) ~= "table"
		or typeof(self._movementValidator.IsTrusted) ~= "function" then
		return false, nil, "MovementValidatorUnavailable"
	end

	local registry = {}
	for interactionId, definition in pairs(manifest.Interactions) do
		if not validToken(interactionId, MAX_TARGET_ID) or typeof(definition) ~= "table"
			or not validToken(definition.TargetStableId, MAX_TARGET_ID)
			or not validToken(definition.IntentType, 40) then
			return false, nil, "InvalidInteractionDefinition"
		end
		local interactionInstance = definition.Instance
		if definition.IntentType == "Resource" then
			if resourceService == nil or not validToken(definition.ResourceNodeId, MAX_TARGET_ID) then
				return false, nil, "ResourceInteractionDependencyMissing"
			end
			interactionInstance = resourceService:GetNodeInstance(definition.ResourceNodeId)
		end
		if typeof(interactionInstance) ~= "Instance"
			or not interactionInstance:IsDescendantOf(mapContext.Model) then
			return false, nil, "InvalidInteractionInstance"
		end
		if registry[definition.TargetStableId] ~= nil then
			return false, nil, "DuplicateTargetStableId"
		end
		registry[definition.TargetStableId] = {
			InteractionId = interactionId,
			TargetStableId = definition.TargetStableId,
			Instance = interactionInstance,
			IntentType = definition.IntentType,
			ObjectiveId = definition.ObjectiveId,
			ProgressAmount = definition.ProgressAmount,
			ResourceNodeId = definition.ResourceNodeId,
			RecipeId = definition.RecipeId,
			BuildableId = definition.BuildableId,
			AllowedPhases = copy(definition.AllowedPhases),
			AllowedRoles = copy(definition.AllowedRoles),
			MaxDistance = definition.MaxDistance,
			CooldownSeconds = definition.CooldownSeconds,
			Generation = definition.Generation or 1,
			StationContext = copy(definition.StationContext),
			Placement = copy(definition.Placement),
		}
	end

	self._context = {
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = matchContext.MapVersion,
		Model = mapContext.Model,
	}
	self._registry = registry
	self._services = {
		Objective = objectiveService,
		Resource = resourceService,
		Crafting = craftingService,
		Shelter = shelterService,
	}
	self._initialized = true
	return true, self:GetReadiness(matchContext.MatchId), nil
end

function TrustedInteractionAdapter:_validateWorld(player: any, definition: any)
	if not self._isPlayer(player) or player.Parent ~= self._players then
		return false, "InvalidPlayer"
	end
	local movementOk, trusted, trustReason = pcall(
		self._movementValidator.IsTrusted, self._movementValidator, player
	)
	if not movementOk then return false, "MovementValidationUnavailable" end
	if trusted ~= true then return false, trustReason or "MovementUntrusted" end

	if definition.Instance.Parent == nil
		or not definition.Instance:IsDescendantOf(self._context.Model) then
		return false, "StaleWorldTarget"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		return false, "CharacterUnavailable"
	end
	local maxDistance = definition.MaxDistance
	if not finite(maxDistance) or maxDistance <= 0 then
		return false, "InvalidInteractionRange"
	end
	local targetPart = if definition.Instance:IsA("BasePart")
		then definition.Instance
		else definition.Instance:FindFirstChildWhichIsA("BasePart", true)
	if targetPart == nil then return false, "InteractionTargetMissingPart" end
	if targetPart.Anchored ~= true or targetPart.CanQuery ~= true then
		return false, "InteractionTargetMustBeAnchoredAndQueryable"
	end
	local delta = targetPart.Position - root.Position
	if delta.Magnitude > maxDistance then return false, "OutOfRange" end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = self._workspace:Raycast(root.Position, delta, params)
	if hit == nil or (hit.Instance ~= definition.Instance
		and not hit.Instance:IsDescendantOf(definition.Instance)) then
		return false, "LineOfSightBlocked"
	end
	return true, nil
end

function TrustedInteractionAdapter:HandleInteraction(player: any, requestEnvelope: any)
	if not self._initialized or self._destroyed or self._context == nil then
		return "Unavailable", nil, "ServiceUnavailable"
	end
	if not self._isPlayer(player) or player.Parent ~= self._players then
		return "Rejected", nil, "InvalidPlayer"
	end
	if not hasOnlyEnvelopeFields(requestEnvelope)
		or not validToken(requestEnvelope.RequestId, MAX_REQUEST_ID)
		or not validToken(requestEnvelope.TargetStableId, MAX_TARGET_ID)
		or not validToken(requestEnvelope.IntentType, 40) then
		return "Rejected", nil, "InvalidInteractionEnvelope"
	end

	local definition = self._registry[requestEnvelope.TargetStableId]
	if definition == nil then return "Rejected", nil, "TargetNotRegistered" end
	if requestEnvelope.IntentType ~= definition.IntentType then
		return "Rejected", nil, "IntentMismatch"
	end
	local key = self._context.MatchId .. "|" .. tostring(player.UserId) .. "|" .. requestEnvelope.RequestId
	local fingerprint = canonical({
		TargetStableId = requestEnvelope.TargetStableId,
		IntentType = requestEnvelope.IntentType,
		Placement = requestEnvelope.Placement,
		ReservationId = requestEnvelope.ReservationId,
		CraftRequestId = requestEnvelope.CraftRequestId,
		StructureId = requestEnvelope.StructureId,
		RepairRequestId = requestEnvelope.RepairRequestId,
	})
	if fingerprint == nil then return "Rejected", nil, "InvalidInteractionOptions" end

	local previous = self._operations[key]
	if previous ~= nil then
		if previous.Fingerprint ~= fingerprint then
			return "Conflict", copy(previous), "RequestPayloadMismatch"
		end
		if previous.State ~= "Completed" then
			return "Pending", copy(previous), previous.Reason or "InteractionInProgress"
		end
		return if previous.Status == "Succeeded" or previous.Status == "AlreadyApplied"
			then "AlreadyApplied" else previous.Status, copy(previous), previous.Reason
	end

	local operationCount = 0
	for _ in pairs(self._operations) do operationCount += 1 end
	if operationCount >= MAX_OPERATIONS then
		-- Never evict an operation record to make room: doing so would permit replay.
		return "Unavailable", nil, "InteractionLedgerFull"
	end

	local now = self._clock()
	if not finite(now) then return "Unavailable", nil, "InteractionClockUnavailable" end
	local operationId = self._context.MatchId .. ":i:" .. tostring(player.UserId) .. ":" .. requestEnvelope.RequestId
	local record = {
		MatchId = self._context.MatchId,
		MapId = self._context.MapId,
		MapVersion = self._context.MapVersion,
		UserId = player.UserId,
		RequestId = requestEnvelope.RequestId,
		OperationId = operationId,
		TargetStableId = definition.TargetStableId,
		IntentType = definition.IntentType,
		Fingerprint = fingerprint,
		Status = "Pending",
		State = "InProgress",
		Reason = "InteractionInProgress",
		CreatedAt = now,
	}
	-- Reserve before invoking policies or gameplay services; they may yield.
	self._operations[key] = record

	local function finish(status: string, result: any?, reason: string?)
		local active = self._initialized and not self._destroyed
			and self._context ~= nil and self._context.MatchId == record.MatchId
		if not active then
			record.Status = "Rejected"
			record.Result = nil
			record.Reason = "MatchNoLongerActive"
			record.State = "Completed"
			return "Rejected", copy(record), record.Reason
		end
		record.Status = status
		record.Result = copy(result)
		record.Reason = reason
		record.State = if status == "Pending" then "InProgress" else "Completed"
		if (status == "Succeeded" or status == "AlreadyApplied") then
			local playerState = self._lastAction[player.UserId] or {}
			playerState[definition.InteractionId] = self._clock()
			self._lastAction[player.UserId] = playerState
		end
		self.ActionChanged:Fire(copy(record))
		return status, copy(record), reason
	end

	-- Rate-limit before the raycast/target checks to bound expensive work.
	local policyCallOk, allowed, policyReason = pcall(
		self._allowRequest, player, definition, requestEnvelope
	)
	if not policyCallOk then return finish("Unavailable", nil, "InteractionPolicyUnavailable") end
	if allowed ~= true then return finish("Rejected", nil, policyReason or "InteractionRateLimited") end

	local worldOk, worldReason = self:_validateWorld(player, definition)
	if not worldOk then return finish("Rejected", nil, worldReason) end

	local contextCallOk, context = pcall(self._getContext, player)
	if not contextCallOk then return finish("Unavailable", nil, "MatchContextUnavailable") end
	if self._destroyed or not self._initialized or self._context == nil
		or self._context.MatchId ~= record.MatchId then
		return finish("Rejected", nil, "MatchNoLongerActive")
	end
	if typeof(context) ~= "table" or context.MatchId ~= self._context.MatchId
		or context.MapId ~= self._context.MapId or context.MapVersion ~= self._context.MapVersion
		or context.InRoster ~= true then
		return finish("Rejected", nil, "PlayerNotInActiveMatch")
	end
	if typeof(definition.AllowedPhases) == "table"
		and definition.AllowedPhases[context.Phase] ~= true then
		return finish("Rejected", nil, "PhaseNotAllowed")
	end
	if typeof(definition.AllowedRoles) == "table"
		and definition.AllowedRoles[context.Role] ~= true then
		return finish("Rejected", nil, "RoleNotAllowed")
	end

	local cooldown = definition.CooldownSeconds or 0
	if not finite(cooldown) or cooldown < 0 then return finish("Rejected", nil, "InvalidCooldown") end
	local playerState = self._lastAction[player.UserId] or {}
	local lastAt = playerState[definition.InteractionId] or 0
	if now - lastAt < cooldown then
		return finish("Rejected", nil, "InteractionCoolingDown")
	end

	local dispatchOk, status, result, reason = pcall(function()
		if definition.IntentType == "Objective" then
			local objective = self._services.Objective
			if objective == nil then return "Unavailable", nil, "ObjectiveServiceUnavailable" end
			local ok, snapshot, objectiveReason = objective:UpdateProgress(
				player, definition.ObjectiveId, definition.ProgressAmount, operationId, record.MatchId
			)
			return if ok then "Succeeded" else "Rejected", snapshot, objectiveReason
		elseif definition.IntentType == "Resource" then
			local resource = self._services.Resource
			if resource == nil then return "Unavailable", nil, "ResourceServiceUnavailable" end
			return resource:CollectResource(player, definition.ResourceNodeId, requestEnvelope.RequestId)
		elseif definition.IntentType == "Craft" or definition.IntentType == "CraftBegin" then
			local crafting = self._services.Crafting
			if crafting == nil then return "Unavailable", nil, "CraftingServiceUnavailable" end
			return crafting:BeginCraft(player, definition.RecipeId, definition.StationContext, requestEnvelope.RequestId)
		elseif definition.IntentType == "CraftCommit" then
			local crafting = self._services.Crafting
			if crafting == nil then return "Unavailable", nil, "CraftingServiceUnavailable" end
			if not validToken(requestEnvelope.CraftRequestId, MAX_REQUEST_ID) then
				return "Rejected", nil, "InvalidCraftRequestId"
			end
			return crafting:CommitCraft(player, requestEnvelope.CraftRequestId)
		elseif definition.IntentType == "ShelterCommit" then
			local shelter = self._services.Shelter
			if shelter == nil then return "Unavailable", nil, "ShelterServiceUnavailable" end
			if not validToken(requestEnvelope.ReservationId, MAX_ENTITY_ID) then
				return "Rejected", nil, "InvalidReservationId"
			end
			return shelter:CommitPlacement(player, requestEnvelope.ReservationId)
		elseif definition.IntentType == "ShelterRepair" then
			local shelter = self._services.Shelter
			if shelter == nil then return "Unavailable", nil, "ShelterServiceUnavailable" end
			if not validToken(requestEnvelope.StructureId, MAX_TARGET_ID)
				or not validToken(requestEnvelope.RepairRequestId, MAX_REQUEST_ID) then
				return "Rejected", nil, "InvalidRepairRequest"
			end
			return shelter:RepairStructure(player, requestEnvelope.StructureId, requestEnvelope.RepairRequestId)
		elseif definition.IntentType == "ShelterPlace" then
			local shelter = self._services.Shelter
			if shelter == nil then return "Unavailable", nil, "ShelterServiceUnavailable" end
			return shelter:ReservePlacement(
				player, definition.BuildableId, requestEnvelope.Placement or definition.Placement, requestEnvelope.RequestId
			)
		end
		return "Rejected", nil, "UnsupportedIntentType"
	end)
	if not dispatchOk then return finish("Unavailable", nil, "InteractionHandlerError") end
	if typeof(status) ~= "string" then
		return finish("Unavailable", nil, "InvalidInteractionServiceResponse")
	end
	return finish(status, result, reason)
end

function TrustedInteractionAdapter:GetInteractionStatus(matchId: string, userId: number, operationId: string)
	if self._context == nil or matchId ~= self._context.MatchId then
		return "Rejected", nil, "MatchIdMismatch"
	end
	for _, record in pairs(self._operations) do
		if record.UserId == userId and record.OperationId == operationId then
			return record.Status, copy(record), record.Reason
		end
	end
	return "Rejected", nil, "OperationNotFound"
end

function TrustedInteractionAdapter:GetReadiness(matchId: string)
	if not self._initialized or self._destroyed or self._context == nil
		or matchId ~= self._context.MatchId then
		return { Ready = false, Reason = "NotInitialized" }
	end
	if self._movementValidator == nil or typeof(self._movementValidator.IsTrusted) ~= "function" then
		return { Ready = false, MatchId = matchId, Reason = "MovementValidatorRequired" }
	end
	local count = 0
	for _ in pairs(self._registry) do count += 1 end
	return { Ready = count > 0, MatchId = matchId, InteractionCount = count }
end

function TrustedInteractionAdapter:DestroyMatch(matchId: string, reason: string)
	if self._context == nil or matchId ~= self._context.MatchId then
		return false, "MatchIdMismatch"
	end
	self._initialized = false
	table.clear(self._registry)
	table.clear(self._operations)
	table.clear(self._lastAction)
	table.clear(self._services)
	self._context = nil
	return true, nil
end

function TrustedInteractionAdapter:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	self._initialized = false
	table.clear(self._registry)
	table.clear(self._operations)
	table.clear(self._lastAction)
	table.clear(self._services)
	self._context = nil
	self.ActionChanged:Destroy()
	return true
end

return TrustedInteractionAdapter