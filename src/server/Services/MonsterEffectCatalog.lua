--!strict
-- RUINED SEASON | MonsterEffectCatalog
-- Reversible server-owned effects for the three Monster pairings.
-- Damage/health remain intentionally outside this catalog; no damage values are invented.

local MonsterEffectCatalog = {}
local Players = game:GetService("Players")

local function findRequired(region: Instance, name: string): Instance
	local value = region:FindFirstChild(name, true)
	if value == nil then error("RequiredMonsterEffectNodeMissing:" .. name) end
	return value
end

local function restoreParts(snapshot: any)
	for _, entry in ipairs(snapshot or {}) do
		local part = entry.Instance
		if part ~= nil and part.Parent ~= nil then
			part.Transparency = entry.Transparency
			part.CanCollide = entry.CanCollide
			part.CanTouch = entry.CanTouch
			part.CanQuery = entry.CanQuery
		end
	end
end

local function applyParts(snapshot: any)
	for _, entry in ipairs(snapshot or {}) do
		local part = entry.Instance
		if part ~= nil and part.Parent ~= nil then
			part.Transparency = entry.ActiveTransparency
			part.CanCollide = entry.ActiveCanCollide
			part.CanTouch = entry.ActiveCanTouch
			part.CanQuery = entry.ActiveCanQuery
		end
	end
end

local function captureParts(
	region: Instance,
	folderName: string,
	change: (BasePart) -> (),
	recordUndoState: ((any) -> ())?
)
	local folder = findRequired(region, folderName)
	local snapshot = {}
	for _, instance in ipairs(folder:GetDescendants()) do
		if instance:IsA("BasePart") then
			table.insert(snapshot, {
				Instance = instance,
				Transparency = instance.Transparency,
				CanCollide = instance.CanCollide,
				CanTouch = instance.CanTouch,
				CanQuery = instance.CanQuery,
			})
		end
	end
	if #snapshot == 0 then error("MonsterEffectHasNoTargets:" .. folderName) end
	-- Journal every baseline value before the first world mutation. If Apply
	-- errors midway, MapHazardService can safely invoke Clear with this snapshot.
	if recordUndoState ~= nil then recordUndoState(snapshot) end
	for _, entry in ipairs(snapshot) do
		local instance = entry.Instance
		change(instance)
		entry.ActiveTransparency = instance.Transparency
		entry.ActiveCanCollide = instance.CanCollide
		entry.ActiveCanTouch = instance.CanTouch
		entry.ActiveCanQuery = instance.CanQuery
	end
	return snapshot
end

local function staged(
	hazardType: string,
	applyActive: (Instance, any) -> any,
	clearActive: (Instance, any) -> (),
	supportsActive: boolean?,
	pauseActive: ((Instance, any) -> ())?,
	resumeActive: ((Instance, any) -> ())?
)
	return table.freeze({
		HazardType = hazardType,
		UndoJournalVersion = 1,
		SupportsActive = supportsActive ~= false,
		Apply = function(region: Instance, envelope: any)
			local function recordWarning(snapshot: any)
				if typeof(envelope.RecordUndoState) == "function" then
					envelope.RecordUndoState({ Stage = "Warning", Snapshot = snapshot })
				end
			end
			if envelope.State == "Warning" then
				local snapshot = captureParts(region, "HazardWarnings", function(part)
					part.Transparency = 0.15
					part.CanCollide = false
				end, recordWarning)
				return { Stage = "Warning", Snapshot = snapshot }
			end
			local activeEnvelope = table.clone(envelope)
			activeEnvelope.RecordUndoState = function(snapshot: any)
				if typeof(envelope.RecordUndoState) == "function" then
					envelope.RecordUndoState({ Stage = "Active", Snapshot = snapshot })
				end
			end
			return { Stage = "Active", Snapshot = applyActive(region, activeEnvelope) }
		end,
		Pause = function(region: Instance, undoState: any)
			if undoState == nil or undoState.Stage ~= "Active" or pauseActive == nil then return true end
			pauseActive(region, undoState.Snapshot)
			return true
		end,
		Resume = function(region: Instance, undoState: any)
			if undoState == nil or undoState.Stage ~= "Active" or resumeActive == nil then return true end
			resumeActive(region, undoState.Snapshot)
			return true
		end,
		Clear = function(region: Instance, snapshot: any, reasonCode: string?)
			if snapshot == nil then return end
			if snapshot.Stage == "Warning" then
				restoreParts(snapshot.Snapshot)
			else
				clearActive(region, snapshot.Snapshot, reasonCode)
			end
		end,
	})
