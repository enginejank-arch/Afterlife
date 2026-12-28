--!strict
-- RUINED SEASON | Server-owned Threat target resolver.
-- Client aim is only a directional hint. This module resolves stable manifest
-- region IDs, range, line of sight, role-filtered targets and coarse intel.

local Resolver = {}
Resolver.__index = Resolver

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function contains(values: any, wanted: string): boolean
	if typeof(values) ~= "table" then return false end
	for _, value in ipairs(values) do if value == wanted then return true end end
	return false
end

local function regionBounds(region: Instance): (CFrame?, Vector3?)
	if region:IsA("BasePart") then return region.CFrame, region.Size end
	if region:IsA("Model") then
		local ok, frame, size = pcall(function() return region:GetBoundingBox() end)
		if ok then return frame, size end
		return nil, nil
	end
	if region:IsA("Folder") then
		local parts = {}
		for _, child in ipairs(region:GetDescendants()) do
			if child:IsA("BasePart") then table.insert(parts, child) end
		end
		if #parts == 0 then return nil, nil end
		local minimum = Vector3.new(math.huge, math.huge, math.huge)
		local maximum = Vector3.new(-math.huge, -math.huge, -math.huge)
		for _, part in ipairs(parts) do
			local half = part.Size * 0.5
			local p = part.Position
			minimum = Vector3.new(math.min(minimum.X, p.X - half.X), math.min(minimum.Y, p.Y - half.Y), math.min(minimum.Z, p.Z - half.Z))
			maximum = Vector3.new(math.max(maximum.X, p.X + half.X), math.max(maximum.Y, p.Y + half.Y), math.max(maximum.Z, p.Z + half.Z))
		end
		return CFrame.new((minimum + maximum) * 0.5), maximum - minimum
	end
	return nil, nil
end

local function worldBounds(frame: CFrame, size: Vector3)
	local half = size * 0.5
	local minimum = Vector3.new(math.huge, math.huge, math.huge)
	local maximum = Vector3.new(-math.huge, -math.huge, -math.huge)
	for xSign = -1, 1, 2 do
		for ySign = -1, 1, 2 do
			for zSign = -1, 1, 2 do
				local corner = frame:PointToWorldSpace(Vector3.new(
					half.X * xSign, half.Y * ySign, half.Z * zSign
				))
				minimum = Vector3.new(math.min(minimum.X, corner.X), math.min(minimum.Y, corner.Y), math.min(minimum.Z, corner.Z))
				maximum = Vector3.new(math.max(maximum.X, corner.X), math.max(maximum.Y, corner.Y), math.max(maximum.Z, corner.Z))
			end
		end
	end
	return minimum, maximum
end

local function boundsOverlap(aFrame: CFrame, aSize: Vector3, bFrame: CFrame, bSize: Vector3): boolean
	local aMin, aMax = worldBounds(aFrame, aSize)
	local bMin, bMax = worldBounds(bFrame, bSize)
	return aMin.X <= bMax.X and aMax.X >= bMin.X
		and aMin.Y <= bMax.Y and aMax.Y >= bMin.Y
		and aMin.Z <= bMax.Z and aMax.Z >= bMin.Z
end

local function regionContains(region: Instance, position: Vector3): boolean
	local frame, size = regionBounds(region)
	if frame == nil or size == nil then return false end
	local localPoint = frame:PointToObjectSpace(position)
	local half = size * 0.5
	return math.abs(localPoint.X) <= half.X
		and math.abs(localPoint.Y) <= half.Y
		and math.abs(localPoint.Z) <= half.Z
end

local function regionCenter(region: Instance): Vector3?
	local frame = regionBounds(region)
	return if frame ~= nil then frame.Position else nil
end

local function denseStrings(values: any): boolean
	if typeof(values) ~= "table" or #values == 0 then return false end
	local seen = {}
	for index, value in ipairs(values) do
		if typeof(value) ~= "string" or value == "" or seen[value] then return false end
		seen[value] = true
		if values[index] ~= value then return false end
	end
	local count = 0
	for key in pairs(values) do
		if typeof(key) ~= "number" or key < 1 or key % 1 ~= 0 then return false end
		count += 1
	end
	return count == #values
end

function Resolver.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.Workspace ~= nil, "WorkspaceRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	return setmetatable({
		_players = dependencies.Players,
		_workspace = dependencies.Workspace,
		_roles = dependencies.RoleService,
	}, Resolver)
end

function Resolver:_origin(context: any, player: any, profile: any): (Vector3?, Vector3?, Instance?)
	local mapContext = context.MapContext
	if typeof(mapContext) ~= "table" then return nil, nil, nil end
	if context.ControllerMode == "EnvironmentController" then
		local anchor = mapContext.ControllerAnchor
		if typeof(anchor) ~= "Instance" or not anchor:IsA("BasePart") then return nil, nil, nil end
		return anchor.Position, anchor.CFrame.LookVector, anchor
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then return nil, nil, nil end
	return root.Position, root.CFrame.LookVector, character
