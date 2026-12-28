--!strict
-- AFTERLIFE | MovementValidator
-- Server-observed horizontal movement validation for client-owned characters.
--
-- This module deliberately does not read Humanoid.WalkSpeed as an authority.
-- Its policy is injected from server-owned match/ability state. It does not
-- kick or ban players; a violation marks movement untrusted until an authorized
-- server recovery path explicitly calls ResetPlayer after restoring a safe state.

local MovementValidator = {}
MovementValidator.__index = MovementValidator

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function isFiniteVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

local function validatePolicy(value: any): (any?, string?)
	if typeof(value) ~= "table" then return nil, "MovementPolicyUnavailable" end
	local maxSpeed = value.MaxHorizontalSpeed
	local burstCapacity = value.BurstAllowanceStuds
	local refillRate = value.BurstRefillStudsPerSecond
	if not isFiniteNumber(maxSpeed) or maxSpeed < 0 then
		return nil, "InvalidMaxHorizontalSpeed"
	end
	if not isFiniteNumber(burstCapacity) or burstCapacity < 0 then
		return nil, "InvalidBurstAllowance"
	end
	if not isFiniteNumber(refillRate) or refillRate < 0 then
		return nil, "InvalidBurstRefillRate"
	end
	return {
		MaxHorizontalSpeed = maxSpeed,
		BurstAllowanceStuds = burstCapacity,
		BurstRefillStudsPerSecond = refillRate,
		MatchId = if typeof(value.MatchId) == "string" then value.MatchId else nil,
	}, nil
end

-- Pure, deterministic evaluator. The vertical axis is intentionally excluded:
-- jump/fall/knockback/ladder rules need a separately authored movement model.
function MovementValidator.EvaluateSample(
	previousPosition: any,
	currentPosition: any,
	elapsedSeconds: any,
	remainingBurstAllowance: any,
	policyValue: any
): (any?, string?)
	if not isFiniteVector3(previousPosition) or not isFiniteVector3(currentPosition) then
		return nil, "InvalidPosition"
	end
	if not isFiniteNumber(elapsedSeconds) or elapsedSeconds <= 0 then
		return nil, "InvalidElapsedTime"
	end
	if not isFiniteNumber(remainingBurstAllowance) or remainingBurstAllowance < 0 then
		return nil, "InvalidBurstBalance"
	end

	local policy, policyReason = validatePolicy(policyValue)
	if policy == nil then return nil, policyReason end

	local availableBurst = math.min(
		policy.BurstAllowanceStuds,
		remainingBurstAllowance + policy.BurstRefillStudsPerSecond * elapsedSeconds
	)
	local delta = currentPosition - previousPosition
	local horizontalDistance = Vector3.new(delta.X, 0, delta.Z).Magnitude
	local speedBudget = policy.MaxHorizontalSpeed * elapsedSeconds
	local excessDistance = math.max(0, horizontalDistance - speedBudget)
	local allowedDistance = speedBudget + availableBurst
	local accepted = excessDistance <= availableBurst

	return {
		Accepted = accepted,
		HorizontalDistance = horizontalDistance,
		VerticalDelta = delta.Y,
		ElapsedSeconds = elapsedSeconds,
		ObservedHorizontalSpeed = horizontalDistance / elapsedSeconds,
		SpeedBudgetDistance = speedBudget,
		AvailableBurstAllowance = availableBurst,
		ExcessDistance = excessDistance,
		AllowedHorizontalDistance = allowedDistance,
		RemainingBurstAllowance = if accepted then availableBurst - excessDistance else 0,
		Reason = if accepted then nil else "HorizontalMovementBudgetExceeded",
	}, nil
end

local function getCharacterParts(player: any): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if character == nil or not character:IsA("Model") then return nil, nil, nil end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil then
		return character, nil, humanoid
	end
	return character, root, humanoid
end

