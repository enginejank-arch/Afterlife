--!strict
-- MatchPlace MapLoader template contract tests. Uses temporary Instances only.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local MapLoader = require(Services:WaitForChild("MapLoader"))
local MapCatalog = require(Services:WaitForChild("MapCatalog"))
local MapManifestCatalog = require(Services:WaitForChild("MapManifestCatalog"))

local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end

local sequence = 0
local function buildTemplate(mapId: string, markerMode: string, spawnCount: number?, duplicateNames: boolean?, versionMismatch: boolean?, prototypeOnly: boolean?, bundleMismatch: boolean?, nonCanonicalNames: boolean?, invalidProtectedVolumes: string?, invalidResourceNodes: string?, invalidHazardRegions: string?, invalidThreatAbilities: string?, invalidShelterZones: string?)
	sequence += 1
	local storage = Instance.new("Folder")
	local templates = Instance.new("Folder")
	templates.Name = "AfterlifeMaps"
	templates.Parent = storage
	local world = Instance.new("Folder")
	local model = Instance.new("Model")
	model.Name = mapId
	model:SetAttribute("MapVersion", if versionMismatch then "WRONG" else "TBD")
	if prototypeOnly then model:SetAttribute("PrototypeOnly", true) end
	local bundle = MapCatalog.GetVersionBundle(mapId)
	for key, value in pairs(bundle) do model:SetAttribute(key, value) end
	if bundleMismatch then model:SetAttribute("ContentRevision", "WRONG") end
	model.Parent = templates

	local spawns = Instance.new("Folder")
	spawns.Name = "SurvivorSpawns"
	spawns.Parent = model
	local spawnPrefixes = { HollowForest = "HF", ForgottenValley = "FV", RookeryFairgrounds = "RF", AshglassFoundry = "AF", CinderlineRidge = "CR" }
	for index = 1, spawnCount or 11 do
		local spawn = Instance.new("Part")
		spawn.Name = if duplicateNames then "DUPLICATE"
			elseif nonCanonicalNames then string.format("WRONG_SURVIVOR_%02d", index)
			else string.format("%s_SURVIVOR_SPAWN_%02d", spawnPrefixes[mapId], index)
		spawn.Anchored = true
		spawn.Parent = spawns
	end

	local function addFolder(name: string, withChild: boolean?)
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = model
		if withChild then
			local child = Instance.new("Folder")
			child.Name = "AuthoredChild"
			child.Parent = folder
		end
	end
	if markerMode == "EmbodiedHunter" or markerMode == "Both" then
		local marker = Instance.new("Part")
		marker.Name = "ThreatSpawn"
		marker.Parent = model
	end
	if markerMode == "EnvironmentController" or markerMode == "Both" then
		local marker = Instance.new("Part")
		marker.Name = "ControllerAnchor"
		marker.Parent = model
	end
	if invalidProtectedVolumes ~= "MissingFolder" then
		local protected = Instance.new("Folder")
		protected.Name = "ProtectedVolumes"
		protected.Parent = model
		for index, volumeId in ipairs(MapManifestCatalog.Get(mapId).ProtectedVolumes) do
			local volume = Instance.new("Part")
			local actualId = if invalidProtectedVolumes == "DuplicateId" and index == 2
				then MapManifestCatalog.Get(mapId).ProtectedVolumes[1]
				elseif invalidProtectedVolumes == "UnexpectedId" and index == 1 then "UNAPPROVED_VOLUME"
				else volumeId
			volume.Name = actualId
			volume.Anchored = true
			if invalidProtectedVolumes ~= "MissingId" then volume:SetAttribute("VolumeId", actualId) end
			volume.Parent = protected
		end
	end
	addFolder("ObjectiveDefinitions")
	addFolder("ObjectivePoints")
	addFolder("ExtractionPoints")
	if invalidResourceNodes ~= "MissingFolder" then
		local resourceSpawns = Instance.new("Folder")
		resourceSpawns.Name = "ResourceSpawns"
		resourceSpawns.Parent = model
		for index, nodeId in ipairs(MapManifestCatalog.Get(mapId).ResourceNodeIds) do
			local actualId = if invalidResourceNodes == "DuplicateId" and index == 2
				then MapManifestCatalog.Get(mapId).ResourceNodeIds[1]
				elseif invalidResourceNodes == "UnexpectedId" and index == 1 then "UNAPPROVED_RESOURCE_NODE"
				else nodeId
			local node = Instance.new("Part")
			node.Name = actualId
			node.Anchored = true
			node:SetAttribute("ManifestNodeId", actualId)
			node:SetAttribute("NodeIdentityStatus", "CanonicalDesignIdentityOnly")
			if invalidResourceNodes ~= "MissingId" then node:SetAttribute("NodeInstanceId", actualId) end
			node.Parent = resourceSpawns
		end
	end
	if invalidShelterZones ~= "MissingFolder" then
		local shelterFolder = Instance.new("Folder")
		shelterFolder.Name = "ShelterZones"
		shelterFolder.Parent = model
		local zoneDefinitions = MapManifestCatalog.Get(mapId).ShelterZones
		for index, zone in ipairs(zoneDefinitions) do
			if not (invalidShelterZones == "MissingZone" and index == 1) then
				local zoneId = if invalidShelterZones == "DuplicateZone" and index == 2
					then zoneDefinitions[1].ZoneId
					elseif invalidShelterZones == "UnexpectedZone" and index == 1 then "UNAPPROVED_ZONE"
					else zone.ZoneId
				local regionId = if invalidShelterZones == "RegionMismatch" and index == 1 then "UNAPPROVED_REGION" else zone.RegionId
				local candidateBuildables = if invalidShelterZones == "CandidateMismatch" and index == 1
					then "KIT_UNAPPROVED" else table.concat(zone.CandidateAllowedBuildables, ",")
				local marker = Instance.new("Part")
				marker.Name = zoneId
				marker.Anchored = true
				marker:SetAttribute("ZoneId", zoneId)
				marker:SetAttribute("RegionId", regionId)
				marker:SetAttribute("CandidateAllowedBuildables", candidateBuildables)
				marker.Parent = shelterFolder
			end
		end
	end
	if invalidHazardRegions ~= "MissingFolder" then
		local hazardZones = Instance.new("Folder")
		hazardZones.Name = "HazardZones"
		hazardZones.Parent = model
		for index, regionId in ipairs(MapManifestCatalog.Get(mapId).Regions) do
			if not (invalidHazardRegions == "MissingRegion" and index == 1) then
				local actualId = if invalidHazardRegions == "DuplicateRegion" and index == 2
					then MapManifestCatalog.Get(mapId).Regions[1]
					elseif invalidHazardRegions == "UnexpectedRegion" and index == 1 then "UNAPPROVED_REGION"
					else regionId
				local regionFolder = Instance.new("Folder")
				regionFolder.Name = actualId
				regionFolder:SetAttribute("RegionId", actualId)
				regionFolder.Parent = hazardZones
				if not (invalidHazardRegions == "MissingVolume" and index == 1) then
					local volume = Instance.new("Part")
					volume.Name = "RegionVolume"
					volume.Anchored = true
					volume.Size = Vector3.new(40, 20, 40)
					volume.Parent = regionFolder
				end
			end
		end
	end
	if invalidThreatAbilities ~= "MissingFolder" then
		local abilityFolder = Instance.new("Folder")
		abilityFolder.Name = "ThreatAbilityDefinitions"
		abilityFolder.Parent = model
		for index, abilityId in ipairs(MapManifestCatalog.Get(mapId).ThreatAbilities) do
			local actualId = if invalidThreatAbilities == "DuplicateId" and index == 2
				then MapManifestCatalog.Get(mapId).ThreatAbilities[1]
				elseif invalidThreatAbilities == "UnexpectedId" and index == 1 then "UNAPPROVED_ABILITY"
				else abilityId
			local definition = Instance.new("Configuration")
			definition.Name = actualId
			if invalidThreatAbilities ~= "MissingId" then definition:SetAttribute("AbilityId", actualId) end
			definition.Parent = abilityFolder
		end
	end
	return storage, world
