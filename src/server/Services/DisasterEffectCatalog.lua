--!strict
-- RUINED SEASON | DisasterEffectCatalog
-- Reversible environmental adapters for the two Disaster maps.
-- Warning cues are distinct from active environmental effects. Numeric damage,
-- spread rates, cooldowns, intensity and timing are authored in map definitions.

local DisasterEffectCatalog = {}
local TweenService = game:GetService("TweenService")

local function findRequired(region: Instance, name: string): Instance
	local found = region:FindFirstChild(name, true)
	if found == nil then error("RequiredHazardNodeMissing:" .. name) end
	return found
end

local function captureAndSetEnabled(
	region: Instance,
	folderName: string,
	predicate: (Instance) -> boolean,
	enabled: boolean,
	recordUndoState: ((any) -> ())?
)
	local folder = findRequired(region, folderName)
	local snapshot = {}
	for _, descendant in ipairs(folder:GetDescendants()) do
		if predicate(descendant) then
			local ok, previous = pcall(function() return descendant.Enabled end)
			if ok then table.insert(snapshot, { Instance = descendant, Enabled = previous }) end
		end
	end
	if #snapshot == 0 then error("HazardEffectHasNoTargets:" .. folderName) end
	if recordUndoState ~= nil then recordUndoState(snapshot) end
	for _, entry in ipairs(snapshot) do
		local instance = entry.Instance
		if instance ~= nil and instance.Parent ~= nil then instance.Enabled = enabled end
	end
	return snapshot
end

local function restoreEnabled(snapshot: any)
	for _, entry in ipairs(snapshot or {}) do
		local instance = entry.Instance
		if instance ~= nil and instance.Parent ~= nil then
			pcall(function() instance.Enabled = entry.Enabled end)
		end
	end
end

local function isEmitter(instance: Instance): boolean
	return instance:IsA("ParticleEmitter")
end

local function isLight(instance: Instance): boolean
	return instance:IsA("PointLight") or instance:IsA("SpotLight") or instance:IsA("SurfaceLight")
end

local function isFireOrSmoke(instance: Instance): boolean
	return instance:IsA("Fire") or instance:IsA("Smoke") or instance:IsA("ParticleEmitter")
end

local function stagedEffect(
	hazardType: string,
	applyActive: (Instance, ((any) -> ())?) -> any,
	clearActive: (Instance, any) -> (),
	pauseActive: ((Instance, any) -> ())?,
	resumeActive: ((Instance, any) -> ())?
)
	return table.freeze({
		HazardType = hazardType,
		UndoJournalVersion = 1,
		SupportsActive = true,
		Apply = function(region: Instance, envelope: any)
			if envelope.State == "Warning" then
				local snapshot = captureAndSetEnabled(
					region, "HazardWarnings", isEmitter, true,
					function(value)
						if typeof(envelope.RecordUndoState) == "function" then
							envelope.RecordUndoState({ Stage = "Warning", Snapshot = value })
						end
					end
				)
				return { Stage = "Warning", Snapshot = snapshot }
			end
			return {
				Stage = "Active",
				Snapshot = applyActive(region, function(value)
					if typeof(envelope.RecordUndoState) == "function" then
						envelope.RecordUndoState({ Stage = "Active", Snapshot = value })
					end
				end),
			}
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
		Clear = function(region: Instance, snapshot: any)
			if snapshot == nil then return end
			if snapshot.Stage == "Warning" then
				restoreEnabled(snapshot.Snapshot)
			else
				clearActive(region, snapshot.Snapshot)
			end
		end,
	})
end

local function emitterEffect(folderName: string, hazardType: string)
	return stagedEffect(hazardType,
		function(region, recordUndoState)
			return captureAndSetEnabled(region, folderName, isEmitter, true, recordUndoState)
		end,
		function(_region, snapshot)
			restoreEnabled(snapshot)
		end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then instance.Enabled = false end
			end
		end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then instance.Enabled = true end
			end
		end
	)
end

local function blackoutEffect()
	return stagedEffect("GridBlackout",
		function(region, recordUndoState)
			return captureAndSetEnabled(region, "PowerLights", isLight, false, recordUndoState)
		end,
		function(_region, snapshot)
			restoreEnabled(snapshot)
		end,
		function(_region, snapshot) restoreEnabled(snapshot) end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then instance.Enabled = false end
			end
		end
	)
end

