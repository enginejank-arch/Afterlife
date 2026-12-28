--!strict
-- RUINED SEASON | EscapeCoordinator
-- Validates each survivor's extraction independently. Team victory occurs only
-- after every admitted survivor has a committed escape record.

local EscapeCoordinator = {}
EscapeCoordinator.__index = EscapeCoordinator

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local DEFAULT_RATE_CAPACITY = 6
local DEFAULT_RATE_REFILL_PER_SECOND = 2

function EscapeCoordinator.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.ObjectiveService ~= nil, "ObjectiveServiceRequired")
	assert(dependencies.SurvivorStateService ~= nil, "SurvivorStateServiceRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(dependencies.MatchService ~= nil, "MatchServiceRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	local self = setmetatable({}, EscapeCoordinator)
	self._players = dependencies.Players
	self._isPlayer = dependencies.IsPlayer or function(player)
		return typeof(player) == "Instance" and player:IsA("Player") and player.Parent == self._players
	end
	self._objectives = dependencies.ObjectiveService
	self._participants = dependencies.SurvivorStateService
	self._roles = dependencies.RoleService
	self._matches = dependencies.MatchService
	self._http = dependencies.HttpService
	self._movementValidator = dependencies.MovementValidator
	self._clock = dependencies.MonotonicClock or os.clock
	self._rateCapacity = if finite(dependencies.RateCapacity) and dependencies.RateCapacity >= 1
		then dependencies.RateCapacity else DEFAULT_RATE_CAPACITY
	self._rateRefillPerSecond = if finite(dependencies.RateRefillPerSecond)
		and dependencies.RateRefillPerSecond > 0 then dependencies.RateRefillPerSecond
		else DEFAULT_RATE_REFILL_PER_SECOND
	self._matchContexts = {}
	self._destroyed = false
	local playerRemoving = self._players.PlayerRemoving
	if playerRemoving ~= nil and typeof(playerRemoving.Connect) == "function" then
		self._playerRemovingConnection = playerRemoving:Connect(function(player)
			for _, context in pairs(self._matchContexts) do
				context.RateLimit[player.UserId] = nil
			end
		end)
	end
	self.EscapeChanged = Instance.new("BindableEvent")
	return self
end

function EscapeCoordinator:Initialize(matchContext: any, mapData: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(matchContext) ~= "table" or typeof(matchContext.MatchId) ~= "string"
		or typeof(mapData) ~= "table" then
		return false, nil, "InvalidEscapeContext"
	end
	if self._matchContexts[matchContext.MatchId] ~= nil then return false, nil, "AlreadyInitialized" end
	local points = mapData.ExtractionPoints
	if typeof(points) ~= "Instance" or not points:IsA("Folder") then
		return false, nil, "ExtractionPointsMissing"
	end
	local markers = {}
	local connections = {}
	local cooldowns = {}
	for _, marker in ipairs(points:GetChildren()) do
		if not marker:IsA("BasePart") then return false, nil, "InvalidExtractionMarker" end
		local markerId = marker:GetAttribute("ExtractionMarkerId")
		local cooldownSeconds = marker:GetAttribute("InteractionCooldownSeconds")
		local prompt = marker:FindFirstChildWhichIsA("ProximityPrompt", true)
		if typeof(markerId) ~= "string" or markerId == "" or #markerId > 64
			or not finite(cooldownSeconds) or cooldownSeconds < 0 or prompt == nil
			or marker.Anchored ~= true or marker.CanQuery ~= true
			or not prompt.Enabled or markers[markerId] ~= nil then
			return false, nil, "InvalidExtractionMarkerDefinition"
		end
		markers[markerId] = { Part = marker, Prompt = prompt, CooldownSeconds = cooldownSeconds }
		prompt.RequiresLineOfSight = true
		local connection = prompt.Triggered:Connect(function(player)
			self:AttemptEscape(player, matchContext.MatchId, markerId)
		end)
		table.insert(connections, connection)
	end
	if next(markers) == nil then return false, nil, "NoExtractionMarkers" end
	self._matchContexts[matchContext.MatchId] = {
		MapVersion = matchContext.MapVersion or mapData.MapVersion,
		Markers = markers,
		Connections = connections,
		Cooldowns = cooldowns,
		RateLimit = {},
		IsPaused = false,
	}
	return true, { MatchId = matchContext.MatchId, MarkerCount = (function()
		local count = 0
		for _ in pairs(markers) do count += 1 end
		return count
	end)() }, nil
end

function EscapeCoordinator:_consumeRateLimit(context: any, userId: number, now: number): boolean
	local bucket = context.RateLimit[userId]
	if bucket == nil then
		context.RateLimit[userId] = {
			Tokens = self._rateCapacity - 1,
			UpdatedAt = now,
		}
		return true
	end
	local elapsed = math.max(0, now - bucket.UpdatedAt)
	bucket.Tokens = math.min(self._rateCapacity,
		bucket.Tokens + elapsed * self._rateRefillPerSecond)
	bucket.UpdatedAt = now
	if bucket.Tokens < 1 then return false end
	bucket.Tokens -= 1
	return true
end

function EscapeCoordinator:SetMovementValidator(movementValidator: any?): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if movementValidator ~= nil and typeof(movementValidator.IsTrusted) ~= "function" then
		return false, "MovementTrustMethodRequired"
	end
	self._movementValidator = movementValidator
	return true, nil
end

function EscapeCoordinator:SetMatchPaused(matchId: string, paused: boolean)
	if self._destroyed then return false, "ServiceUnavailable" end
	if typeof(paused) ~= "boolean" then return false, "InvalidPauseState" end
	local context = self._matchContexts[matchId]
	if context == nil then return false, "EscapeNotInitialized" end
	context.IsPaused = paused
	return true, nil
end

function EscapeCoordinator:AttemptEscape(player: any, matchId: string, markerId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if not self._isPlayer(player) or player.Parent ~= self._players
		or typeof(matchId) ~= "string" or typeof(markerId) ~= "string" then
		return "Rejected", nil, "InvalidEscapeRequest"
	end
	local context = self._matchContexts[matchId]
	if context == nil then return "Rejected", nil, "EscapeNotInitialized" end
	if context.IsPaused == true then return "Rejected", nil, "MatchPaused" end
	local now = self._clock()
	if not finite(now) then return "Unavailable", nil, "EscapeClockUnavailable" end
	if not self:_consumeRateLimit(context, player.UserId, now) then
		return "Rejected", nil, "RateLimited"
	end
	if self._movementValidator == nil or typeof(self._movementValidator.IsTrusted) ~= "function" then
		return "Unavailable", nil, "MovementValidatorUnavailable"
	end
	local movementCallOk, movementTrusted, movementReason = pcall(
		self._movementValidator.IsTrusted, self._movementValidator, player
	)
	if not movementCallOk then return "Unavailable", nil, "MovementValidationUnavailable" end
	if movementTrusted ~= true then return "Rejected", nil, movementReason or "MovementUntrusted" end
	if self._roles:GetPlayerMatchId(player) ~= matchId or not self._roles:IsSurvivor(player) then
		return "Rejected", nil, "SurvivorRoleRequired"
	end
	local match = self._matches:GetMatchSnapshot()
	if match == nil or match.MatchId ~= matchId or match.MapVersion ~= context.MapVersion
		or (match.Phase ~= "Active" and match.Phase ~= "Escalation" and match.Phase ~= "FinalObjective") then
		return "Rejected", nil, "InvalidMatchPhase"
	end
	local outcome = self._objectives:GetOutcomeSnapshot(matchId)
	if outcome == nil or outcome.ExtractionReady ~= true then return "Rejected", nil, "ExtractionNotReady" end
	local participantStatus, participant = self._participants:GetParticipantSnapshot(matchId, player.UserId)
	if participantStatus ~= "Found" or participant == nil then
		return participantStatus, nil, "SurvivorParticipantStateUnavailable"
	end
	if participant.Role ~= "Survivor" then return "Rejected", nil, "SurvivorRoleRequired" end
	if participant.ParticipationState == "Escaped" then return "AlreadyApplied", participant, nil end
	if participant.ParticipationState ~= "Active" and participant.ParticipationState ~= "Revived" then
		return "Rejected", participant, "ParticipantNotEligibleToEscape"
	end
	local marker = context.Markers[markerId]
	if marker == nil or marker.Part.Parent == nil or not marker.Part.Anchored
		or not marker.Part.CanQuery or not marker.Prompt.Enabled then
		return "Rejected", nil, "ExtractionMarkerUnavailable"
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return "Rejected", nil, "CharacterNotReady"
	end
	if (root.Position - marker.Part.Position).Magnitude > marker.Prompt.MaxActivationDistance then
		return "Rejected", nil, "OutsideExtractionRange"
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(root.Position, marker.Part.Position - root.Position, params)
	if hit ~= nil and hit.Instance ~= marker.Part and not hit.Instance:IsDescendantOf(marker.Part) then
		return "Rejected", nil, "ExtractionLineOfSightBlocked"
	end

	local cooldownKey = tostring(player.UserId) .. ":" .. markerId
	if now < (context.Cooldowns[cooldownKey] or 0) then return "Rejected", nil, "ExtractionOnCooldown" end
	local operationId = self._http:GenerateGUID(false)
	local status, snapshot, reason = self._participants:MarkEscaped(matchId, player.UserId, operationId, {
		ExtractionId = markerId,
		MapVersion = context.MapVersion,
	})
	if status ~= "Succeeded" and status ~= "AlreadyApplied" then return status, snapshot, reason end
	context.Cooldowns[cooldownKey] = now + marker.CooldownSeconds
	player:SetAttribute("RuinedSeasonParticipantState", "Escaped")
	self.EscapeChanged:Fire(matchId, player.UserId, snapshot)
	return status, snapshot, nil
end

function EscapeCoordinator:DestroyMatch(matchId: string)
	local context = self._matchContexts[matchId]
	if context == nil then return true, nil end
	for _, connection in ipairs(context.Connections) do connection:Disconnect() end
	table.clear(context.Cooldowns)
	table.clear(context.RateLimit)
	self._matchContexts[matchId] = nil
	return true, nil
end

function EscapeCoordinator:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	self._movementValidator = nil
	if self._playerRemovingConnection ~= nil then
		self._playerRemovingConnection:Disconnect()
		self._playerRemovingConnection = nil
	end
	for matchId in pairs(self._matchContexts) do self:DestroyMatch(matchId) end
	self.EscapeChanged:Destroy()
	return true
end

return EscapeCoordinator
