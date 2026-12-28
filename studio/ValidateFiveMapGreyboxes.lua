-- RUINED SEASON | Five-map greybox semantic validator
-- Run manually in Roblox Studio after BuildFiveMapGreyboxes.lua.
-- Checks structure and stable IDs only; it does NOT validate geometry, traversal,
-- balance, accessibility, performance, Luau runtime integration or production readiness.

local root = workspace:FindFirstChild("AfterlifeGreyboxMaps")
assert(root ~= nil and root:IsA("Folder"), "Run BuildFiveMapGreyboxes.lua first")

local expected = {
	HollowForest = {
		regions = {"HF_FOREST_EDGE","HF_DEEP_WOODLAND","HF_FACILITY_EXTERIOR","HF_FACILITY_INTERIOR","HF_UNDERGROUND_FACILITY","HF_SHELTER_CLEARINGS","HF_EXTRACTION_CORRIDOR"},
		objectives = {"HF_DISCOVER_ACCESS","HF_RESTORE_FACILITY","HF_PREPARE_EXTRACTION","HF_ACTIVATE_EXTRACTION","HF_FINAL_ESCAPE","HF_RECOVER_RESEARCH","HF_ESTABLISH_SAFE_ROUTE"},
		dependencies = {
			HF_DISCOVER_ACCESS = "", HF_RESTORE_FACILITY = "HF_DISCOVER_ACCESS",
			HF_PREPARE_EXTRACTION = "HF_RESTORE_FACILITY", HF_ACTIVATE_EXTRACTION = "HF_PREPARE_EXTRACTION",
			HF_FINAL_ESCAPE = "HF_ACTIVATE_EXTRACTION", HF_RECOVER_RESEARCH = "",
			HF_ESTABLISH_SAFE_ROUTE = "HF_DISCOVER_ACCESS",
		},
		abilities = {"HF_SCENT_TRACE","HF_POUNCE","HF_ROOT_SNARE","HF_ECHO_HOWL","HF_SHADOW_STEP"},
		openingObjectiveId = "HF_DISCOVER_ACCESS", openingObjectiveRegionId = "HF_FOREST_EDGE",
		mode = "EmbodiedHunter", spawn = "ThreatSpawn", threatId = "Warden", survivalPillar = "MonsterSurvival", threatStartId = "HF_WARDEN_START_DEN", extractionId = "HF_EXTRACTION_MARKER_01", finalObjectiveId = "HF_FINAL_ESCAPE", extractionRegionId = "HF_EXTRACTION_CORRIDOR", survivorSpawnCount = 11, spawnPrefix = "HF", protectedVolumeIds = { "HF_SPAWN_PROTECTION_VOLUME", "HF_FIRST_OBJECTIVE_PROTECTION_VOLUME" }, resourceNodeIds = {"HF_NODE_WOOD_01","HF_NODE_SCRAP_01","HF_NODE_METAL_01","HF_NODE_CLOTH_01","HF_NODE_MEDICAL_01","HF_NODE_ELECTRICAL_01","HF_NODE_RESEARCH_01"}, shelterZoneIds = {"HF_SHELTER_FOREST_EDGE","HF_SHELTER_CLEARING"}, interactionPointIds = {"INT_HF_FACILITY_ACCESS","INT_HF_FACILITY_SYSTEM","INT_HF_EXTRACTION_PREP","INT_HF_EXTRACTION_ACTIVATE","INT_HF_RESEARCH_CACHE","INT_HF_SAFE_ROUTE"},
	},
	ForgottenValley = {
		regions = {"FV_RESIDENTIAL_DISTRICT","FV_CIVIC_EMERGENCY_DISTRICT","FV_UTILITY_DISTRICT","FV_FLOOD_CORRIDOR","FV_MOUNTAIN_EVAC_ROUTE","FV_HIGH_GROUND_SHELTER_ZONES","FV_UNDERGROUND_SHELTER"},
		objectives = {"FV_RESTORE_POWER","FV_RESTORE_COMMS","FV_CLEAR_EVAC_ROUTE","FV_STAGE_EVACUATION","FV_FINAL_EVAC","FV_RESCUE_SURVIVORS","FV_RESTORE_BEACONS"},
		dependencies = {
			FV_RESTORE_POWER = "", FV_RESTORE_COMMS = "FV_RESTORE_POWER",
			FV_CLEAR_EVAC_ROUTE = "", FV_STAGE_EVACUATION = "FV_RESTORE_COMMS,FV_CLEAR_EVAC_ROUTE",
			FV_FINAL_EVAC = "FV_STAGE_EVACUATION", FV_RESCUE_SURVIVORS = "",
			FV_RESTORE_BEACONS = "FV_RESTORE_POWER",
		},
		abilities = {"FV_PRESSURE_FRONT","FV_FLASH_FLOOD","FV_GRID_BLACKOUT","FV_STRUCTURAL_SHOCK"},
		openingObjectiveId = "FV_RESTORE_POWER", openingObjectiveRegionId = "FV_UTILITY_DISTRICT",
		mode = "EnvironmentController", spawn = "ControllerAnchor", threatId = "Tempest", survivalPillar = "DisasterSurvival", controllerAnchorId = "FV_CONTROLLER_ANCHOR", extractionId = "FV_EXTRACTION_MARKER_01", finalObjectiveId = "FV_FINAL_EVAC", extractionRegionId = "FV_MOUNTAIN_EVAC_ROUTE", survivorSpawnCount = 11, spawnPrefix = "FV", protectedVolumeIds = { "FV_SPAWN_PROTECTION_VOLUME", "FV_FIRST_OBJECTIVE_PROTECTION_VOLUME" }, resourceNodeIds = {"FV_NODE_WOOD_01","FV_NODE_SCRAP_01","FV_NODE_METAL_01","FV_NODE_CLOTH_01","FV_NODE_FOOD_01","FV_NODE_MEDICAL_01","FV_NODE_ELECTRICAL_01","FV_NODE_FUEL_01"}, shelterZoneIds = {"FV_SHELTER_RESIDENTIAL","FV_SHELTER_HIGH_GROUND","FV_SHELTER_UNDERGROUND"}, interactionPointIds = {"INT_FV_POWER_PANEL","INT_FV_COMMS_CONSOLE","INT_FV_ROUTE_DEBRIS","INT_FV_EVAC_STAGING","INT_FV_RESCUE","INT_FV_BEACON"},
	},
	RookeryFairgrounds = {
		regions = {"RF_MAIN_GATE","RF_MIDWAY","RF_MIRROR_PAVILION","RF_CAROUSEL_GRANDSTAND","RF_SERVICE_YARD","RF_MAINTENANCE_TUNNEL","RF_FIRST_AID_PAVILION","RF_PERIMETER_GATE"},
		objectives = {"RF_FIND_MAINTENANCE_ACCESS","RF_RESTORE_FAIR_POWER","RF_RELEASE_PERIMETER_GATE","RF_ACTIVATE_RESCUE_SIGNAL","RF_EXTRACTION_READY","RF_RECOVER_INCIDENT_LEDGER","RF_RESTORE_PUBLIC_LIGHTS"},
		dependencies = {
			RF_FIND_MAINTENANCE_ACCESS = "", RF_RESTORE_FAIR_POWER = "RF_FIND_MAINTENANCE_ACCESS",
			RF_RELEASE_PERIMETER_GATE = "RF_RESTORE_FAIR_POWER", RF_ACTIVATE_RESCUE_SIGNAL = "RF_RELEASE_PERIMETER_GATE",
			RF_EXTRACTION_READY = "RF_ACTIVATE_RESCUE_SIGNAL", RF_RECOVER_INCIDENT_LEDGER = "",
			RF_RESTORE_PUBLIC_LIGHTS = "",
		},
		abilities = {"RF_TOLLING_BELL","RF_MIRROR_LURE","RF_RIDE_REVERSAL","RF_SHOWTIME"},
		openingObjectiveId = "RF_FIND_MAINTENANCE_ACCESS", openingObjectiveRegionId = "RF_MAINTENANCE_TUNNEL",
		mode = "EmbodiedHunter", spawn = "ThreatSpawn", threatId = "Bellman", survivalPillar = "MonsterSurvival", threatStartId = "RF_BELLMAN_START_SERVICE", extractionId = "RF_EXTRACTION_MARKER_01", finalObjectiveId = "RF_EXTRACTION_READY", extractionRegionId = "RF_MIDWAY", survivorSpawnCount = 11, spawnPrefix = "RF", protectedVolumeIds = { "RF_SPAWN_PROTECTION_VOLUME", "RF_FIRST_OBJECTIVE_PROTECTION_VOLUME" }, resourceNodeIds = {"RF_NODE_WOOD_01","RF_NODE_SCRAP_01","RF_NODE_METAL_01","RF_NODE_CLOTH_01","RF_NODE_MEDICAL_01","RF_NODE_ELECTRICAL_01","RF_NODE_LEDGER_01"}, shelterZoneIds = {"RF_SHELTER_MAIN","RF_SHELTER_SERVICE"}, interactionPointIds = {"INT_RF_MAINTENANCE_ACCESS","INT_RF_POWER_CONTROL","INT_RF_PERIMETER_RELEASE","INT_RF_RESCUE_SIGNAL","INT_RF_INCIDENT_LEDGER","INT_RF_PUBLIC_LIGHTS"},
	},
	AshglassFoundry = {
		regions = {"AF_RECEIVING_YARD","AF_FURNACE_HALL","AF_CASTING_FLOOR","AF_PUMP_COOLING_PLANT","AF_MAINTENANCE_TUNNEL","AF_CONTROL_LOFT","AF_SHIPPING_BAY","AF_BREAK_ROOM_SHELTER"},
		objectives = {"AF_LOCATE_CONTROL_STATION","AF_STABILIZE_FURNACE","AF_CLEAR_SHIPPING_ROUTE","AF_RELEASE_SHIPPING_GATE","AF_EXTRACTION_READY","AF_RESTORE_SAFETY_LIGHTS","AF_RECOVER_SHIFT_RECORDS"},
		dependencies = {
			AF_LOCATE_CONTROL_STATION = "", AF_STABILIZE_FURNACE = "AF_LOCATE_CONTROL_STATION",
			AF_CLEAR_SHIPPING_ROUTE = "AF_LOCATE_CONTROL_STATION",
			AF_RELEASE_SHIPPING_GATE = "AF_STABILIZE_FURNACE,AF_CLEAR_SHIPPING_ROUTE",
			AF_EXTRACTION_READY = "AF_RELEASE_SHIPPING_GATE", AF_RESTORE_SAFETY_LIGHTS = "",
			AF_RECOVER_SHIFT_RECORDS = "",
		},
		abilities = {"AF_GROUNDING_BLOW","AF_RIPPER_CHARGE","AF_FORGE_LOCK","AF_TEMPERED_HIDE"},
		openingObjectiveId = "AF_LOCATE_CONTROL_STATION", openingObjectiveRegionId = "AF_CONTROL_LOFT",
		mode = "EmbodiedHunter", spawn = "ThreatSpawn", threatId = "Breaker", survivalPillar = "MonsterSurvival", threatStartId = "AF_BREAKER_START_FURNACE", extractionId = "AF_EXTRACTION_MARKER_01", finalObjectiveId = "AF_EXTRACTION_READY", extractionRegionId = "AF_BREAK_ROOM_SHELTER", survivorSpawnCount = 11, spawnPrefix = "AF", protectedVolumeIds = { "AF_SPAWN_PROTECTION_VOLUME", "AF_FIRST_OBJECTIVE_PROTECTION_VOLUME" }, resourceNodeIds = {"AF_NODE_WOOD_01","AF_NODE_SCRAP_01","AF_NODE_METAL_01","AF_NODE_CLOTH_01","AF_NODE_MEDICAL_01","AF_NODE_ELECTRICAL_01","AF_NODE_FUEL_01"}, shelterZoneIds = {"AF_SHELTER_BREAKROOM","AF_SHELTER_CONTROL"}, interactionPointIds = {"INT_AF_CONTROL_STATION","INT_AF_FURNACE_STABILIZE","INT_AF_CLEAR_SHIPPING","INT_AF_SHIPPING_GATE","INT_AF_SAFETY_LIGHTS","INT_AF_SHIFT_RECORDS"},
	},
	CinderlineRidge = {
		regions = {"CR_RANGER_STATION","CR_WATER_TANK_CREEK","CR_NORTH_FIREBREAK","CR_QUARRY","CR_RIDGE_ROAD","CR_LOOKOUT","CR_CAMPGROUND_SHELTER","CR_EVAC_STAGING"},
		objectives = {"CR_RESTORE_WATER_PUMP","CR_ESTABLISH_FIREBREAK","CR_CLEAR_RIDGE_ROUTE","CR_SIGNAL_EVACUATION","CR_EXTRACTION_READY","CR_RESCUE_CAMPERS","CR_ACTIVATE_LOOKOUT_BEACON"},
		dependencies = {
			CR_RESTORE_WATER_PUMP = "", CR_ESTABLISH_FIREBREAK = "CR_RESTORE_WATER_PUMP",
			CR_CLEAR_RIDGE_ROUTE = "CR_RESTORE_WATER_PUMP",
			CR_SIGNAL_EVACUATION = "CR_ESTABLISH_FIREBREAK,CR_CLEAR_RIDGE_ROUTE",
			CR_EXTRACTION_READY = "CR_SIGNAL_EVACUATION", CR_RESCUE_CAMPERS = "",
			CR_ACTIVATE_LOOKOUT_BEACON = "",
		},
		abilities = {"CR_WIND_SHIFT","CR_SPOT_FIRE","CR_SMOKE_SURGE","CR_FALLING_TIMBER"},
		openingObjectiveId = "CR_RESTORE_WATER_PUMP", openingObjectiveRegionId = "CR_WATER_TANK_CREEK",
		mode = "EnvironmentController", spawn = "ControllerAnchor", threatId = "Wildfire", survivalPillar = "DisasterSurvival", controllerAnchorId = "CR_CONTROLLER_ANCHOR", extractionId = "CR_EXTRACTION_MARKER_01", finalObjectiveId = "CR_EXTRACTION_READY", extractionRegionId = "CR_LOOKOUT", survivorSpawnCount = 11, spawnPrefix = "CR", protectedVolumeIds = { "CR_SPAWN_PROTECTION_VOLUME", "CR_FIRST_OBJECTIVE_PROTECTION_VOLUME" }, resourceNodeIds = {"CR_NODE_WOOD_01","CR_NODE_SCRAP_01","CR_NODE_METAL_01","CR_NODE_CLOTH_01","CR_NODE_FOOD_01","CR_NODE_MEDICAL_01","CR_NODE_FUEL_01","CR_NODE_ELECTRICAL_01"}, shelterZoneIds = {"CR_SHELTER_CAMPGROUND","CR_SHELTER_RANGER"}, interactionPointIds = {"INT_CR_WATER_PUMP","INT_CR_FIREBREAK","INT_CR_RIDGE_ROUTE","INT_CR_EVAC_SIGNAL","INT_CR_RESCUE_CAMPERS","INT_CR_LOOKOUT_BEACON"},
	},
}

