--!strict
-- AFTERLIFE | ObjectiveInteractionAdapter
-- Server-owned bridge from world prompts to ObjectiveService progress.
--
-- ProximityPrompt activation is untrusted input. The server derives the
-- operation identity and progress amount, then checks match, role, phase,
-- objective state, live character, range, line of sight, cooldown and rate.
-- FinalEscape is intentionally excluded; EscapeCoordinator owns individual escape.

local ObjectiveInteractionAdapter = {}
ObjectiveInteractionAdapter.__index = ObjectiveInteractionAdapter

local MAX_MARKER_ID_LENGTH = 64
local MAX_OBJECTIVE_ID_LENGTH = 64
local MAX_INTERACTION_DISTANCE = 20
local MIN_COOLDOWN_SECONDS = 0.1
local MAX_COOLDOWN_SECONDS = 30
local MAX_PROGRESS_AMOUNT = 100

-- Prototype protection values, not gameplay reward/balance values. Keep these
-- centralized and version them if analytics later justify a tuning change.
local TOKEN_CAPACITY = 5
local TOKEN_REFILL_PER_SECOND = 1.25

local ALLOWED_PHASES = table.freeze({
	Preparation = true,
	Active = true,
	Escalation = true,
	FinalObjective = true,
})

local ALLOWED_ROLES = table.freeze({
	Survivor = true,
	Threat = true,
})

local DEFAULT_PHASES = table.freeze({ "Active", "Escalation", "FinalObjective" })
local DEFAULT_ROLES = table.freeze({ "Survivor" })