function MovementValidator.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.RunService ~= nil, "RunServiceRequired")
	assert(dependencies.RunService:IsServer() == true, "ServerOnly")
	assert(typeof(dependencies.PolicyProvider) == "function", "PolicyProviderRequired")
	assert(typeof(dependencies.MatchId) == "string" and dependencies.MatchId ~= "", "MatchIdRequired")
	assert(typeof(dependencies.OnViolation) == "function", "OnViolationRequired")

	local sampleInterval = dependencies.SampleIntervalSeconds
	local maximumGap = dependencies.MaxSampleGapSeconds
	local maximumExemption = dependencies.MaxExemptionSeconds
	assert(isFiniteNumber(sampleInterval) and sampleInterval >= 0.02 and sampleInterval <= 1,
		"InvalidSampleIntervalSeconds")
	assert(isFiniteNumber(maximumGap) and maximumGap > sampleInterval,
		"InvalidMaxSampleGapSeconds")
	assert(isFiniteNumber(maximumExemption) and maximumExemption > 0,
		"InvalidMaxExemptionSeconds")

	local self = setmetatable({}, MovementValidator)
	self._players = dependencies.Players
	self._matchId = dependencies.MatchId
	self._runService = dependencies.RunService
	self._policyProvider = dependencies.PolicyProvider
	self._onViolation = dependencies.OnViolation
	self._sampleInterval = sampleInterval
	self._maxSampleGap = maximumGap
	self._maxExemption = maximumExemption
	self._clock = dependencies.Clock or os.clock
	assert(typeof(self._clock) == "function", "InvalidClock")
	self._logger = dependencies.Logger
	assert(self._logger == nil or typeof(self._logger) == "function", "InvalidLogger")
	self._states = {}
	self._connections = {}
	self._accumulator = 0
	self._started = false
	self._destroyed = false
	return self
end

function MovementValidator:_log(eventName: string, detail: string?)
	if typeof(self._logger) == "function" then
		task.defer(function()
			pcall(self._logger, eventName, detail)
		end)
	end
end

function MovementValidator:_readPolicy(player: Player, character: Model): (any?, string?)
	local ok, value, providerReason = pcall(self._policyProvider, player, character)
	if not ok then return nil, "MovementPolicyProviderError" end
	-- A player who is connected to the server but not admitted to this match is
	-- not a movement-policy error. Do not poison their state before arrival.
	if value == nil and providerReason == "PlayerNotInActiveMatch" then
		return nil, "PlayerNotInActiveMatch"
	end
	local policy, reason = validatePolicy(value)
	if policy == nil then return nil, reason end
	if policy.MatchId ~= self._matchId then return nil, "MovementMatchMismatch" end
	return policy
end

function MovementValidator:_anchorState(
	player: Player,
	character: Model,
	root: BasePart,
	policy: any,
	now: number
)
	self._states[player.UserId] = {
		Character = character,
		Root = root,
		LastTrustedPosition = root.Position,
		LastTrustedCFrame = root.CFrame,
		LastSampleAt = now,
		RemainingBurstAllowance = policy.BurstAllowanceStuds,
		Trusted = true,
		TrustReason = nil,
		LastViolation = nil,
		ExemptUntil = 0,
		ExemptionReason = nil,
	}
end

function MovementValidator:_initializePlayer(player: Player, character: Model, root: BasePart, now: number)
	local policy, reason = self:_readPolicy(player, character)
	if policy == nil and reason == "PlayerNotInActiveMatch" then
		self._states[player.UserId] = nil
		return
	end
	if policy == nil then
		self._states[player.UserId] = {
			Character = character,
			Root = root,
			LastTrustedPosition = root.Position,
			LastTrustedCFrame = root.CFrame,
			LastSampleAt = now,
			RemainingBurstAllowance = 0,
			Trusted = false,
			TrustReason = reason or "MovementPolicyUnavailable",
			LastViolation = nil,
			ExemptUntil = 0,
			ExemptionReason = nil,
		}
		self:_log("MovementPolicyRejected", reason)
		return
	end
	self:_anchorState(player, character, root, policy, now)
end

function MovementValidator:_reportViolation(player: Player, state: any, evidence: any)
	state.Trusted = false
	state.TrustReason = evidence.Reason
	state.LastViolation = table.freeze(evidence)
	self:_log("MovementValidationViolation", evidence.Reason)

	-- This callback must be synchronous. It may neutralize the movement (for
	-- example, server-correct the character) and then call ResetPlayer only
	-- after it has verified the new server-owned position.
	local ok, callbackReason = pcall(self._onViolation, player, state.LastViolation)
	if not ok then
		self:_log("MovementViolationHandlerError", tostring(callbackReason))
	end
end