end

local function rootSnare()
	local function applyToCharacter(snapshot: any, character: Model)
		local player = Players:GetPlayerFromCharacter(character)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if player == nil or player:GetAttribute("RuinedSeasonRole") ~= "Survivor"
			or humanoid == nil or humanoid.Health <= 0 or snapshot.Slowed[humanoid] ~= nil then
			return
		end
		snapshot.Slowed[humanoid] = humanoid.WalkSpeed
		humanoid.WalkSpeed = math.min(humanoid.WalkSpeed, snapshot.TargetWalkSpeed)
	end

	local function disconnectTraps(snapshot: any)
		for _, connection in ipairs(snapshot.Connections) do
			connection:Disconnect()
		end
		table.clear(snapshot.Connections)
	end

	local function restoreSlowed(snapshot: any)
		for humanoid, walkSpeed in pairs(snapshot.Slowed) do
			if humanoid ~= nil and humanoid.Parent ~= nil then humanoid.WalkSpeed = walkSpeed end
		end
		table.clear(snapshot.Slowed)
	end

	local function connectTraps(snapshot: any)
		for _, entry in ipairs(snapshot.Parts) do
			local part = entry.Instance
			if part ~= nil and part.Parent ~= nil then
				local connection = part.Touched:Connect(function(hit)
					if snapshot.Paused then return end
					local character = hit:FindFirstAncestorOfClass("Model")
					if character ~= nil then applyToCharacter(snapshot, character) end
				end)
				table.insert(snapshot.Connections, connection)
			end
		end
	end

	local function pointInsidePart(position: Vector3, part: BasePart): boolean
		local localPosition = part.CFrame:PointToObjectSpace(position)
		local half = part.Size * 0.5
		return math.abs(localPosition.X) <= half.X
			and math.abs(localPosition.Y) <= half.Y
			and math.abs(localPosition.Z) <= half.Z
	end

	local function clearActive(_region: Instance, snapshot: any)
		snapshot.Paused = true
		disconnectTraps(snapshot)
		restoreParts(snapshot.Parts)
		restoreSlowed(snapshot)
	end

	return staged("RootSnare",
		function(region, envelope)
			local targetSpeed = envelope.TargetWalkSpeed
			if typeof(targetSpeed) ~= "number" or targetSpeed <= 0 then error("RootSnareTuningMissing") end
			local folder = findRequired(region, "RootSnareTraps")
			local snapshot = {
				Region = region,
				TargetWalkSpeed = targetSpeed,
				Parts = {},
				Connections = {},
				Slowed = {},
				Paused = false,
			}
			for _, instance in ipairs(folder:GetDescendants()) do
				if instance:IsA("BasePart") then
					table.insert(snapshot.Parts, {
						Instance = instance,
						Transparency = instance.Transparency,
						CanCollide = instance.CanCollide,
						CanTouch = instance.CanTouch,
						CanQuery = instance.CanQuery,
					})
				end
			end
			if #snapshot.Parts == 0 then error("RootSnareTrapsEmpty") end
			if typeof(envelope.RecordUndoState) == "function" then envelope.RecordUndoState(snapshot) end
			for _, entry in ipairs(snapshot.Parts) do
				local instance = entry.Instance
				instance.Transparency = 0.15
				instance.CanTouch = true
			end
			connectTraps(snapshot)
			return snapshot
		end,
		clearActive,
		nil,
		function(_region, snapshot)
			snapshot.Paused = true
			disconnectTraps(snapshot)
			restoreSlowed(snapshot)
		end,
		function(_region, snapshot)
			snapshot.Paused = false
			connectTraps(snapshot)
			-- Reapply only to survivors still standing inside a trap; someone who
			-- left during the paused interval must not inherit a stale snare.
			for _, entry in ipairs(snapshot.Parts) do
				local part = entry.Instance
				if part ~= nil and part.Parent ~= nil then
					for _, player in ipairs(Players:GetPlayers()) do
						local character = player.Character
						local root = character and character:FindFirstChild("HumanoidRootPart")
						if player:GetAttribute("RuinedSeasonRole") == "Survivor"
							and character ~= nil and root ~= nil and root:IsA("BasePart") and pointInsidePart(root.Position, part) then
							applyToCharacter(snapshot, character)
						end
					end
				end
			end
		end
	)
