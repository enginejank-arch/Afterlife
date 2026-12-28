--!strict
-- AFTERLIFE | ObjectiveInteractionAdapter
-- Converts server-observed ProximityPrompt activations into validated objective
-- progress. Client input never supplies progress, role, target instances or rewards.
--
-- Map authoring contract:
--   Anchored BasePart in the active map model, with a ProximityPrompt descendant.
--   Attributes on the BasePart:
--     AfterlifeObjectiveId: string
--     AfterlifeMarkerId: string (unique within the map)
--     AfterlifeActionId: string
--     AfterlifeProgress: number (finite, > 0, server-authored)
--     AfterlifeAllowedPhases: comma-separated MatchService phase names
--     AfterlifeInteractionRadius: number (1..18 studs)
--     AfterlifeCooldownSeconds: number (0.5..30 seconds)
--
-- Required-item actions are deliberately rejected until the inventory transaction
-- adapter is composed. A prompt is not an authorization boundary by itself.

local ObjectiveInteractionAdapter = {}
ObjectiveInteractionAdapter.__index = ObjectiveInteractionAdapter

local VALID_PHASES = table.freeze({
	Preparation = true,
	Active = true,
	Escalation = true,
	FinalObjective = true,
})

local MAX_INTERACTION_RADIUS = 18
local MIN_COOLDOWN = 0.5
local MAX_COOLDOWN = 30
local PLAYER_BUCKET_CAPACITY = 8
local PLAYER_BUCKET_REFILL_PER_SECOND = 1
local MAX_PROGRESS_PER_ACTIVATION = 1000