end

local function tryLoad(mapId: string, markerMode: string, spawnCount: number?, duplicateNames: boolean?, versionMismatch: boolean?, prototypeOnly: boolean?, bundleMismatch: boolean?, nonCanonicalNames: boolean?, invalidProtectedVolumes: string?, invalidResourceNodes: string?, invalidHazardRegions: string?, invalidThreatAbilities: string?, invalidShelterZones: string?)
	local storage, world = buildTemplate(mapId, markerMode, spawnCount, duplicateNames, versionMismatch, prototypeOnly, bundleMismatch, nonCanonicalNames, invalidProtectedVolumes, invalidResourceNodes, invalidHazardRegions, invalidThreatAbilities, invalidShelterZones)
	local loader = MapLoader.new({
		ServerStorage = storage,
		Workspace = world,
		IsMapRuntimeReady = function(_) return true end,
		CompileManifest = function(mapId, _options)
			return { MapId = mapId, RuntimeReady = true, PrototypeOnly = false, SurvivorSpawnCandidates = MapManifestCatalog.Get(mapId).SurvivorSpawnCandidates, ProtectedVolumes = MapManifestCatalog.Get(mapId).ProtectedVolumes, ResourceNodeIds = MapManifestCatalog.Get(mapId).ResourceNodeIds, Regions = MapManifestCatalog.Get(mapId).Regions, ThreatAbilities = MapManifestCatalog.Get(mapId).ThreatAbilities, ShelterZones = MapManifestCatalog.Get(mapId).ShelterZones }, nil
		end,
	})
	local ok, data, reason = loader:LoadMap(mapId, "MATCH-CONTRACT-" .. tostring(sequence))
	return loader, storage, world, ok, data, reason