end

local function pounce()
	local function restore(snapshot)
		for _, entry in ipairs(snapshot or {}) do
			local humanoid = entry.Humanoid
			if humanoid ~= nil and humanoid.Parent ~= nil then humanoid.WalkSpeed = entry.WalkSpeed end
		end
	end
	local function reapply(snapshot)
		for _, entry in ipairs(snapshot or {}) do
			local humanoid = entry.Humanoid
			if humanoid ~= nil and humanoid.Parent ~= nil then
				humanoid.WalkSpeed = math.min(humanoid.WalkSpeed, entry.ActiveWalkSpeed)
			end
		end
	end
	return staged("Pounce",
		function(_region, envelope)
			local targetSpeed = envelope.TargetWalkSpeed
			if typeof(targetSpeed) ~= "number" or targetSpeed <= 0 then error("PounceTuningMissing") end
			local snapshot = {}
			for _, userId in ipairs(envelope.TargetUserIds or {}) do
				local player = Players:GetPlayerByUserId(userId)
				local character = player and player.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				if humanoid ~= nil and humanoid.Health > 0 then
					local entry = { Humanoid = humanoid, WalkSpeed = humanoid.WalkSpeed }
					entry.ActiveWalkSpeed = math.min(humanoid.WalkSpeed, targetSpeed)
					table.insert(snapshot, entry)
				end
			end
			if #snapshot == 0 then error("PounceNoValidTargets") end
			if typeof(envelope.RecordUndoState) == "function" then envelope.RecordUndoState(snapshot) end
			for _, entry in ipairs(snapshot) do
				local humanoid = entry.Humanoid
				if humanoid ~= nil and humanoid.Parent ~= nil then humanoid.WalkSpeed = entry.ActiveWalkSpeed end
			end
			return snapshot
		end,
		function(_region, snapshot) restore(snapshot) end,
		nil,
		function(_region, snapshot) restore(snapshot) end,
		function(_region, snapshot) reapply(snapshot) end
	)
end

local function shadowStep()
	local function restore(snapshot)
		for _, entry in ipairs(snapshot or {}) do
			local part = entry.Instance
			if part ~= nil and part.Parent ~= nil then part.Transparency = entry.Transparency end
		end
	end
	local function reapply(snapshot)
		for _, entry in ipairs(snapshot or {}) do
			local part = entry.Instance
			if part ~= nil and part.Parent ~= nil then part.Transparency = entry.ActiveTransparency end
		end
	end
	return staged("ShadowStep",
		function(_region, envelope)
			local player = Players:GetPlayerByUserId(envelope.SourceUserId)
			local character = player and player.Character
			if character == nil then error("ShadowStepCharacterMissing") end
			local snapshot = {}
			for _, instance in ipairs(character:GetDescendants()) do
				if instance:IsA("BasePart") and instance.Name ~= "HumanoidRootPart" then
					local entry = {
						Instance = instance,
						Transparency = instance.Transparency,
						ActiveTransparency = math.max(instance.Transparency, 0.7),
					}
					table.insert(snapshot, entry)
				end
			end
			if typeof(envelope.RecordUndoState) == "function" then envelope.RecordUndoState(snapshot) end
			for _, entry in ipairs(snapshot) do
				local part = entry.Instance
				if part ~= nil and part.Parent ~= nil then part.Transparency = entry.ActiveTransparency end
			end
			return snapshot
		end,
		function(_region, snapshot) restore(snapshot) end,
		nil,
		function(_region, snapshot) restore(snapshot) end,
		function(_region, snapshot) reapply(snapshot) end
	)
end