local errors = {}
local blockers = {}
local function fail(mapId: string, reason: string)
	table.insert(errors, mapId .. ": " .. reason)
end
local function block(mapId: string, reason: string)
	table.insert(blockers, mapId .. ": " .. reason)
end
local function childFolder(parent: Instance, name: string): Folder?
	local value = parent:FindFirstChild(name)
	if value and value:IsA("Folder") then return value end
	return nil
end
local function contains(list: {string}, value: string): boolean
	return table.find(list, value) ~= nil
end

local MIN_SEMANTIC_MARKER_SEPARATION = 10
local function regionVolumeFor(regionFolder: Folder, regionId: string): BasePart?
	local region = regionFolder:FindFirstChild(regionId)
	if region == nil then return nil end
	local volume = region:FindFirstChild("RegionVolume")
	if volume and volume:IsA("BasePart") then return volume end
	return nil
end
local function pointInsideRegion(volume: BasePart, position: Vector3): boolean
	local localPosition = volume.CFrame:PointToObjectSpace(position)
	local half = volume.Size * 0.5
	return math.abs(localPosition.X) <= half.X - 1
		and math.abs(localPosition.Y) <= half.Y - 1
		and math.abs(localPosition.Z) <= half.Z - 1
end
local function hasSolidBoundsOverlap(model: Model, regionId: string, position: Vector3): boolean
	local geometry = model:FindFirstChild("GreyboxGeometry")
	if geometry == nil then return true end
	local floorTile = geometry:FindFirstChild(regionId .. "_GreyboxFloor")
	local ground = geometry:FindFirstChild("GreyboxGround")
	if floorTile == nil or ground == nil then return true end
	local params = OverlapParams.new()
	params.IncludeInstances = {model}
	params.ExcludeInstances = {floorTile, ground}
	params.RespectCanCollide = true
	return #workspace:GetPartBoundsInBox(CFrame.new(position), Vector3.new(8, 6, 8), params) > 0