local function floodEffect()
	return stagedEffect("FlashFlood",
		function(region, recordUndoState)
			local surface = findRequired(region, "FloodSurface")
			if not surface:IsA("BasePart") then error("FloodSurfaceMustBeBasePart") end
			local riseStuds = surface:GetAttribute("FloodRiseStuds")
			local riseSeconds = surface:GetAttribute("FloodRiseSeconds")
			if typeof(riseStuds) ~= "number" or riseStuds <= 0
				or typeof(riseSeconds) ~= "number" or riseSeconds <= 0 then
				error("FloodSimulationTuningMissing")
			end
			local snapshot = {
				Instance = surface,
				CFrame = surface.CFrame,
				Transparency = surface.Transparency,
				CanCollide = surface.CanCollide,
				CanTouch = surface.CanTouch,
				CanQuery = surface.CanQuery,
				RiseSeconds = riseSeconds,
			}
			local tween = TweenService:Create(
				surface,
				TweenInfo.new(riseSeconds, Enum.EasingStyle.Linear),
				{ CFrame = snapshot.CFrame * CFrame.new(0, riseStuds, 0), Transparency = 0.35 }
			)
			snapshot.Tween = tween
			if recordUndoState ~= nil then recordUndoState(snapshot) end
			surface.CanCollide = true
			surface.CanTouch = true
			surface.CanQuery = true
			tween:Play()
			return snapshot
		end,
		function(_region, snapshot)
			local surface = snapshot and snapshot.Instance
			if surface == nil or surface.Parent == nil then return end
			if snapshot.Tween ~= nil then pcall(function() snapshot.Tween:Cancel() end) end
			local returnTween = TweenService:Create(
				surface,
				TweenInfo.new(snapshot.RiseSeconds, Enum.EasingStyle.Linear),
				{ CFrame = snapshot.CFrame, Transparency = snapshot.Transparency }
			)
			returnTween.Completed:Connect(function()
				if surface.Parent ~= nil then
					surface.CanCollide = snapshot.CanCollide
					surface.CanTouch = snapshot.CanTouch
					surface.CanQuery = snapshot.CanQuery
				end
			end)
			returnTween:Play()
		end,
		function(_region, snapshot)
			local surface = snapshot.Instance
			if surface ~= nil and surface.Parent ~= nil then
				surface.CanCollide = false
				surface.CanTouch = false
				surface.CanQuery = false
			end
			if snapshot.Tween ~= nil and snapshot.Tween.PlaybackState == Enum.PlaybackState.Playing then
				snapshot.Tween:Pause()
			end
		end,
		function(_region, snapshot)
			local surface = snapshot.Instance
			if surface ~= nil and surface.Parent ~= nil then
				surface.CanCollide = true
				surface.CanTouch = true
				surface.CanQuery = true
			end
			if snapshot.Tween ~= nil and snapshot.Tween.PlaybackState == Enum.PlaybackState.Paused then
				snapshot.Tween:Play()
			end
		end
	)
end

local function ignitionEffect()
	return stagedEffect("SpotIgnition",
		function(region, recordUndoState)
			return captureAndSetEnabled(region, "FuelNodes", isFireOrSmoke, true, recordUndoState)
		end,
		function(_region, snapshot)
			restoreEnabled(snapshot)
		end,
		function(_region, snapshot) restoreEnabled(snapshot) end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then instance.Enabled = true end
			end
		end
	)
end

local function structuralShockEffect()
	return stagedEffect("StructuralShock",
		function(region, recordUndoState)
			local folder = findRequired(region, "StructuralShockBlockers")
			local snapshot = {}
			for _, instance in ipairs(folder:GetDescendants()) do
				if instance:IsA("BasePart") and instance:GetAttribute("ThreatEffectEligible") == true then
					if instance.CanCollide then error("StructuralShockBlockerMustStartNonCollidable") end
					table.insert(snapshot, {
						Instance = instance,
						CanCollide = instance.CanCollide,
						CanTouch = instance.CanTouch,
						CanQuery = instance.CanQuery,
						PreviousActive = instance:GetAttribute("RuinedSeasonStructuralShockActive"),
					})
				end
			end
			if #snapshot == 0 then error("StructuralShockBlockersMissingOrIneligible") end
			if recordUndoState ~= nil then recordUndoState(snapshot) end
			for _, entry in ipairs(snapshot) do
				local instance = entry.Instance
				instance.CanCollide = true
				instance.CanTouch = true
				instance.CanQuery = true
				instance:SetAttribute("RuinedSeasonStructuralShockActive", true)
			end
			return snapshot
		end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then
					instance.CanCollide = entry.CanCollide
					instance.CanTouch = entry.CanTouch
					instance.CanQuery = entry.CanQuery
					instance:SetAttribute("RuinedSeasonStructuralShockActive", entry.PreviousActive)
				end
			end
		end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then
					instance.CanCollide = entry.CanCollide
					instance.CanTouch = entry.CanTouch
					instance.CanQuery = entry.CanQuery
					instance:SetAttribute("RuinedSeasonStructuralShockActive", entry.PreviousActive)
				end
			end
		end,
		function(_region, snapshot)
			for _, entry in ipairs(snapshot or {}) do
				local instance = entry.Instance
				if instance ~= nil and instance.Parent ~= nil then
					instance.CanCollide = true
					instance.CanTouch = true
					instance.CanQuery = true
					instance:SetAttribute("RuinedSeasonStructuralShockActive", true)
				end
			end
		end
	)