local function finiteNumber(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function parseAllowedPhases(value: any): {[string]: boolean}?
	if typeof(value) ~= "string" or #value == 0 or #value > 128 then
		return nil
	end
	local phases: {[string]: boolean} = {}
	for token in string.gmatch(value, "[^,]+") do
		local phase = string.gsub(token, "^%s*(.-)%s*$", "%1")
		if not VALID_PHASES[phase] or phases[phase] then
			return nil
		end
		phases[phase] = true
	end
	if next(phases) == nil then return nil end
	return phases
end

local function getCharacterRoot(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if character == nil then return nil, nil, nil end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil then
		return character, nil, humanoid
	end
	return character, root, humanoid
end

function ObjectiveInteractionAdapter.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.Workspace ~= nil, "WorkspaceRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	assert(dependencies.MatchService ~= nil, "MatchServiceRequired")
	assert(dependencies.MapLoader ~= nil, "MapLoaderRequired")
	assert(dependencies.ObjectiveService ~= nil, "ObjectiveServiceRequired")
	assert(dependencies.MovementValidator ~= nil, "MovementValidatorRequired")

	local self = setmetatable({}, ObjectiveInteractionAdapter)
	self._players = dependencies.Players
	self._workspace = dependencies.Workspace
	self._http = dependencies.HttpService
	self._matchService = dependencies.MatchService
	self._mapLoader = dependencies.MapLoader
	self._objectives = dependencies.ObjectiveService
	self._movementValidator = dependencies.MovementValidator
	self._clock = dependencies.Clock or os.clock
	assert(typeof(self._clock) == "function", "InvalidClock")
	self._logger = dependencies.Logger
	self._connections = {}
	self._markerConnections = {}
	self._markerCooldowns = {}
	self._playerBuckets = {}
	self._sequences = {}
	self._matchId = nil
	self._mapModel = nil
	self._started = false
	self._destroyed = false
	return self
end

function ObjectiveInteractionAdapter:_log(eventName: string, reason: string?)
	if typeof(self._logger) == "function" then
		task.defer(function()
			pcall(self._logger, eventName, reason)
		end)
	end
end

function ObjectiveInteractionAdapter:_consumePlayerToken(userId: number): boolean
	local now = self._clock()
	local bucket = self._playerBuckets[userId]
	if bucket == nil then
		bucket = { Tokens = PLAYER_BUCKET_CAPACITY, UpdatedAt = now }
		self._playerBuckets[userId] = bucket
	end
	local elapsed = math.max(0, now - bucket.UpdatedAt)
	bucket.Tokens = math.min(
		PLAYER_BUCKET_CAPACITY,
		bucket.Tokens + elapsed * PLAYER_BUCKET_REFILL_PER_SECOND
	)
	bucket.UpdatedAt = now
	if bucket.Tokens < 1 then return false end
	bucket.Tokens -= 1
	return true
end

function ObjectiveInteractionAdapter:_validateMarker(marker: BasePart): (any?, string?)
	local objectiveId = marker:GetAttribute("AfterlifeObjectiveId")
	local markerId = marker:GetAttribute("AfterlifeMarkerId")
	local actionId = marker:GetAttribute("AfterlifeActionId")
	local progress = marker:GetAttribute("AfterlifeProgress")
	local radius = marker:GetAttribute("AfterlifeInteractionRadius")
	local cooldown = marker:GetAttribute("AfterlifeCooldownSeconds")
	local phases = parseAllowedPhases(marker:GetAttribute("AfterlifeAllowedPhases"))

	if typeof(objectiveId) ~= "string" or #objectiveId < 1 or #objectiveId > 64
		or typeof(markerId) ~= "string" or #markerId < 1 or #markerId > 64
		or typeof(actionId) ~= "string" or #actionId < 1 or #actionId > 64
		or not finiteNumber(progress) or progress <= 0 or progress > MAX_PROGRESS_PER_ACTIVATION
		or not finiteNumber(radius) or radius < 1 or radius > MAX_INTERACTION_RADIUS
		or not finiteNumber(cooldown) or cooldown < MIN_COOLDOWN or cooldown > MAX_COOLDOWN
		or phases == nil then
		return nil, "InvalidMarkerConfiguration"
	end
	if marker.Anchored ~= true or marker.CanQuery ~= true then
		return nil, "MarkerMustBeAnchoredAndQueryable"
	end
	if marker:GetAttribute("AfterlifeRequiredItemId") ~= nil then
		return nil, "RequiredItemAdapterNotIntegrated"
	end

	return {
		ObjectiveId = objectiveId,
		MarkerId = markerId,
		ActionId = actionId,
		Progress = progress,
		Radius = radius,
		Cooldown = cooldown,
		AllowedPhases = phases,
	}, nil
end

function ObjectiveInteractionAdapter:_hasLineOfSight(character: Model, root: BasePart, marker: BasePart): boolean
	local direction = marker.Position - root.Position
	if direction.Magnitude <= 0 then return true end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.IgnoreWater = true
	local result = self._workspace:Raycast(root.Position, direction, params)
	return result ~= nil and result.Instance == marker
end

function ObjectiveInteractionAdapter:_onTriggered(marker: BasePart, prompt: ProximityPrompt, player: Player)
	if self._destroyed or self._matchId == nil or player.Parent ~= self._players or prompt.Enabled ~= true then return end
	if self._mapModel == nil or not marker:IsDescendantOf(self._mapModel)
		or not prompt:IsDescendantOf(marker) then return end

	local config, configReason = self:_validateMarker(marker)
	if config == nil then
		self:_log("ObjectiveInteractionRejected", configReason)
		return
	end

	local snapshot = self._matchService:GetMatchSnapshot()
	if typeof(snapshot) ~= "table" or snapshot.MatchId ~= self._matchId then return end
	if config.AllowedPhases[snapshot.Phase] ~= true then return end

	local character, root, humanoid = getCharacterRoot(player)
	if character == nil or root == nil or humanoid == nil or humanoid.Health <= 0 then return end
	local movementCallOk, movementTrusted, movementReason = pcall(function()
		return self._movementValidator:IsTrusted(player)
	end)
	if not movementCallOk or movementTrusted ~= true then
		self:_log("ObjectiveInteractionRejected", if movementCallOk then movementReason or "MovementUntrusted" else "MovementValidatorError")
		return
	end

	local distance = (root.Position - marker.Position).Magnitude
	if distance > config.Radius then return end
	if not self:_hasLineOfSight(character, root, marker) then return end

	local cooldownKey = tostring(player.UserId) .. ":" .. config.MarkerId
	local now = self._clock()
	local lastAt = self._markerCooldowns[cooldownKey]
	if lastAt ~= nil and now - lastAt < config.Cooldown then return end
	if not self:_consumePlayerToken(player.UserId) then return end

	-- Reserve the cooldown before entering the objective service. The service is
	-- synchronous and server-owned; failed validation does not open a spam loop.
	self._markerCooldowns[cooldownKey] = now
	local sequenceKey = tostring(player.UserId) .. ":" .. config.MarkerId
	local sequence = (self._sequences[sequenceKey] or 0) + 1
	self._sequences[sequenceKey] = sequence
	local interactionId = self._matchId .. ":" .. tostring(player.UserId) .. ":"
		.. config.MarkerId .. ":" .. tostring(sequence) .. ":" .. self._http:GenerateGUID(false)

	local ok, objectiveSnapshot, reason = self._objectives:UpdateProgress(
		player,
		config.ObjectiveId,
		config.Progress,
		interactionId,
		self._matchId
	)
	if not ok then
		self:_log("ObjectiveInteractionRejected", reason)
		return
	end
	self:_log("ObjectiveInteractionCommitted", config.ActionId)
end

function ObjectiveInteractionAdapter:_unbindMarkers()
	for _, connection in ipairs(self._markerConnections) do
		connection:Disconnect()
	end
	table.clear(self._markerConnections)
	self._mapModel = nil
end

function ObjectiveInteractionAdapter:_bindActiveMap(matchId: string)
	self:_unbindMarkers()
	local mapModel, reason = self._mapLoader:GetLoadedMap(matchId)
	if mapModel == nil or not mapModel:IsA("Model") then
		self:_log("ObjectiveMarkerBindingDeferred", reason or "MapNotLoaded")
		return false
	end
	self._mapModel = mapModel
	local markerIds: {[string]: boolean} = {}
	local bound = 0
	for _, descendant in ipairs(mapModel:GetDescendants()) do
		if descendant:IsA("BasePart") and descendant:GetAttribute("AfterlifeMarkerId") ~= nil then
			local config, configReason = self:_validateMarker(descendant)
			if config == nil or markerIds[config.MarkerId] then
				self:_log("ObjectiveMarkerInvalid", configReason or "DuplicateMarkerId")
				self:_unbindMarkers()
				return false
			end
			markerIds[config.MarkerId] = true
			local prompts = {}
			for _, child in ipairs(descendant:GetDescendants()) do
				if child:IsA("ProximityPrompt") then table.insert(prompts, child) end
			end
			if #prompts == 0 then
				self:_log("ObjectiveMarkerInvalid", "ProximityPromptMissing")
				self:_unbindMarkers()
				return false
			end
			for _, prompt in ipairs(prompts) do
				table.insert(self._markerConnections, prompt.Triggered:Connect(function(player)
					self:_onTriggered(descendant, prompt, player)
				end))
				bound += 1
			end
		end
	end
	if bound == 0 then
		self:_log("ObjectiveMarkerBindingDeferred", "NoAuthoredObjectiveMarkers")
		return false
	end
	self:_log("ObjectiveMarkersBound", tostring(bound))
	return true
end

function ObjectiveInteractionAdapter:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._started then return false, "AlreadyStarted" end
	self._started = true
	table.insert(self._connections, self._matchService.PhaseChanged.Event:Connect(function(phase, snapshot)
		if typeof(snapshot) ~= "table" then return end
		if phase == "Preparation" then
			self._matchId = snapshot.MatchId
			self:_bindActiveMap(snapshot.MatchId)
		elseif phase == "Closed" then
			self:_unbindMarkers()
		end
	end))
	local snapshot = self._matchService:GetMatchSnapshot()
	if typeof(snapshot) == "table" and snapshot.MatchId ~= nil then
		self._matchId = snapshot.MatchId
		if snapshot.Phase ~= "Lobby" then self:_bindActiveMap(snapshot.MatchId) end
	end
	return true, nil
end

function ObjectiveInteractionAdapter:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	self:_unbindMarkers()
	for _, connection in ipairs(self._connections) do connection:Disconnect() end
	table.clear(self._connections)
	table.clear(self._markerCooldowns)
	table.clear(self._playerBuckets)
	table.clear(self._sequences)
	self._matchId = nil
	return true
end

return ObjectiveInteractionAdapter
