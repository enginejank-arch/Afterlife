--!strict
-- RUINED SEASON | Server-authoritative embodied Threat movement effects.
-- All movement magnitudes and modes come from owner-approved ability profiles.
-- Pending operations are never replayed after an uncertain commit.

local Service = {}
Service.__index = Service

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function positive(value: any): boolean
	return finite(value) and value > 0
end

local function nonNegative(value: any): boolean
	return finite(value) and value >= 0
end

local function pointInsidePart(position: Vector3, part: BasePart): boolean
	local localPoint = part.CFrame:PointToObjectSpace(position)
	local half = part.Size * 0.5
	return math.abs(localPoint.X) <= half.X
		and math.abs(localPoint.Y) <= half.Y
		and math.abs(localPoint.Z) <= half.Z
end

local function segmentIntersectsPart(startPosition: Vector3, endPosition: Vector3, part: BasePart): boolean
	local a = part.CFrame:PointToObjectSpace(startPosition)
	local b = part.CFrame:PointToObjectSpace(endPosition)
	local delta = b - a
	local half = part.Size * 0.5
	local tMin, tMax = 0, 1
	for _, axis in ipairs({ "X", "Y", "Z" }) do
		local origin = a[axis]
		local direction = delta[axis]
		local extent = half[axis]
		if math.abs(direction) < 1e-7 then
			if origin < -extent or origin > extent then return false end
		else
			local first = (-extent - origin) / direction
			local second = (extent - origin) / direction
			if first > second then first, second = second, first end
			tMin = math.max(tMin, first)
			tMax = math.min(tMax, second)
			if tMin > tMax then return false end
		end
	end
	return true
end

function Service.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(typeof(dependencies.Now) == "function", "MonotonicClockRequired")
	local isPlayer = dependencies.IsPlayer or function(candidate)
		return typeof(candidate) == "Instance" and candidate:IsA("Player")
	end
	return setmetatable({
		_players = dependencies.Players,
		_roles = dependencies.RoleService,
		_now = dependencies.Now,
		_isPlayer = isPlayer,
		_matches = {},
		_destroyed = false,
	}, Service)
end

function Service:InitializeMatch(matchContext: any, mapContext: any)
	if self._destroyed then return false, nil, "ServiceDestroyed" end
	if typeof(matchContext) ~= "table" or typeof(mapContext) ~= "table"
		or not nonEmpty(matchContext.MatchId) or not nonEmpty(matchContext.MapId)
		or not nonEmpty(matchContext.MapVersion) or not positive(matchContext.RosterRevision)
		or not positive(matchContext.ThreatUserId) or matchContext.ControllerMode ~= "EmbodiedHunter"
		or mapContext.MapId ~= matchContext.MapId or mapContext.MapVersion ~= matchContext.MapVersion
		or typeof(mapContext.ProtectedVolumes) ~= "Instance" or not mapContext.ProtectedVolumes:IsA("Folder") then
		return false, nil, "InvalidThreatMovementMatchContext"
	end
	local existing = self._matches[matchContext.MatchId]
	if existing ~= nil then
		if existing.MapId ~= matchContext.MapId or existing.MapVersion ~= matchContext.MapVersion
			or existing.ThreatUserId ~= matchContext.ThreatUserId
			or existing.RosterRevision ~= matchContext.RosterRevision then
			return false, nil, "ThreatMovementMatchContextConflict"
		end
		return true, existing, nil
	end
	self._matches[matchContext.MatchId] = {
		MatchId = matchContext.MatchId,
		MapId = matchContext.MapId,
		MapVersion = matchContext.MapVersion,
		RosterRevision = matchContext.RosterRevision,
		ThreatUserId = matchContext.ThreatUserId,
		MapContext = mapContext,
		Effects = {},
		IsPaused = false,
		Destroyed = false,
	}
	return true, self._matches[matchContext.MatchId], nil
end

function Service:SetMatchPaused(matchId: string, paused: boolean)
	if self._destroyed then return false, "ServiceDestroyed" end
	if typeof(paused) ~= "boolean" then return false, "InvalidPauseState" end
	local match = self._matches[matchId]
	if match == nil or match.Destroyed then return false, "ThreatMovementMatchNotInitialized" end
	if match.IsPaused == paused then return true, nil end
	if paused then
		local player = self._players:GetPlayerByUserId(match.ThreatUserId)
		local character = player and player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root ~= nil and root:IsA("BasePart") then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end
	match.IsPaused = paused
	return true, nil
end

function Service:GetReadiness(matchId: string)
	if self._destroyed then return false, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil or match.Destroyed then return false, "ThreatMovementMatchNotInitialized" end
	return true, nil
end

