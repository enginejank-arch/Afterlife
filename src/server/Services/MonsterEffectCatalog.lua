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

local function captureParts(region: Instance, folderName: string, change: (BasePart) -> ())
	local folder = findRequired(region, folderName)
	local snapshot = {}
	for _, instance in ipairs(folder:GetDescendants()) do
		if instance:IsA("BasePart") then
			local entry = {
				Instance = instance,
				Transparency = instance.Transparency,
				CanCollide = instance.CanCollide,
				CanTouch = instance.CanTouch,
				CanQuery = instance.CanQuery,
			}
			table.insert(snapshot, entry)
			change(instance)
			entry.ActiveTransparency = instance.Transparency
			entry.ActiveCanCollide = instance.CanCollide
			entry.ActiveCanTouch = instance.CanTouch
			entry.ActiveCanQuery = instance.CanQuery
		end
	end
	if #snapshot == 0 then error("MonsterEffectHasNoTargets:" .. folderName) end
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
		SupportsActive = supportsActive ~= false,
		Apply = function(region: Instance, envelope: any)
			if envelope.State == "Warning" then
				return {
					Stage = "Warning",
					Snapshot = captureParts(region, "HazardWarnings", function(part)
						part.Transparency = 0.15
						part.CanCollide = false
					end),
				}
			end
			return { Stage = "Active", Snapshot = applyActive(region, envelope) }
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
	return staged("RootSnare",
		function(region, envelope)
			local targetSpeed = envelope.TargetWalkSpeed
			if typeof(targetSpeed) ~= "number" or targetSpeed <= 0 then error("RootSnareTuningMissing") end
			local folder = findRequired(region, "RootSnareTraps")
			local snapshot = { Parts = {}, Connections = {}, Slowed = {} }
			for _, instance in ipairs(folder:GetDescendants()) do
				if instance:IsA("BasePart") then
					table.insert(snapshot.Parts, {
						Instance = instance,
						Transparency = instance.Transparency,
						CanCollide = instance.CanCollide,
						CanTouch = instance.CanTouch,
						CanQuery = instance.CanQuery,
					})
					instance.Transparency = 0.15
					instance.CanTouch = true
					local connection = instance.Touched:Connect(function(hit)
						local character = hit:FindFirstAncestorOfClass("Model")
						local player = character and Players:GetPlayerFromCharacter(character)
						local humanoid = character and character:FindFirstChildOfClass("Humanoid")
						if player == nil or player:GetAttribute("RuinedSeasonRole") ~= "Survivor"
							or humanoid == nil or humanoid.Health <= 0 or snapshot.Slowed[humanoid] ~= nil then
							return
						end
						snapshot.Slowed[humanoid] = humanoid.WalkSpeed
						humanoid.WalkSpeed = math.min(humanoid.WalkSpeed, targetSpeed)
					end)
					table.insert(snapshot.Connections, connection)
				end
			end
			if #snapshot.Parts == 0 then error("RootSnareTrapsEmpty") end
			return snapshot
		end,
		function(_region, snapshot)
			for _, connection in ipairs(snapshot.Connections or {}) do connection:Disconnect() end
			restoreParts(snapshot.Parts)
			for humanoid, walkSpeed in pairs(snapshot.Slowed or {}) do
				if humanoid ~= nil and humanoid.Parent ~= nil then humanoid.WalkSpeed = walkSpeed end
			end
		end
	)
end

local function pounce()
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
					table.insert(snapshot, { Humanoid = humanoid, WalkSpeed = humanoid.WalkSpeed })
					humanoid.WalkSpeed = math.min(humanoid.WalkSpeed, targetSpeed)
				end
			end
			if #snapshot == 0 then error("PounceNoValidTargets") end
			return snapshot
		end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local humanoid = entry.Humanoid
				if humanoid ~= nil and humanoid.Parent ~= nil then humanoid.WalkSpeed = entry.WalkSpeed end
			end
		end
	)
end