function MovementValidator:_samplePlayer(player: Player, now: number)
	if player.Parent ~= self._players then return end
	local character, root, humanoid = getCharacterParts(player)
	if character == nil or root == nil or humanoid == nil or humanoid.Health <= 0 then
		self._states[player.UserId] = nil
		return
	end

	local state = self._states[player.UserId]
	if state == nil or state.Character ~= character or state.Root ~= root then
		self:_initializePlayer(player, character, root, now)
		return
	end
	if state.Trusted ~= true then return end

	local policy, policyReason = self:_readPolicy(player, character)
	if policy == nil and policyReason == "PlayerNotInActiveMatch" then
		self._states[player.UserId] = nil
		return
	end
	if policy == nil then
		state.Trusted = false
		state.TrustReason = policyReason or "MovementPolicyUnavailable"
		self:_log("MovementPolicyRejected", state.TrustReason)
		return
	end

	if state.ExemptUntil > now then
		state.LastTrustedPosition = root.Position
		state.LastTrustedCFrame = root.CFrame
		state.LastSampleAt = now
		state.RemainingBurstAllowance = policy.BurstAllowanceStuds
		return
	end
	state.ExemptUntil = 0
	state.ExemptionReason = nil

	local elapsed = now - state.LastSampleAt
	if not isFiniteNumber(elapsed) or elapsed <= 0 then return end
	if elapsed > self._maxSampleGap then
		-- An unobserved interval is not safe evidence of legitimate movement.
		-- Mark trust unavailable and let a server-owned recovery path verify/re-anchor.
		local delta = root.Position - state.LastTrustedPosition
		local horizontalDistance = Vector3.new(delta.X, 0, delta.Z).Magnitude
		self:_reportViolation(player, state, {
			Reason = "MovementObservationGapExceeded",
			UserId = player.UserId,
			MatchId = policy.MatchId,
			HorizontalDistance = horizontalDistance,
			VerticalDelta = delta.Y,
			ElapsedSeconds = elapsed,
			ObservedHorizontalSpeed = horizontalDistance / elapsed,
			MaxHorizontalSpeed = policy.MaxHorizontalSpeed,
			AllowedHorizontalDistance = policy.MaxHorizontalSpeed * elapsed
				+ math.min(policy.BurstAllowanceStuds,
					state.RemainingBurstAllowance + policy.BurstRefillStudsPerSecond * elapsed),
			LastTrustedPosition = state.LastTrustedPosition,
			LastTrustedCFrame = state.LastTrustedCFrame,
			ObservedPosition = root.Position,
			ObservedCFrame = root.CFrame,
		})
		return
	end

	local result, resultReason = MovementValidator.EvaluateSample(
		state.LastTrustedPosition,
		root.Position,
		elapsed,
		state.RemainingBurstAllowance,
		policy
	)
	state.LastSampleAt = now
	if result == nil then
		state.Trusted = false
		state.TrustReason = resultReason or "InvalidMovementSample"
		self:_log("MovementSampleRejected", state.TrustReason)
		return
	end

	if result.Accepted then
		state.LastTrustedPosition = root.Position
		state.LastTrustedCFrame = root.CFrame
		state.RemainingBurstAllowance = result.RemainingBurstAllowance
		return
	end

	local evidence = {
		Reason = result.Reason,
		UserId = player.UserId,
		MatchId = if typeof(policy.MatchId) == "string" then policy.MatchId else nil,
		HorizontalDistance = result.HorizontalDistance,
		VerticalDelta = result.VerticalDelta,
		ElapsedSeconds = result.ElapsedSeconds,
		ObservedHorizontalSpeed = result.ObservedHorizontalSpeed,
		MaxHorizontalSpeed = policy.MaxHorizontalSpeed,
		AllowedHorizontalDistance = result.AllowedHorizontalDistance,
		LastTrustedPosition = state.LastTrustedPosition,
		LastTrustedCFrame = state.LastTrustedCFrame,
		ObservedPosition = root.Position,
		ObservedCFrame = root.CFrame,
	}
	self:_reportViolation(player, state, evidence)
end

function MovementValidator:_step(deltaTime: number)
	if not isFiniteNumber(deltaTime) or deltaTime <= 0 then return end
	self._accumulator += deltaTime
	if self._accumulator < self._sampleInterval then return end
	self._accumulator = 0

	local now = self._clock()
	for _, player in ipairs(self._players:GetPlayers()) do
		self:_samplePlayer(player, now)
	end
end

function MovementValidator:Start(): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._started then return false, "AlreadyStarted" end
	self._started = true

	table.insert(self._connections, self._players.PlayerRemoving:Connect(function(player)
		self._states[player.UserId] = nil
	end))
	table.insert(self._connections, self._runService.Heartbeat:Connect(function(deltaTime)
		self:_step(deltaTime)
	end))
	self:_step(self._sampleInterval)
	return true, nil
end

