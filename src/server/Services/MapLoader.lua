--!strict
-- AFTERLIFE | MapLoader
-- Clones server-authored map templates into the match server.

local MapLoader = {}
MapLoader.__index = MapLoader

local MapCatalog = require(script.Parent:WaitForChild("MapCatalog"))
local MapManifestCompiler = require(script.Parent:WaitForChild("MapManifestCompiler"))

local function isFolder(parent: Instance, name: string): boolean
	local child = parent:FindFirstChild(name)
	return child ~= nil and child:IsA("Folder")
end

local function hasStableVolumeIds(folder: Instance, expectedIds: any): boolean
	if not folder:IsA("Folder") or typeof(expectedIds) ~= "table" or #expectedIds == 0 then return false end
	local expected, found = {}, {}
	for _, id in ipairs(expectedIds) do
		if typeof(id) ~= "string" or id == "" or expected[id] then return false end
		expected[id] = true
	end
	for _, child in ipairs(folder:GetChildren()) do
		if not child:IsA("BasePart") then return false end
		local id = child:GetAttribute("VolumeId") or child.Name
		if typeof(id) ~= "string" or id == "" or found[id] or not expected[id] then return false end
		found[id] = true
	end
	for id in pairs(expected) do if not found[id] then return false end end
	return true
end

local function hasStableShelterZoneMarkers(folder: Instance, expectedZones: any): boolean
	if not folder:IsA("Folder") or typeof(expectedZones) ~= "table" or #expectedZones == 0 then return false end
	local expected, found = {}, {}
	for _, zone in ipairs(expectedZones) do
		if typeof(zone) ~= "table" or typeof(zone.ZoneId) ~= "string" or zone.ZoneId == ""
			or typeof(zone.RegionId) ~= "string" or zone.RegionId == ""
			or typeof(zone.CandidateAllowedBuildables) ~= "table" or #zone.CandidateAllowedBuildables == 0
			or expected[zone.ZoneId] then return false end
		expected[zone.ZoneId] = {
			RegionId = zone.RegionId,
			CandidateAllowedBuildables = table.concat(zone.CandidateAllowedBuildables, ","),
			AllowedBuildables = zone.AllowedBuildables,
			PlacementBounds = zone.PlacementBounds,
			StructureLimit = zone.StructureLimit,
		}
	end
	for _, marker in ipairs(folder:GetChildren()) do
		if not marker:IsA("BasePart") then return false end
		local zoneId = marker:GetAttribute("ZoneId")
		local definition = expected[zoneId]
		if typeof(zoneId) ~= "string" or marker.Name ~= zoneId or definition == nil or found[zoneId]
			or marker:GetAttribute("RegionId") ~= definition.RegionId
			or marker:GetAttribute("CandidateAllowedBuildables") ~= definition.CandidateAllowedBuildables then
			return false
		end
		local approvedBuildables = definition.AllowedBuildables
		local physicalApprovedBuildables = marker:GetAttribute("AllowedBuildables")
		if approvedBuildables == nil then
			if physicalApprovedBuildables ~= nil then return false end
		elseif typeof(approvedBuildables) ~= "table" or physicalApprovedBuildables ~= table.concat(approvedBuildables, ",") then
			return false
		end
		local placementBounds = definition.PlacementBounds
		if placementBounds ~= nil and (typeof(placementBounds) ~= "table"
			or typeof(placementBounds.CFrame) ~= "CFrame" or typeof(placementBounds.Size) ~= "Vector3"
			or marker.CFrame ~= placementBounds.CFrame or marker.Size ~= placementBounds.Size) then
			return false
		end
		local physicalStructureLimit = marker:GetAttribute("StructureLimit")
		if definition.StructureLimit == nil then
			if physicalStructureLimit ~= nil then return false end
		elseif physicalStructureLimit ~= definition.StructureLimit then
			return false
		end
		found[zoneId] = true
	end
	for zoneId in pairs(expected) do if not found[zoneId] then return false end end
	return #folder:GetChildren() == #expectedZones
end

