--!strict
-- AFTERLIFE | ShelterService
-- Match-local placement reservations, consume-once BuildableKit transfer and
-- server-owned structure identity. Placement geometry and world writes are
-- delegated to mandatory server adapters; client transforms are never trusted.

local ShelterService = {}
ShelterService.__index = ShelterService

local MAX_ID_LENGTH = 80
local MAX_REQUESTS = 512
local MAX_BUILDABLES = 64
local MAX_DAMAGE_EFFECTS_PER_STRUCTURE = 4096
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

local function isFinite(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function isValidString(value: any, maximum: number?): boolean
	return typeof(value) == "string" and #value > 0 and #value <= (maximum or MAX_ID_LENGTH)
end

local function copy(value: any): any
	if typeof(value) ~= "table" then return value end
	local result = {}
	for key, child in pairs(value) do result[key] = copy(child) end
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
		if not isValidString(value) then return nil, "InvalidStringArrayValue" end
		if seen[value] then return nil, "DuplicateStringArrayValue" end
		if allowed ~= nil and allowed[value] ~= true then return nil, "UnsupportedValue" end
		seen[value] = true
		table.insert(output, value)
	end
	table.sort(output)
	return output, nil
end

local function validateBuildableDefinition(definition: any): (any?, string?)
	if typeof(definition) ~= "table" then return nil, "InvalidBuildableDefinition" end
	if not isValidString(definition.BuildableId)
		or not isValidString(definition.DefinitionVersion)
		or not isValidString(definition.StructureTemplateId)
		or not isValidString(definition.BuildableTokenItemId)
		or not isValidString(definition.RepairTokenItemId) then
		return nil, "InvalidBuildableIdentity"
	end
	if not isFinite(definition.MaximumHealth) or definition.MaximumHealth <= 0
		or not isFinite(definition.RepairAmount) or definition.RepairAmount <= 0 then
		return nil, "InvalidBuildableHealthPolicy"
	end
	for _, field in ipairs({ "MaxPerMatch", "MaxPerPlayer" }) do
		local value = definition[field]
		if not isInteger(value) or value < 1 or value > 10000 then
			return nil, "Invalid" .. field
		end
	end
	local roles, roleReason = validateStringArray(definition.AllowedRoles)
	if roles == nil then return nil, roleReason or "InvalidBuildableRoles" end
	local phases, phaseReason = validateStringArray(definition.AllowedPhases, VALID_PHASES)
	if phases == nil then return nil, phaseReason or "InvalidBuildablePhases" end
	local maps, mapReason = validateStringArray(definition.AllowedMaps)
	if maps == nil then return nil, mapReason or "InvalidBuildableMaps" end
	local regions, regionReason = validateStringArray(definition.AllowedRegions)
	if regions == nil then return nil, regionReason or "InvalidBuildableRegions" end

	return table.freeze({
		BuildableId = definition.BuildableId,
		DefinitionVersion = definition.DefinitionVersion,
		StructureTemplateId = definition.StructureTemplateId,
		BuildableTokenItemId = definition.BuildableTokenItemId,
		RepairTokenItemId = definition.RepairTokenItemId,
		MaximumHealth = definition.MaximumHealth,
		RepairAmount = definition.RepairAmount,
		MaxPerMatch = definition.MaxPerMatch,
		MaxPerPlayer = definition.MaxPerPlayer,
		AllowedRoles = table.freeze(roles),
		AllowedPhases = table.freeze(phases),
		AllowedMaps = table.freeze(maps),
		AllowedRegions = table.freeze(regions),
	}), nil
end

local function validateBuildableCatalog(manifest: any): ({[string]: any}?, string?)
	if typeof(manifest) ~= "table" or typeof(manifest.Buildables) ~= "table" then
		return nil, "BuildableCatalogRequired"
	end
	local count = 0
	for key in pairs(manifest.Buildables) do
		if not isInteger(key) or key < 1 or key > MAX_BUILDABLES then
			return nil, "InvalidBuildableCatalog"
		end
		count += 1
	end
	if count == 0 or count > MAX_BUILDABLES or #manifest.Buildables ~= count then
		return nil, "InvalidBuildableCatalog"
	end
	local definitions = {}
	for _, raw in ipairs(manifest.Buildables) do
		local definition, reason = validateBuildableDefinition(raw)
		if definition == nil then return nil, reason end
		if definitions[definition.BuildableId] ~= nil then return nil, "DuplicateBuildableId" end
		definitions[definition.BuildableId] = definition
	end
	return definitions, nil
end

local function mapsEqual(left: any, right: any): boolean
	if typeof(left) ~= "table" or typeof(right) ~= "table" then return false end
	for key, value in pairs(left) do if right[key] ~= value then return false end end
	for key, value in pairs(right) do if left[key] ~= value then return false end end
	return true
end

local function validateProductionHeader(matchContext: any, manifest: any): (boolean, string?)
	if typeof(matchContext) ~= "table" or typeof(manifest) ~= "table" then
		return false, "MatchContextAndBuildableManifestRequired"
	end
	if not isValidString(matchContext.MapId)
		or not isValidString(matchContext.MapVersion)
		or typeof(matchContext.MapVersionBundle) ~= "table"
		or manifest.MapId ~= matchContext.MapId or manifest.MapVersion ~= matchContext.MapVersion
		or not mapsEqual(manifest.VersionBundle, matchContext.MapVersionBundle)
		or manifest.CatalogVersion ~= matchContext.MapVersionBundle.ShelterRegionSetVersion then
		return false, "BuildableManifestIdentityMismatch"
	end
	if manifest.CatalogStatus ~= "Approved"
		or manifest.RuntimeReady ~= true
		or manifest.NumericTuningApproved ~= true
		or manifest.Purpose ~= "Production"
		or not isInteger(manifest.SchemaVersion) or manifest.SchemaVersion < 1
		or not isValidString(manifest.CatalogVersion)
		or typeof(manifest.VersionBundle) ~= "table" then
		return false, "BuildableCatalogNotProductionReady"
	end
	return true, nil
end

local function isFiniteCFrame(transform: any): boolean
	if typeof(transform) ~= "CFrame" then return false end
	local components = { transform:GetComponents() }
	for _, component in ipairs(components) do
		if not isFinite(component) then return false end
	end
	return true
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

function ShelterService.ValidateBuildableDefinition(definition: any): (any?, string?)
	return validateBuildableDefinition(definition)
end

function ShelterService.ValidateBuildableCatalog(manifest: any): ({[string]: any}?, string?)
	return validateBuildableCatalog(manifest)
end

function ShelterService.ValidateProductionHeader(matchContext: any, manifest: any): (boolean, string?)
	return validateProductionHeader(matchContext, manifest)
end

function ShelterService.GetNonReconcileStatus(status: string): string?
	if status == "Reserved" then return "Reserved" end
	if status == "Succeeded" then return "AlreadyApplied" end
	if status == "Rejected" or status == "Conflict" or status == "Cancelled"
		or status == "Expired" or status == "Compensated" then
		return status
	end
	return nil
end

function ShelterService.GetNonReconcileRepairStatus(status: string): string?
	if status == "Succeeded" then return "AlreadyApplied" end
	if status == "Rejected" or status == "Conflict" then return status end
	return nil
end

function ShelterService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.RunService ~= nil, "RunServiceRequired")
	assert(dependencies.RunService:IsServer() == true, "ServerOnly")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.Workspace ~= nil, "WorkspaceRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	assert(dependencies.MapLoader ~= nil, "MapLoaderRequired")
	assert(dependencies.InventoryService ~= nil, "InventoryServiceRequired")
	assert(dependencies.CraftingService ~= nil, "CraftingServiceRequired")
	assert(dependencies.MovementValidator ~= nil, "MovementValidatorRequired")
	assert(typeof(dependencies.GetPlayerContext) == "function", "GetPlayerContextRequired")
	assert(typeof(dependencies.CanPlaceBuildable) == "function", "CanPlaceBuildablePolicyRequired")
	assert(typeof(dependencies.CanRepairStructure) == "function", "CanRepairStructurePolicyRequired")
	assert(typeof(dependencies.EvaluatePlacement) == "function", "EvaluatePlacementRequired")
	assert(typeof(dependencies.CreateStructure) == "function", "CreateStructureRequired")
	assert(typeof(dependencies.GetStructureByPlacementRequest) == "function", "GetStructureByPlacementRequestRequired")
	assert(typeof(dependencies.ApplyStructureState) == "function", "ApplyStructureStateRequired")
	assert(typeof(dependencies.ConsumeRateLimit) == "function", "ConsumeRateLimitRequired")
	assert(typeof(dependencies.ValidateDamageSource) == "function", "ValidateDamageSourceRequired")
	assert(typeof(dependencies.MapLoader.GetLoadedMap) == "function", "MapLoaderInterfaceRequired")
	assert(typeof(dependencies.InventoryService.HasItem) == "function", "InventoryHasItemInterfaceRequired")
	assert(typeof(dependencies.InventoryService.GetInventorySnapshot) == "function", "InventorySnapshotInterfaceRequired")
	assert(typeof(dependencies.InventoryService.ApplyInventoryTransaction) == "function", "InventoryTransactionInterfaceRequired")
	assert(typeof(dependencies.InventoryService.GetTransactionStatus) == "function", "InventoryStatusInterfaceRequired")
	assert(typeof(dependencies.CraftingService.GetCraftStatus) == "function", "CraftStatusInterfaceRequired")
	assert(typeof(dependencies.MovementValidator.IsTrusted) == "function", "MovementTrustInterfaceRequired")
	assert(typeof(dependencies.Players.GetPlayerByUserId) == "function", "PlayerLookupInterfaceRequired")
	assert(typeof(dependencies.Workspace.Raycast) == "function", "WorldRaycastInterfaceRequired")

	local policy = dependencies.Policy
	assert(typeof(policy) == "table", "ShelterPolicyRequired")
	assert(isFinite(policy.ReservationLifetimeSeconds)
		and policy.ReservationLifetimeSeconds > 0
		and policy.ReservationLifetimeSeconds <= 3600, "InvalidReservationLifetimeSeconds")
	assert(isInteger(policy.MaxClientRequestIdLength)
		and policy.MaxClientRequestIdLength >= 1 and policy.MaxClientRequestIdLength <= 128,
		"InvalidMaxClientRequestIdLength")
	assert(isInteger(policy.MaxReservationsPerPlayer) and policy.MaxReservationsPerPlayer >= 1,
		"InvalidMaxReservationsPerPlayer")
	assert(isInteger(policy.MaxRepairOperationsPerPlayer) and policy.MaxRepairOperationsPerPlayer >= 1,
		"InvalidMaxRepairOperationsPerPlayer")
	assert(isInteger(policy.MaxRevisionRetries) and policy.MaxRevisionRetries >= 0,
		"InvalidMaxRevisionRetries")

	local self = setmetatable({}, ShelterService)
	self._runService = dependencies.RunService
	self._players = dependencies.Players
	self._workspace = dependencies.Workspace
	self._http = dependencies.HttpService
	self._mapLoader = dependencies.MapLoader
	self._inventory = dependencies.InventoryService
	self._crafting = dependencies.CraftingService
	self._movement = dependencies.MovementValidator
	self._getPlayerContext = dependencies.GetPlayerContext
	self._canPlaceBuildable = dependencies.CanPlaceBuildable
	self._canRepairStructure = dependencies.CanRepairStructure
	self._evaluatePlacement = dependencies.EvaluatePlacement
	self._createStructure = dependencies.CreateStructure
	self._getStructureByPlacementRequest = dependencies.GetStructureByPlacementRequest
	self._applyStructureState = dependencies.ApplyStructureState
	self._consumeRateLimit = dependencies.ConsumeRateLimit
	self._validateDamageSource = dependencies.ValidateDamageSource
	self._policy = table.freeze(table.clone(policy))
	self._clock = dependencies.Clock or os.clock
	assert(typeof(self._clock) == "function", "InvalidClock")
	self._logger = dependencies.Logger
	assert(self._logger == nil or typeof(self._logger) == "function", "InvalidLogger")
	self._active = nil
	self._reservationsById = {}
	self._requestsByPlayer = {}
	self._requestCounts = {}
	self._reservedBySlot = {}
	self._kitClaimsByCraftOperationId = {}
	self._structuresById = {}
	self._structuresByPlacementRequest = {}
	self._structureBySlot = {}
	self._damageByEffectId = {}
	self._repairsByOperationId = {}
	self._repairRequestsByPlayer = {}
	self._repairCounts = {}
	self._destroyed = false
	return self