end
local function recordMarkerPosition(mapId: string, model: Model, regionFolder: Folder, positionsByRegion: {[string]: {{position: Vector3, label: string}}}, regionId: string, position: Vector3, label: string, checkGeometry: boolean)
	local volume = regionVolumeFor(regionFolder, regionId)
	if volume == nil or not pointInsideRegion(volume, position) then
		fail(mapId, "MarkerOutsideAssignedRegion:" .. label .. ":" .. regionId)
		return
	end
	if checkGeometry and hasSolidBoundsOverlap(model, regionId, position) then
		fail(mapId, "MarkerIntersectsSolidBounds:" .. label .. ":" .. regionId)
	end
	local occupied = positionsByRegion[regionId]
	if occupied == nil then occupied = {}; positionsByRegion[regionId] = occupied end
	for _, entry in ipairs(occupied) do
		local distance = (entry.position - position).Magnitude
		if distance < MIN_SEMANTIC_MARKER_SEPARATION then
			fail(mapId, ("SemanticMarkerSpacingUnder10Studs:%s:%s:%.2f"):format(label, entry.label, distance))
		end
	end
	table.insert(occupied, {position = position, label = label})
end

for mapId, spec in pairs(expected) do
	local model = root:FindFirstChild(mapId)
	if model == nil or not model:IsA("Model") then
		fail(mapId, "GreyboxModelMissing")
		continue
	end
	if spec.objectives[1] ~= spec.openingObjectiveId then
		fail(mapId, "OpeningObjectiveSpecMustMatchFirstObjective:" .. tostring(spec.openingObjectiveId))
	end
	if not contains(spec.regions, spec.openingObjectiveRegionId) then
		fail(mapId, "OpeningObjectiveRegionNotInMap:" .. tostring(spec.openingObjectiveRegionId))
	end
	if model:GetAttribute("PrototypeOnly") ~= true or model:GetAttribute("RuntimeReady") ~= false then
		fail(mapId, "PrototypeReadinessGuardMissing")
	end
	if model:GetAttribute("MapVersion") ~= "TBD" or model:GetAttribute("NumericTuningApproved") ~= false then
		fail(mapId, "PrototypeVersionOrTuningGuardMissing")
	end
	for _, versionKey in ipairs({
		"ContentRevision", "ObjectiveGraphVersion", "ItemCatalogVersion", "ResourceNodeSetVersion",
		"RecipeCatalogVersion", "ShelterRegionSetVersion", "ThreatAbilityCatalogVersion", "AccessibilityProfileVersion",
	}) do
		if model:GetAttribute(versionKey) ~= "TBD" then fail(mapId, "PrototypeVersionBundleMustRemainTBD:" .. versionKey) end
	end
	if model:GetAttribute("ControllerMode") ~= spec.mode then fail(mapId, "ControllerModeMismatch") end
	if model:GetAttribute("ThreatId") ~= spec.threatId or model:GetAttribute("SurvivalPillar") ~= spec.survivalPillar then
		fail(mapId, "ThreatOrSurvivalPillarIdentityMismatch")
	end
	local spawnMarker = model:FindFirstChild(spec.spawn)
	if spawnMarker == nil or not spawnMarker:IsA("BasePart") then
		fail(mapId, "ControllerMarkerMissing")
	elseif spec.mode == "EmbodiedHunter" then
		if spawnMarker:GetAttribute("MarkerId") ~= spec.threatStartId or spawnMarker:GetAttribute("SpawnRole") ~= "Threat"
			or spawnMarker:GetAttribute("MarkerPlacementStatus") ~= "BoundsCheckedPrototype" then
			fail(mapId, "ThreatStartIdentityMismatch")
		end
	elseif spawnMarker:GetAttribute("ControllerAnchorId") ~= spec.controllerAnchorId
		or spawnMarker:GetAttribute("ControllerMode") ~= "EnvironmentController"
		or spawnMarker:GetAttribute("MarkerPlacementStatus") ~= "BoundsCheckedPrototype" then
		fail(mapId, "ControllerAnchorIdentityMismatch")
	end

	local geometryFolder = childFolder(model, "GreyboxGeometry")
	local regionFolder = childFolder(model, "GreyboxRegions")
	local boundaryFolder = childFolder(model, "GreyboxBoundaries")
	local protectedVolumes = childFolder(model, "ProtectedVolumes")
	local hazardFolder = childFolder(model, "HazardZones")
	local objectiveFolder = childFolder(model, "ObjectiveDefinitions")
	local objectivePoints = childFolder(model, "ObjectivePoints")
	local extractionPoints = childFolder(model, "ExtractionPoints")
	local survivorSpawns = childFolder(model, "SurvivorSpawns")
	local resourceSpawns = childFolder(model, "ResourceSpawns")
	local shelterZones = childFolder(model, "ShelterZones")
	local abilityFolder = childFolder(model, "ThreatAbilityDefinitions")
	if not geometryFolder or not regionFolder or not boundaryFolder or not protectedVolumes or not hazardFolder or not objectiveFolder or not objectivePoints
		or not extractionPoints or not survivorSpawns or not resourceSpawns or not shelterZones or not abilityFolder then
		fail(mapId, "RequiredSemanticFolderMissing")
		continue
	end
	local expectedProtectedIds = {}
	for _, volumeId in ipairs(spec.protectedVolumeIds) do expectedProtectedIds[volumeId] = true end
	local seenProtectedIds = {}
	for _, volume in ipairs(protectedVolumes:GetChildren()) do
		local volumeId = volume:GetAttribute("VolumeId")
		local regionId = volume:GetAttribute("RegionId")
		if not volume:IsA("BasePart") or volume.Name ~= volumeId or not expectedProtectedIds[volumeId]
			or seenProtectedIds[volumeId] or volume:GetAttribute("PrototypeOnly") ~= true
			or volume:GetAttribute("GameplayProtectionImplemented") ~= false
			or typeof(regionId) ~= "string" or not contains(spec.regions, regionId)
			or volume.CanCollide ~= false or volume.CanTouch ~= false or volume.CanQuery ~= false then
			fail(mapId, "InvalidOrNoncanonicalProtectedVolume:" .. volume.Name)
		end
		if typeof(volumeId) == "string" then seenProtectedIds[volumeId] = true end
	end
	if #protectedVolumes:GetChildren() ~= #spec.protectedVolumeIds then fail(mapId, "ProtectedVolumeCountMismatch") end
	for volumeId in pairs(expectedProtectedIds) do
		if not seenProtectedIds[volumeId] then fail(mapId, "CanonicalProtectedVolumeMissing:" .. volumeId) end
	end

	local markerPositionsByRegion: {[string]: {{position: Vector3, label: string}}} = {}

	for _, regionId in ipairs(spec.regions) do
		local region = regionFolder:FindFirstChild(regionId)
		local floor = geometryFolder:FindFirstChild(regionId .. "_GreyboxFloor")
		local landmarkBase = geometryFolder:FindFirstChild(regionId .. "_LandmarkBase")
		local hazard = hazardFolder:FindFirstChild(regionId)
		local volume = hazard and hazard:FindFirstChild("RegionVolume", true)
		local regionVolume = region and region:FindFirstChild("RegionVolume")
		if region == nil or floor == nil or not floor:IsA("BasePart") or landmarkBase == nil or not landmarkBase:IsA("BasePart")
			or regionVolume == nil or not regionVolume:IsA("BasePart")
			or (landmarkBase and (landmarkBase:GetAttribute("RegionId") ~= regionId or typeof(landmarkBase:GetAttribute("LandmarkKind")) ~= "string"))
			or hazard == nil or volume == nil or not volume:IsA("BasePart") then
			fail(mapId, "RegionLandmarkOrHazardVolumeMissing:" .. regionId)
		end
	end
	if spawnMarker and spawnMarker:IsA("BasePart") then
		recordMarkerPosition(mapId, model, regionFolder, markerPositionsByRegion, spec.regions[2], spawnMarker.Position, "ControllerStart:" .. spec.spawn, true)
	end
	local adjacency = {}
	for _, regionId in ipairs(spec.regions) do adjacency[regionId] = {} end
	local geometry = childFolder(model, "GreyboxGeometry")
	if geometry then
		for _, route in ipairs(geometry:GetChildren()) do
			local fromId = route:GetAttribute("FromRegionId")
			local toId = route:GetAttribute("ToRegionId")
			if typeof(fromId) == "string" and typeof(toId) == "string" then
				if adjacency[fromId] == nil or adjacency[toId] == nil then
					fail(mapId, "RouteReferencesUnknownRegion")
				else
					adjacency[fromId][toId] = true
					adjacency[toId][fromId] = true
				end
			end
		end
	end
	local reached = {}
	local queue = {spec.regions[1]}
	local cursor = 1
	while cursor <= #queue do
		local current = queue[cursor]
		cursor += 1
		if not reached[current] then
			reached[current] = true
			for neighbor in pairs(adjacency[current] or {}) do
				if not reached[neighbor] then table.insert(queue, neighbor) end
			end
		end
	end
	for _, regionId in ipairs(spec.regions) do
		if not reached[regionId] then fail(mapId, "DisconnectedPrototypeRouteGraph:" .. regionId) end
	end
	if #boundaryFolder:GetChildren() ~= 4 then fail(mapId, "MapBoundarySetIncomplete") end
	local protectionKinds = {}
	for _, volume in ipairs(openingProtection:GetChildren()) do
		local kind = volume:GetAttribute("ProtectionKind")
		local regionId = volume:GetAttribute("RegionId")
		if typeof(kind) ~= "string" or typeof(regionId) ~= "string" or not contains(spec.regions, regionId) then
			fail(mapId, "InvalidOpeningProtectionVolume")
		else
			protectionKinds[kind] = true
		end
		if volume:GetAttribute("GameplayProtectionImplemented") ~= false then
			fail(mapId, "PrototypeProtectionMustNotClaimRuntimeEnforcement")
		end
	end
	if not protectionKinds.SurvivorOpeningPocket or not protectionKinds.FirstObjectiveInteraction then
		fail(mapId, "OpeningProtectionReviewVolumesMissing")
	end
	local survivorSpawnChildren = survivorSpawns:GetChildren()
	if #survivorSpawnChildren ~= spec.survivorSpawnCount then
		fail(mapId, "SurvivorSpawnCountMismatch:" .. tostring(#survivorSpawnChildren))
	end
	local expectedSpawnNames = {}
	for index = 1, spec.survivorSpawnCount do
		expectedSpawnNames[string.format("%s_SURVIVOR_SPAWN_%02d", spec.spawnPrefix, index)] = true
	end
	local seenSpawnNames = {}
	for _, spawn in ipairs(survivorSpawnChildren) do
		if not spawn:IsA("BasePart") or spawn:GetAttribute("SpawnRole") ~= "Survivor"
			or spawn:GetAttribute("PrototypeOnly") ~= true
			or spawn:GetAttribute("MarkerPlacementStatus") ~= "BoundsCheckedPrototype"
			or spawn:GetAttribute("FacingObjectiveId") ~= spec.openingObjectiveId
			or spawn:GetAttribute("FacingRegionId") ~= spec.openingObjectiveRegionId
			or spawn:GetAttribute("SpawnFacingStatus") ~= "PrototypeFacing" then
			fail(mapId, "InvalidSurvivorSpawnMarker:" .. spawn.Name)
		end
		if seenSpawnNames[spawn.Name] then fail(mapId, "DuplicateSurvivorSpawnMarker:" .. spawn.Name) end
		if not expectedSpawnNames[spawn.Name] then fail(mapId, "NonCanonicalSurvivorSpawnMarker:" .. spawn.Name) end
		seenSpawnNames[spawn.Name] = true
		if spawn:IsA("BasePart") then
			local objectiveVolume = regionVolumeFor(regionFolder, spec.openingObjectiveRegionId)
			local target = objectiveVolume and Vector3.new(objectiveVolume.Position.X, spawn.Position.Y, objectiveVolume.Position.Z)
			local facing = target and (target - spawn.Position)
			if facing == nil or facing.Magnitude < 1 or spawn.CFrame.LookVector:Dot(facing.Unit) < 0.98 then
				fail(mapId, "SurvivorSpawnOpeningObjectiveFacingMismatch:" .. spawn.Name)
			end
			recordMarkerPosition(mapId, model, regionFolder, markerPositionsByRegion, spec.regions[1], spawn.Position, "SurvivorSpawn:" .. spawn.Name, true)
		end
	end
	for expectedName in pairs(expectedSpawnNames) do
		if not seenSpawnNames[expectedName] then fail(mapId, "CanonicalSurvivorSpawnMarkerMissing:" .. expectedName) end
	end

	local expectedInteractionIds = {}
	for _, interactionId in ipairs(spec.interactionPointIds) do expectedInteractionIds[interactionId] = true end
	local seenInteractionIds = {}
	for _, point in ipairs(objectivePoints:GetChildren()) do
		local markerId = point:GetAttribute("MarkerId")
		local interactionId = point:GetAttribute("InteractionId")
		local objectiveId = point:GetAttribute("ObjectiveId")
		local regionId = point:GetAttribute("RegionId")
		local prompt = point:FindFirstChildWhichIsA("ProximityPrompt", true)
		local allowedPhases = point:GetAttribute("AllowedPhases")
		if not point:IsA("BasePart") or point.Name ~= markerId or markerId ~= interactionId
			or not expectedInteractionIds[markerId] or seenInteractionIds[markerId]
			or not contains(spec.objectives, objectiveId) or not contains(spec.regions, regionId)
			or point:GetAttribute("PrototypeOnly") ~= true
			or point:GetAttribute("MarkerPlacementStatus") ~= "BoundsCheckedPrototype"
			or point:GetAttribute("AllowedRoles") ~= "Survivor"
			or (allowedPhases ~= "Active,Escalation" and allowedPhases ~= "FinalObjective")
			or (point:GetAttribute("ActionType") ~= "Interact" and point:GetAttribute("ActionType") ~= "Repair" and point:GetAttribute("ActionType") ~= "Deliver")
			or prompt == nil or prompt.Enabled then
			fail(mapId, "InvalidOrNoncanonicalObjectiveInteractionPoint:" .. point.Name)
		end
		if point:GetAttribute("ProgressAmount") ~= nil or point:GetAttribute("MaxInteractionDistance") ~= nil
			or point:GetAttribute("InteractionCooldownSeconds") ~= nil then
			fail(mapId, "PrototypeInteractionMustNotClaimUnapprovedNumericValues:" .. point.Name)
		end
		if typeof(markerId) == "string" then seenInteractionIds[markerId] = true end
		if point:IsA("BasePart") and typeof(regionId) == "string" then
			recordMarkerPosition(mapId, model, regionFolder, markerPositionsByRegion, regionId, point.Position, "Objective:" .. point.Name, true)
		end
	end
	if #objectivePoints:GetChildren() ~= #spec.interactionPointIds then fail(mapId, "ObjectiveInteractionPointCountMismatch") end
	for interactionId in pairs(expectedInteractionIds) do
		if not seenInteractionIds[interactionId] then fail(mapId, "CanonicalObjectiveInteractionPointMissing:" .. interactionId) end
	end

	local expectedResourceIds = {}
	for _, nodeId in ipairs(spec.resourceNodeIds) do expectedResourceIds[nodeId] = true end
	local seenResourceIds = {}
	for _, resource in ipairs(resourceSpawns:GetChildren()) do
		local nodeId = resource:GetAttribute("ManifestNodeId")
		local regionId = resource:GetAttribute("RegionId")
		if not resource:IsA("BasePart") or resource.Name ~= nodeId or not expectedResourceIds[nodeId]
			or seenResourceIds[nodeId] or resource:GetAttribute("PrototypeOnly") ~= true
			or resource:GetAttribute("MarkerPlacementStatus") ~= "BoundsCheckedPrototype"
			or typeof(resource:GetAttribute("ItemId")) ~= "string"
			or typeof(regionId) ~= "string" or not contains(spec.regions, regionId) then
			fail(mapId, "InvalidOrNoncanonicalResourceNodeMarker:" .. resource.Name)
		end
		if resource:GetAttribute("NodeInstanceId") ~= nodeId
			or resource:GetAttribute("NodeIdentityStatus") ~= "CanonicalDesignIdentityOnly"
			or resource:GetAttribute("ResourceId") ~= nil or resource:GetAttribute("Quantity") ~= nil then
			fail(mapId, "PrototypeResourceMustRemainIdentityOnly:" .. resource.Name)
		end
		if typeof(nodeId) == "string" then seenResourceIds[nodeId] = true end
		if resource:IsA("BasePart") and typeof(regionId) == "string" then
			recordMarkerPosition(mapId, model, regionFolder, markerPositionsByRegion, regionId, resource.Position, "Resource:" .. resource.Name, true)
		end
	end
	if #resourceSpawns:GetChildren() ~= #spec.resourceNodeIds then fail(mapId, "ResourceNodeMarkerCountMismatch") end
	for nodeId in pairs(expectedResourceIds) do
		if not seenResourceIds[nodeId] then fail(mapId, "CanonicalResourceNodeMarkerMissing:" .. nodeId) end
	end

	local expectedShelterIds = {}
	for _, zoneId in ipairs(spec.shelterZoneIds) do expectedShelterIds[zoneId] = true end
	local seenShelterIds = {}
	for _, shelter in ipairs(shelterZones:GetChildren()) do
		local zoneId = shelter:GetAttribute("ZoneId")
		local regionId = shelter:GetAttribute("RegionId")
		if not shelter:IsA("BasePart") or shelter.Name ~= zoneId or not expectedShelterIds[zoneId]
			or seenShelterIds[zoneId] or shelter:GetAttribute("PrototypeOnly") ~= true
			or shelter:GetAttribute("MarkerPlacementStatus") ~= "BoundsCheckedPrototype"
			or typeof(regionId) ~= "string" or not contains(spec.regions, regionId)
			or typeof(shelter:GetAttribute("CandidateAllowedBuildables")) ~= "string"
			or shelter:GetAttribute("AllowedBuildables") ~= nil
			or shelter:GetAttribute("FootprintBoundsStatus") ~= "TBD_MAP_ASSET"
			or shelter:GetAttribute("StructureLimitStatus") ~= "TBD_POSITIVE_INTEGER"
			or shelter:GetAttribute("PlacementValidationImplemented") ~= false then
			fail(mapId, "InvalidOrNoncanonicalShelterZoneMarker:" .. shelter.Name)
		end
		if typeof(zoneId) == "string" then seenShelterIds[zoneId] = true end
		if shelter:IsA("BasePart") and typeof(regionId) == "string" then
			recordMarkerPosition(mapId, model, regionFolder, markerPositionsByRegion, regionId, shelter.Position, "Shelter:" .. shelter.Name, true)
		end
	end
	if #shelterZones:GetChildren() ~= #spec.shelterZoneIds then fail(mapId, "ShelterZoneMarkerCountMismatch") end
	for zoneId in pairs(expectedShelterIds) do
		if not seenShelterIds[zoneId] then fail(mapId, "CanonicalShelterZoneMarkerMissing:" .. zoneId) end
	end

	local definitionsById = {}
	local finalCount = 0
	for _, definition in ipairs(objectiveFolder:GetChildren()) do
		local id = definition:GetAttribute("ObjectiveId")
		if typeof(id) ~= "string" or definitionsById[id] then
			fail(mapId, "InvalidOrDuplicateObjectiveDefinition")
		else
			definitionsById[id] = definition
		end
		if definition:GetAttribute("IsFinalEscape") == true then finalCount += 1 end
		if definition:GetAttribute("RequiredPlayers") ~= 1 then fail(mapId, "ObjectiveNotSoloCompletable:" .. tostring(id)) end
		if definition:GetAttribute("RequiredProgress") == nil then block(mapId, "UnapprovedRequiredProgress:" .. tostring(id)) end
	end
	for _, objectiveId in ipairs(spec.objectives) do
		local definition = definitionsById[objectiveId]
		if definition == nil then
			fail(mapId, "ObjectiveDefinitionMissing:" .. objectiveId)
		else
			local actualDependencies = definition:GetAttribute("Dependencies") or ""
			if actualDependencies ~= spec.dependencies[objectiveId] then
				fail(mapId, "ObjectiveDependencyMismatch:" .. objectiveId)
			end
		end
	end
	if finalCount ~= 1 then fail(mapId, "ExpectedExactlyOneFinalEscapeDefinition") end

	local markerByObjective = {}
	for _, point in ipairs(objectivePoints:GetChildren()) do
		local id = point:GetAttribute("ObjectiveId")
		if typeof(id) ~= "string" or markerByObjective[id] then
			fail(mapId, "InvalidOrDuplicateObjectiveMarker")
		else
			markerByObjective[id] = point
		end
		local regionId = point:GetAttribute("ObjectiveRegionId")
		if typeof(regionId) ~= "string" or not contains(spec.regions, regionId) then fail(mapId, "ObjectiveRegionUnassigned:" .. tostring(id)) end
		if typeof(id) == "string" and definitionsById[id] == nil then fail(mapId, "MarkerReferencesUnknownObjective:" .. id) end
		if point:FindFirstChildOfClass("ProximityPrompt") == nil then fail(mapId, "ObjectivePromptMissing:" .. tostring(id)) end
	end
	for objectiveId, definition in pairs(definitionsById) do
		local isFinal = definition:GetAttribute("IsFinalEscape") == true
		if isFinal then
			if markerByObjective[objectiveId] ~= nil then fail(mapId, "FinalEscapeUsesGenericObjectiveMarker") end
		else
			if markerByObjective[objectiveId] == nil then fail(mapId, "ObjectiveMarkerMissing:" .. objectiveId) end
		end
		local dependencies = definition:GetAttribute("Dependencies")
		if typeof(dependencies) == "string" and dependencies ~= "" then
			for dependencyId in string.gmatch(dependencies, "[^,]+") do
				local normalized = string.gsub(dependencyId, "^%s*(.-)%s*$", "%1")
				if definitionsById[normalized] == nil then fail(mapId, "UnknownObjectiveDependency:" .. normalized) end
			end
		end
	end
	local visiting, visited = {}, {}
	local function visitObjective(objectiveId: string): boolean
		if visiting[objectiveId] then return false end
		if visited[objectiveId] then return true end
		local definition = definitionsById[objectiveId]
		if definition == nil then return false end
		visiting[objectiveId] = true
		local dependencies = definition:GetAttribute("Dependencies")
		if typeof(dependencies) == "string" and dependencies ~= "" then
			for dependencyId in string.gmatch(dependencies, "[^,]+") do
				local normalized = string.gsub(dependencyId, "^%s*(.-)%s*$", "%1")
				if not visitObjective(normalized) then return false end
			end
		end
		visiting[objectiveId] = nil
		visited[objectiveId] = true
		return true
	end
	for objectiveId in pairs(definitionsById) do
		if not visitObjective(objectiveId) then fail(mapId, "ObjectiveGraphCycleOrInvalidEdge") break end
	end
	local extractionCount = 0
	for _, point in ipairs(extractionPoints:GetChildren()) do
		if point:IsA("BasePart") then
			extractionCount += 1
			if point.Name ~= spec.extractionId or point:GetAttribute("ExtractionId") ~= spec.extractionId
				or point:GetAttribute("ObjectiveId") ~= spec.finalObjectiveId
				or point:GetAttribute("RegionId") ~= spec.extractionRegionId
				or point:GetAttribute("PrototypeOnly") ~= true
				or point:GetAttribute("MarkerPlacementStatus") ~= "BoundsCheckedPrototype"
			then
				fail(mapId, "ExtractionIdentityOrFinalObjectiveRegionMismatch")
			end
			if typeof(point:GetAttribute("RegionId")) == "string" then
				recordMarkerPosition(mapId, model, regionFolder, markerPositionsByRegion, point:GetAttribute("RegionId"), point.Position, "Extraction:" .. point.Name, true)
			end
		end
	end
	if extractionCount ~= 1 then fail(mapId, "ExpectedOneExtractionMarker") end

	local abilityIds = {}
	for _, ability in ipairs(abilityFolder:GetChildren()) do
		abilityIds[ability:GetAttribute("AbilityId")] = true
		if ability:GetAttribute("CooldownSeconds") == nil
			or ability:GetAttribute("WarningSeconds") == nil
			or ability:GetAttribute("ActiveSeconds") == nil
			or ability:GetAttribute("EffectDefinitionId") == nil
			or ability:GetAttribute("AllowedRegionIds") == nil then
			block(mapId, "AbilityNeedsApprovedDefinition:" .. tostring(ability:GetAttribute("AbilityId")))
		end
	end
	for _, abilityId in ipairs(spec.abilities) do
		if not abilityIds[abilityId] then fail(mapId, "AbilityDefinitionMissing:" .. abilityId) end
	end
	block(mapId, "GeometryAndTraversalNeedHumanStudioReview")
	block(mapId, "ProductionModelsTexturesAndAudioNotImportedOrVerified")
	block(mapId, "ObjectiveResourceShelterAndHazardRuntimeBindingsNotApproved")
	block(mapId, "ThreatAndEnvironmentControllerEffectsNotRuntimeVerified")
	block(mapId, "SoloOneVsOneCriticalPathNotExecuted")
	block(mapId, "ElevenSurvivorFullRosterSpawnAndTraversalNotExecuted")
	block(mapId, "StudioAndHumanMultiplayerEvidenceMissing")
	block(mapId, "MapVersionBundleAndRuntimeApprovalOutstanding")
end

local modelCount = 0
for _, child in ipairs(root:GetChildren()) do
	if child:IsA("Model") then modelCount += 1 end
end
if modelCount ~= 5 then table.insert(errors, "Expected exactly five V1 greybox models; found " .. modelCount) end

print(("Greybox semantic validation: %d errors, %d explicit production blockers"):format(#errors, #blockers))
for _, value in ipairs(errors) do warn("[GREYBOX ERROR] " .. value) end
for _, value in ipairs(blockers) do print("[NOT READY] " .. value) end
assert(#errors == 0, "Greybox semantic validation failed; see errors above")
print("PASS: stable IDs, folder contract, controller mode and marker references are structurally present.")
print("NOT PASS: this is not geometry, traversal, gameplay, performance or production-readiness certification.")