end

function Resolver:_regions(context: any, profile: any)
	local mapContext = context.MapContext
	local manifest = mapContext and mapContext.Manifest
	local folder = mapContext and mapContext.HazardZones
	local protectedFolder = mapContext and mapContext.ProtectedVolumes
	if typeof(mapContext) ~= "table" or mapContext.MapId ~= context.MapId or mapContext.MapVersion ~= context.MapVersion
		or typeof(manifest) ~= "table" or not denseStrings(manifest.Regions)
		or not denseStrings(manifest.ProtectedVolumes)
		or typeof(folder) ~= "Instance" or not folder:IsA("Folder")
		or typeof(protectedFolder) ~= "Instance" or not protectedFolder:IsA("Folder")
		or not denseStrings(profile.AllowedRegionIds) then
		return nil, "ThreatRegionOrProtectedVolumeManifestUnavailable"
	end
	local protectedVolumes = {}
	local protectedIds = {}
	for _, volume in ipairs(protectedFolder:GetChildren()) do
		if not volume:IsA("BasePart") then return nil, "InvalidProtectedVolumeInstance" end
		local volumeId = volume:GetAttribute("VolumeId") or volume.Name
		if not contains(manifest.ProtectedVolumes, volumeId) or protectedIds[volumeId] then
			return nil, "ProtectedVolumeIdentityMismatch"
		end
		protectedIds[volumeId] = true
		table.insert(protectedVolumes, volume)
	end
	for _, volumeId in ipairs(manifest.ProtectedVolumes) do
		if not protectedIds[volumeId] then return nil, "ProtectedVolumeMissing:" .. volumeId end
	end
	local allowed = {}
	for _, id in ipairs(profile.AllowedRegionIds) do
		if not contains(manifest.Regions, id) then return nil, "ThreatAbilityRegionNotInManifest" end
		allowed[id] = true
	end
	local regions = {}
	for _, child in ipairs(folder:GetChildren()) do
		local regionId = child:GetAttribute("RegionId") or child.Name
		if allowed[regionId] then
			if regions[regionId] ~= nil then return nil, "DuplicateThreatRegionIdentity" end
			if child:GetAttribute("Protected") == true or child:GetAttribute("SpawnExclusion") == true then
				return nil, "ThreatAbilityRegionProtected:" .. regionId
			end
			local regionFrame, regionSize = regionBounds(child)
			if regionFrame == nil or regionSize == nil then return nil, "ThreatAbilityRegionBoundsMissing:" .. regionId end
			for _, volume in ipairs(protectedVolumes) do
				if boundsOverlap(regionFrame, regionSize, volume.CFrame, volume.Size) then
					return nil, "ThreatAbilityRegionOverlapsProtectedVolume:" .. regionId
				end
			end
			regions[regionId] = child
		end
	end
	for id in pairs(allowed) do
		if regions[id] == nil or regionCenter(regions[id]) == nil then
			return nil, "ThreatAbilityRegionMissing:" .. id
		end
	end
	return regions, nil
end

function Resolver:_lineOfSight(origin: Vector3, destination: Vector3, exclude: Instance?, region: Instance): boolean
	local direction = destination - origin
	if direction.Magnitude <= 0 then return true end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if exclude ~= nil then { exclude } else {}
	params.IgnoreWater = false
	local result = self._workspace:Raycast(origin, direction, params)
	return result == nil or result.Instance:IsDescendantOf(region)
end

function Resolver:ValidateMapContext(context: any, profiles: {any})
	if typeof(context) ~= "table" or typeof(context.MapContext) ~= "table"
		or typeof(profiles) ~= "table" or #profiles == 0 then
		return false, "InvalidThreatMapValidationContext"
	end
	local mapContext = context.MapContext
	if mapContext.MapId ~= context.MapId or mapContext.MapVersion ~= context.MapVersion then
		return false, "ThreatMapVersionMismatch"
	end
	if context.ControllerMode == "EnvironmentController" then
		if typeof(mapContext.ControllerAnchor) ~= "Instance" or not mapContext.ControllerAnchor:IsA("BasePart") then
			return false, "DisasterControllerAnchorMissing"
		end
	elseif context.ControllerMode == "EmbodiedHunter" then
		if typeof(mapContext.ThreatSpawn) ~= "Instance" or not mapContext.ThreatSpawn:IsA("BasePart") then
			return false, "EmbodiedThreatSpawnMissing"
		end
	else
		return false, "InvalidThreatControllerMode"
	end
	for _, profile in ipairs(profiles) do
		local regions, reason = self:_regions(context, profile)
		if regions == nil then return false, reason or "ThreatAbilityMapRegionsUnavailable" end
	end
	return true, nil
end