end

local function fallingTimber()
	return stagedEffect("FallingTimber",
		function(region, recordUndoState)
			local folder = findRequired(region, "FallingTimber")
			local snapshot = {}
			for _, instance in ipairs(folder:GetDescendants()) do
				if instance:IsA("BasePart") then
					local axis = instance:GetAttribute("FallAxis")
					local angle = instance:GetAttribute("FallAngleRadians")
					local duration = instance:GetAttribute("FallDurationSeconds")
					if typeof(axis) ~= "Vector3" or axis.Magnitude <= 0
						or typeof(angle) ~= "number" or angle == 0 or angle ~= angle
						or angle == math.huge or angle == -math.huge
						or typeof(duration) ~= "number" or duration <= 0 or duration ~= duration
						or duration == math.huge or duration == -math.huge then
						error("FallingTimberAuthoredTuningMissing")
					end
					local record = {
						Instance = instance,
						CFrame = instance.CFrame,
						CanCollide = instance.CanCollide,
						CanTouch = instance.CanTouch,
						CanQuery = instance.CanQuery,
						DurationSeconds = duration,
					}
					local tween = TweenService:Create(
						instance,
						TweenInfo.new(duration, Enum.EasingStyle.Linear),
						{ CFrame = record.CFrame * CFrame.fromAxisAngle(axis.Unit, angle) }
					)
					record.Tween = tween
					table.insert(snapshot, record)
				end
			end
			if #snapshot == 0 then error("FallingTimberTargetsMissing") end
			if recordUndoState ~= nil then recordUndoState(snapshot) end
			for _, record in ipairs(snapshot) do
				local instance = record.Instance
				instance.CanCollide = true
				instance.CanTouch = true
				instance.CanQuery = true
				record.Tween:Play()
			end
			return snapshot
		end,
		function(_region, snapshot)
			for _, record in ipairs(snapshot or {}) do
				local part = record.Instance
				if part ~= nil and part.Parent ~= nil then
					if record.Tween ~= nil then pcall(function() record.Tween:Cancel() end) end
					local restore = TweenService:Create(
						part,
						TweenInfo.new(record.DurationSeconds, Enum.EasingStyle.Linear),
						{ CFrame = record.CFrame }
					)
					restore.Completed:Connect(function()
						if part.Parent ~= nil then
							part.CanCollide = record.CanCollide
							part.CanTouch = record.CanTouch
							part.CanQuery = record.CanQuery
						end
					end)
					restore:Play()
				end
			end
		end,
		function(_region, snapshot)
			for _, record in ipairs(snapshot or {}) do
				local part = record.Instance
				if part ~= nil and part.Parent ~= nil then
					part.CanCollide = false
					part.CanTouch = false
					part.CanQuery = false
				end
				if record.Tween ~= nil and record.Tween.PlaybackState == Enum.PlaybackState.Playing then
					record.Tween:Pause()
				end
			end
		end,
		function(_region, snapshot)
			for _, record in ipairs(snapshot or {}) do
				local part = record.Instance
				if part ~= nil and part.Parent ~= nil then
					part.CanCollide = true
					part.CanTouch = true
					part.CanQuery = true
				end
				if record.Tween ~= nil and record.Tween.PlaybackState == Enum.PlaybackState.Paused then
					record.Tween:Play()
				end
			end
		end
	)
end

local BY_MAP = table.freeze({
	ForgottenValley = table.freeze({
		TEMPEST_PRESSURE_FRONT = emitterEffect("WindEffects", "PressureFront"),
		TEMPEST_FLASH_FLOOD = floodEffect(),
		TEMPEST_GRID_BLACKOUT = blackoutEffect(),
		TEMPEST_STRUCTURAL_SHOCK = structuralShockEffect(),
	}),
	CinderlineRidge = table.freeze({
		WILDFIRE_WIND_SHIFT = emitterEffect("WindEffects", "WindShift"),
		WILDFIRE_SPOT_IGNITION = ignitionEffect(),
		WILDFIRE_SMOKE_WALL = emitterEffect("SmokeEffects", "SmokeWall"),
		WILDFIRE_EMBERFALL = emitterEffect("EmberEffects", "Emberfall"),
		WILDFIRE_FALLING_TIMBER = fallingTimber(),
	}),
})

function DisasterEffectCatalog.GetForMap(mapId: string)
	local source = BY_MAP[mapId]
	if source == nil then return nil end
	local result = {}
	for effectDefinitionId, definition in pairs(source) do
		result[effectDefinitionId] = table.freeze({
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

return table.freeze(DisasterEffectCatalog)