end

function ShelterService:_log(eventName: string, reason: string?)
	if typeof(self._logger) == "function" then
		task.defer(function() pcall(self._logger, eventName, reason) end)
	end
end

function ShelterService:_getContext(player: Player): (any?, string?)
	local ok, context = pcall(self._getPlayerContext, player)
	if not ok or typeof(context) ~= "table" then return nil, "PlayerContextUnavailable" end
	if context.UserId ~= player.UserId or context.InMatch ~= true
		or not isValidString(context.MatchId) or not isValidString(context.MapId)
		or not isValidString(context.MapVersion) or typeof(context.MapVersionBundle) ~= "table"
		or not isValidString(context.Phase)
		or not isValidString(context.Role) then
		return nil, "InvalidPlayerContext"
	end
	return context, nil
end

function ShelterService:Initialize(matchContext: any, manifest: any)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if self._active ~= nil then return "Conflict", nil, "AlreadyInitialized" end
	local headerOk, headerReason = validateProductionHeader(matchContext, manifest)
	if not headerOk then
		return if headerReason == "BuildableManifestIdentityMismatch" then "Rejected" else "Unavailable",
			nil, headerReason
	end
	local definitions, catalogReason = validateBuildableCatalog(manifest)
	if definitions == nil then return "Rejected", nil, catalogReason end
	local mapModel, mapReason = self._mapLoader:GetLoadedMap(matchContext.MatchId)
	if mapModel == nil or not mapModel:IsA("Model") then
		return "Unavailable", nil, mapReason or "LoadedMapUnavailable"
	end
	self._active = {
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = matchContext.MapVersion,
		MapModel = mapModel,
		CatalogVersion = manifest.CatalogVersion,
		SchemaVersion = manifest.SchemaVersion,
		Buildables = definitions,
		BuildableCount = 0,
	}
	for _ in pairs(definitions) do self._active.BuildableCount += 1 end
	local status, snapshot, reason = self:GetReadiness(matchContext.MatchId)
	if status ~= "Ready" then
		self._active = nil
		return "Unavailable", nil, reason or "ShelterReadinessFailed"
	end
	return "Ready", snapshot, nil
end