local function shadowStep()
	return staged("ShadowStep",
		function(_region, envelope)
			local player = Players:GetPlayerByUserId(envelope.SourceUserId)
			local character = player and player.Character
			if character == nil then error("ShadowStepCharacterMissing") end
			local snapshot = {}
			for _, instance in ipairs(character:GetDescendants()) do
				if instance:IsA("BasePart") and instance.Name ~= "HumanoidRootPart" then
					table.insert(snapshot, { Instance = instance, Transparency = instance.Transparency })
					instance.Transparency = math.max(instance.Transparency, 0.7)
				end
			end
			return snapshot
		end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local part = entry.Instance
				if part ~= nil and part.Parent ~= nil then part.Transparency = entry.Transparency end
			end
		end
	)
end

local function falseCall()
	return staged("FalseCall",
		function(region)
			local sound = findRequired(region, "FalseCallSound")
			if not sound:IsA("Sound") then error("FalseCallSoundMustBeSound") end
			sound:Play()
			return { Sound = sound }
		end,
		function(_region, snapshot)
			local sound = snapshot and snapshot.Sound
			if sound ~= nil and sound.Parent ~= nil then sound:Stop() end
		end
	)
end

local function resonancePulse()
	return staged("ResonancePulse",
		function(region)
			local folder = findRequired(region, "ResonanceNodes")
			local snapshot = {}
			for _, instance in ipairs(folder:GetDescendants()) do
				if instance:IsA("ParticleEmitter") then
					table.insert(snapshot, { Instance = instance, Kind = "Emitter", Enabled = instance.Enabled })
					instance.Enabled = true
				elseif instance:IsA("Sound") then
					table.insert(snapshot, { Instance = instance, Kind = "Sound" })
					instance:Play()
				end
			end
			if #snapshot == 0 then error("ResonanceNodesEmpty") end
			return snapshot
		end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then
					if entry.Kind == "Sound" then
						instance:Stop()
					else
						instance.Enabled = entry.Enabled
					end
				end
			end
		end
	)
end

local function breachCharge()
	return staged("BreachCharge",
		function(region)
			return captureParts(region, "BreakableObstacles", function(part)
				part.CanCollide = false
				part.CanTouch = false
				part.Transparency = math.max(part.Transparency, 0.65)
			end)
		end,
		function(_region, snapshot) restoreParts(snapshot) end
	)
end

local function shatterGrip()
	return staged("ShatterGrip",
		function(region)
			return captureParts(region, "ReinforcedBarriers", function(part)
				part.CanCollide = false
				part.CanTouch = false
				part.Transparency = math.max(part.Transparency, 0.65)
			end)
		end,
		function(_region, snapshot) restoreParts(snapshot) end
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
	return staged(hazardType,
		function(region)
			local folder = findRequired(region, folderName)
			local snapshot = {}
			for _, instance in ipairs(folder:GetDescendants()) do
				if instance:GetAttribute(eligibilityAttribute) == true then
					table.insert(snapshot, {
						Instance = instance,
						Previous = instance:GetAttribute(stateAttribute),
					})
					instance:SetAttribute(stateAttribute, true)
				end
			end
			if #snapshot == 0 then error("ThreatMechanicHasNoEligibleTargets:" .. folderName) end
			return snapshot
		end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then
					instance:SetAttribute(stateAttribute, entry.Previous)
				end
			end
		end
	)
end

local function mirrorLure()
	return staged("MirrorLure",
		function(region)
			return captureParts(region, "MirrorLureVisuals", function(part)
				part.Transparency = math.max(part.Transparency, 0.35)
				part.CanCollide = false
			end)
		end,
		function(_region, snapshot) restoreParts(snapshot) end
	)
end

local function showtime()
	return staged("Showtime",
		function(region)
			return captureParts(region, "ShowtimeStage", function(part)
				part.Transparency = math.min(part.Transparency, 0.15)
			end)
		end,
		function(_region, snapshot) restoreParts(snapshot) end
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
			Clear = definition.Clear,
		})
	end
	return table.freeze(result)
end

return table.freeze(MonsterEffectCatalog)