local function hasStableThreatAbilityIds(folder: Instance, expectedIds: any): boolean
	if not folder:IsA("Folder") or typeof(expectedIds) ~= "table" or #expectedIds == 0 then return false end
	local expected, found = {}, {}
	for _, id in ipairs(expectedIds) do
		if typeof(id) ~= "string" or id == "" or expected[id] then return false end
		expected[id] = true
	end
	for _, definition in ipairs(folder:GetChildren()) do
		if not definition:IsA("Configuration") then return false end
		local id = definition:GetAttribute("AbilityId")
		if typeof(id) ~= "string" or id == "" or definition.Name ~= id
			or not expected[id] or found[id] then return false end
		found[id] = true
	end
	for id in pairs(expected) do if not found[id] then return false end end
	return #folder:GetChildren() == #expectedIds
end

local function hasStableHazardRegionVolumes(folder: Instance, expectedRegionIds: any): boolean
	if not folder:IsA("Folder") or typeof(expectedRegionIds) ~= "table" or #expectedRegionIds == 0 then return false end
	local expected, found = {}, {}
	for _, id in ipairs(expectedRegionIds) do
		if typeof(id) ~= "string" or id == "" or expected[id] then return false end
		expected[id] = true
	end
	for _, regionFolder in ipairs(folder:GetChildren()) do
		if not regionFolder:IsA("Folder") then return false end
		local regionId = regionFolder:GetAttribute("RegionId")
		if typeof(regionId) ~= "string" or regionId == "" or regionFolder.Name ~= regionId
			or not expected[regionId] or found[regionId] then return false end
		local volume = regionFolder:FindFirstChild("RegionVolume")
		if volume == nil or not volume:IsA("BasePart") or not volume.Anchored
			or volume.Size.X <= 0 or volume.Size.Y <= 0 or volume.Size.Z <= 0 then
			return false
		end
		found[regionId] = true
	end
	for id in pairs(expected) do if not found[id] then return false end end
	return #folder:GetChildren() == #expectedRegionIds
end

local function hasStableResourceNodeIds(folder: Instance, expectedIds: any): boolean
	if not folder:IsA("Folder") or typeof(expectedIds) ~= "table" or #expectedIds == 0 then return false end
	local expected, found = {}, {}
	for _, id in ipairs(expectedIds) do
		if typeof(id) ~= "string" or id == "" or expected[id] then return false end
		expected[id] = true
	end
	for _, child in ipairs(folder:GetChildren()) do
		if not child:IsA("BasePart") then return false end
		local id = child:GetAttribute("NodeInstanceId")
		local identityStatus = child:GetAttribute("NodeIdentityStatus")
		if typeof(id) ~= "string" or id == "" or child.Name ~= id
			or child:GetAttribute("ManifestNodeId") ~= id
			or (identityStatus ~= "CanonicalDesignIdentityOnly" and identityStatus ~= "Approved")
			or found[id] or not expected[id] then
			return false
		end
		found[id] = true
	end
	for id in pairs(expected) do if not found[id] then return false end end
	return #folder:GetChildren() == #expectedIds
end

local function hasCanonicalSurvivorSpawns(folder: Instance, expectedCandidates: any): boolean
	if typeof(expectedCandidates) ~= "table" or #expectedCandidates ~= 11 then return false end
	local expected = {}
	for _, name in ipairs(expectedCandidates) do
		if typeof(name) ~= "string" or name == "" or expected[name] then return false end
		expected[name] = true
	end
	local children = folder:GetChildren()
	if #children ~= 11 then return false end
	local seen = {}
	for _, child in ipairs(children) do
		if not child:IsA("BasePart") or child.Name == "" or not expected[child.Name] or seen[child.Name] then
			return false
		end
		seen[child.Name] = true
	end
	for name in pairs(expected) do
		if not seen[name] then return false end
	end
	return true
end

local function safeMatchSuffix(matchId: string): string?
	if typeof(matchId) ~= "string" or #matchId < 1 or #matchId > 64 then return nil end
	if string.match(matchId, "^[%w%-]+$") == nil then return nil end
	return matchId
end