function ShelterService:GetReadiness(matchId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	local active = self._active
	if active == nil then return "Unavailable", nil, "ShelterServiceNotInitialized" end
	if active.MatchId ~= matchId then return "Rejected", nil, "MatchContextMismatch" end
	if active.MapModel.Parent == nil then return "Unavailable", nil, "ActiveMapUnavailable" end
	return "Ready", table.freeze({
		MatchId = active.MatchId,
		MapId = active.MapId,
		MapVersion = active.MapVersion,
		CatalogVersion = active.CatalogVersion,
		BuildableCount = active.BuildableCount,
	}), nil
end

function ShelterService:_definition(buildableId: string): (any?, string?)
	local active = self._active
	if active == nil then return nil, "ShelterServiceNotInitialized" end
	local definition = active.Buildables[buildableId]
	if definition == nil then return nil, "BuildableNotFound" end
	return definition, nil
end

function ShelterService:_validatePlan(context: any, definition: any, rawPlan: any): (any?, string?)
	local active = self._active
	if active == nil or typeof(rawPlan) ~= "table" then return nil, "PlacementPlanUnavailable" end
	if rawPlan.MapId ~= context.MapId or rawPlan.MapVersion ~= context.MapVersion
		or rawPlan.StructureTemplateId ~= definition.StructureTemplateId then
		return nil, "PlacementPlanIdentityMismatch"
	end
	if not isValidString(rawPlan.RegionId) or not table.find(definition.AllowedRegions, rawPlan.RegionId) then
		return nil, "PlacementRegionNotAllowed"
	end
	if not isValidString(rawPlan.PlacementSlotKey, 128)
		or not isValidString(rawPlan.Fingerprint, 128)
		or not isFiniteCFrame(rawPlan.Transform) then
		return nil, "InvalidNormalizedPlacementPlan"
	end
	return table.freeze({
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		BuildableId = definition.BuildableId,
		DefinitionVersion = definition.DefinitionVersion,
		StructureTemplateId = definition.StructureTemplateId,
		RegionId = rawPlan.RegionId,
		PlacementSlotKey = rawPlan.PlacementSlotKey,
		Fingerprint = rawPlan.Fingerprint,
		Transform = rawPlan.Transform,
		Metadata = if typeof(rawPlan.Metadata) == "table" then table.freeze(copy(rawPlan.Metadata)) else nil,
	}), nil
end

function ShelterService:_countBuildable(buildableId: string, userId: number?): number
	local count = 0
	for _, structure in pairs(self._structuresById) do
		if structure.BuildableId == buildableId and (userId == nil or structure.OwnerUserId == userId)
			and structure.State ~= "Destroyed" then
			count += 1
		end
	end
	for _, reservation in pairs(self._reservationsById) do
		if reservation.BuildableId == buildableId and (userId == nil or reservation.UserId == userId)
			and (reservation.Status == "Reserved" or reservation.Status == "Committing"
				or reservation.Status == "Pending" or reservation.Status == "CompensationRequired") then
			count += 1
		end
	end
	return count
end

function ShelterService:_authorizePlacement(
	player: Player,
	context: any,
	definition: any,
	placementIntent: any,
	consumeRateLimit: boolean
): (any?, string?)
	local active = self._active
	if active == nil or context.MatchId ~= active.MatchId
		or context.MapId ~= active.MapId or context.MapVersion ~= active.MapVersion then
		return nil, "MatchContextMismatch"
	end
	if not table.find(definition.AllowedMaps, context.MapId) then return nil, "BuildableNotAllowedOnMap" end
	if not table.find(definition.AllowedRoles, context.Role) then return nil, "RoleNotAuthorized" end
	if not table.find(definition.AllowedPhases, context.Phase) then return nil, "PhaseNotAllowed" end
	if self:_countBuildable(definition.BuildableId) >= definition.MaxPerMatch then
		return nil, "MatchBuildableLimitReached"
	end
	if self:_countBuildable(definition.BuildableId, player.UserId) >= definition.MaxPerPlayer then
		return nil, "PlayerBuildableLimitReached"
	end

	local policyOk, allowed, reason = pcall(self._canPlaceBuildable, player, context, definition)
	if not policyOk or allowed ~= true then
		return nil, if policyOk then tostring(reason or "BuildableNotAllowed") else "BuildablePolicyError"
	end
	local movementOk, trusted, movementReason = pcall(self._movement.IsTrusted, self._movement, player)
	if not movementOk or trusted ~= true then
		return nil, if movementOk then tostring(movementReason or "MovementUntrusted") else "MovementValidatorError"
	end
	local character, root, humanoid = getCharacterParts(player)
	if character == nil or root == nil or humanoid == nil or humanoid.Health <= 0 then
		return nil, "CharacterUnavailable"
	end

	local hasItemCallOk, itemStatus, hasKit, itemReason = pcall(
		self._inventory.HasItem,
		self._inventory,
		player,
		definition.BuildableTokenItemId,
		1
	)
	if not hasItemCallOk then return nil, "InventoryHasItemCallFailed" end
	if itemStatus ~= "Succeeded" or hasKit ~= true then
		return nil, if itemStatus == "Succeeded" then "BuildableKitUnavailable"
			else tostring(itemReason or "InventoryUnavailable")
	end

	local ok, rawPlan = pcall(
		self._evaluatePlacement,
		player,
		context,
		definition,
		placementIntent,
		active.MapModel,
		self._structuresBySlot,
		self._reservedBySlot
	)
	if not ok or rawPlan == nil then return nil, "PlacementValidationFailed" end
	local plan, planReason = self:_validatePlan(context, definition, rawPlan)
	if plan == nil then return nil, planReason end
	if consumeRateLimit then
		local rateOk, rateAllowed, rateReason = pcall(self._consumeRateLimit, player, context, self._clock())
		if not rateOk or rateAllowed ~= true then
			return nil, if rateOk then tostring(rateReason or "RateLimited") else "RateLimitUnavailable"
		end
	end
	return plan, nil
end

function ShelterService:_previewSnapshot(definition: any, plan: any, inventoryStatus: string?)
	return table.freeze({
		BuildableId = definition.BuildableId,
		DefinitionVersion = definition.DefinitionVersion,
		StructureTemplateId = definition.StructureTemplateId,
		MapId = plan.MapId,
		MapVersion = plan.MapVersion,
		RegionId = plan.RegionId,
		PlacementSlotKey = plan.PlacementSlotKey,
		Transform = plan.Transform,
		InventoryStatus = inventoryStatus,
	})
end

function ShelterService:CanPlace(player: any, buildableId: string, placementIntent: any)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return "Rejected", nil, "InvalidPlayer"
	end
	if not isValidString(buildableId) then return "Rejected", nil, "InvalidBuildableId" end
	local context, contextReason = self:_getContext(player)
	if context == nil then return "Rejected", nil, contextReason end
	local definition, definitionReason = self:_definition(buildableId)
	if definition == nil then return "Rejected", nil, definitionReason end
	local plan, reason = self:_authorizePlacement(player, context, definition, placementIntent, false)
	if plan == nil then return "Rejected", nil, reason end
	return "Allowed", self:_previewSnapshot(definition, plan, "Available"), nil
end

function ShelterService:_snapshotReservation(reservation: any)
	return table.freeze({
		ReservationId = reservation.ReservationId,
		PlacementRequestId = reservation.PlacementRequestId,
		ClientRequestId = reservation.ClientRequestId,
		UserId = reservation.UserId,
		MatchId = reservation.MatchId,
		MapId = reservation.MapId,
		MapVersion = reservation.MapVersion,
		BuildableId = reservation.BuildableId,
		DefinitionVersion = reservation.DefinitionVersion,
		BuildableTokenItemId = reservation.BuildableTokenItemId,
		RepairTokenItemId = reservation.RepairTokenItemId,
		MaximumHealth = reservation.MaximumHealth,
		RepairAmount = reservation.RepairAmount,
		BuildableKitOperationId = reservation.BuildableKitOperationId,
		PlacementOperationId = reservation.PlacementOperationId,
		StructureId = reservation.StructureId,
		RegionId = reservation.Plan.RegionId,
		PlacementSlotKey = reservation.Plan.PlacementSlotKey,
		Transform = reservation.Plan.Transform,
		Status = reservation.Status,
		InventoryStatus = reservation.InventoryStatus,
		StructureStatus = reservation.StructureStatus,
		CompensationStatus = reservation.CompensationStatus,
		ExpiresAt = reservation.ExpiresAt,
		CreatedAt = reservation.CreatedAt,
		CommittedAt = reservation.CommittedAt,
		Reason = reservation.Reason,
	})
end

function ShelterService:_releaseReservationSlot(reservation: any)
	local active = self._active
	if active == nil then return end
	if self._reservedBySlot[reservation.Plan.PlacementSlotKey] == reservation.PlacementRequestId then
		self._reservedBySlot[reservation.Plan.PlacementSlotKey] = nil
	end
end

function ShelterService:_expireReservation(reservation: any, now: number)
	if reservation.Status == "Reserved" and reservation.ExpiresAt <= now then
		reservation.Status = "Expired"
		reservation.Reason = "PlacementReservationExpired"
		self:_releaseReservationSlot(reservation)
		return true
	end
	return false
end

function ShelterService:ReservePlacement(player: any, buildableId: string, placementIntent: any, clientRequestId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return "Rejected", nil, "InvalidPlayer"
	end
	if not isValidString(buildableId)
		or not isValidString(clientRequestId, self._policy.MaxClientRequestIdLength) then
		return "Rejected", nil, "InvalidPlacementRequest"
	end
	-- The client request ID is an immutable idempotency key. Return its original
	-- reservation before rerunning geometry or HasItem checks: a reserved slot
	-- would otherwise make an identical replay appear unavailable.
	local priorRequests = self._requestsByPlayer[player.UserId]
	local prior = if priorRequests ~= nil then priorRequests[clientRequestId] else nil
	if prior ~= nil then
		if prior.BuildableId ~= buildableId then return "Conflict", nil, "ClientRequestPayloadConflict" end
		local existing = self._reservationsById[prior.ReservationId]
		if existing == nil then return "Unavailable", nil, "PlacementReservationMissing" end
		self:_expireReservation(existing, self._clock())
		if existing.Status == "Succeeded" then
			return "AlreadyApplied", self:_structureSnapshot(existing.StructureId), nil
		end
		if existing.Status == "Pending" or existing.Status == "Committing"
			or existing.Status == "CompensationRequired" then
			return self:_reconcile(existing)
		end
		if existing.Status == "Reserved" then
			return "AlreadyReserved", self:_snapshotReservation(existing), nil
		end
		return existing.Status, self:_snapshotReservation(existing), existing.Reason
	end
	local context, contextReason = self:_getContext(player)
	if context == nil then return "Rejected", nil, contextReason end
	local definition, definitionReason = self:_definition(buildableId)
	if definition == nil then return "Rejected", nil, definitionReason end
	local plan, planReason = self:_authorizePlacement(player, context, definition, placementIntent, true)
	if plan == nil then return "Rejected", nil, planReason end

	local fingerprint = table.concat({
		context.MatchId, context.MapId, tostring(context.MapVersion),
		definition.BuildableId, definition.DefinitionVersion, plan.Fingerprint,
	}, "|")
	local requests = self._requestsByPlayer[player.UserId]
	local previous = if requests ~= nil then requests[clientRequestId] else nil
	if previous ~= nil then
		if previous.Fingerprint ~= fingerprint then return "Conflict", nil, "ClientRequestPayloadConflict" end
		local existing = self._reservationsById[previous.ReservationId]
		if existing == nil then return "Unavailable", nil, "PlacementReservationMissing" end
		self:_expireReservation(existing, self._clock())
		return if existing.Status == "Reserved" then "AlreadyReserved" else existing.Status,
			self:_snapshotReservation(existing), existing.Reason
	end

	local currentCount = self._requestCounts[player.UserId] or 0
	if currentCount >= self._policy.MaxReservationsPerPlayer then
		return "Unavailable", nil, "PlacementReservationLedgerFull"
	end
	-- The placement evaluator and injected policies may yield. Recheck state,
	-- caps, slot ownership and client request identity before committing a lease.
	local latestContext, latestContextReason = self:_getContext(player)
	if latestContext == nil or latestContext.MatchId ~= context.MatchId
		or latestContext.MapId ~= context.MapId or latestContext.MapVersion ~= context.MapVersion then
		return "Conflict", nil, latestContextReason or "PlacementContextChanged"
	end
	local latestRequests = self._requestsByPlayer[player.UserId]
	local raced = if latestRequests ~= nil then latestRequests[clientRequestId] else nil
	if raced ~= nil then
		if raced.Fingerprint ~= fingerprint then return "Conflict", nil, "ClientRequestPayloadConflict" end
		local existing = self._reservationsById[raced.ReservationId]
		if existing == nil then return "Unavailable", nil, "PlacementReservationMissing" end
		return "AlreadyReserved", self:_snapshotReservation(existing), nil
	end
	local now = self._clock()
	local existingSlot = self._reservedBySlot[plan.PlacementSlotKey]
	if existingSlot ~= nil then return "Conflict", nil, "PlacementSlotAlreadyReserved" end
	if self._structureBySlot[plan.PlacementSlotKey] ~= nil then return "Rejected", nil, "PlacementSlotOccupied" end
	if self:_countBuildable(buildableId) >= definition.MaxPerMatch
		or self:_countBuildable(buildableId, player.UserId) >= definition.MaxPerPlayer then
		return "Rejected", nil, "BuildableLimitChanged"
	end
	local latestCount = self._requestCounts[player.UserId] or 0
	if latestCount >= self._policy.MaxReservationsPerPlayer then
		return "Unavailable", nil, "PlacementReservationLedgerFull"
	end
	local guidOk, guid = pcall(self._http.GenerateGUID, self._http, false)
	if not guidOk or not isValidString(guid, 64) then return "Unavailable", nil, "PlacementRequestIdUnavailable" end
	local reservation = {
		ReservationId = "reservation:" .. guid,
		PlacementRequestId = "placement:" .. guid,
		ClientRequestId = clientRequestId,
		UserId = player.UserId,
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		BuildableId = definition.BuildableId,
		DefinitionVersion = definition.DefinitionVersion,
		BuildableTokenItemId = definition.BuildableTokenItemId,
		RepairTokenItemId = definition.RepairTokenItemId,
		MaximumHealth = definition.MaximumHealth,
		RepairAmount = definition.RepairAmount,
		BuildableKitOperationId = nil,
		PlacementOperationId = "placement-consume:" .. guid,
		CompensationOperationId = "placement-refund:" .. guid,
		StructureId = "structure:" .. guid,
		Plan = plan,
		Status = "Reserved",
		InventoryStatus = "NotStarted",
		StructureStatus = "NotStarted",
		CompensationStatus = "NotRequired",
		ExpiresAt = now + self._policy.ReservationLifetimeSeconds,
		CreatedAt = now,
		CommittedAt = nil,
		Reason = nil,
	}
	self._reservationsById[reservation.ReservationId] = reservation
	self._reservedBySlot[plan.PlacementSlotKey] = reservation.PlacementRequestId
	if requests == nil then
		requests = {}
		self._requestsByPlayer[player.UserId] = requests
	end
	requests[clientRequestId] = {
		Fingerprint = fingerprint,
		BuildableId = buildableId,
		ReservationId = reservation.ReservationId,
	}
	self._requestCounts[player.UserId] = currentCount + 1
	return "Reserved", self:_snapshotReservation(reservation), nil
end

function ShelterService:_validCraftKit(player: Player, reservation: any, craftOperationId: string): (boolean, string?)
	if not isValidString(craftOperationId, 128) then return false, "InvalidBuildableKitOperationId" end
	local statusCallOk, status, snapshot, reason = pcall(
		self._crafting.GetCraftStatus,
		self._crafting,
		reservation.MatchId,
		player.UserId,
		craftOperationId
	)
	if not statusCallOk then return false, "CraftStatusUnavailable" end
	if status ~= "AlreadyApplied" and status ~= "Succeeded" then
		return false, if status == "Pending" or status == "Unavailable"
			then "BuildableKitCraftPending" else tostring(reason or "BuildableKitCraftNotCommitted")
	end
	if typeof(snapshot) ~= "table" or snapshot.CraftOperationId ~= craftOperationId
		or snapshot.UserId ~= player.UserId or snapshot.MatchId ~= reservation.MatchId
		or snapshot.MapId ~= reservation.MapId or snapshot.MapVersion ~= reservation.MapVersion then
		return false, "BuildableKitCraftIdentityMismatch"
	end
	local matchingQuantity = 0
	for _, output in ipairs(snapshot.Outputs or {}) do
		if output.ItemId == reservation.BuildableTokenItemId then
			matchingQuantity += output.Quantity
		end
	end
	if matchingQuantity ~= 1 then return false, "BuildableKitCraftOutputMismatch" end
	return true, nil
end

function ShelterService:_releaseKitClaim(reservation: any)
	local operationId = reservation.BuildableKitOperationId
	if operationId ~= nil and self._kitClaimsByCraftOperationId[operationId] == reservation.PlacementRequestId then
		self._kitClaimsByCraftOperationId[operationId] = nil
	end
end

function ShelterService:_operationSnapshot(reservation: any)
	return self:_snapshotReservation(reservation)
end

function ShelterService:_finishRejected(reservation: any, reason: string): (string, any?, string?)
	reservation.Status = "Rejected"
	reservation.Reason = reason
	reservation.InventoryStatus = if reservation.InventoryStatus == "NotStarted"
		then "Rejected" else reservation.InventoryStatus
	self:_releaseReservationSlot(reservation)
	self:_releaseKitClaim(reservation)
	return "Rejected", self:_operationSnapshot(reservation), reason
end

function ShelterService:_createCompensationObligation(reservation: any, reason: string)
	reservation.Status = "CompensationRequired"
	reservation.CompensationStatus = "Pending"
	reservation.Reason = reason
	reservation.StructureStatus = "Rejected"
	self:_log("PlacementCompensationRequired", reason)
	return "Pending", self:_operationSnapshot(reservation), "PlacementCompensationRequired"
end

function ShelterService:_applyCompensation(reservation: any): (string, any?, string?)
	local player = self._players:GetPlayerByUserId(reservation.UserId)
	if player == nil then
		reservation.Status = "CompensationRequired"
		reservation.CompensationStatus = "Pending"
		reservation.Reason = "PlayerUnavailableForCompensation"
		return "Pending", self:_operationSnapshot(reservation), reservation.Reason
	end

	local ledgerOk, ledgerStatus, ledgerSnapshot, ledgerReason = pcall(
		self._inventory.GetTransactionStatus,
		self._inventory,
		player,
		reservation.CompensationOperationId
	)
	if not ledgerOk then
		reservation.Status = "CompensationRequired"
		reservation.CompensationStatus = "Pending"
		reservation.Reason = "CompensationStatusCallFailed"
		return "Pending", self:_operationSnapshot(reservation), reservation.Reason
	end
	if ledgerStatus == "Succeeded" or ledgerStatus == "AlreadyApplied" then
		reservation.Status = "Compensated"
		reservation.CompensationStatus = "Succeeded"
		reservation.CompensationInventoryRevision = if typeof(ledgerSnapshot) == "table"
			then ledgerSnapshot.Revision else nil
		reservation.Reason = "StructureCreationFailedKitReturned"
		self:_releaseReservationSlot(reservation)
		self:_releaseKitClaim(reservation)
		return "Compensated", self:_operationSnapshot(reservation), reservation.Reason
	end
	if ledgerStatus == "Rejected" and ledgerReason ~= "NotFound" then
		reservation.Status = "CompensationRequired"
		reservation.CompensationStatus = "Rejected"
		reservation.Reason = tostring(ledgerReason or "CompensationRejected")
		self:_log("PlacementCompensationRejected", reservation.Reason)
		return "Pending", self:_operationSnapshot(reservation), "PlacementCompensationRejected"
	end
	if ledgerStatus ~= "Rejected" or ledgerReason ~= "NotFound" then
		reservation.Status = "CompensationRequired"
		reservation.CompensationStatus = "Pending"
		reservation.Reason = tostring(ledgerReason or ledgerStatus or "CompensationOutcomeUnknown")
		return "Pending", self:_operationSnapshot(reservation), reservation.Reason
	end

	for attempt = 0, self._policy.MaxRevisionRetries do
		local snapshotOk, status, snapshot, reason = pcall(
			self._inventory.GetInventorySnapshot,
			self._inventory,
			player
		)
		if not snapshotOk or status ~= "Succeeded"
			or typeof(snapshot) ~= "table" or not isInteger(snapshot.Revision) then
			reservation.Status = "CompensationRequired"
			reservation.CompensationStatus = "Pending"
			reservation.Reason = if snapshotOk then tostring(reason or "CompensationInventoryUnavailable")
				else "CompensationInventoryCallFailed"
			return "Pending", self:_operationSnapshot(reservation), reservation.Reason
		end
		local applyOk, applyStatus, updated, applyReason = pcall(
			self._inventory.ApplyInventoryTransaction,
			self._inventory,
			player,
			reservation.CompensationOperationId,
			snapshot.Revision,
			{},
			{ { ItemId = reservation.BuildableTokenItemId, Quantity = 1 } },
			"ShelterService.Compensation",
			{
				PlacementRequestId = reservation.PlacementRequestId,
				OriginalOperationId = reservation.PlacementOperationId,
				BuildableId = reservation.BuildableId,
			}
		)
		if not applyOk then
			reservation.Status = "CompensationRequired"
			reservation.CompensationStatus = "Pending"
			reservation.Reason = "CompensationTransactionCallFailed"
			return "Pending", self:_operationSnapshot(reservation), reservation.Reason
		end
		if applyStatus == "Succeeded" or applyStatus == "AlreadyApplied" then
			reservation.Status = "Compensated"
			reservation.CompensationStatus = "Succeeded"
			reservation.CompensationInventoryRevision = if typeof(updated) == "table" then updated.Revision else nil
			reservation.Reason = "StructureCreationFailedKitReturned"
			self:_releaseReservationSlot(reservation)
			self:_releaseKitClaim(reservation)
			return "Compensated", self:_operationSnapshot(reservation), nil
		end
		if applyStatus == "Conflict" and applyReason == "InventoryRevisionConflict" then
			if attempt < self._policy.MaxRevisionRetries then continue end
			reservation.Status = "CompensationRequired"
			reservation.CompensationStatus = "Pending"
			reservation.Reason = "CompensationRevisionRetryBudgetExhausted"
			return "Pending", self:_operationSnapshot(reservation), reservation.Reason
		end
		reservation.Status = "CompensationRequired"
		reservation.CompensationStatus = if applyStatus == "Rejected" then "Rejected" else "Pending"
		reservation.Reason = tostring(applyReason or applyStatus or "CompensationOutcomeUnknown")
		return "Pending", self:_operationSnapshot(reservation), reservation.Reason
	end
	return "Pending", self:_operationSnapshot(reservation), "CompensationRevisionRetryBudgetExhausted"
end

function ShelterService:_completeStructure(reservation: any, structureModel: any): (string, any?, string?)
	local active = self._active
	if typeof(structureModel) ~= "Instance" or not structureModel:IsA("Model")
		or active == nil or not structureModel:IsDescendantOf(active.MapModel) then
		return self:_createCompensationObligation(reservation, "CreatedStructureNotInActiveMap")
	end
	local record = self._structuresById[reservation.StructureId]
	if record == nil then
		record = {
			StructureId = reservation.StructureId,
			PlacementRequestId = reservation.PlacementRequestId,
			OwnerUserId = reservation.UserId,
			MatchId = reservation.MatchId,
			MapId = reservation.MapId,
			MapVersion = reservation.MapVersion,
			BuildableId = reservation.BuildableId,
			DefinitionVersion = reservation.DefinitionVersion,
			BuildableTokenItemId = reservation.BuildableTokenItemId,
			StructureTemplateId = reservation.Plan.StructureTemplateId,
			RegionId = reservation.Plan.RegionId,
			PlacementSlotKey = reservation.Plan.PlacementSlotKey,
			Model = structureModel,
			MaximumHealth = reservation.MaximumHealth,
			RepairAmount = reservation.RepairAmount,
			RepairTokenItemId = reservation.RepairTokenItemId,
			Health = reservation.MaximumHealth,
			Revision = 1,
			DamageEffectCount = 0,
			MutationInProgress = nil,
			PendingDamageEffectId = nil,
			State = "Active",
			DamageEffects = {},
		}
		self._structuresById[record.StructureId] = record
		self._structuresByPlacementRequest[record.PlacementRequestId] = record.StructureId
		self._structureBySlot[record.PlacementSlotKey] = record.StructureId
	end
	local applyOk, applied, applyReason = pcall(
		self._applyStructureState,
		structureModel,
		{
			StructureId = record.StructureId,
			PlacementRequestId = record.PlacementRequestId,
			BuildableId = record.BuildableId,
			DefinitionVersion = record.DefinitionVersion,
			OwnerUserId = record.OwnerUserId,
			MaximumHealth = record.MaximumHealth,
			Health = record.Health,
			Revision = record.Revision,
			State = record.State,
		}
	)
	if not applyOk or (applied ~= true and applied ~= "AlreadyApplied") then
		reservation.Status = "Pending"
		reservation.StructureStatus = "Pending"
		reservation.Reason = if applyOk then tostring(applyReason or "StructureStateApplyPending")
			else "StructureStateApplyError"
		return "Pending", self:_operationSnapshot(reservation), reservation.Reason
	end
	reservation.Status = "Succeeded"
	reservation.StructureStatus = "Succeeded"
	reservation.CommittedAt = self._clock()
	reservation.Reason = nil
	self:_releaseReservationSlot(reservation)
	return "Committed", table.freeze({
		StructureId = record.StructureId,
		PlacementRequestId = record.PlacementRequestId,
		MatchId = record.MatchId,
		MapId = record.MapId,
		MapVersion = record.MapVersion,
		BuildableId = record.BuildableId,
		RegionId = record.RegionId,
		OwnerUserId = record.OwnerUserId,
		Health = record.Health,
		MaximumHealth = record.MaximumHealth,
		Revision = record.Revision,
		State = record.State,
	}), nil
end

function ShelterService:_ensureStructure(reservation: any): (string, any?, string?)
	local active = self._active
	if active == nil or active.MatchId ~= reservation.MatchId then
		reservation.Status = "Pending"
		reservation.StructureStatus = "Unavailable"
		reservation.Reason = "ActiveMapUnavailableForPlacementRecovery"
		return "Pending", self:_operationSnapshot(reservation), reservation.Reason
	end
	local resolveOk, resolveStatus, existingModel, resolveReason = pcall(
		self._getStructureByPlacementRequest,
		reservation.MatchId,
		reservation.PlacementRequestId,
		reservation.StructureId,
		active.MapModel
	)
	if resolveOk and (resolveStatus == "Succeeded" or resolveStatus == "AlreadyApplied")
		and existingModel ~= nil then
		return self:_completeStructure(reservation, existingModel)
	end
	if not resolveOk or resolveStatus == "Pending" or resolveStatus == "Unavailable" then
		reservation.Status = "Pending"
		reservation.StructureStatus = "Pending"
		reservation.Reason = if resolveOk then tostring(resolveReason or resolveStatus)
			else "StructureLookupCallFailed"
		return "Pending", self:_operationSnapshot(reservation), reservation.Reason
	end

	local createOk, createStatus, createdModel, createReason = pcall(
		self._createStructure,
		reservation.PlacementRequestId,
		reservation.StructureId,
		active.MapModel,
		reservation.BuildableId,
		reservation.DefinitionVersion,
		reservation.Plan
	)
	if not createOk then
		reservation.Status = "Pending"
		reservation.StructureStatus = "Pending"
		reservation.Reason = "StructureCreationCallFailed"
		return "Pending", self:_operationSnapshot(reservation), reservation.Reason
	end
	if createStatus == "Succeeded" or createStatus == "AlreadyApplied" then
		return self:_completeStructure(reservation, createdModel)
	end
	if createStatus == "Rejected" then
		return self:_createCompensationObligation(reservation, tostring(createReason or "StructureCreationRejected"))
	end
	reservation.Status = "Pending"
	reservation.StructureStatus = createStatus or "Pending"
	reservation.Reason = tostring(createReason or "StructureCreationOutcomeUnknown")
	return "Pending", self:_operationSnapshot(reservation), reservation.Reason
end

function ShelterService:_applyConsumption(reservation: any, player: Player): (string, any?, string?)
	for attempt = 0, self._policy.MaxRevisionRetries do
		local snapshotOk, status, inventorySnapshot, reason = pcall(
			self._inventory.GetInventorySnapshot,
			self._inventory,
			player
		)
		if not snapshotOk or status ~= "Succeeded"
			or typeof(inventorySnapshot) ~= "table" or not isInteger(inventorySnapshot.Revision) then
			reservation.Status = "Pending"
			reservation.InventoryStatus = "Unavailable"
			reservation.Reason = if snapshotOk then tostring(reason or "InventorySnapshotUnavailable")
				else "InventorySnapshotCallFailed"
			return "Pending", self:_operationSnapshot(reservation), reservation.Reason
		end
		local applyOk, applyStatus, updated, applyReason = pcall(
			self._inventory.ApplyInventoryTransaction,
			self._inventory,
			player,
			reservation.PlacementOperationId,
			inventorySnapshot.Revision,
			{ { ItemId = reservation.BuildableTokenItemId, Quantity = 1 } },
			{},
			"ShelterService",
			{
				PlacementRequestId = reservation.PlacementRequestId,
				BuildableKitOperationId = reservation.BuildableKitOperationId,
				BuildableId = reservation.BuildableId,
				StructureId = reservation.StructureId,
			}
		)
		if not applyOk then
			reservation.Status = "Pending"
			reservation.InventoryStatus = "Unavailable"
			reservation.Reason = "BuildableKitTransactionCallFailed"
			return "Pending", self:_operationSnapshot(reservation), reservation.Reason
		end
		reservation.InventoryStatus = applyStatus
		if applyStatus == "Succeeded" or applyStatus == "AlreadyApplied" then
			reservation.InventoryStatus = "Succeeded"
			reservation.InventoryRevision = if typeof(updated) == "table" then updated.Revision else nil
			reservation.CommittedAt = self._clock()
			return self:_ensureStructure(reservation)
		end
		if applyStatus == "Conflict" and applyReason == "InventoryRevisionConflict" then
			if attempt < self._policy.MaxRevisionRetries then continue end
			reservation.Status = "Pending"
			reservation.Reason = "PlacementRevisionRetryBudgetExhausted"
			return "Pending", self:_operationSnapshot(reservation), reservation.Reason
		end
		if applyStatus == "Rejected" or applyStatus == "Conflict" then
			return self:_finishRejected(reservation, tostring(applyReason or applyStatus))
		end
		reservation.Status = "Pending"
		reservation.Reason = tostring(applyReason or applyStatus or "PlacementInventoryOutcomeUnknown")
		return "Pending", self:_operationSnapshot(reservation), reservation.Reason
	end
	reservation.Status = "Pending"
	reservation.Reason = "PlacementRevisionRetryBudgetExhausted"
	return "Pending", self:_operationSnapshot(reservation), reservation.Reason
end

function ShelterService:_reconcile(reservation: any): (string, any?, string?)
	self:_expireReservation(reservation, self._clock())
	local nonReconcileStatus = ShelterService.GetNonReconcileStatus(reservation.Status)
	if nonReconcileStatus ~= nil then
		local result = if nonReconcileStatus == "AlreadyApplied" and reservation.Status == "Succeeded"
			then self:_structureSnapshot(reservation.StructureId) else self:_operationSnapshot(reservation)
		return nonReconcileStatus, result, reservation.Reason
	end
	if reservation.Status == "CompensationRequired" then
		return self:_applyCompensation(reservation)
	end
	if reservation.InventoryStatus == "Succeeded" then
		return self:_ensureStructure(reservation)
	end
	local player = self._players:GetPlayerByUserId(reservation.UserId)
	if player == nil then return "Pending", self:_operationSnapshot(reservation), "PlayerUnavailableForPlacementReconciliation" end
	local statusOk, status, snapshot, reason = pcall(
		self._inventory.GetTransactionStatus,
		self._inventory,
		player,
		reservation.PlacementOperationId
	)
	if not statusOk then
		reservation.Status = "Pending"
		reservation.Reason = "PlacementInventoryStatusCallFailed"
		return "Pending", self:_operationSnapshot(reservation), reservation.Reason
	end
	if status == "Succeeded" or status == "AlreadyApplied" then
		reservation.InventoryStatus = "Succeeded"
		reservation.InventoryRevision = if typeof(snapshot) == "table" then snapshot.Revision else nil
		return self:_ensureStructure(reservation)
	end
	if status == "Rejected" and reason == "NotFound" then
		return self:_applyConsumption(reservation, player)
	end
	if status == "Rejected" or status == "Conflict" then
		return self:_finishRejected(reservation, tostring(reason or status))
	end
	reservation.Status = "Pending"
	reservation.Reason = tostring(reason or status or "PlacementOutcomeUnknown")
	return "Pending", self:_operationSnapshot(reservation), reservation.Reason
end

function ShelterService:CommitPlacement(player: any, reservationId: string, buildableKitOperationId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return "Rejected", nil, "InvalidPlayer"
	end
	if not isValidString(reservationId, 128) then return "Rejected", nil, "InvalidReservationId" end
	local reservation = self._reservationsById[reservationId]
	if reservation == nil then return "Rejected", nil, "PlacementReservationNotFound" end
	if reservation.UserId ~= player.UserId then return "Rejected", nil, "PlacementReservationOwnerMismatch" end
	self:_expireReservation(reservation, self._clock())
	if reservation.Status == "Succeeded" then
		return "AlreadyApplied", self:_structureSnapshot(reservation.StructureId), nil
	end
	if reservation.Status == "Pending" or reservation.Status == "Committing"
		or reservation.InventoryStatus == "Succeeded" or reservation.Status == "CompensationRequired" then
		return self:_reconcile(reservation)
	end
	if reservation.Status ~= "Reserved" then
		return reservation.Status, self:_operationSnapshot(reservation), reservation.Reason
	end

	local context, contextReason = self:_getContext(player)
	if context == nil or context.MatchId ~= reservation.MatchId
		or context.MapId ~= reservation.MapId or context.MapVersion ~= reservation.MapVersion then
		return self:_finishRejected(reservation, contextReason or "PlacementContextChanged")
	end
	local definition = self._active.Buildables[reservation.BuildableId]
	if definition == nil or definition.DefinitionVersion ~= reservation.DefinitionVersion then
		return self:_finishRejected(reservation, "BuildableDefinitionChanged")
	end
	local craftOk, craftReason = self:_validCraftKit(player, reservation, buildableKitOperationId)
	if not craftOk then
		if craftReason == "BuildableKitCraftPending" or craftReason == "CraftStatusUnavailable" then
			return "Pending", self:_operationSnapshot(reservation), craftReason
		end
		return self:_finishRejected(reservation, craftReason or "BuildableKitProofRejected")
	end
	local existingClaim = self._kitClaimsByCraftOperationId[buildableKitOperationId]
	if existingClaim ~= nil and existingClaim ~= reservation.PlacementRequestId then
		return "Conflict", self:_operationSnapshot(reservation), "BuildableKitAlreadyClaimed"
	end
	-- Craft status can yield. Recheck reservation/expiry and source-operation claim
	-- immediately before locking the kit and consuming inventory.
	self:_expireReservation(reservation, self._clock())
	if reservation.Status ~= "Reserved" then return "Conflict", self:_operationSnapshot(reservation), "PlacementReservationNoLongerActive" end
	existingClaim = self._kitClaimsByCraftOperationId[buildableKitOperationId]
	if existingClaim ~= nil and existingClaim ~= reservation.PlacementRequestId then
		return "Conflict", self:_operationSnapshot(reservation), "BuildableKitAlreadyClaimed"
	end
	self._kitClaimsByCraftOperationId[buildableKitOperationId] = reservation.PlacementRequestId
	reservation.BuildableKitOperationId = buildableKitOperationId
	reservation.Status = "Committing"
	return self:_applyConsumption(reservation, player)
end

function ShelterService:CancelPlacement(player: any, reservationId: string, reason: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return "Rejected", nil, "InvalidPlayer"
	end
	if not isValidString(reservationId, 128) or not isValidString(reason) then
		return "Rejected", nil, "InvalidCancellationRequest"
	end
	local reservation = self._reservationsById[reservationId]
	if reservation == nil then return "Rejected", nil, "PlacementReservationNotFound" end
	if reservation.UserId ~= player.UserId then return "Rejected", nil, "PlacementReservationOwnerMismatch" end
	self:_expireReservation(reservation, self._clock())
	if reservation.Status == "Expired" then return "Expired", self:_operationSnapshot(reservation), reservation.Reason end
	if reservation.Status == "Cancelled" then return "AlreadyCancelled", self:_operationSnapshot(reservation), nil end
	if reservation.Status == "Succeeded" or reservation.InventoryStatus == "Succeeded" then
		return "Conflict", self:_operationSnapshot(reservation), "PlacementAlreadyCommitted"
	end
	if reservation.Status ~= "Reserved" then
		return if reservation.Status == "Pending" or reservation.Status == "Committing"
			then "Pending" else "Conflict", self:_operationSnapshot(reservation), "PlacementOutcomeMustBeReconciled"
	end
	reservation.Status = "Cancelled"
	reservation.Reason = reason
	self:_releaseReservationSlot(reservation)
	return "Cancelled", self:_operationSnapshot(reservation), nil
end

function ShelterService:_structureSnapshot(structureId: string)
	local record = self._structuresById[structureId]
	if record == nil then return nil end
	return table.freeze({
		StructureId = record.StructureId,
		PlacementRequestId = record.PlacementRequestId,
		OwnerUserId = record.OwnerUserId,
		MatchId = record.MatchId,
		MapId = record.MapId,
		MapVersion = record.MapVersion,
		BuildableId = record.BuildableId,
		DefinitionVersion = record.DefinitionVersion,
		RegionId = record.RegionId,
		Health = record.Health,
		MaximumHealth = record.MaximumHealth,
		Revision = record.Revision,
		State = record.State,
	})
end

function ShelterService:GetStructureSnapshot(structureId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if not isValidString(structureId, 128) then return "Rejected", nil, "InvalidStructureId" end
	local snapshot = self:_structureSnapshot(structureId)
	if snapshot == nil then return "Rejected", nil, "StructureNotFound" end
	return "Succeeded", snapshot, nil
end

function ShelterService:GetPlacementStatus(matchId: string, userId: number, placementRequestId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if not isValidString(matchId) or not isInteger(userId) or userId <= 0
		or not isValidString(placementRequestId, 128) then
		return "Rejected", nil, "InvalidPlacementStatusQuery"
	end
	for _, reservation in pairs(self._reservationsById) do
		if reservation.PlacementRequestId == placementRequestId then
			if reservation.MatchId ~= matchId or reservation.UserId ~= userId then
				return "Rejected", nil, "PlacementRequestIdentityMismatch"
			end
			return self:_reconcile(reservation)
		end
	end
	return "Rejected", nil, "PlacementRequestNotFound"
end

function ShelterService:SweepExpiredReservations()
	if self._destroyed then return 0 end
	local now = self._clock()
	local expired = 0
	for _, reservation in pairs(self._reservationsById) do
		if self:_expireReservation(reservation, now) then expired += 1 end
	end
	return expired
end

function ShelterService:_repairSnapshot(operation: any)
	return table.freeze({
		RepairOperationId = operation.RepairOperationId,
		ClientRequestId = operation.ClientRequestId,
		UserId = operation.UserId,
		MatchId = operation.MatchId,
		MapId = operation.MapId,
		MapVersion = operation.MapVersion,
		StructureId = operation.StructureId,
		BuildableId = operation.BuildableId,
		RepairTokenItemId = operation.RepairTokenItemId,
		RepairAmount = operation.RepairAmount,
		PreviousHealth = operation.PreviousHealth,
		NewHealth = operation.NewHealth,
		PreviousRevision = operation.PreviousRevision,
		NewRevision = operation.NewRevision,
		Status = operation.Status,
		InventoryStatus = operation.InventoryStatus,
		StructureStatus = operation.StructureStatus,
		CompensationStatus = operation.CompensationStatus,
		CreatedAt = operation.CreatedAt,
		CompletedAt = operation.CompletedAt,
		Reason = operation.Reason,
	})
end

function ShelterService:_releaseRepairLock(operation: any)
	local structure = self._structuresById[operation.StructureId]
	if structure ~= nil and structure.MutationInProgress == operation.RepairOperationId then
		structure.MutationInProgress = nil
	end
end

function ShelterService:_finishRepairRejected(operation: any, reason: string)
	operation.Status = "Rejected"
	operation.Reason = reason
	operation.InventoryStatus = if operation.InventoryStatus == "NotStarted"
		then "Rejected" else operation.InventoryStatus
	self:_releaseRepairLock(operation)
	return "Rejected", self:_repairSnapshot(operation), reason
end

function ShelterService:_applyRepairCompensation(operation: any): (string, any?, string?)
	local player = self._players:GetPlayerByUserId(operation.UserId)
	if player == nil then
		operation.Status = "CompensationRequired"
		operation.CompensationStatus = "Pending"
		operation.Reason = "PlayerUnavailableForRepairCompensation"
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	local ledgerOk, ledgerStatus, ledgerSnapshot, ledgerReason = pcall(
		self._inventory.GetTransactionStatus,
		self._inventory,
		player,
		operation.CompensationOperationId
	)
	if not ledgerOk then
		operation.Status = "CompensationRequired"
		operation.CompensationStatus = "Pending"
		operation.Reason = "RepairCompensationStatusCallFailed"
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	if ledgerStatus == "Succeeded" or ledgerStatus == "AlreadyApplied" then
		operation.Status = "Rejected"
		operation.CompensationStatus = "Succeeded"
		operation.CompensationInventoryRevision = if typeof(ledgerSnapshot) == "table"
			then ledgerSnapshot.Revision else nil
		operation.Reason = "StructureRepairFailedRepairTokenReturned"
		self:_releaseRepairLock(operation)
		return "Rejected", self:_repairSnapshot(operation), operation.Reason
	end
	if ledgerStatus == "Rejected" and ledgerReason ~= "NotFound" then
		operation.Status = "CompensationRequired"
		operation.CompensationStatus = "Rejected"
		operation.Reason = tostring(ledgerReason or "RepairCompensationRejected")
		return "Pending", self:_repairSnapshot(operation), "RepairCompensationRejected"
	end
	if ledgerStatus ~= "Rejected" or ledgerReason ~= "NotFound" then
		operation.Status = "CompensationRequired"
		operation.CompensationStatus = "Pending"
		operation.Reason = tostring(ledgerReason or ledgerStatus or "RepairCompensationUnknown")
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end

	for attempt = 0, self._policy.MaxRevisionRetries do
		local snapshotOk, status, snapshot, reason = pcall(
			self._inventory.GetInventorySnapshot,
			self._inventory,
			player
		)
		if not snapshotOk or status ~= "Succeeded"
			or typeof(snapshot) ~= "table" or not isInteger(snapshot.Revision) then
			operation.Status = "CompensationRequired"
			operation.CompensationStatus = "Pending"
			operation.Reason = if snapshotOk then tostring(reason or "RepairCompensationInventoryUnavailable")
				else "RepairCompensationInventoryCallFailed"
			return "Pending", self:_repairSnapshot(operation), operation.Reason
		end
		local applyOk, applyStatus, updated, applyReason = pcall(
			self._inventory.ApplyInventoryTransaction,
			self._inventory,
			player,
			operation.CompensationOperationId,
			snapshot.Revision,
			{},
			{ { ItemId = operation.RepairTokenItemId, Quantity = 1 } },
			"ShelterService.RepairCompensation",
			{
				RepairOperationId = operation.RepairOperationId,
				StructureId = operation.StructureId,
				OriginalOperationId = operation.RepairOperationId,
			}
		)
		if not applyOk then
			operation.Status = "CompensationRequired"
			operation.CompensationStatus = "Pending"
			operation.Reason = "RepairCompensationTransactionCallFailed"
			return "Pending", self:_repairSnapshot(operation), operation.Reason
		end
		if applyStatus == "Succeeded" or applyStatus == "AlreadyApplied" then
			operation.Status = "Rejected"
			operation.CompensationStatus = "Succeeded"
			operation.CompensationInventoryRevision = if typeof(updated) == "table" then updated.Revision else nil
			operation.Reason = "StructureRepairFailedRepairTokenReturned"
			self:_releaseRepairLock(operation)
			return "Rejected", self:_repairSnapshot(operation), operation.Reason
		end
		if applyStatus == "Conflict" and applyReason == "InventoryRevisionConflict" then
			if attempt < self._policy.MaxRevisionRetries then continue end
			operation.Status = "CompensationRequired"
			operation.CompensationStatus = "Pending"
			operation.Reason = "RepairCompensationRevisionRetryBudgetExhausted"
			return "Pending", self:_repairSnapshot(operation), operation.Reason
		end
		operation.Status = "CompensationRequired"
		operation.CompensationStatus = if applyStatus == "Rejected" then "Rejected" else "Pending"
		operation.Reason = tostring(applyReason or applyStatus or "RepairCompensationOutcomeUnknown")
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	return "Pending", self:_repairSnapshot(operation), "RepairCompensationRevisionRetryBudgetExhausted"
end

function ShelterService:_applyRepairState(operation: any): (string, any?, string?)
	local structure = self._structuresById[operation.StructureId]
	if structure == nil then
		operation.Status = "Pending"
		operation.StructureStatus = "Unavailable"
		operation.Reason = "RepairStructureRecordUnavailable"
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	if structure.MutationInProgress ~= operation.RepairOperationId then
		operation.Status = "Pending"
		operation.StructureStatus = "Conflict"
		operation.Reason = "RepairMutationLockLost"
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	if structure.Model == nil or typeof(structure.Model) ~= "Instance"
		or structure.Model.Parent == nil then
		operation.Status = "Pending"
		operation.StructureStatus = "Unavailable"
		operation.Reason = "RepairStructureModelUnavailable"
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	if operation.StructureWriteInProgress == true then
		operation.Status = "Pending"
		operation.StructureStatus = "Pending"
		operation.Reason = "RepairStructureWriteInProgress"
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	if structure.Revision ~= operation.PreviousRevision then
		operation.Status = "Pending"
		operation.StructureStatus = "Conflict"
		operation.Reason = "RepairStructureRevisionChanged"
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	operation.StructureWriteInProgress = true
	local applyOk, applied, applyReason = pcall(
		self._applyStructureState,
		structure.Model,
		{
			StructureId = structure.StructureId,
			Health = operation.NewHealth,
			MaximumHealth = structure.MaximumHealth,
			Revision = operation.NewRevision,
			State = "Active",
			LastRepairOperationId = operation.RepairOperationId,
			RepairTokenItemId = operation.RepairTokenItemId,
			RepairAmount = operation.RepairAmount,
		}
	)
	operation.StructureWriteInProgress = false
	if not applyOk then
		operation.Status = "Pending"
		operation.StructureStatus = "Pending"
		operation.Reason = "RepairStructureApplyCallFailed"
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	if applied == "Rejected" then
		operation.Status = "CompensationRequired"
		operation.CompensationStatus = "Pending"
		operation.StructureStatus = "Rejected"
		operation.Reason = tostring(applyReason or "StructureRepairDefinitivelyRejected")
		return self:_applyRepairCompensation(operation)
	end
	if applied ~= true and applied ~= "AlreadyApplied" then
		operation.Status = "Pending"
		operation.StructureStatus = "Pending"
		operation.Reason = tostring(applyReason or "RepairStructureApplyPending")
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	structure.Health = operation.NewHealth
	structure.Revision = operation.NewRevision
	structure.State = "Active"
	structure.MutationInProgress = nil
	operation.Status = "Succeeded"
	operation.StructureStatus = "Succeeded"
	operation.CompletedAt = self._clock()
	operation.Reason = nil
	return "Succeeded", self:_structureSnapshot(operation.StructureId), nil
end

function ShelterService:_applyRepairInventory(operation: any, player: Player): (string, any?, string?)
	for attempt = 0, self._policy.MaxRevisionRetries do
		local snapshotOk, status, snapshot, reason = pcall(
			self._inventory.GetInventorySnapshot,
			self._inventory,
			player
		)
		if not snapshotOk or status ~= "Succeeded"
			or typeof(snapshot) ~= "table" or not isInteger(snapshot.Revision) then
			operation.Status = "Pending"
			operation.InventoryStatus = "Unavailable"
			operation.Reason = if snapshotOk then tostring(reason or "RepairInventorySnapshotUnavailable")
				else "RepairInventorySnapshotCallFailed"
			return "Pending", self:_repairSnapshot(operation), operation.Reason
		end
		local applyOk, applyStatus, updated, applyReason = pcall(
			self._inventory.ApplyInventoryTransaction,
			self._inventory,
			player,
			operation.RepairOperationId,
			snapshot.Revision,
			{ { ItemId = operation.RepairTokenItemId, Quantity = 1 } },
			{},
			"ShelterService.Repair",
			{
				RepairOperationId = operation.RepairOperationId,
				StructureId = operation.StructureId,
				BuildableId = operation.BuildableId,
			}
		)
		if not applyOk then
			operation.Status = "Pending"
			operation.InventoryStatus = "Unavailable"
			operation.Reason = "RepairInventoryTransactionCallFailed"
			return "Pending", self:_repairSnapshot(operation), operation.Reason
		end
		operation.InventoryStatus = applyStatus
		if applyStatus == "Succeeded" or applyStatus == "AlreadyApplied" then
			operation.InventoryStatus = "Succeeded"
			operation.InventoryRevision = if typeof(updated) == "table" then updated.Revision else nil
			return self:_applyRepairState(operation)
		end
		if applyStatus == "Conflict" and applyReason == "InventoryRevisionConflict" then
			if attempt < self._policy.MaxRevisionRetries then continue end
			operation.Status = "Pending"
			operation.Reason = "RepairRevisionRetryBudgetExhausted"
			return "Pending", self:_repairSnapshot(operation), operation.Reason
		end
		if applyStatus == "Rejected" or applyStatus == "Conflict" then
			operation.Status = applyStatus
			operation.Reason = tostring(applyReason or applyStatus)
			self:_releaseRepairLock(operation)
			return applyStatus, self:_repairSnapshot(operation), operation.Reason
		end
		operation.Status = "Pending"
		operation.Reason = tostring(applyReason or applyStatus or "RepairInventoryOutcomeUnknown")
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	operation.Status = "Pending"
	operation.Reason = "RepairRevisionRetryBudgetExhausted"
	return "Pending", self:_repairSnapshot(operation), operation.Reason
end

function ShelterService:_reconcileRepair(operation: any): (string, any?, string?)
	local terminalStatus = ShelterService.GetNonReconcileRepairStatus(operation.Status)
	if terminalStatus ~= nil then
		local result = if terminalStatus == "AlreadyApplied"
			then self:_structureSnapshot(operation.StructureId) else self:_repairSnapshot(operation)
		return terminalStatus, result, operation.Reason
	end
	if operation.Status == "CompensationRequired" then
		return self:_applyRepairCompensation(operation)
	end
	if operation.InventoryStatus == "Succeeded" then
		return self:_applyRepairState(operation)
	end
	local player = self._players:GetPlayerByUserId(operation.UserId)
	if player == nil then return "Pending", self:_repairSnapshot(operation), "PlayerUnavailableForRepairReconciliation" end
	local statusOk, status, snapshot, reason = pcall(
		self._inventory.GetTransactionStatus,
		self._inventory,
		player,
		operation.RepairOperationId
	)
	if not statusOk then
		operation.Status = "Pending"
		operation.Reason = "RepairInventoryStatusCallFailed"
		return "Pending", self:_repairSnapshot(operation), operation.Reason
	end
	if status == "Succeeded" or status == "AlreadyApplied" then
		operation.InventoryStatus = "Succeeded"
		operation.InventoryRevision = if typeof(snapshot) == "table" then snapshot.Revision else nil
		return self:_applyRepairState(operation)
	end
	if status == "Rejected" and reason == "NotFound" then
		return self:_applyRepairInventory(operation, player)
	end
	if status == "Rejected" or status == "Conflict" then
		operation.Status = status
		operation.Reason = tostring(reason or status)
		self:_releaseRepairLock(operation)
		return status, self:_repairSnapshot(operation), operation.Reason
	end
	operation.Status = "Pending"
	operation.Reason = tostring(reason or status or "RepairInventoryOutcomeUnknown")
	return "Pending", self:_repairSnapshot(operation), operation.Reason
end

function ShelterService:RepairStructure(player: any, structureId: string, requestId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return "Rejected", nil, "InvalidPlayer"
	end
	if not isValidString(structureId, 128)
		or not isValidString(requestId, self._policy.MaxClientRequestIdLength) then
		return "Rejected", nil, "InvalidRepairRequest"
	end
	local previousRequests = self._repairRequestsByPlayer[player.UserId]
	local previousId = if previousRequests ~= nil then previousRequests[requestId] else nil
	if previousId ~= nil then
		local existing = self._repairsByOperationId[previousId]
		if existing == nil then return "Unavailable", nil, "RepairOperationRecordMissing" end
		if existing.StructureId ~= structureId then
			return "Conflict", self:_repairSnapshot(existing), "RepairRequestPayloadConflict"
		end
		return self:_reconcileRepair(existing)
	end

	local structure = self._structuresById[structureId]
	if structure == nil then return "Rejected", nil, "StructureNotFound" end
	if structure.State == "Destroyed" then return "Rejected", self:_structureSnapshot(structureId), "StructureDestroyed" end
	if structure.Health >= structure.MaximumHealth then
		return "Rejected", self:_structureSnapshot(structureId), "StructureAtMaximumHealth"
	end
	if structure.MutationInProgress ~= nil or structure.PendingDamageEffectId ~= nil then
		return "Pending", self:_structureSnapshot(structureId), "StructureMutationInProgress"
	end
	local context, contextReason = self:_getContext(player)
	if context == nil or context.MatchId ~= structure.MatchId
		or context.MapId ~= structure.MapId or context.MapVersion ~= structure.MapVersion then
		return "Rejected", self:_structureSnapshot(structureId), contextReason or "RepairContextMismatch"
	end
	local policyOk, allowed, policyReason = pcall(self._canRepairStructure, player, context, structure)
	if not policyOk or allowed ~= true then
		return "Rejected", self:_structureSnapshot(structureId),
			if policyOk then tostring(policyReason or "RepairNotAllowed") else "RepairPolicyError"
	end
	local movementOk, trusted, movementReason = pcall(self._movement.IsTrusted, self._movement, player)
	if not movementOk or trusted ~= true then
		return "Rejected", self:_structureSnapshot(structureId),
			if movementOk then tostring(movementReason or "MovementUntrusted") else "MovementValidatorError"
	end
	local character, root, humanoid = getCharacterParts(player)
	if character == nil or root == nil or humanoid == nil or humanoid.Health <= 0 then
		return "Rejected", self:_structureSnapshot(structureId), "CharacterUnavailable"
	end
	local structureModel = structure.Model
	local repairTarget = if structureModel ~= nil then structureModel.PrimaryPart else nil
	local repairRadius = if structureModel ~= nil
		then structureModel:GetAttribute("AfterlifeRepairInteractionRadius") else nil
	if repairTarget == nil or not repairTarget:IsA("BasePart")
		or not isFinite(repairRadius) or repairRadius <= 0 then
		return "Unavailable", self:_structureSnapshot(structureId), "RepairInteractionMetadataUnavailable"
	end
	local repairDistance = (root.Position - repairTarget.Position).Magnitude
	if repairDistance > repairRadius then
		return "Rejected", self:_structureSnapshot(structureId), "RepairOutOfRange"
	end
	local direction = repairTarget.Position - root.Position
	if direction.Magnitude > 0 then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		params.IgnoreWater = true
		local raycast = self._workspace:Raycast(root.Position, direction, params)
		if raycast == nil or not raycast.Instance:IsDescendantOf(structureModel) then
			return "Rejected", self:_structureSnapshot(structureId), "RepairLineOfSightBlocked"
		end
	end
	local itemOk, itemStatus, hasToken, itemReason = pcall(
		self._inventory.HasItem,
		self._inventory,
		player,
		structure.RepairTokenItemId,
		1
	)
	if not itemOk or itemStatus ~= "Succeeded" or hasToken ~= true then
		return "Rejected", self:_structureSnapshot(structureId),
			if itemOk then tostring(itemReason or "RepairTokenUnavailable") else "RepairInventoryLookupFailed"
	end
	local rateOk, rateAllowed, rateReason = pcall(self._consumeRateLimit, player, context, self._clock())
	if not rateOk or rateAllowed ~= true then
		return "Rejected", self:_structureSnapshot(structureId),
			if rateOk then tostring(rateReason or "RateLimited") else "RepairRateLimitUnavailable"
	end

	local latestRequests = self._repairRequestsByPlayer[player.UserId]
	if latestRequests ~= nil and latestRequests[requestId] ~= nil then
		local existing = self._repairsByOperationId[latestRequests[requestId]]
		if existing == nil then return "Unavailable", nil, "RepairOperationRecordMissing" end
		if existing.StructureId ~= structureId then
			return "Conflict", self:_repairSnapshot(existing), "RepairRequestPayloadConflict"
		end
		return self:_reconcileRepair(existing)
	end
	if structure.State == "Destroyed" or structure.Model == nil or structure.Model.Parent == nil then
		return "Rejected", self:_structureSnapshot(structureId), "StructureUnavailableForRepair"
	end
	if structure.Health >= structure.MaximumHealth then
		return "Rejected", self:_structureSnapshot(structureId), "StructureAtMaximumHealth"
	end
	local latestContext, latestContextReason = self:_getContext(player)
	if latestContext == nil or latestContext.MatchId ~= structure.MatchId
		or latestContext.MapId ~= structure.MapId or latestContext.MapVersion ~= structure.MapVersion then
		return "Conflict", self:_structureSnapshot(structureId), latestContextReason or "RepairContextChanged"
	end
	local latestMovementOk, latestMovementTrusted, latestMovementReason = pcall(
		self._movement.IsTrusted,
		self._movement,
		player
	)
	if not latestMovementOk or latestMovementTrusted ~= true then
		return "Rejected", self:_structureSnapshot(structureId),
			if latestMovementOk then tostring(latestMovementReason or "MovementUntrusted")
				else "MovementValidatorError"
	end
	local latestCharacter, latestRoot, latestHumanoid = getCharacterParts(player)
	local latestModel = structure.Model
	local latestTarget = if latestModel ~= nil then latestModel.PrimaryPart else nil
	local latestRadius = if latestModel ~= nil
		then latestModel:GetAttribute("AfterlifeRepairInteractionRadius") else nil
	if latestCharacter == nil or latestRoot == nil or latestHumanoid == nil or latestHumanoid.Health <= 0
		or latestModel == nil or latestModel.Parent == nil or latestTarget == nil
		or not latestTarget:IsA("BasePart") or not isFinite(latestRadius) or latestRadius <= 0 then
		return "Rejected", self:_structureSnapshot(structureId), "RepairTargetChangedDuringAuthorization"
	end
	if latestModel ~= structure.Model or not latestModel:IsDescendantOf(self._active.MapModel) then
		return "Rejected", self:_structureSnapshot(structureId), "RepairStructureOutsideActiveMap"
	end
	if (latestRoot.Position - latestTarget.Position).Magnitude > latestRadius then
		return "Rejected", self:_structureSnapshot(structureId), "RepairOutOfRange"
	end
	local latestDirection = latestTarget.Position - latestRoot.Position
	if latestDirection.Magnitude > 0 then
		local latestParams = RaycastParams.new()
		latestParams.FilterType = Enum.RaycastFilterType.Exclude
		latestParams.FilterDescendantsInstances = { latestCharacter }
		latestParams.IgnoreWater = true
		local latestRaycast = self._workspace:Raycast(latestRoot.Position, latestDirection, latestParams)
		if latestRaycast == nil or not latestRaycast.Instance:IsDescendantOf(latestModel) then
			return "Rejected", self:_structureSnapshot(structureId), "RepairLineOfSightBlocked"
		end
	end
	local count = self._repairCounts[player.UserId] or 0
	if count >= self._policy.MaxRepairOperationsPerPlayer then
		return "Unavailable", nil, "RepairOperationLedgerFull"
	end
	if structure.MutationInProgress ~= nil or structure.PendingDamageEffectId ~= nil then
		return "Pending", self:_structureSnapshot(structureId), "StructureMutationInProgress"
	end
	local guidOk, guid = pcall(self._http.GenerateGUID, self._http, false)
	if not guidOk or not isValidString(guid, 64) then
		return "Unavailable", nil, "RepairOperationIdUnavailable"
	end
	local operation = {
		RepairOperationId = "repair:" .. guid,
		CompensationOperationId = "repair-refund:" .. guid,
		ClientRequestId = requestId,
		UserId = player.UserId,
		MatchId = structure.MatchId,
		MapId = structure.MapId,
		MapVersion = structure.MapVersion,
		StructureId = structure.StructureId,
		BuildableId = structure.BuildableId,
		RepairTokenItemId = structure.RepairTokenItemId,
		RepairAmount = structure.RepairAmount,
		PreviousHealth = structure.Health,
		NewHealth = math.min(structure.MaximumHealth, structure.Health + structure.RepairAmount),
		PreviousRevision = structure.Revision,
		NewRevision = structure.Revision + 1,
		Status = "Committing",
		InventoryStatus = "NotStarted",
		StructureStatus = "NotStarted",
		StructureWriteInProgress = false,
		CompensationStatus = "NotRequired",
		CreatedAt = self._clock(),
		CompletedAt = nil,
		Reason = nil,
	}
	structure.MutationInProgress = operation.RepairOperationId
	self._repairsByOperationId[operation.RepairOperationId] = operation
	if latestRequests == nil then
		latestRequests = {}
		self._repairRequestsByPlayer[player.UserId] = latestRequests
	end
	latestRequests[requestId] = operation.RepairOperationId
	self._repairCounts[player.UserId] = count + 1
	return self:_applyRepairInventory(operation, player)
end

function ShelterService:GetRepairStatus(matchId: string, userId: number, repairOperationId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if not isValidString(matchId) or not isInteger(userId) or userId <= 0
		or not isValidString(repairOperationId, 128) then
		return "Rejected", nil, "InvalidRepairStatusQuery"
	end
	local operation = self._repairsByOperationId[repairOperationId]
	if operation == nil then return "Rejected", nil, "RepairOperationNotFound" end
	if operation.MatchId ~= matchId or operation.UserId ~= userId then
		return "Rejected", nil, "RepairOperationIdentityMismatch"
	end
	return self:_reconcileRepair(operation)
end

function ShelterService:ApplyDamage(structureId: string, effectId: string, amount: number, damageType: string, context: any)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if not isValidString(structureId, 128) or not isValidString(effectId, 128)
		or not isFinite(amount) or amount <= 0 or not isValidString(damageType)
		or typeof(context) ~= "table"
		or not isValidString(context.SourceService) or not isValidString(context.SourceOperationId, 128) then
		return "Rejected", nil, "InvalidDamageRequest"
	end
	local record = self._structuresById[structureId]
	if record == nil then return "Rejected", nil, "StructureNotFound" end
	if record.State == "Destroyed" then return "Rejected", self:_structureSnapshot(structureId), "StructureDestroyed" end

	local fingerprint = table.concat({
		structureId, string.format("%.17g", amount), damageType,
		context.SourceService, context.SourceOperationId,
	}, "|")
	local previous = self._damageByEffectId[effectId]
	if previous == nil and (record.MutationInProgress ~= nil or record.PendingDamageEffectId ~= nil) then
		return "Pending", self:_structureSnapshot(structureId), "StructureMutationInProgress"
	end
	if previous ~= nil then
		if previous.Fingerprint ~= fingerprint then
			return "Conflict", self:_structureSnapshot(structureId), "DamageEffectPayloadConflict"
		end
		if previous.Status == "Succeeded" then
			return "AlreadyApplied", self:_structureSnapshot(structureId), nil
		end
		if previous.Status == "Rejected" then
			return "Rejected", self:_structureSnapshot(structureId), previous.Reason or "DamageEffectRejected"
		end
		if previous.StructureId ~= structureId then
			return "Conflict", self:_structureSnapshot(structureId), "DamageEffectStructureConflict"
		end
		if record.MutationInProgress ~= nil then
			return "Pending", self:_structureSnapshot(structureId), "StructureMutationInProgress"
		end
	else
		if record.PendingDamageEffectId ~= nil then
			return "Pending", self:_structureSnapshot(structureId), "StructureMutationInProgress"
		end
		if record.DamageEffectCount >= MAX_DAMAGE_EFFECTS_PER_STRUCTURE then
			return "Unavailable", self:_structureSnapshot(structureId), "DamageEffectLedgerFull"
		end
		local sourceOk, allowed, sourceReason = pcall(
			self._validateDamageSource,
			effectId,
			amount,
			damageType,
			context,
			record
		)
		if not sourceOk or allowed ~= true then
			return "Rejected", self:_structureSnapshot(structureId),
				if sourceOk then tostring(sourceReason or "DamageSourceNotAuthorized") else "DamageSourceValidationError"
		end

		-- Source validation may yield. Re-read the global effect ledger and the
		-- structure lock before creating a Pending operation or calculating health.
		local raced = self._damageByEffectId[effectId]
		if raced ~= nil then
			if raced.Fingerprint ~= fingerprint then
				return "Conflict", self:_structureSnapshot(structureId), "DamageEffectPayloadConflict"
			end
			if raced.StructureId ~= structureId then
				return "Conflict", self:_structureSnapshot(structureId), "DamageEffectStructureConflict"
			end
			if raced.Status == "Succeeded" then
				return "AlreadyApplied", self:_structureSnapshot(structureId), nil
			end
			previous = raced
		else
			if record.MutationInProgress ~= nil or record.PendingDamageEffectId ~= nil then
				return "Pending", self:_structureSnapshot(structureId), "StructureMutationInProgress"
			end
			local newHealth = math.max(0, record.Health - amount)
			previous = {
				StructureId = structureId,
				MatchId = record.MatchId,
				Fingerprint = fingerprint,
				Status = "Pending",
				NewHealth = newHealth,
				NewState = if newHealth <= 0 then "Destroyed" else "Active",
				NewRevision = record.Revision + 1,
				DamageType = damageType,
			}
			record.PendingDamageEffectId = effectId
			self._damageByEffectId[effectId] = previous
		end
	end

	if previous.Status == "Succeeded" then
		return "AlreadyApplied", self:_structureSnapshot(structureId), nil
	end
	if record.MutationInProgress ~= nil then
		return "Pending", self:_structureSnapshot(structureId), "StructureMutationInProgress"
	end
	if record.Revision + 1 ~= previous.NewRevision then
		return "Conflict", self:_structureSnapshot(structureId), "StructureRevisionChanged"
	end
	record.MutationInProgress = effectId
	local applyOk, applied, applyReason = pcall(
		self._applyStructureState,
		record.Model,
		{
			StructureId = record.StructureId,
			Health = previous.NewHealth,
			MaximumHealth = record.MaximumHealth,
			Revision = previous.NewRevision,
			State = previous.NewState,
			LastDamageEffectId = effectId,
			DamageType = previous.DamageType,
			SourceService = context.SourceService,
			SourceOperationId = context.SourceOperationId,
		}
	)
	record.MutationInProgress = nil
	if not applyOk or (applied ~= true and applied ~= "AlreadyApplied") then
		if applyOk and applied == "Rejected" then
			previous.Status = "Rejected"
			previous.Reason = tostring(applyReason or "StructureDamageRejected")
			record.PendingDamageEffectId = nil
			return "Rejected", self:_structureSnapshot(structureId), previous.Reason
		end
		previous.Status = "Pending"
		previous.Reason = if applyOk then tostring(applyReason or "StructureDamageApplyPending")
			else "StructureDamageApplyError"
		return "Pending", self:_structureSnapshot(structureId), previous.Reason
	end
	record.Health = previous.NewHealth
	record.Revision = previous.NewRevision
	record.State = previous.NewState
	record.DamageEffects[effectId] = fingerprint
	record.DamageEffectCount += 1
	record.PendingDamageEffectId = nil
	previous.Status = "Succeeded"
	previous.Reason = nil
	if record.State == "Destroyed" and self._structureBySlot[record.PlacementSlotKey] == record.StructureId then
		self._structureBySlot[record.PlacementSlotKey] = nil
	end
	return "Succeeded", self:_structureSnapshot(structureId), nil
end

function ShelterService:DestroyMatch(matchId: string, reason: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if not isValidString(matchId) or not isValidString(reason) then
		return "Rejected", nil, "InvalidDestroyRequest"
	end
	if self._active == nil then return "Succeeded", { Destroyed = false }, nil end
	if self._active.MatchId ~= matchId then return "Rejected", nil, "MatchContextMismatch" end
	local pending = 0
	for _, reservation in pairs(self._reservationsById) do
		if reservation.MatchId == matchId
			and (reservation.Status == "Pending" or reservation.Status == "Committing"
				or reservation.Status == "CompensationRequired") then
			pending += 1
		end
	end
	for _, effect in pairs(self._damageByEffectId) do
		if effect.MatchId == matchId and effect.Status == "Pending" then
			pending += 1
		end
	end
	for _, operation in pairs(self._repairsByOperationId) do
		if operation.MatchId == matchId
			and (operation.Status == "Pending" or operation.Status == "Committing"
				or operation.Status == "CompensationRequired") then
			pending += 1
		end
	end
	if pending > 0 then
		return "Pending", table.freeze({ PendingShelterOperations = pending }), "ShelterReconciliationRequired"
	end
	for _, reservation in pairs(self._reservationsById) do
		if reservation.MatchId == matchId and reservation.Status == "Reserved" then
			reservation.Status = "Cancelled"
			reservation.Reason = reason
			self:_releaseReservationSlot(reservation)
		end
	end
	for _, structure in pairs(self._structuresById) do
		if structure.MatchId == matchId then
			structure.State = "Destroyed"
			structure.Health = 0
			if structure.Model.Parent ~= nil then structure.Model:Destroy() end
		end
	end
	self._active = nil
	table.clear(self._reservationsById)
	table.clear(self._requestsByPlayer)
	table.clear(self._requestCounts)
	table.clear(self._reservedBySlot)
	table.clear(self._kitClaimsByCraftOperationId)
	table.clear(self._structuresById)
	table.clear(self._structuresByPlacementRequest)
	table.clear(self._structureBySlot)
	table.clear(self._damageByEffectId)
	table.clear(self._repairsByOperationId)
	table.clear(self._repairRequestsByPlayer)
	table.clear(self._repairCounts)
	return "Succeeded", { MatchId = matchId, Reason = reason }, nil
end

function ShelterService:Destroy()
	if self._destroyed then return true, nil end
	if self._active ~= nil then
		local status, _, reason = self:DestroyMatch(self._active.MatchId, "ServiceDestroy")
		if status ~= "Succeeded" then return false, reason or status end
	end
	self._destroyed = true
	return true, nil
end

return ShelterService