function MovementValidator:IsTrusted(player: Player): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if not self._started then return false, "ServiceNotStarted" end
	if typeof(player) ~= "Instance" or not player:IsA("Player")
		or player.Parent ~= self._players then
		return false, "InvalidPlayer"
	end
	local now = self._clock()
	if not isFiniteNumber(now) then return false, "MovementClockUnavailable" end
	-- Heartbeat samples are a detection aid, not an authorization cache. Refresh
	-- the current server-observed root synchronously before granting an interaction.
	self:_samplePlayer(player, now)
	local state = self._states[player.UserId]
	if state == nil then return false, "MovementSampleUnavailable" end
	if state.Trusted ~= true then return false, state.TrustReason or "MovementUntrusted" end
	return true, nil
end

function MovementValidator:GetReadiness(matchId: string): (boolean, string?)
	if self._destroyed or not self._started then
		return false, "ServiceUnavailable"
	end
	if matchId ~= self._matchId then return false, "MatchIdMismatch" end
	return true, nil
end

function MovementValidator:GetTrustSnapshot(player: Player): (any?, string?)
	if self._destroyed then return nil, "ServiceUnavailable" end
	if not self._started then return nil, "ServiceNotStarted" end
	local state = self._states[player.UserId]
	if state == nil then return nil, "MovementSampleUnavailable" end
	return table.freeze({
		UserId = player.UserId,
		Trusted = state.Trusted,
		TrustReason = state.TrustReason,
		LastSampleAt = state.LastSampleAt,
		LastTrustedPosition = state.LastTrustedPosition,
		LastViolation = state.LastViolation,
		ExemptUntil = state.ExemptUntil,
		ExemptionReason = state.ExemptionReason,
	}), nil
end

-- Call only from an authorized server-owned recovery/teleport/respawn path.
-- Never expose this method through a RemoteEvent or RemoteFunction.
function MovementValidator:ResetPlayer(player: Player, reason: string): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if not self._started then return false, "ServiceNotStarted" end
	if player.Parent ~= self._players then return false, "PlayerUnavailable" end
	if typeof(reason) ~= "string" or #reason < 1 or #reason > 64 then
		return false, "InvalidResetReason"
	end

	local character, root, humanoid = getCharacterParts(player)
	if character == nil or root == nil or humanoid == nil or humanoid.Health <= 0 then
		return false, "CharacterUnavailable"
	end
	local policy, policyReason = self:_readPolicy(player, character)
	if policy == nil then return false, policyReason or "MovementPolicyUnavailable" end
	self:_anchorState(player, character, root, policy, self._clock())
	self:_log("MovementTrustReset", reason)
	return true, nil
end

-- Grants a short, server-authorized period for teleports or other explicit
-- movement mechanics. Callers must validate the ability/teleport before using it.
function MovementValidator:GrantExemption(
	player: Player,
	durationSeconds: number,
	reason: string
): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if not self._started then return false, "ServiceNotStarted" end
	if player.Parent ~= self._players then return false, "PlayerUnavailable" end
	if not isFiniteNumber(durationSeconds) or durationSeconds <= 0
		or durationSeconds > self._maxExemption then
		return false, "InvalidExemptionDuration"
	end
	if typeof(reason) ~= "string" or #reason < 1 or #reason > 64 then
		return false, "InvalidExemptionReason"
	end

	local character, root, humanoid = getCharacterParts(player)
	if character == nil or root == nil or humanoid == nil or humanoid.Health <= 0 then
		return false, "CharacterUnavailable"
	end
	local state = self._states[player.UserId]
	if state == nil or state.Character ~= character or state.Root ~= root then
		self:_initializePlayer(player, character, root, self._clock())
		state = self._states[player.UserId]
	end
	if state == nil or state.Trusted ~= true then
		return false, if state == nil then "MovementSampleUnavailable" else "MovementUntrusted"
	end
	local policy, policyReason = self:_readPolicy(player, character)
	if policy == nil then return false, policyReason or "MovementPolicyUnavailable" end

	local now = self._clock()
	state.ExemptUntil = now + durationSeconds
	state.ExemptionReason = reason
	state.LastTrustedPosition = root.Position
	state.LastTrustedCFrame = root.CFrame
	state.LastSampleAt = now
	state.RemainingBurstAllowance = policy.BurstAllowanceStuds
	return true, nil
end

function MovementValidator:Destroy(): (boolean, string?)
	if self._destroyed then return true, nil end
	self._destroyed = true
	for _, connection in ipairs(self._connections) do
		connection:Disconnect()
	end
	table.clear(self._connections)
	table.clear(self._states)
	self._started = false
	return true, nil
end

return MovementValidator