function MapLoader.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.ServerStorage ~= nil, "ServerStorageRequired")
	assert(dependencies.Workspace ~= nil, "WorkspaceRequired")
	local self = setmetatable({}, MapLoader)
	self._serverStorage = dependencies.ServerStorage
	self._workspace = dependencies.Workspace
	self._templateFolderName = dependencies.TemplateFolderName or "RuinedSeasonMaps"
	self._isMapRuntimeReady = dependencies.IsMapRuntimeReady or MapCatalog.IsRuntimeReady
	assert(typeof(self._isMapRuntimeReady) == "function", "InvalidMapReadinessValidator")
	self._compileManifest = dependencies.CompileManifest or MapManifestCompiler.Compile
	assert(typeof(self._compileManifest) == "function", "InvalidMapManifestCompiler")
	self._loaded = {}
	self._loadedData = {}
	self._destroyed = false
	return self
end

function MapLoader:LoadMap(mapId: string, matchId: string)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if not MapCatalog.IsSupportedMap(mapId) then return false, nil, "InvalidMap" end
	if not self._isMapRuntimeReady(mapId) then return false, nil, "MapNotRuntimeReady" end
	local compiledManifest, manifestReason = self._compileManifest(mapId, { Purpose = "Production" })
	if compiledManifest == nil then
		return false, nil, "MapManifestNotReady:" .. tostring(manifestReason)
	end
	local suffix = safeMatchSuffix(matchId)
	if suffix == nil then return false, nil, "InvalidMatchId" end
	if self._loaded[matchId] ~= nil then return false, nil, "MapAlreadyLoaded" end

	local templates = self._serverStorage:FindFirstChild(self._templateFolderName)
	if templates == nil or not templates:IsA("Folder") then
		return false, nil, "MapTemplatesMissing"
	end
	local template = templates:FindFirstChild(mapId)
	if template == nil or not template:IsA("Model") then
		return false, nil, "MapTemplateMissing"
	end
	if template:GetAttribute("PrototypeOnly") == true then
		return false, nil, "PrototypeMapNotLoadable"
	end

	local mapDefinition = MapCatalog.GetDefinition(mapId)
	if mapDefinition == nil then return false, nil, "InvalidMap" end
	local controllerMode = mapDefinition.ControllerMode
	local mapVersion = template:GetAttribute("MapVersion")
	if typeof(mapVersion) ~= "string" or mapVersion == "" or mapVersion ~= mapDefinition.MapVersion then
		return false, nil, "MapVersionMismatch"
	end
	local versionBundle = MapCatalog.GetVersionBundle(mapId)
	if typeof(versionBundle) ~= "table" then return false, nil, "MapVersionBundleMissing" end
	for key, expectedValue in pairs(versionBundle) do
		if typeof(expectedValue) ~= "string" or expectedValue == ""
			or template:GetAttribute(key) ~= expectedValue then
			return false, nil, "MapVersionBundleMismatch"
		end
	end
	local hazardZones = template:FindFirstChild("HazardZones")
	local protectedVolumes = template:FindFirstChild("ProtectedVolumes")
	local threatAbilityDefinitions = template:FindFirstChild("ThreatAbilityDefinitions")
	local survivorSpawns = template:FindFirstChild("SurvivorSpawns")
	local threatSpawn = template:FindFirstChild("ThreatSpawn")
	local controllerAnchor = template:FindFirstChild("ControllerAnchor")
	local objectiveDefinitions = template:FindFirstChild("ObjectiveDefinitions")
	local objectivePoints = template:FindFirstChild("ObjectivePoints")
	local extractionPoints = template:FindFirstChild("ExtractionPoints")
	local resourceSpawns = template:FindFirstChild("ResourceSpawns")
	local shelterZones = template:FindFirstChild("ShelterZones")
	if survivorSpawns == nil or not survivorSpawns:IsA("Folder")
		or not hasCanonicalSurvivorSpawns(survivorSpawns, compiledManifest.SurvivorSpawnCandidates)
		or (controllerMode == "EmbodiedHunter" and (threatSpawn == nil or not threatSpawn:IsA("BasePart")))
		or (controllerMode == "EnvironmentController" and (threatSpawn ~= nil or controllerAnchor == nil or not controllerAnchor:IsA("BasePart")))
		or (controllerMode == "EmbodiedHunter" and controllerAnchor ~= nil)
		or (controllerMode ~= "EmbodiedHunter" and controllerMode ~= "EnvironmentController")
		or objectiveDefinitions == nil or not objectiveDefinitions:IsA("Folder")
		or objectivePoints == nil or not objectivePoints:IsA("Folder")
		or extractionPoints == nil or not extractionPoints:IsA("Folder")
		or resourceSpawns == nil or not resourceSpawns:IsA("Folder")
		or not hasStableResourceNodeIds(resourceSpawns, compiledManifest.ResourceNodeIds)
		or shelterZones == nil or not shelterZones:IsA("Folder")
		or not hasStableShelterZoneMarkers(shelterZones, compiledManifest.ShelterZones)
		or typeof(mapVersion) ~= "string" or mapVersion == ""
		or hazardZones == nil or not hazardZones:IsA("Folder")
		or not hasStableHazardRegionVolumes(hazardZones, compiledManifest.Regions) or #hazardZones:GetChildren() == 0
		or protectedVolumes == nil or not protectedVolumes:IsA("Folder")
		or not hasStableVolumeIds(protectedVolumes, compiledManifest.ProtectedVolumes)
		or threatAbilityDefinitions == nil or not threatAbilityDefinitions:IsA("Folder")
		or not hasStableThreatAbilityIds(threatAbilityDefinitions, compiledManifest.ThreatAbilities) then
		return false, nil, "InvalidMapTemplate"
	end

	local clone = template:Clone()
	clone.Name = "AFTERLIFE_ACTIVE_MAP_" .. suffix
	local clonedShelterZones = clone:FindFirstChild("ShelterZones")
	if clonedShelterZones ~= nil and clonedShelterZones:IsA("Folder") then
		for _, zoneMarker in ipairs(clonedShelterZones:GetChildren()) do
			if zoneMarker:IsA("BasePart") then
				zoneMarker.Transparency = 1
				zoneMarker.CanCollide = false
				zoneMarker.CanTouch = false
				zoneMarker.CanQuery = true
				for _, descendant in ipairs(zoneMarker:GetDescendants()) do
					if descendant:IsA("BillboardGui") then descendant.Enabled = false end
				end
			end
		end
	end
	for _, serverOnlyName in ipairs({
		"SurvivorSpawns",
		"ProtectedVolumes",
		"ThreatSpawn",
		"ControllerAnchor",
		"ObjectiveDefinitions",
		"ThreatAbilityDefinitions",
		"ResourceSpawns",
	}) do
		local serverOnlyChild = clone:FindFirstChild(serverOnlyName)
		if serverOnlyChild ~= nil then serverOnlyChild:Destroy() end
	end
	clone.Parent = self._workspace
	self._loaded[matchId] = clone
	local mapData = {
		MatchId = matchId,
		MapId = mapId,
		MapVersion = mapVersion,
		VersionBundle = MapCatalog.GetVersionBundle(mapId),
		Manifest = compiledManifest,
		ControllerMode = controllerMode,
		HazardZones = clone:FindFirstChild("HazardZones"),
		ProtectedVolumes = protectedVolumes,
		ThreatAbilityDefinitions = threatAbilityDefinitions,
		Model = clone,
		SurvivorSpawns = survivorSpawns,
		ThreatSpawn = threatSpawn,
		ControllerAnchor = controllerAnchor,
		ObjectiveDefinitions = objectiveDefinitions,
		ObjectivePoints = clone:FindFirstChild("ObjectivePoints"),
		ExtractionPoints = clone:FindFirstChild("ExtractionPoints"),
		ResourceSpawns = resourceSpawns,
		ShelterZones = clone:FindFirstChild("ShelterZones"),
	}
	self._loadedData[matchId] = mapData
	return true, mapData, nil