local function falseCall()
	local function stop(snapshot)
		local sound = snapshot and snapshot.Sound
		if sound ~= nil and sound.Parent ~= nil then sound:Stop() end
	end
	local function play(snapshot)
		local sound = snapshot and snapshot.Sound
		if sound ~= nil and sound.Parent ~= nil then sound:Play() end
	end
	return staged("FalseCall",
		function(region, envelope)
			local sound = findRequired(region, "FalseCallSound")
			if not sound:IsA("Sound") then error("FalseCallSoundMustBeSound") end
			local snapshot = { Sound = sound }
			if typeof(envelope.RecordUndoState) == "function" then envelope.RecordUndoState(snapshot) end
			sound:Play()
			return snapshot
		end,
		function(_region, snapshot) stop(snapshot) end,
		nil,
		function(_region, snapshot) stop(snapshot) end,
		function(_region, snapshot) play(snapshot) end
	)
end

local function resonancePulse()
	local function pause(snapshot)
		for _, entry in ipairs(snapshot or {}) do
			local instance = entry.Instance
			if instance ~= nil and instance.Parent ~= nil then
				if entry.Kind == "Sound" then instance:Stop() else instance.Enabled = false end
			end
		end
	end
	local function resume(snapshot)
		for _, entry in ipairs(snapshot or {}) do
			local instance = entry.Instance
			if instance ~= nil and instance.Parent ~= nil then
				if entry.Kind == "Sound" then instance:Play() else instance.Enabled = true end
			end
		end
	end
	return staged("ResonancePulse",
		function(region, envelope)
			local folder = findRequired(region, "ResonanceNodes")
			local snapshot = {}
			for _, instance in ipairs(folder:GetDescendants()) do
				if instance:IsA("ParticleEmitter") then
					table.insert(snapshot, { Instance = instance, Kind = "Emitter", Enabled = instance.Enabled })
				elseif instance:IsA("Sound") then
					table.insert(snapshot, { Instance = instance, Kind = "Sound" })
				end
			end
			if #snapshot == 0 then error("ResonanceNodesEmpty") end
			if typeof(envelope.RecordUndoState) == "function" then envelope.RecordUndoState(snapshot) end
			for _, entry in ipairs(snapshot) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then
					if entry.Kind == "Sound" then instance:Play() else instance.Enabled = true end
				end
			end
			return snapshot
		end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then
					if entry.Kind == "Sound" then instance:Stop() else instance.Enabled = entry.Enabled end
				end
			end
		end,
		nil,
		function(_region, snapshot) pause(snapshot) end,
		function(_region, snapshot) resume(snapshot) end
	)
end

local function breachCharge()
	return staged("BreachCharge",
		function(region, envelope)
			return captureParts(region, "BreakableObstacles", function(part)
				part.CanCollide = false
				part.CanTouch = false
				part.Transparency = math.max(part.Transparency, 0.65)
			end, envelope.RecordUndoState)
		end,
		function(_region, snapshot) restoreParts(snapshot) end,
		nil,
		function(_region, snapshot) restoreParts(snapshot) end,
		function(_region, snapshot) applyParts(snapshot) end
	)
end

local function shatterGrip()
	return staged("ShatterGrip",
		function(region, envelope)
			return captureParts(region, "ReinforcedBarriers", function(part)
				part.CanCollide = false
				part.CanTouch = false
				part.Transparency = math.max(part.Transparency, 0.65)
			end, envelope.RecordUndoState)
		end,
		function(_region, snapshot) restoreParts(snapshot) end,
		nil,
		function(_region, snapshot) restoreParts(snapshot) end,
		function(_region, snapshot) applyParts(snapshot) end
	)
end

local function telegraphOnly(hazardType: string)
	return staged(hazardType,
		function(_region, _envelope)
			error("ThreatAbilityUsesDomainEffectRoute")
		end,
		function(_region, _snapshot) end,
		false
	)
end