function Resolver:ResolveTarget(context: any, player: any, definition: any, aimHint: any, profile: any)
	if typeof(context) ~= "table" or typeof(player) ~= "Instance" or not player:IsA("Player")
		or typeof(definition) ~= "table" or typeof(profile) ~= "table" then
		return nil, "InvalidThreatTargetContext"
	end
	local origin, forward, excluded = self:_origin(context, player, profile)
	if origin == nil or forward == nil then return nil, "ThreatControllerAnchorUnavailable" end
	local regions, regionReason = self:_regions(context, profile)
	if regions == nil then return nil, regionReason end
	local aimPosition = nil
	if typeof(aimHint) == "table" and finite(aimHint.X) and finite(aimHint.Y) and finite(aimHint.Z) then
		aimPosition = Vector3.new(aimHint.X, aimHint.Y, aimHint.Z)
	end
	if definition.TargetingMode == "Self" then
		for regionId, region in pairs(regions) do
			if regionContains(region, origin) then
				return {
					RegionId = regionId,
					RegionInstance = region,
					Position = origin,
					TargetPlayers = if profile.TargetRole == "Threat" then { player } else {},
					TargetingMode = definition.TargetingMode,
					TargetFingerprint = context.MapId .. ":" .. regionId .. ":self",
				}, nil
			end
		end
		return nil, "ThreatControllerOutsideAuthoredRegions"
	end
	if aimPosition == nil then aimPosition = origin + forward * profile.RangeStuds end
	local selectedId, selectedRegion, selectedCenter, selectedDistance = nil, nil, nil, math.huge
	for regionId, region in pairs(regions) do
		local center = regionCenter(region)
		if center ~= nil then
			local aimDistance = (center - aimPosition).Magnitude
			local sourceDistance = (center - origin).Magnitude
			if sourceDistance <= profile.RangeStuds and aimDistance < selectedDistance then
				selectedId, selectedRegion, selectedCenter, selectedDistance = regionId, region, center, aimDistance
			end
		end
	end
	if selectedRegion == nil or selectedCenter == nil then return nil, "NoEligibleThreatRegionInRange" end
	if profile.RequireLineOfSight and not self:_lineOfSight(origin, selectedCenter, excluded, selectedRegion) then
		return nil, "ThreatTargetOccluded"
	end
	local targetPlayers = {}
	if profile.TargetRole ~= nil then
		for _, candidate in ipairs(self._players:GetPlayers()) do
			local roleOk, roleMatches = pcall(function()
				if profile.TargetRole == "Survivor" then return self._roles:IsSurvivor(candidate) end
				return self._roles:IsThreat(candidate)
			end)
			local character = candidate.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if roleOk and roleMatches == true and root ~= nil and root:IsA("BasePart")
				and humanoid ~= nil and humanoid.Health > 0 and regionContains(selectedRegion, root.Position) then
				table.insert(targetPlayers, candidate)
			end
		end
		table.sort(targetPlayers, function(a, b) return a.UserId < b.UserId end)
		if #targetPlayers == 0 then return nil, "NoEligibleThreatTargets" end
		if #targetPlayers > profile.MaxTargets then return nil, "ThreatTargetLimitExceeded" end
	end
	local targetUserIds = {}
	for _, candidate in ipairs(targetPlayers) do table.insert(targetUserIds, candidate.UserId) end
	return {
		RegionId = selectedId,
		RegionInstance = selectedRegion,
		Position = selectedCenter,
		TargetPlayers = targetPlayers,
		TargetUserIds = targetUserIds,
		TargetingMode = definition.TargetingMode,
		TargetFingerprint = context.MapId .. ":" .. selectedId .. ":" .. table.concat(
			(function()
				local ids = {}
				for _, candidate in ipairs(targetPlayers) do table.insert(ids, tostring(candidate.UserId)) end
				return ids
			end)(), ","
		),
	}, nil
end

function Resolver:GetCoarseIntel(context: any, _player: any, _definition: any, target: any, profile: any)
	if typeof(target) ~= "table" or not nonEmpty(target.RegionId) then
		return nil, "ThreatIntelTargetMissing"
	end
	local region = target.RegionInstance
	if typeof(region) ~= "Instance" then return nil, "ThreatIntelRegionMissing" end
	local activity = 0
	for _, candidate in ipairs(self._players:GetPlayers()) do
		local ok, survivor = pcall(self._roles.IsSurvivor, self._roles, candidate)
		local character = candidate.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if ok and survivor == true and root ~= nil and root:IsA("BasePart")
			and regionContains(region, root.Position) then
			activity += 1
		end
	end
	local hints = {}
	if activity > 0 then
		table.insert(hints, {
			RegionId = target.RegionId,
			ActivityLevel = if activity > 1 then "Multiple" else "Possible",
		})
	end
	return {
		MatchId = context.MatchId,
		MapId = context.MapId,
		AbilityId = profile.AbilityId,
		IntelScope = "CoarseRegion",
		Hints = hints,
	}, nil
end

return Resolver