end

function MapLoader:SpawnPlayers(matchId: string, assignments: any, playersByUserId: any)
	if self._destroyed then return false, "ServiceUnavailable" end
	local mapData = self._loadedData[matchId]
	if mapData == nil then return false, "MapNotLoaded" end
	if typeof(assignments) ~= "table" or typeof(playersByUserId) ~= "table" then
		return false, "InvalidAssignments"
	end

	local survivors = {}
	local threat = nil
	for userId, assignment in pairs(assignments) do
		local player = playersByUserId[userId]
		if typeof(userId) ~= "number" or typeof(assignment) ~= "table"
			or typeof(player) ~= "Instance" or not player:IsA("Player") then
			return false, "InvalidAssignments"
		end
		if assignment.Role == "Threat" then
			if threat ~= nil then return false, "MultipleThreats" end
			threat = player
		elseif assignment.Role == "Survivor" then
			table.insert(survivors, player)
		else
			return false, "InvalidRole"
		end
	end
	if threat == nil or #survivors < 1 then return false, "InvalidRoster" end

	table.sort(survivors, function(a, b) return a.UserId < b.UserId end)
	local spawnPoints = {}
	for _, child in ipairs(mapData.SurvivorSpawns:GetChildren()) do
		if child:IsA("BasePart") then table.insert(spawnPoints, child) end
	end
	table.sort(spawnPoints, function(a, b) return a.Name < b.Name end)
	if #spawnPoints < #survivors then return false, "InsufficientSurvivorSpawns" end

	local function place(player: Player, spawnPart: BasePart): (boolean, string?)
		local deadline = os.clock() + 10
		local character = player.Character
		while character == nil and player.Parent ~= nil and os.clock() < deadline do
			task.wait(0.1)
			character = player.Character
		end
		if character == nil or player.Parent == nil then return false, "CharacterUnavailable" end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		while (humanoid == nil or root == nil or not root:IsA("BasePart"))
			and player.Parent ~= nil and os.clock() < deadline do
			task.wait(0.1)
			character = player.Character
			if character == nil then break end
			humanoid = character:FindFirstChildOfClass("Humanoid")
			root = character:FindFirstChild("HumanoidRootPart")
		end
		if character == nil or humanoid == nil or root == nil or not root:IsA("BasePart") then
			return false, "CharacterNotReady"
		end
		character:PivotTo(spawnPart.CFrame * CFrame.new(0, 3, 0))
		return true, nil
	end

	if mapData.ControllerMode == "EmbodiedHunter" then
		if mapData.ThreatSpawn == nil or not mapData.ThreatSpawn:IsA("BasePart") then
			return false, "ThreatSpawnMissing"
		end
		local threatPlaced, threatReason = place(threat, mapData.ThreatSpawn)
		if not threatPlaced then return false, threatReason end
	elseif mapData.ControllerMode ~= "EnvironmentController" then
		return false, "InvalidControllerMode"
	end
	for index, player in ipairs(survivors) do
		local placed, reason = place(player, spawnPoints[index])
		if not placed then return false, reason end
	end
	return true, nil