local function reversibleMechanic(hazardType: string, folderName: string, eligibilityAttribute: string, stateAttribute: string)
	local function restore(snapshot)
		for _, entry in ipairs(snapshot or {}) do
			local instance = entry.Instance
			if instance ~= nil and instance.Parent ~= nil then
				instance:SetAttribute(stateAttribute, entry.Previous)
			end
		end
	end
	local function activate(snapshot)
		for _, entry in ipairs(snapshot or {}) do
			local instance = entry.Instance
			if instance ~= nil and instance.Parent ~= nil then instance:SetAttribute(stateAttribute, true) end
		end
	end
	return staged(hazardType,
		function(region, envelope)
			local folder = findRequired(region, folderName)
			local snapshot = {}
			for _, instance in ipairs(folder:GetDescendants()) do
				if instance:GetAttribute(eligibilityAttribute) == true then
					table.insert(snapshot, {
						Instance = instance,
						Previous = instance:GetAttribute(stateAttribute),
					})
				end
			end
			if #snapshot == 0 then error("ThreatMechanicHasNoEligibleTargets:" .. folderName) end
			-- Journal the exact prior attribute values before mutating authored controls.
			if typeof(envelope.RecordUndoState) == "function" then envelope.RecordUndoState(snapshot) end
			for _, entry in ipairs(snapshot) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then instance:SetAttribute(stateAttribute, true) end
			end
			return snapshot
		end,
		function(_region, snapshot) restore(snapshot) end,
		nil,
		function(_region, snapshot) restore(snapshot) end,
		function(_region, snapshot) activate(snapshot) end
	)
end

local function mirrorLure()
	return staged("MirrorLure",
		function(region, envelope)
			return captureParts(region, "MirrorLureVisuals", function(part)
				part.Transparency = math.max(part.Transparency, 0.35)
				part.CanCollide = false
			end, envelope.RecordUndoState)
		end,
		function(_region, snapshot) restoreParts(snapshot) end,
		nil,
		function(_region, snapshot) restoreParts(snapshot) end,
		function(_region, snapshot) applyParts(snapshot) end
	)
end

local function showtime()
	return staged("Showtime",
		function(region, envelope)
			return captureParts(region, "ShowtimeStage", function(part)
				part.Transparency = math.min(part.Transparency, 0.15)
			end, envelope.RecordUndoState)
		end,
		function(_region, snapshot) restoreParts(snapshot) end,
		nil,
		function(_region, snapshot) restoreParts(snapshot) end,
		function(_region, snapshot) applyParts(snapshot) end
	)
end

local BY_MAP = table.freeze({
	HollowForest = table.freeze({
		WARDEN_SCENT_TRACE = telegraphOnly("ScentTrace"),
		WARDEN_ECHO_HOWL = telegraphOnly("EchoHowl"),
		WARDEN_ROOT_SNARE = rootSnare(),
		WARDEN_POUNCE = pounce(),
		WARDEN_SHADOW_STEP = shadowStep(),
	}),
	RookeryFairgrounds = table.freeze({
		BELLMAN_FALSE_CALL = falseCall(),
		BELLMAN_RESONANCE_PULSE = resonancePulse(),
		BELLMAN_MIRROR_LURE = mirrorLure(),
		BELLMAN_RIDE_REVERSAL = reversibleMechanic("RideReversal", "RideMechanisms", "ReversibleMechanic", "RuinedSeasonReversed"),
		BELLMAN_SHOWTIME = showtime(),
	}),
	AshglassFoundry = table.freeze({
		BREAKER_GROUNDING_BLOW = telegraphOnly("GroundingBlow"),
		BREAKER_BREACH_CHARGE = breachCharge(),
		BREAKER_FORGE_LOCK = reversibleMechanic("ForgeLock", "ForgeControls", "ThreatLockable", "RuinedSeasonLocked"),
		BREAKER_TEMPERED_HIDE = telegraphOnly("TemperedHide"),
		BREAKER_SHATTER_GRIP = shatterGrip(),
	}),
})

function MonsterEffectCatalog.GetForMap(mapId: string)
	local source = BY_MAP[mapId]
	if source == nil then return nil end
	local result = {}
	for definitionId, definition in pairs(source) do
		result[definitionId] = table.freeze({
			MapId = mapId,
			HazardType = definition.HazardType,
			SupportsActive = definition.SupportsActive == true,
			Apply = definition.Apply,
			Pause = definition.Pause,
			Resume = definition.Resume,
			Clear = definition.Clear,
		})
	end
	return table.freeze(result)
end

return table.freeze(MonsterEffectCatalog)
