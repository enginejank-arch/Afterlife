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

local function captureAndSetEnabled(region: Instance, folderName: string, predicate: (Instance) -> boolean, enabled: boolean)
	local folder = findRequired(region, folderName)
	local snapshot = {}
	for _, descendant in ipairs(folder:GetDescendants()) do
		if predicate(descendant) then
			local ok, previous = pcall(function() return descendant.Enabled end)
			if ok then
				table.insert(snapshot, { Instance = descendant, Enabled = previous })
				descendant.Enabled = enabled
			end
		end
	end
	if #snapshot == 0 then error("HazardEffectHasNoTargets:" .. folderName) end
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

local function stagedEffect(hazardType: string, applyActive: (Instance) -> any, clearActive: (Instance, any) -> ())
	return table.freeze({
		HazardType = hazardType,
		Apply = function(region: Instance, envelope: any)
			if envelope.State == "Warning" then
				return {
					Stage = "Warning",
					Snapshot = captureAndSetEnabled(region, "HazardWarnings", isEmitter, true),
				}
			end
			return { Stage = "Active", Snapshot = applyActive(region) }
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
		function(region)
			return captureAndSetEnabled(region, folderName, isEmitter, true)
		end,
		function(_region, snapshot)
			restoreEnabled(snapshot)
		end
	)
end

local function blackoutEffect()
	return stagedEffect("GridBlackout",
		function(region)
			return captureAndSetEnabled(region, "PowerLights", isLight, false)
		end,
		function(_region, snapshot)
			restoreEnabled(snapshot)
		end
	)
end

local function floodEffect()
	return stagedEffect("FlashFlood",
		function(region)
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
			surface.CanCollide = true
			surface.CanTouch = true
			surface.CanQuery = true
			local tween = TweenService:Create(
				surface,
				TweenInfo.new(riseSeconds, Enum.EasingStyle.Linear),
				{ CFrame = snapshot.CFrame * CFrame.new(0, riseStuds, 0), Transparency = 0.35 }
			)
			snapshot.Tween = tween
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
		end
	)
end

local function ignitionEffect()
	return stagedEffect("SpotIgnition",
		function(region)
			return captureAndSetEnabled(region, "FuelNodes", isFireOrSmoke, true)
		end,
		function(_region, snapshot)
			restoreEnabled(snapshot)
		end
	)
end

local function structuralShockEffect()
	return stagedEffect("StructuralShock",
		function(region)
			return captureAndSetEnabled(region, "StructuralWarnings", isEmitter, true)
		end,
		function(_region, snapshot)
			restoreEnabled(snapshot)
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
			Apply = definition.Apply,
			Clear = definition.Clear,
		})
	end
	return table.freeze(result)
end

return table.freeze(DisasterEffectCatalog)