end

function MapLoader:GetTemplate(mapId: string)
	if self._destroyed then return nil, "ServiceUnavailable" end
	if not MapCatalog.IsSupportedMap(mapId) then return nil, "InvalidMap" end
	local templates = self._serverStorage:FindFirstChild(self._templateFolderName)
	if templates == nil or not templates:IsA("Folder") then return nil, "MapTemplatesMissing" end
	local template = templates:FindFirstChild(mapId)
	if template == nil or not template:IsA("Model") then return nil, "MapTemplateMissing" end
	return template, nil
end

function MapLoader:GetLoadedMap(matchId: string)
	local map = self._loaded[matchId]
	if map == nil then return nil, "MapNotLoaded" end
	return map, nil
end

function MapLoader:GetLoadedMapData(matchId: string)
	local mapData = self._loadedData[matchId]
	if mapData == nil then return nil, "MapNotLoaded" end
	return mapData, nil
end

function MapLoader:DestroyMap(matchId: string)
	local map = self._loaded[matchId]
	if map == nil then return true, nil end
	self._loaded[matchId] = nil
	self._loadedData[matchId] = nil
	if map.Parent ~= nil then map:Destroy() end
	return true, nil
end

function MapLoader:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	for matchId in pairs(self._loaded) do
		self:DestroyMap(matchId)
	end
	return true
end

return MapLoader