local function isFinite(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function isNonEmptyString(value: any, maximumLength: number): boolean
	return typeof(value) == "string" and value ~= "" and #value <= maximumLength
end

local function copyArray(source: {any}): {any}
	local result = {}
	for index, value in ipairs(source) do
		result[index] = value
	end
	return result
end

local function parseCsv(value: any, fallback: {string}): {string}?
	if value == nil then return copyArray(fallback) end
	if typeof(value) ~= "string" or value == "" or #value > 256 then return nil end

	local values = {}
	local seen = {}
	for token in string.gmatch(value, "[^,]+") do
		local normalized = string.match(token, "^%s*(.-)%s*$")
		if normalized == "" or seen[normalized] then return nil end
		seen[normalized] = true
		table.insert(values, normalized)
	end
	if #values == 0 then return nil end
	return values
end

local function parseAllowlist(values: any, allowedValues: {[string]: boolean}, invalidReason: string)
	if typeof(values) ~= "table" or #values == 0 then return nil, invalidReason end
	local result = {}
	for _, value in ipairs(values) do
		if typeof(value) ~= "string" or allowedValues[value] ~= true or result[value] then
			return nil, invalidReason
		end
		result[value] = true
	end
	return result, nil
end

-- Pure validation surface for deterministic tests and content-authoring tools.
-- Marker values are sourced only from server-authored attributes.
function ObjectiveInteractionAdapter.ValidateMarkerDescriptor(descriptor: any)
	if typeof(descriptor) ~= "table" then return nil, "InvalidMarkerDescriptor" end

	if not isNonEmptyString(descriptor.MarkerId, MAX_MARKER_ID_LENGTH)
		or not isNonEmptyString(descriptor.ObjectiveId, MAX_OBJECTIVE_ID_LENGTH) then
		return nil, "InvalidMarkerIdentity"
	end
	if not isFinite(descriptor.ProgressAmount)
		or descriptor.ProgressAmount <= 0
		or descriptor.ProgressAmount > MAX_PROGRESS_AMOUNT then
		return nil, "InvalidProgressAmount"
	end
	if not isFinite(descriptor.MaxDistance)
		or descriptor.MaxDistance <= 0
		or descriptor.MaxDistance > MAX_INTERACTION_DISTANCE then
		return nil, "InvalidInteractionDistance"
	end
	if not isFinite(descriptor.CooldownSeconds)
		or descriptor.CooldownSeconds < MIN_COOLDOWN_SECONDS
		or descriptor.CooldownSeconds > MAX_COOLDOWN_SECONDS then
		return nil, "InvalidInteractionCooldown"
	end

	local roleSet, roleReason = parseAllowlist(descriptor.AllowedRoles, ALLOWED_ROLES, "InvalidAllowedRoles")
	if roleSet == nil then return nil, roleReason end
	local phaseSet, phaseReason = parseAllowlist(descriptor.AllowedPhases, ALLOWED_PHASES, "InvalidAllowedPhases")
	if phaseSet == nil then return nil, phaseReason end

	return {
		MarkerId = descriptor.MarkerId,
		ObjectiveId = descriptor.ObjectiveId,
		ProgressAmount = descriptor.ProgressAmount,
		MaxDistance = descriptor.MaxDistance,
		CooldownSeconds = descriptor.CooldownSeconds,
		AllowedRoles = roleSet,
		AllowedPhases = phaseSet,
	}, nil
end

function ObjectiveInteractionAdapter.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.ObjectiveService ~= nil, "ObjectiveServiceRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(dependencies.MatchService ~= nil, "MatchServiceRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	if dependencies.MovementValidator ~= nil then
		assert(typeof(dependencies.MovementValidator.IsTrusted) == "function", "MovementTrustMethodRequired")
	end
	assert(dependencies.Players == nil or typeof(dependencies.Players) == "Instance", "InvalidPlayersService")
	assert(dependencies.Workspace == nil or typeof(dependencies.Workspace) == "Instance", "InvalidWorkspace")
	assert(dependencies.MonotonicClock == nil or typeof(dependencies.MonotonicClock) == "function", "InvalidClock")

	local self = setmetatable({}, ObjectiveInteractionAdapter)
	self._players = dependencies.Players or game:GetService("Players")
	self._isPlayer = dependencies.IsPlayer or function(player)
		return typeof(player) == "Instance" and player:IsA("Player") and player.Parent == self._players
	end
	self._workspace = dependencies.Workspace or workspace
	self._objectives = dependencies.ObjectiveService
	self._roles = dependencies.RoleService
	self._matches = dependencies.MatchService
	self._http = dependencies.HttpService
	self._movementValidator = dependencies.MovementValidator
	self._clock = dependencies.MonotonicClock or os.clock
	self._matchesById = {}
	self._tokensByUserId = {}
	self._destroyed = false
	self.InteractionChanged = Instance.new("BindableEvent")
	return self
end

function ObjectiveInteractionAdapter:SetMovementValidator(movementValidator: any?): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if movementValidator ~= nil and typeof(movementValidator.IsTrusted) ~= "function" then
		return false, "MovementTrustMethodRequired"
	end
	self._movementValidator = movementValidator
	return true, nil
end

function ObjectiveInteractionAdapter:_consumeToken(userId: number): boolean
	local now = self._clock()
	if not isFinite(now) then return false end
	local bucket = self._tokensByUserId[userId]
	if bucket == nil then
		self._tokensByUserId[userId] = { Tokens = TOKEN_CAPACITY - 1, UpdatedAt = now }
		return true
	end

	local elapsed = math.max(0, now - bucket.UpdatedAt)
	bucket.Tokens = math.min(TOKEN_CAPACITY, bucket.Tokens + elapsed * TOKEN_REFILL_PER_SECOND)
	bucket.UpdatedAt = now
	if bucket.Tokens < 1 then return false end
	bucket.Tokens -= 1
	return true
end

function ObjectiveInteractionAdapter:_hasLineOfSight(character: Model, marker: BasePart): boolean
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then return false end

	local direction = marker.Position - root.Position
	if direction.Magnitude <= 0.01 then return true end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.IgnoreWater = true

	local result = self._workspace:Raycast(root.Position, direction, params)
	if result == nil then return true end
	return result.Instance == marker or result.Instance:IsDescendantOf(marker)
end

function ObjectiveInteractionAdapter:_reject(matchId: string, markerId: string, player: Player?, reason: string)
	self.InteractionChanged:Fire("Rejected", matchId, {
		MarkerId = markerId,
		UserId = if player ~= nil then player.UserId else nil,
		ReasonCode = reason,
	})
	return false, nil, reason
end

function ObjectiveInteractionAdapter:_onTriggered(matchId: string, markerId: string, player: Player)
	local match = self._matchesById[matchId]
	local descriptor = match and match.Markers[markerId]
	if self._destroyed or match == nil or descriptor == nil then
		return self:_reject(matchId, markerId, player, "InteractionUnavailable")
	end
	if not self._isPlayer(player) or player.Parent ~= self._players then
		return self:_reject(matchId, markerId, nil, "InvalidPlayer")
	end
	if not self:_consumeToken(player.UserId) then
		return self:_reject(matchId, markerId, player, "RateLimited")
	end

	-- ProximityPrompt activation is client-triggerable at arbitrary range and
	-- frequency. Do not trust the character's replicated position without a
	-- current positive server movement-trust decision.
	if self._movementValidator == nil then
		return self:_reject(matchId, markerId, player, "MovementValidatorUnavailable")
	end
	local movementCallOk, movementTrusted, movementReason = pcall(
		self._movementValidator.IsTrusted, self._movementValidator, player
	)
	if not movementCallOk then
		return self:_reject(matchId, markerId, player, "MovementValidationUnavailable")
	end
	if movementTrusted ~= true then
		return self:_reject(matchId, markerId, player, movementReason or "MovementUntrusted")
	end

	local currentMatch, matchReason = self._matches:GetMatchSnapshot()
	if currentMatch == nil or currentMatch.MatchId ~= matchId
		or (match.MapId ~= nil and currentMatch.MapId ~= match.MapId)
		or currentMatch.MapVersion ~= match.MapVersion then
		return self:_reject(matchId, markerId, player, matchReason or "MatchUnavailable")
	end
	local rosterMember = false
	if typeof(currentMatch.RosterUserIds) == "table" then
		for _, userId in ipairs(currentMatch.RosterUserIds) do
			if userId == player.UserId then rosterMember = true break end
		end
	end
	if not rosterMember then
		return self:_reject(matchId, markerId, player, "PlayerNotInMatchRoster")
	end
	if descriptor.AllowedPhases[currentMatch.Phase] ~= true then
		return self:_reject(matchId, markerId, player, "InvalidMatchPhase")
	end

	local role = self._roles:GetPlayerRole(player)
	if role == nil or descriptor.AllowedRoles[role] ~= true then
		return self:_reject(matchId, markerId, player, "RoleNotAuthorized")
	end

	local objective, objectiveReason = self._objectives:GetObjectiveSnapshot(matchId, descriptor.ObjectiveId)
	if objective == nil then
		return self:_reject(matchId, markerId, player, objectiveReason or "ObjectiveUnavailable")
	end
	if objective.IsFinalEscape == true or objective.ObjectiveType == "FinalEscape" then
		return self:_reject(matchId, markerId, player, "DedicatedEscapePathRequired")
	end
	if objective.State ~= "Available" and objective.State ~= "InProgress" then
		return self:_reject(matchId, markerId, player, "ObjectiveNotActive")
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character == nil or humanoid == nil or humanoid.Health <= 0
		or root == nil or not root:IsA("BasePart") then
		return self:_reject(matchId, markerId, player, "CharacterNotReady")
	end
	if descriptor.Part.Parent == nil or not descriptor.Part:IsDescendantOf(match.Model)
		or descriptor.Part.Anchored ~= true or descriptor.Part.CanQuery ~= true
		or not descriptor.Prompt.Enabled then
		return self:_reject(matchId, markerId, player, "InteractionMarkerUnavailable")
	end

	local effectiveDistance = math.min(descriptor.MaxDistance, descriptor.Prompt.MaxActivationDistance)
	if not isFinite(effectiveDistance) or effectiveDistance <= 0
		or (root.Position - descriptor.Part.Position).Magnitude > effectiveDistance then
		return self:_reject(matchId, markerId, player, "OutsideInteractionRange")
	end
	if not self:_hasLineOfSight(character, descriptor.Part) then
		return self:_reject(matchId, markerId, player, "InteractionLineOfSightBlocked")
	end

	local now = self._clock()
	local cooldownKey = tostring(player.UserId) .. ":" .. descriptor.ObjectiveId
	if now < (match.Cooldowns[cooldownKey] or 0) then
		return self:_reject(matchId, markerId, player, "InteractionOnCooldown")
	end

	-- Server-side GUID and descriptor values prevent client-controlled progress,
	-- objective selection and operation identity.
	local operationId = self._http:GenerateGUID(false)
	local succeeded, snapshot, reason = self._objectives:UpdateProgress(
		player,
		descriptor.ObjectiveId,
		descriptor.ProgressAmount,
		operationId,
		matchId
	)
	if not succeeded then
		return self:_reject(matchId, markerId, player, reason or "ObjectiveProgressRejected")
	end

	match.Cooldowns[cooldownKey] = now + descriptor.CooldownSeconds
	self.InteractionChanged:Fire("Succeeded", matchId, {
		MarkerId = markerId,
		ObjectiveId = descriptor.ObjectiveId,
		UserId = player.UserId,
		ObjectiveState = snapshot.State,
		CurrentProgress = snapshot.CurrentProgress,
		RequiredProgress = snapshot.RequiredProgress,
	})
	return true, snapshot, nil
end

function ObjectiveInteractionAdapter:Initialize(matchContext: any, mapData: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(matchContext) ~= "table"
		or not isNonEmptyString(matchContext.MatchId, 64)
		or not isNonEmptyString(matchContext.MapId, 64)
		or typeof(mapData) ~= "table"
		or mapData.MapId ~= matchContext.MapId
		or not isNonEmptyString(mapData.MapVersion, 64)
		or mapData.MapVersion == "TBD"
		or typeof(mapData.VersionBundle) ~= "table"
		or not isNonEmptyString(mapData.VersionBundle.ObjectiveGraphVersion, 64)
		or mapData.VersionBundle.ObjectiveGraphVersion == "TBD"
		or typeof(mapData.Model) ~= "Instance" or not mapData.Model:IsA("Model")
		or typeof(mapData.ObjectiveDefinitions) ~= "Instance" or not mapData.ObjectiveDefinitions:IsA("Folder") then
		return false, nil, "InvalidObjectiveInteractionContext"
	end
	if self._matchesById[matchContext.MatchId] ~= nil then
		return false, nil, "AlreadyInitialized"
	end

	local points = mapData.ObjectivePoints or mapData.Model:FindFirstChild("ObjectivePoints")
	if typeof(points) ~= "Instance" or not points:IsA("Folder")
		or not points:IsDescendantOf(mapData.Model) then
		return false, nil, "ObjectivePointsMissing"
	end

	local objectiveTypes = {}
	for _, definition in ipairs(mapData.ObjectiveDefinitions:GetChildren()) do
		local objectiveId = definition:GetAttribute("ObjectiveId")
		local objectiveType = definition:GetAttribute("ObjectiveType")
		if isNonEmptyString(objectiveId, MAX_OBJECTIVE_ID_LENGTH)
			and typeof(objectiveType) == "string" then
			if objectiveTypes[objectiveId] ~= nil then return false, nil, "DuplicateObjectiveDefinition" end
			objectiveTypes[objectiveId] = objectiveType
		end
	end

	local descriptors = {}
	local connections = {}
	local cooldowns = {}
	local function rollback(reason: string)
		for _, connection in ipairs(connections) do connection:Disconnect() end
		table.clear(connections)
		return false, nil, reason
	end

	for _, marker in ipairs(points:GetDescendants()) do
		if marker:IsA("BasePart") and marker:GetAttribute("ObjectiveId") ~= nil then
			local objectiveId = marker:GetAttribute("ObjectiveId")
			local objectiveType = objectiveTypes[objectiveId]
			local prompt = marker:FindFirstChildWhichIsA("ProximityPrompt", true)
			if objectiveType == nil or prompt == nil or not prompt.Enabled then
				return rollback("InvalidObjectivePointDefinition")
			end

			local allowedRoles = parseCsv(marker:GetAttribute("AllowedRoles"), DEFAULT_ROLES)
			local allowedPhases = parseCsv(marker:GetAttribute("AllowedPhases"), DEFAULT_PHASES)
			local progressAmount = marker:GetAttribute("ProgressAmount")
			local maxDistance = marker:GetAttribute("MaxInteractionDistance")
			local cooldownSeconds = marker:GetAttribute("InteractionCooldownSeconds")
			if maxDistance == nil then maxDistance = prompt.MaxActivationDistance end
			if not isFinite(prompt.MaxActivationDistance)
				or prompt.MaxActivationDistance <= 0
				or prompt.MaxActivationDistance > MAX_INTERACTION_DISTANCE then
				return rollback("InvalidPromptDistance")
			end
			if not isFinite(maxDistance) or maxDistance <= 0 then
				return rollback("InvalidInteractionDistance")
			end

			local markerId = marker:GetAttribute("MarkerId") or marker.Name
			local validated, validationReason = ObjectiveInteractionAdapter.ValidateMarkerDescriptor({
				MarkerId = markerId,
				ObjectiveId = objectiveId,
				ProgressAmount = progressAmount,
				MaxDistance = math.min(maxDistance, prompt.MaxActivationDistance),
				CooldownSeconds = cooldownSeconds,
				AllowedRoles = allowedRoles,
				AllowedPhases = allowedPhases,
			})
			if validated == nil then return rollback(validationReason or "InvalidObjectivePointDefinition") end
			if descriptors[validated.MarkerId] ~= nil then return rollback("DuplicateObjectiveMarker") end

			local objective, objectiveReason = self._objectives:GetObjectiveSnapshot(
				matchContext.MatchId,
				validated.ObjectiveId
			)
			if objective == nil then return rollback(objectiveReason or "ObjectiveUnavailable") end
			if objective.IsFinalEscape == true or objective.ObjectiveType == "FinalEscape"
				or objectiveType == "FinalEscape" then
				return rollback("DedicatedEscapePathRequired")
			end

			local entry = {
				MarkerId = validated.MarkerId,
				ObjectiveId = validated.ObjectiveId,
				ProgressAmount = validated.ProgressAmount,
				MaxDistance = validated.MaxDistance,
				CooldownSeconds = validated.CooldownSeconds,
				AllowedRoles = validated.AllowedRoles,
				AllowedPhases = validated.AllowedPhases,
				Part = marker,
				Prompt = prompt,
			}
			descriptors[entry.MarkerId] = entry
			prompt.RequiresLineOfSight = true
			local connection = prompt.Triggered:Connect(function(player)
				self:_onTriggered(matchContext.MatchId, entry.MarkerId, player)
			end)
			table.insert(connections, connection)
		end
	end

	if next(descriptors) == nil then return rollback("NoObjectiveInteractionMarkers") end
	self._matchesById[matchContext.MatchId] = {
		MapId = matchContext.MapId,
		MapVersion = mapData.MapVersion,
		ObjectiveGraphVersion = mapData.VersionBundle.ObjectiveGraphVersion,
		Model = mapData.Model,
		Markers = descriptors,
		Connections = connections,
		Cooldowns = cooldowns,
		InitializedAt = self._clock(),
	}
	return true, {
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = mapData.MapVersion,
		ObjectiveGraphVersion = mapData.VersionBundle.ObjectiveGraphVersion,
		MarkerCount = (function()
			local count = 0
			for _ in pairs(descriptors) do count += 1 end
			return count
		end)(),
	}, nil
end

function ObjectiveInteractionAdapter:GetReadiness(matchId: string)
	if self._destroyed then return false, "ServiceUnavailable" end
	local match = self._matchesById[matchId]
	if match == nil then return false, "InteractionAdapterNotInitialized" end
	local count = 0
	for _ in pairs(match.Markers) do count += 1 end
	return true, {
		MatchId = matchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		ObjectiveGraphVersion = match.ObjectiveGraphVersion,
		MarkerCount = count,
	}, nil
end

function ObjectiveInteractionAdapter:DestroyMatch(matchId: string)
	local match = self._matchesById[matchId]
	if match == nil then return true, nil end
	for _, connection in ipairs(match.Connections) do
		connection:Disconnect()
	end
	table.clear(match.Cooldowns)
	self._matchesById[matchId] = nil
	if next(self._matchesById) == nil then
		table.clear(self._tokensByUserId)
	end
	return true, nil
end

function ObjectiveInteractionAdapter:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	self._movementValidator = nil
	local matchIds = {}
	for matchId in pairs(self._matchesById) do table.insert(matchIds, matchId) end
	for _, matchId in ipairs(matchIds) do self:DestroyMatch(matchId) end
	self._tokensByUserId = {}
	self.InteractionChanged:Destroy()
	return true
end

return ObjectiveInteractionAdapter