function Service:ApplyMovement(matchId: string, mapVersion: string, phaseRevision: number,
	player: Player, effectId: string, fingerprint: string, targetPosition: Vector3, parameters: any)
	if self._destroyed then return "Unavailable", nil, "ServiceDestroyed" end
	local match = self._matches[matchId]
	if match == nil or match.Destroyed then return "NotFound", nil, "ThreatMovementMatchNotInitialized" end
	if mapVersion ~= match.MapVersion then return "Rejected", nil, "ThreatMovementMapVersionMismatch" end
	if match.IsPaused == true then return "Rejected", nil, "MatchPaused" end
	if not positive(phaseRevision) or not nonEmpty(effectId) or not nonEmpty(fingerprint)
		or typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players
		or player.UserId ~= match.ThreatUserId or not self._roles:IsThreat(player)
		or typeof(targetPosition) ~= "Vector3" or typeof(parameters) ~= "table" then
		return "Rejected", nil, "InvalidThreatMovementRequest"
	end
	local mode = parameters.Mode
	if mode ~= "Dash" and mode ~= "Pounce" and mode ~= "Charge" then
		return "Rejected", nil, "UnsupportedThreatMovementMode"
	end
	if not positive(parameters.Speed) or not positive(parameters.MaxTravelStuds)
		or not nonNegative(parameters.VerticalSpeed)
		or (parameters.DirectionMode ~= "Horizontal" and parameters.DirectionMode ~= "Full3D") then
		return "Unavailable", nil, "OwnerApprovedThreatMovementParametersRequired"
	end
	local existing = match.Effects[effectId]
	if existing ~= nil then
		if existing.Fingerprint ~= fingerprint then return "Conflict", nil, "ThreatMovementIdentityConflict" end
		if existing.Status == "Succeeded" then return "AlreadyApplied", existing.Snapshot, nil end
		return "Pending", existing.Snapshot, "ThreatMovementOutcomeUncertain"
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return "Rejected", nil, "ThreatCharacterUnavailable"
	end
	local offset = targetPosition - root.Position
	local distance = offset.Magnitude
	if not positive(distance) or distance > parameters.MaxTravelStuds then
		return "Rejected", nil, "ThreatMovementTargetOutOfRange"
	end
	for _, volume in ipairs(match.MapContext.ProtectedVolumes:GetChildren()) do
		if not volume:IsA("BasePart") then return "Unavailable", nil, "InvalidProtectedVolumeInstance" end
		if pointInsidePart(targetPosition, volume) or segmentIntersectsPart(root.Position, targetPosition, volume) then
			return "Rejected", nil, "ThreatMovementCrossesProtectedVolume"
		end
	end
	local directionVector = if parameters.DirectionMode == "Horizontal"
		then Vector3.new(offset.X, 0, offset.Z) else offset
	if not positive(directionVector.Magnitude) then return "Rejected", nil, "ThreatMovementDirectionInvalid" end
	local direction = directionVector.Unit
	local startedAt = self._now()
	if not finite(startedAt) then return "Unavailable", nil, "ThreatMovementClockUnavailable" end
	local snapshot = {
		EffectId = effectId,
		Mode = mode,
		SourceUserId = player.UserId,
		BeforePosition = root.Position,
		TargetPosition = targetPosition,
		MapVersion = mapVersion,
		PhaseRevision = phaseRevision,
		StartedAt = startedAt,
	}
	match.Effects[effectId] = { Fingerprint = fingerprint, Status = "Pending", Snapshot = snapshot }
	root:SetAttribute("ThreatMovementEffectId", effectId)
	root:SetAttribute("ThreatMovementCommitState", "Pending")
	local applied, applyError = pcall(function()
		root:SetNetworkOwner(nil)
		root.AssemblyLinearVelocity = direction * parameters.Speed + Vector3.new(0, parameters.VerticalSpeed, 0)
	end)
	if not applied then
		return "Pending", snapshot, "ThreatMovementCommitUncertain:" .. tostring(applyError)
	end
	snapshot.AfterVelocity = root.AssemblyLinearVelocity
	local committedAt = self._now()
	if not finite(committedAt) then return "Pending", snapshot, "ThreatMovementCommitClockUncertain" end
	snapshot.CommittedAt = committedAt
	root:SetAttribute("ThreatMovementCommitState", "Committed")
	match.Effects[effectId].Status = "Succeeded"
	match.Effects[effectId].Snapshot = snapshot
	return "Succeeded", snapshot, nil
end

function Service:GetMovementStatus(matchId: string, effectId: string, fingerprint: string)
	local match = self._matches[matchId]
	if match == nil or match.Destroyed then return "NotFound", nil, "ThreatMovementMatchNotFound" end
	local record = match.Effects[effectId]
	if record == nil then return "NotFound", nil, "ThreatMovementEffectNotFound" end
	if record.Fingerprint ~= fingerprint then return "Conflict", nil, "ThreatMovementIdentityConflict" end
	if record.Status == "Succeeded" then return "Found", record, nil end
	return "Pending", record, "ThreatMovementOutcomeUncertain"
end

function Service:DestroyMatch(matchId: string)
	local match = self._matches[matchId]
	if match == nil then return true, nil end
	for _, record in pairs(match.Effects) do
		if record.Status == "Pending" then return false, "ThreatMovementRecoveryRequired" end
	end
	match.Destroyed = true
	self._matches[matchId] = nil
	return true, nil
end

function Service:Destroy()
	if self._destroyed then return true end
	for matchId in pairs(self._matches) do
		local ok, reason = self:DestroyMatch(matchId)
		if not ok then return false, reason end
	end
	self._destroyed = true
	return true, nil
end

return Service