end

run("Monster map requires ThreatSpawn and eleven unique Survivor spawns", function()
	local loader, storage, world, ok, data, reason = tryLoad("HollowForest", "EmbodiedHunter")
	expect(ok, true, "load")
	expect(reason, nil, "reason")
	expect(data.Manifest.MapId, "HollowForest", "compiled manifest identity")
	expect(data.ControllerMode, "EmbodiedHunter", "controller mode")
	expect(data.ThreatSpawn:IsA("BasePart"), true, "threat spawn")
	expect(data.ProtectedVolumes:IsA("Folder"), true, "server-only protected volumes")
	expect(data.ProtectedVolumes:IsDescendantOf(storage), true, "protected volumes retained in template")
	expect(data.ResourceSpawns:IsA("Folder"), true, "server-only resource spawn identities")
	expect(data.ResourceSpawns:IsDescendantOf(storage), true, "resource spawn identities retained in template")
	expect(#data.ResourceSpawns:GetChildren(), #MapManifestCatalog.Get("HollowForest").ResourceNodeIds, "canonical resource node count")
	expect(#data.HazardZones:GetChildren(), #MapManifestCatalog.Get("HollowForest").Regions, "canonical hazard region volume count")
	expect(#data.ThreatAbilityDefinitions:GetChildren(), #MapManifestCatalog.Get("HollowForest").ThreatAbilities, "canonical Threat ability definition count")
	expect(#data.ShelterZones:GetChildren(), #MapManifestCatalog.Get("HollowForest").ShelterZones, "canonical shelter zone marker count")
	expect(data.ShelterZones:IsDescendantOf(data.Model), true, "shelter placement markers belong to active map clone")
	expect(data.ShelterZones:IsDescendantOf(storage), false, "shelter placement markers are not resolved from immutable template")
	local shelterMarker = data.ShelterZones:FindFirstChild("HF_SHELTER_FOREST_EDGE")
	expect(shelterMarker.Transparency, 1, "shelter marker is hidden in active map")
	expect(shelterMarker.CanCollide, false, "shelter marker does not block traversal")
	expect(shelterMarker.CanTouch, false, "shelter marker does not emit touch events")
	expect(shelterMarker.CanQuery, true, "shelter marker remains available for server spatial validation")
	local shelterMarker = data.ShelterZones:FindFirstChild("HF_SHELTER_FOREST_EDGE")
	expect(shelterMarker.Transparency, 1, "shelter marker is hidden in active map")
	expect(shelterMarker.CanCollide, false, "shelter marker does not block traversal")
	expect(shelterMarker.CanTouch, false, "shelter marker does not emit touch events")
	expect(shelterMarker.CanQuery, true, "shelter marker remains available for server spatial validation")
	expect(data.ControllerAnchor, nil, "controller anchor")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("Disaster map requires ControllerAnchor and omits ThreatSpawn", function()
	local loader, storage, world, ok, data, reason = tryLoad("ForgottenValley", "EnvironmentController")
	expect(ok, true, "load")
	expect(reason, nil, "reason")
	expect(data.ControllerMode, "EnvironmentController", "controller mode")
	expect(data.ControllerAnchor:IsA("BasePart"), true, "controller anchor")
	expect(data.ThreatSpawn, nil, "threat spawn")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("Disaster map with legacy ThreatSpawn is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("ForgottenValley", "EmbodiedHunter")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("Monster map with ControllerAnchor is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "Both")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("ten Survivor spawns are rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", 10)
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("duplicate Survivor spawn names are rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", 11, true)
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("eleven unique but noncanonical Survivor spawn names are rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", 11, false, false, false, false, true)
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("missing ProtectedVolumes folder is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, "MissingFolder")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("duplicate ProtectedVolumes VolumeId is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, "DuplicateId")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("missing ProtectedVolumes VolumeId is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, "MissingId")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("unexpected ProtectedVolumes VolumeId is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, "UnexpectedId")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("missing ResourceSpawns folder is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, "MissingFolder")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("missing ResourceSpawns NodeInstanceId is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, "MissingId")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("duplicate ResourceSpawns NodeInstanceId is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, "DuplicateId")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("unexpected ResourceSpawns NodeInstanceId is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, "UnexpectedId")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("missing HazardZones folder is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, "MissingFolder")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("missing hazard region volume is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, "MissingVolume")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("missing hazard region identity is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, "MissingRegion")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("duplicate hazard region identity is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, "DuplicateRegion")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("unexpected hazard region identity is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, "UnexpectedRegion")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("missing ThreatAbilityDefinitions folder is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, nil, "MissingFolder")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("missing Threat AbilityId is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, nil, "MissingId")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("duplicate Threat AbilityId is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, nil, "DuplicateId")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("unexpected Threat AbilityId is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, nil, "UnexpectedId")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("missing ShelterZones folder is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, nil, nil, "MissingFolder")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("missing shelter zone identity is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, nil, nil, "MissingZone")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("duplicate shelter zone identity is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, nil, nil, "DuplicateZone")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("unexpected shelter zone identity is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, nil, nil, "UnexpectedZone")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("shelter zone region mismatch is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, nil, nil, "RegionMismatch")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("shelter candidate buildable mismatch is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", nil, false, false, false, false, false, nil, nil, nil, nil, "CandidateMismatch")
	expect(ok, false, "load")
	expect(reason, "InvalidMapTemplate", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("map version mismatch is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", 11, false, true)
	expect(ok, false, "load")
	expect(reason, "MapVersionMismatch", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("prototype-only map is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", 11, false, false, true)
	expect(ok, false, "load")
	expect(reason, "PrototypeMapNotLoadable", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

run("version bundle mismatch is rejected", function()
	local loader, storage, world, ok, _, reason = tryLoad("HollowForest", "EmbodiedHunter", 11, false, false, false, true)
	expect(ok, false, "load")
	expect(reason, "MapVersionBundleMismatch", "reason")
	loader:Destroy()
	storage:Destroy()
	world:Destroy()
end)

print(string.format("MapLoaderFiveMapTemplateContract self-test: %d/33 passed", passed))
