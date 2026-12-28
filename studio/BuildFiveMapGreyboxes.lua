-- RUINED SEASON | Five-map greybox authoring generator
-- Run manually from Roblox Studio's Command Bar.
-- Output is PROTOTYPE geometry only: not a production map, not runtime-ready,
-- and not a source of approved dimensions, coordinates, balance or gameplay tuning.
-- Re-running replaces only Workspace.AfterlifeGreyboxMaps.

local RunService = game:GetService("RunService")
assert(RunService:IsStudio(), "GreyboxGeneratorStudioOnly")

local ROOT_NAME = "AfterlifeGreyboxMaps"
local REVISION = "Greybox-0.1"
local BLOCKOUT_COLOR = Color3.fromRGB(126, 126, 126)
local DARK_COLOR = Color3.fromRGB(82, 82, 82)
local LIGHT_COLOR = Color3.fromRGB(165, 165, 165)

local function makeFolder(parent: Instance, name: string): Folder
	local value = Instance.new("Folder")
	value.Name = name
	value.Parent = parent
	return value
end

local function makePart(parent: Instance, name: string, size: Vector3, cf: CFrame, material: Enum.Material?, color: Color3?): Part
	local value = Instance.new("Part")
	value.Name = name
	value.Anchored = true
	value.Size = size
	value.CFrame = cf
	value.Material = material or Enum.Material.Concrete
	value.Color = color or BLOCKOUT_COLOR
	value.TopSurface = Enum.SurfaceType.Smooth
	value.BottomSurface = Enum.SurfaceType.Smooth
	value.CanTouch = false
	value.CanQuery = true
	value.Parent = parent
	return value
end

local function setAttributes(instance: Instance, values: {[string]: any})
	for key, value in pairs(values) do
		instance:SetAttribute(key, value)
	end
end

local function addLabel(parent: BasePart, text: string)
	local gui = Instance.new("BillboardGui")
	gui.Name = "PrototypeLandmarkLabel"
	gui.Size = UDim2.fromOffset(220, 42)
	gui.StudsOffset = Vector3.new(0, math.max(8, parent.Size.Y + 3), 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 500
	gui.Parent = parent
	local label = Instance.new("TextLabel")
	label.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	label.BackgroundTransparency = 0.2
	label.BorderSizePixel = 0
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Parent = gui
end

local function marker(parent: Instance, name: string, position: Vector3, attributes: {[string]: any}?): Part
	local value = makePart(parent, name, Vector3.new(5, 1, 5), CFrame.new(position), Enum.Material.Neon, LIGHT_COLOR)
	value.Transparency = 0.2
	value.CanCollide = false
	value.CanTouch = false
	value.CanQuery = false
	if attributes then setAttributes(value, attributes) end
	return value
end

local function landmark(parent: Instance, kind: string, center: Vector3)
	local base = makePart(parent, kind .. "_LandmarkBase", Vector3.new(34, 2, 26), CFrame.new(center + Vector3.new(0, 1, 0)), Enum.Material.Concrete, DARK_COLOR)
	addLabel(base, kind:gsub("_", " "))
	if kind == "ForestGrove" then
		for index = 1, 7 do
			local dx = ((index - 1) % 3 - 1) * 15
			local dz = (math.floor((index - 1) / 3) - 1) * 15
			makePart(parent, "GreyboxTreeTrunk_" .. index, Vector3.new(4, 22 + (index % 3) * 3, 4), CFrame.new(center + Vector3.new(dx, 13, dz)), Enum.Material.Wood, DARK_COLOR)
			local canopy = makePart(parent, "GreyboxCanopy_" .. index, Vector3.new(16, 12, 16), CFrame.new(center + Vector3.new(dx, 29, dz)), Enum.Material.Grass, BLOCKOUT_COLOR)
			canopy.Shape = Enum.PartType.Ball
		end
	elseif kind == "ResearchFacility" then
		makePart(parent, "FacilityMainBlock", Vector3.new(42, 22, 34), CFrame.new(center + Vector3.new(0, 12, 0)), Enum.Material.Concrete, LIGHT_COLOR)
		makePart(parent, "FacilityRoof", Vector3.new(46, 3, 38), CFrame.new(center + Vector3.new(0, 24, 0)), Enum.Material.Metal, DARK_COLOR)
		makePart(parent, "AntennaMast", Vector3.new(2, 28, 2), CFrame.new(center + Vector3.new(14, 38, -10)), Enum.Material.Metal, DARK_COLOR)
	elseif kind == "TownBlock" then
		for index = 1, 3 do
			makePart(parent, "Building_" .. index, Vector3.new(18, 14 + index * 3, 18), CFrame.new(center + Vector3.new((index - 2) * 23, 8 + index * 1.5, -8)), Enum.Material.Concrete, index == 2 and LIGHT_COLOR or BLOCKOUT_COLOR)
		end
	elseif kind == "CivicHall" then
		makePart(parent, "CivicHall", Vector3.new(42, 24, 32), CFrame.new(center + Vector3.new(0, 13, 0)), Enum.Material.Brick, LIGHT_COLOR)
		makePart(parent, "CivicHallRoof", Vector3.new(46, 3, 36), CFrame.new(center + Vector3.new(0, 26, 0)), Enum.Material.Slate, DARK_COLOR)
	elseif kind == "UtilityPlant" then
		makePart(parent, "GeneratorHall", Vector3.new(38, 16, 28), CFrame.new(center + Vector3.new(0, 9, 0)), Enum.Material.Metal, DARK_COLOR)
		for index = 1, 3 do
			makePart(parent, "UtilityStack_" .. index, Vector3.new(5, 28, 5), CFrame.new(center + Vector3.new((index - 2) * 13, 22, -12)), Enum.Material.Metal, LIGHT_COLOR)
		end
	elseif kind == "FairgroundMidway" then
		for index = 1, 5 do
			local stall = makePart(parent, "MidwayStall_" .. index, Vector3.new(14, 9, 10), CFrame.new(center + Vector3.new((index - 3) * 18, 5, 0)), Enum.Material.WoodPlanks, BLOCKOUT_COLOR)
			makePart(parent, "StallCanopy_" .. index, Vector3.new(16, 2, 12), stall.CFrame * CFrame.new(0, 6, 0), Enum.Material.Fabric, LIGHT_COLOR)
		end
	elseif kind == "MirrorPavilion" then
		makePart(parent, "PavilionFloor", Vector3.new(38, 2, 38), CFrame.new(center + Vector3.new(0, 1, 0)), Enum.Material.Concrete, DARK_COLOR)
		for index = 1, 4 do
			local angle = math.rad((index - 1) * 90)
			local x, z = math.cos(angle) * 16, math.sin(angle) * 16
			local panel = makePart(parent, "MirrorPanel_" .. index, Vector3.new(2, 16, 18), CFrame.new(center + Vector3.new(x, 9, z)) * CFrame.Angles(0, -angle, 0), Enum.Material.Glass, LIGHT_COLOR)
			panel.Transparency = 0.35
		end
	elseif kind == "Carousel" then
		local platform = makePart(parent, "CarouselPlatform", Vector3.new(34, 3, 34), CFrame.new(center + Vector3.new(0, 2, 0)), Enum.Material.Metal, DARK_COLOR)
		platform.Shape = Enum.PartType.Cylinder
		local pole = makePart(parent, "CarouselCenter", Vector3.new(4, 22, 4), CFrame.new(center + Vector3.new(0, 13, 0)), Enum.Material.Metal, LIGHT_COLOR)
		for index = 1, 6 do
			local angle = math.rad((index - 1) * 60)
			makePart(parent, "CarouselSupport_" .. index, Vector3.new(3, 13, 3), CFrame.new(center + Vector3.new(math.cos(angle) * 12, 9, math.sin(angle) * 12)), Enum.Material.Metal, BLOCKOUT_COLOR)
		end
	elseif kind == "Grandstand" then
		for index = 1, 5 do
			makePart(parent, "StandTier_" .. index, Vector3.new(38, 2, 8), CFrame.new(center + Vector3.new(0, index * 2, (index - 3) * 7)), Enum.Material.WoodPlanks, BLOCKOUT_COLOR)
		end
	elseif kind == "FoundryFurnace" then
		makePart(parent, "FurnaceBody", Vector3.new(34, 30, 30), CFrame.new(center + Vector3.new(0, 16, 0)), Enum.Material.Metal, DARK_COLOR)
		makePart(parent, "FurnaceMouth", Vector3.new(14, 12, 2), CFrame.new(center + Vector3.new(0, 12, -16)), Enum.Material.Neon, LIGHT_COLOR)
		for index = 1, 4 do
			makePart(parent, "FurnacePipe_" .. index, Vector3.new(4, 26, 4), CFrame.new(center + Vector3.new((index - 2.5) * 11, 30, 14)), Enum.Material.Metal, BLOCKOUT_COLOR)
		end
	elseif kind == "CastingFloor" then
		for index = 1, 4 do
			makePart(parent, "CastingMachine_" .. index, Vector3.new(12, 15, 12), CFrame.new(center + Vector3.new((index - 2.5) * 17, 8, 0)), Enum.Material.Metal, DARK_COLOR)
		end
	elseif kind == "PumpPlant" then
		makePart(parent, "PumpHouse", Vector3.new(32, 13, 24), CFrame.new(center + Vector3.new(0, 7, 0)), Enum.Material.Metal, LIGHT_COLOR)
		for index = 1, 3 do
			makePart(parent, "PumpTank_" .. index, Vector3.new(9, 18, 9), CFrame.new(center + Vector3.new((index - 2) * 13, 10, 18)), Enum.Material.Metal, DARK_COLOR)
		end
	elseif kind == "RangerStation" then
		makePart(parent, "RangerBuilding", Vector3.new(34, 15, 26), CFrame.new(center + Vector3.new(0, 8, 0)), Enum.Material.WoodPlanks, BLOCKOUT_COLOR)
		makePart(parent, "StationRoof", Vector3.new(40, 3, 32), CFrame.new(center + Vector3.new(0, 17, 0)), Enum.Material.Slate, DARK_COLOR)
	elseif kind == "WaterTank" then
		makePart(parent, "TankLegs", Vector3.new(5, 24, 5), CFrame.new(center + Vector3.new(-8, 13, -8)), Enum.Material.Metal, DARK_COLOR)
		makePart(parent, "TankLegs2", Vector3.new(5, 24, 5), CFrame.new(center + Vector3.new(8, 13, -8)), Enum.Material.Metal, DARK_COLOR)
		makePart(parent, "WaterTank", Vector3.new(28, 14, 28), CFrame.new(center + Vector3.new(0, 28, -8)), Enum.Material.Metal, LIGHT_COLOR)
	elseif kind == "Quarry" then
		for index = 1, 7 do
			local rock = makePart(parent, "QuarryRock_" .. index, Vector3.new(12 + index, 8 + (index % 3) * 4, 10 + index), CFrame.new(center + Vector3.new((index - 4) * 10, 5, (index % 2) * 15)), Enum.Material.Rock, DARK_COLOR)
			rock.Shape = Enum.PartType.Ball
		end
	elseif kind == "Lookout" then
		makePart(parent, "LookoutTower", Vector3.new(8, 34, 8), CFrame.new(center + Vector3.new(0, 18, 0)), Enum.Material.Wood, DARK_COLOR)
		makePart(parent, "LookoutDeck", Vector3.new(24, 3, 24), CFrame.new(center + Vector3.new(0, 32, 0)), Enum.Material.WoodPlanks, LIGHT_COLOR)
	elseif kind == "FacilityInterior" then
		makePart(parent, "FacilityInteriorFloor", Vector3.new(38, 2, 30), CFrame.new(center + Vector3.new(0, 1, 0)), Enum.Material.Concrete, LIGHT_COLOR)
		for index = 1, 4 do
			makePart(parent, "ResearchConsole_" .. index, Vector3.new(7, 8, 4), CFrame.new(center + Vector3.new((index - 2.5) * 10, 5, -8)), Enum.Material.Metal, DARK_COLOR)
		end
		makePart(parent, "FacilityInteriorWall", Vector3.new(38, 14, 3), CFrame.new(center + Vector3.new(0, 8, 14)), Enum.Material.Concrete, DARK_COLOR)
	elseif kind == "UndergroundFacility" then
		makePart(parent, "UndergroundAccessHatch", Vector3.new(18, 2, 18), CFrame.new(center + Vector3.new(0, 2, 0)), Enum.Material.Metal, DARK_COLOR)
		makePart(parent, "UndergroundAccessRamp", Vector3.new(12, 2, 34), CFrame.new(center + Vector3.new(0, -4, -22)) * CFrame.Angles(math.rad(18), 0, 0), Enum.Material.Concrete, LIGHT_COLOR)
		makePart(parent, "UndergroundLabBlock", Vector3.new(30, 12, 26), CFrame.new(center + Vector3.new(0, -12, -42)), Enum.Material.Metal, BLOCKOUT_COLOR)
	elseif kind == "ShelterClearing" then
		makePart(parent, "ClearingShelterFloor", Vector3.new(24, 2, 20), CFrame.new(center + Vector3.new(0, 1, 0)), Enum.Material.WoodPlanks, DARK_COLOR)
		for index = 1, 4 do
			makePart(parent, "ClearingShelterPost_" .. index, Vector3.new(2, 12, 2), CFrame.new(center + Vector3.new(index % 2 == 0 and 10 or -10, 7, index <= 2 and -8 or 8)), Enum.Material.Wood, BLOCKOUT_COLOR)
		end
		makePart(parent, "ClearingShelterRoof", Vector3.new(28, 2, 24), CFrame.new(center + Vector3.new(0, 14, 0)), Enum.Material.WoodPlanks, DARK_COLOR)
	elseif kind == "ExtractionCorridor" then
		makePart(parent, "ExtractionApproach", Vector3.new(20, 2, 46), CFrame.new(center + Vector3.new(0, 1, 0)), Enum.Material.Concrete, LIGHT_COLOR)
		makePart(parent, "ExtractionWallLeft", Vector3.new(3, 12, 46), CFrame.new(center + Vector3.new(-12, 6, 0)), Enum.Material.Concrete, DARK_COLOR)
		makePart(parent, "ExtractionWallRight", Vector3.new(3, 12, 46), CFrame.new(center + Vector3.new(12, 6, 0)), Enum.Material.Concrete, DARK_COLOR)
	elseif kind == "FloodChannel" then
		makePart(parent, "FloodChannelBed", Vector3.new(64, 2, 30), CFrame.new(center + Vector3.new(0, 1, 0)), Enum.Material.Concrete, DARK_COLOR)
		makePart(parent, "FloodWallLeft", Vector3.new(64, 10, 3), CFrame.new(center + Vector3.new(0, 5, -17)), Enum.Material.Concrete, LIGHT_COLOR)
		makePart(parent, "FloodWallRight", Vector3.new(64, 10, 3), CFrame.new(center + Vector3.new(0, 5, 17)), Enum.Material.Concrete, LIGHT_COLOR)
	elseif kind == "MountainRoad" or kind == "RidgeRoad" then
		makePart(parent, "EvacuationRoad", Vector3.new(24, 2, 60), CFrame.new(center + Vector3.new(0, 1, 0)), Enum.Material.Asphalt, DARK_COLOR)
		makePart(parent, "RoadGuardrailLeft", Vector3.new(2, 4, 60), CFrame.new(center + Vector3.new(-14, 3, 0)), Enum.Material.Metal, LIGHT_COLOR)
		makePart(parent, "RoadGuardrailRight", Vector3.new(2, 4, 60), CFrame.new(center + Vector3.new(14, 3, 0)), Enum.Material.Metal, LIGHT_COLOR)
	elseif kind == "HighGroundShelter" then
		makePart(parent, "HighGroundDeck", Vector3.new(34, 3, 28), CFrame.new(center + Vector3.new(0, 9, 0)), Enum.Material.WoodPlanks, LIGHT_COLOR)
		makePart(parent, "HighGroundRamp", Vector3.new(16, 2, 34), CFrame.new(center + Vector3.new(0, 4, 26)) * CFrame.Angles(math.rad(-18), 0, 0), Enum.Material.Concrete, DARK_COLOR)
		makePart(parent, "HighGroundShelterRoof", Vector3.new(30, 2, 24), CFrame.new(center + Vector3.new(0, 20, 0)), Enum.Material.Metal, BLOCKOUT_COLOR)
	elseif kind == "UndergroundShelter" then
		makePart(parent, "ShelterEntryHatch", Vector3.new(20, 2, 20), CFrame.new(center + Vector3.new(0, 2, 0)), Enum.Material.Metal, DARK_COLOR)
		makePart(parent, "ShelterEntryRamp", Vector3.new(12, 2, 34), CFrame.new(center + Vector3.new(0, -4, -22)) * CFrame.Angles(math.rad(18), 0, 0), Enum.Material.Concrete, LIGHT_COLOR)
		makePart(parent, "UndergroundRefugeBlock", Vector3.new(30, 12, 28), CFrame.new(center + Vector3.new(0, -12, -42)), Enum.Material.Concrete, BLOCKOUT_COLOR)
	elseif kind == "GateArch" or kind == "PerimeterGate" then
		makePart(parent, "GatePostLeft", Vector3.new(5, 22, 5), CFrame.new(center + Vector3.new(-18, 12, 0)), Enum.Material.Metal, DARK_COLOR)
		makePart(parent, "GatePostRight", Vector3.new(5, 22, 5), CFrame.new(center + Vector3.new(18, 12, 0)), Enum.Material.Metal, DARK_COLOR)
		makePart(parent, "GateHeader", Vector3.new(42, 4, 6), CFrame.new(center + Vector3.new(0, 24, 0)), Enum.Material.Metal, LIGHT_COLOR)
		if kind == "PerimeterGate" then
			makePart(parent, "PerimeterGatePanelLeft", Vector3.new(16, 12, 2), CFrame.new(center + Vector3.new(-9, 7, 0)), Enum.Material.Metal, DARK_COLOR)
			makePart(parent, "PerimeterGatePanelRight", Vector3.new(16, 12, 2), CFrame.new(center + Vector3.new(9, 7, 0)), Enum.Material.Metal, DARK_COLOR)
		end
	elseif kind == "CarouselGrandstand" then
		local platform = makePart(parent, "CarouselPlatform", Vector3.new(32, 3, 32), CFrame.new(center + Vector3.new(-14, 2, 0)), Enum.Material.Metal, DARK_COLOR)
		platform.Shape = Enum.PartType.Cylinder
		makePart(parent, "CarouselCenter", Vector3.new(4, 22, 4), CFrame.new(center + Vector3.new(-14, 13, 0)), Enum.Material.Metal, LIGHT_COLOR)
		for index = 1, 4 do
			makePart(parent, "GrandstandTier_" .. index, Vector3.new(38, 2, 7), CFrame.new(center + Vector3.new(18, index * 2, (index - 2.5) * 7)), Enum.Material.WoodPlanks, BLOCKOUT_COLOR)
		end
	elseif kind == "MaintenanceTunnel" then
		makePart(parent, "TunnelFloor", Vector3.new(20, 2, 52), CFrame.new(center + Vector3.new(0, 1, 0)), Enum.Material.Concrete, DARK_COLOR)
		makePart(parent, "TunnelWallLeft", Vector3.new(3, 16, 52), CFrame.new(center + Vector3.new(-12, 8, 0)), Enum.Material.Concrete, LIGHT_COLOR)
		makePart(parent, "TunnelWallRight", Vector3.new(3, 16, 52), CFrame.new(center + Vector3.new(12, 8, 0)), Enum.Material.Concrete, LIGHT_COLOR)
		makePart(parent, "TunnelRoof", Vector3.new(27, 3, 52), CFrame.new(center + Vector3.new(0, 17, 0)), Enum.Material.Metal, DARK_COLOR)
	elseif kind == "FirstAidPavilion" then
		makePart(parent, "FirstAidFloor", Vector3.new(32, 2, 26), CFrame.new(center + Vector3.new(0, 1, 0)), Enum.Material.Concrete, LIGHT_COLOR)
		for index = 1, 4 do
			makePart(parent, "PavilionPost_" .. index, Vector3.new(2, 12, 2), CFrame.new(center + Vector3.new(index % 2 == 0 and 13 or -13, 7, index <= 2 and -10 or 10)), Enum.Material.Metal, DARK_COLOR)
		end
		makePart(parent, "PavilionCanopy", Vector3.new(36, 2, 30), CFrame.new(center + Vector3.new(0, 14, 0)), Enum.Material.Fabric, BLOCKOUT_COLOR)
	elseif kind == "ReceivingDock" or kind == "ShippingBay" then
		makePart(parent, "WarehouseBlock", Vector3.new(42, 20, 32), CFrame.new(center + Vector3.new(0, 11, 0)), Enum.Material.Metal, DARK_COLOR)
		makePart(parent, "LoadingDoor", Vector3.new(18, 14, 3), CFrame.new(center + Vector3.new(0, 8, -17)), Enum.Material.Metal, LIGHT_COLOR)
		for index = 1, 3 do
			makePart(parent, "LoadingDock_" .. index, Vector3.new(12, 3, 8), CFrame.new(center + Vector3.new((index - 2) * 14, 2, -24)), Enum.Material.Concrete, BLOCKOUT_COLOR)
		end
	elseif kind == "ControlLoft" then
		makePart(parent, "LoftSupport", Vector3.new(6, 20, 6), CFrame.new(center + Vector3.new(-12, 10, 0)), Enum.Material.Metal, DARK_COLOR)
		makePart(parent, "LoftPlatform", Vector3.new(36, 3, 26), CFrame.new(center + Vector3.new(0, 20, 0)), Enum.Material.Metal, LIGHT_COLOR)
		makePart(parent, "LoftConsole", Vector3.new(18, 8, 6), CFrame.new(center + Vector3.new(0, 25, -7)), Enum.Material.Metal, DARK_COLOR)
		makePart(parent, "LoftAccessRamp", Vector3.new(14, 2, 30), CFrame.new(center + Vector3.new(0, 8, 26)) * CFrame.Angles(math.rad(-28), 0, 0), Enum.Material.Metal, BLOCKOUT_COLOR)
	elseif kind == "BreakRoomShelter" then
		makePart(parent, "BreakRoomShell", Vector3.new(30, 14, 24), CFrame.new(center + Vector3.new(0, 8, 0)), Enum.Material.Concrete, LIGHT_COLOR)
		makePart(parent, "BreakRoomRoof", Vector3.new(34, 3, 28), CFrame.new(center + Vector3.new(0, 16, 0)), Enum.Material.Metal, DARK_COLOR)
	elseif kind == "FirebreakClearing" then
		for index = 1, 5 do
			makePart(parent, "FirebreakLogLine_" .. index, Vector3.new(34, 3, 3), CFrame.new(center + Vector3.new(0, 2, (index - 3) * 9)), Enum.Material.Wood, DARK_COLOR)
		end
	elseif kind == "CampgroundShelter" then
		makePart(parent, "CampCabin", Vector3.new(22, 12, 18), CFrame.new(center + Vector3.new(-12, 7, 0)), Enum.Material.WoodPlanks, DARK_COLOR)
		for index = 1, 2 do
			local tent = makePart(parent, "CampTent_" .. index, Vector3.new(14, 8, 12), CFrame.new(center + Vector3.new(12, 5, (index - 1.5) * 18)), Enum.Material.Fabric, LIGHT_COLOR)
			tent.Shape = Enum.PartType.Wedge
		end
	elseif kind == "EvacStaging" then
		makePart(parent, "EvacStagingPad", Vector3.new(42, 2, 34), CFrame.new(center + Vector3.new(0, 1, 0)), Enum.Material.Concrete, LIGHT_COLOR)
		makePart(parent, "EvacSignalMast", Vector3.new(3, 28, 3), CFrame.new(center + Vector3.new(16, 15, -10)), Enum.Material.Metal, DARK_COLOR)
	end
	return base
end

local maps = {
	{
		id = "HollowForest", display = "The Hollow Forest", threat = "Warden", mode = "EmbodiedHunter",
		regions = {
			{"HF_FOREST_EDGE", "ForestGrove", -170, 0, "Forest edge / arrival"},
			{"HF_DEEP_WOODLAND", "ForestGrove", -65, -105, "Deep woodland"},
			{"HF_FACILITY_EXTERIOR", "ResearchFacility", 70, -125, "Research facility exterior"},
			{"HF_FACILITY_INTERIOR", "FacilityInterior", 165, -25, "Research facility interior"},
			{"HF_UNDERGROUND_FACILITY", "UndergroundFacility", 75, 105, "Underground facility access"},
			{"HF_SHELTER_CLEARINGS", "ShelterClearing", -70, 115, "Shelter clearings"},
			{"HF_EXTRACTION_CORRIDOR", "ExtractionCorridor", -170, 105, "Extraction corridor / bypass"},
		},
		links = {
			{"HF_FOREST_EDGE","HF_DEEP_WOODLAND"},{"HF_DEEP_WOODLAND","HF_FACILITY_EXTERIOR"},
			{"HF_FACILITY_EXTERIOR","HF_FACILITY_INTERIOR"},{"HF_FACILITY_INTERIOR","HF_EXTRACTION_CORRIDOR"},
			{"HF_EXTRACTION_CORRIDOR","HF_FOREST_EDGE"},{"HF_DEEP_WOODLAND","HF_SHELTER_CLEARINGS"},
			{"HF_SHELTER_CLEARINGS","HF_FACILITY_EXTERIOR"},{"HF_FACILITY_INTERIOR","HF_UNDERGROUND_FACILITY"},
		},
		spawns = { "HF_SURVIVOR_SPAWN_01", "HF_SURVIVOR_SPAWN_02", "HF_SURVIVOR_SPAWN_03", "HF_SURVIVOR_SPAWN_04", "HF_SURVIVOR_SPAWN_05", "HF_SURVIVOR_SPAWN_06", "HF_SURVIVOR_SPAWN_07", "HF_SURVIVOR_SPAWN_08", "HF_SURVIVOR_SPAWN_09", "HF_SURVIVOR_SPAWN_10", "HF_SURVIVOR_SPAWN_11" },
		protectedVolumes = { "HF_SPAWN_PROTECTION_VOLUME", "HF_FIRST_OBJECTIVE_PROTECTION_VOLUME" },
		threatSpawn = "HF_WARDEN_START_DEN", extraction = "HF_EXTRACTION_MARKER_01", extractionRegion = "HF_EXTRACTION_CORRIDOR",
		objectives = {
			{"HF_DISCOVER_ACCESS","Discover facility access","Primary",""},
			{"HF_RESTORE_FACILITY","Restore facility systems","Primary","HF_DISCOVER_ACCESS"},
			{"HF_PREPARE_EXTRACTION","Prepare extraction equipment and route","Preparation","HF_RESTORE_FACILITY"},
			{"HF_ACTIVATE_EXTRACTION","Activate the extraction system","Primary","HF_PREPARE_EXTRACTION"},
			{"HF_FINAL_ESCAPE","Extraction readiness","FinalEscape","HF_ACTIVATE_EXTRACTION"},
			{"HF_RECOVER_RESEARCH","Recover research evidence","Secondary",""},
			{"HF_ESTABLISH_SAFE_ROUTE","Establish an optional safe route","Secondary","HF_DISCOVER_ACCESS"},
		},
		objectiveRegions = {
			HF_DISCOVER_ACCESS = "HF_FOREST_EDGE",
			HF_RESTORE_FACILITY = "HF_FACILITY_INTERIOR",
			HF_PREPARE_EXTRACTION = "HF_FACILITY_EXTERIOR",
			HF_ACTIVATE_EXTRACTION = "HF_EXTRACTION_CORRIDOR",
			HF_FINAL_ESCAPE = "HF_EXTRACTION_CORRIDOR",
			HF_RECOVER_RESEARCH = "HF_UNDERGROUND_FACILITY",
			HF_ESTABLISH_SAFE_ROUTE = "HF_SHELTER_CLEARINGS",
		},
		interactions = {
			{id="INT_HF_FACILITY_ACCESS",objective="HF_DISCOVER_ACCESS",region="HF_FOREST_EDGE",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_HF_FACILITY_SYSTEM",objective="HF_RESTORE_FACILITY",region="HF_FACILITY_INTERIOR",action="Repair",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_HF_EXTRACTION_PREP",objective="HF_PREPARE_EXTRACTION",region="HF_FACILITY_EXTERIOR",action="Deliver",roles={"Survivor"},phases={"FinalObjective"}},
			{id="INT_HF_EXTRACTION_ACTIVATE",objective="HF_ACTIVATE_EXTRACTION",region="HF_EXTRACTION_CORRIDOR",action="Interact",roles={"Survivor"},phases={"FinalObjective"}},
			{id="INT_HF_RESEARCH_CACHE",objective="HF_RECOVER_RESEARCH",region="HF_UNDERGROUND_FACILITY",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_HF_SAFE_ROUTE",objective="HF_ESTABLISH_SAFE_ROUTE",region="HF_SHELTER_CLEARINGS",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
		},
		abilities = {"HF_SCENT_TRACE","HF_POUNCE","HF_ROOT_SNARE","HF_ECHO_HOWL","HF_SHADOW_STEP"},
		resources = {
			{"HF_NODE_WOOD_01","MAT_WOOD","HF_FOREST_EDGE"},
			{"HF_NODE_SCRAP_01","MAT_SCRAP","HF_FACILITY_EXTERIOR"},
			{"HF_NODE_METAL_01","MAT_METAL","HF_UNDERGROUND_FACILITY"},
			{"HF_NODE_CLOTH_01","MAT_CLOTH","HF_FACILITY_INTERIOR"},
			{"HF_NODE_MEDICAL_01","SUPPLY_MEDICAL","HF_FACILITY_INTERIOR"},
			{"HF_NODE_ELECTRICAL_01","MAT_ELECTRICAL","HF_UNDERGROUND_FACILITY"},
			{"HF_NODE_RESEARCH_01","ITEM_RESEARCH_SAMPLE","HF_FACILITY_INTERIOR"},
		},
		shelters = {
			{id="HF_SHELTER_FOREST_EDGE",region="HF_FOREST_EDGE",buildables={"KIT_NOISE_DECOY","KIT_NOISE_DAMPENER","KIT_CONCEALED_SHELTER"}},
			{id="HF_SHELTER_CLEARING",region="HF_SHELTER_CLEARINGS",buildables={"KIT_NOISE_DECOY","KIT_NOISE_DAMPENER","KIT_CONCEALED_SHELTER"}},
		},
	},
	{
		id = "ForgottenValley", display = "The Forgotten Valley", threat = "Tempest", mode = "EnvironmentController",
		regions = {
			{"FV_RESIDENTIAL_DISTRICT","TownBlock",-165,0,"Residential district"},
			{"FV_CIVIC_EMERGENCY_DISTRICT","CivicHall",-55,-105,"Civic / emergency district"},
			{"FV_UTILITY_DISTRICT","UtilityPlant",85,-115,"Utility district"},
			{"FV_FLOOD_CORRIDOR","FloodChannel",175,0,"Flood corridor"},
			{"FV_MOUNTAIN_EVAC_ROUTE","MountainRoad",85,120,"Mountain evacuation route"},
			{"FV_HIGH_GROUND_SHELTER_ZONES","HighGroundShelter",-55,120,"High-ground shelter"},
			{"FV_UNDERGROUND_SHELTER","UndergroundShelter",-165,120,"Underground shelter"},
		},
		links = {
			{"FV_RESIDENTIAL_DISTRICT","FV_CIVIC_EMERGENCY_DISTRICT"},{"FV_CIVIC_EMERGENCY_DISTRICT","FV_UTILITY_DISTRICT"},
			{"FV_UTILITY_DISTRICT","FV_FLOOD_CORRIDOR"},{"FV_FLOOD_CORRIDOR","FV_MOUNTAIN_EVAC_ROUTE"},
			{"FV_MOUNTAIN_EVAC_ROUTE","FV_HIGH_GROUND_SHELTER_ZONES"},{"FV_HIGH_GROUND_SHELTER_ZONES","FV_RESIDENTIAL_DISTRICT"},
			{"FV_RESIDENTIAL_DISTRICT","FV_UNDERGROUND_SHELTER"},{"FV_UNDERGROUND_SHELTER","FV_FLOOD_CORRIDOR"},
		},
		spawns = { "FV_SURVIVOR_SPAWN_01", "FV_SURVIVOR_SPAWN_02", "FV_SURVIVOR_SPAWN_03", "FV_SURVIVOR_SPAWN_04", "FV_SURVIVOR_SPAWN_05", "FV_SURVIVOR_SPAWN_06", "FV_SURVIVOR_SPAWN_07", "FV_SURVIVOR_SPAWN_08", "FV_SURVIVOR_SPAWN_09", "FV_SURVIVOR_SPAWN_10", "FV_SURVIVOR_SPAWN_11" },
		protectedVolumes = { "FV_SPAWN_PROTECTION_VOLUME", "FV_FIRST_OBJECTIVE_PROTECTION_VOLUME" },
		controllerAnchor = "FV_CONTROLLER_ANCHOR", extraction = "FV_EXTRACTION_MARKER_01", extractionRegion = "FV_MOUNTAIN_EVAC_ROUTE",
		objectives = {
			{"FV_RESTORE_POWER","Restore emergency power","Primary",""},
			{"FV_RESTORE_COMMS","Restore emergency communications","Primary","FV_RESTORE_POWER"},
			{"FV_CLEAR_EVAC_ROUTE","Clear the evacuation route","Primary",""},
			{"FV_STAGE_EVACUATION","Stage evacuation","Preparation","FV_RESTORE_COMMS,FV_CLEAR_EVAC_ROUTE"},
			{"FV_FINAL_EVAC","Extraction readiness","FinalEscape","FV_STAGE_EVACUATION"},
			{"FV_RESCUE_SURVIVORS","Rescue survivors","Secondary",""},
			{"FV_RESTORE_BEACONS","Restore warning beacons","Secondary","FV_RESTORE_POWER"},
		},
 		objectiveRegions = {
			FV_RESTORE_POWER = "FV_UTILITY_DISTRICT",
			FV_RESTORE_COMMS = "FV_CIVIC_EMERGENCY_DISTRICT",
			FV_CLEAR_EVAC_ROUTE = "FV_MOUNTAIN_EVAC_ROUTE",
			FV_STAGE_EVACUATION = "FV_MOUNTAIN_EVAC_ROUTE",
			FV_FINAL_EVAC = "FV_MOUNTAIN_EVAC_ROUTE",
			FV_RESCUE_SURVIVORS = "FV_RESIDENTIAL_DISTRICT",
			FV_RESTORE_BEACONS = "FV_CIVIC_EMERGENCY_DISTRICT",
		},
		interactions = {
			{id="INT_FV_POWER_PANEL",objective="FV_RESTORE_POWER",region="FV_UTILITY_DISTRICT",action="Repair",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_FV_COMMS_CONSOLE",objective="FV_RESTORE_COMMS",region="FV_CIVIC_EMERGENCY_DISTRICT",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_FV_ROUTE_DEBRIS",objective="FV_CLEAR_EVAC_ROUTE",region="FV_MOUNTAIN_EVAC_ROUTE",action="Repair",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_FV_EVAC_STAGING",objective="FV_STAGE_EVACUATION",region="FV_MOUNTAIN_EVAC_ROUTE",action="Deliver",roles={"Survivor"},phases={"FinalObjective"}},
			{id="INT_FV_RESCUE",objective="FV_RESCUE_SURVIVORS",region="FV_RESIDENTIAL_DISTRICT",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_FV_BEACON",objective="FV_RESTORE_BEACONS",region="FV_CIVIC_EMERGENCY_DISTRICT",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
		},
		abilities = {"FV_PRESSURE_FRONT","FV_FLASH_FLOOD","FV_GRID_BLACKOUT","FV_STRUCTURAL_SHOCK"},
		resources = {
			{"FV_NODE_WOOD_01","MAT_WOOD","FV_RESIDENTIAL_DISTRICT"},
			{"FV_NODE_SCRAP_01","MAT_SCRAP","FV_RESIDENTIAL_DISTRICT"},
			{"FV_NODE_METAL_01","MAT_METAL","FV_UTILITY_DISTRICT"},
			{"FV_NODE_CLOTH_01","MAT_CLOTH","FV_RESIDENTIAL_DISTRICT"},
			{"FV_NODE_FOOD_01","SUPPLY_FOOD","FV_CIVIC_EMERGENCY_DISTRICT"},
			{"FV_NODE_MEDICAL_01","SUPPLY_MEDICAL","FV_CIVIC_EMERGENCY_DISTRICT"},
			{"FV_NODE_ELECTRICAL_01","MAT_ELECTRICAL","FV_UTILITY_DISTRICT"},
			{"FV_NODE_FUEL_01","MAT_FUEL","FV_UTILITY_DISTRICT"},
		},
		shelters = {
			{id="FV_SHELTER_RESIDENTIAL",region="FV_RESIDENTIAL_DISTRICT",buildables={"KIT_FLOOD_BARRIER","KIT_EMERGENCY_LIGHT","KIT_REINFORCED_SHELTER"}},
			{id="FV_SHELTER_HIGH_GROUND",region="FV_HIGH_GROUND_SHELTER_ZONES",buildables={"KIT_SIGNAL_BEACON","KIT_EMERGENCY_LIGHT","KIT_REINFORCED_SHELTER"}},
			{id="FV_SHELTER_UNDERGROUND",region="FV_UNDERGROUND_SHELTER",buildables={"KIT_FLOOD_BARRIER","KIT_EMERGENCY_LIGHT","KIT_REINFORCED_SHELTER"}},
		},
	},
	{
		id = "RookeryFairgrounds", display = "Rookery Fairgrounds", threat = "Bellman", mode = "EmbodiedHunter",
		regions = {
			{"RF_MAIN_GATE","GateArch",-170,0,"Main gate"},
			{"RF_MIDWAY","FairgroundMidway",-65,-105,"Midway"},
			{"RF_MIRROR_PAVILION","MirrorPavilion",70,-125,"Mirror pavilion"},
			{"RF_CAROUSEL_GRANDSTAND","CarouselGrandstand",165,-25,"Carousel / grandstand"},
			{"RF_SERVICE_YARD","UtilityPlant",75,105,"Service yard"},
			{"RF_MAINTENANCE_TUNNEL","MaintenanceTunnel",-70,115,"Maintenance tunnel"},
			{"RF_FIRST_AID_PAVILION","FirstAidPavilion",-170,105,"First aid pavilion"},
			{"RF_PERIMETER_GATE","PerimeterGate",170,115,"Perimeter gate"},
		},
		links = {
			{"RF_MAIN_GATE","RF_MIDWAY"},{"RF_MIDWAY","RF_CAROUSEL_GRANDSTAND"},{"RF_CAROUSEL_GRANDSTAND","RF_PERIMETER_GATE"},
			{"RF_PERIMETER_GATE","RF_SERVICE_YARD"},{"RF_SERVICE_YARD","RF_MIDWAY"},{"RF_MIDWAY","RF_MIRROR_PAVILION"},
			{"RF_MAIN_GATE","RF_FIRST_AID_PAVILION"},{"RF_FIRST_AID_PAVILION","RF_SERVICE_YARD"},
			{"RF_MIDWAY","RF_MAINTENANCE_TUNNEL"},{"RF_MAINTENANCE_TUNNEL","RF_SERVICE_YARD"},
		},
		spawns = { "RF_SURVIVOR_SPAWN_01", "RF_SURVIVOR_SPAWN_02", "RF_SURVIVOR_SPAWN_03", "RF_SURVIVOR_SPAWN_04", "RF_SURVIVOR_SPAWN_05", "RF_SURVIVOR_SPAWN_06", "RF_SURVIVOR_SPAWN_07", "RF_SURVIVOR_SPAWN_08", "RF_SURVIVOR_SPAWN_09", "RF_SURVIVOR_SPAWN_10", "RF_SURVIVOR_SPAWN_11" },
		protectedVolumes = { "RF_SPAWN_PROTECTION_VOLUME", "RF_FIRST_OBJECTIVE_PROTECTION_VOLUME" },
		threatSpawn = "RF_BELLMAN_START_SERVICE", extraction = "RF_EXTRACTION_MARKER_01", extractionRegion = "RF_MIDWAY",
		objectives = {
			{"RF_FIND_MAINTENANCE_ACCESS","Find maintenance access","Primary",""},
			{"RF_RESTORE_FAIR_POWER","Restore essential fairground power","Primary","RF_FIND_MAINTENANCE_ACCESS"},
			{"RF_RELEASE_PERIMETER_GATE","Release the perimeter gate","Primary","RF_RESTORE_FAIR_POWER"},
			{"RF_ACTIVATE_RESCUE_SIGNAL","Activate the rescue signal","Preparation","RF_RELEASE_PERIMETER_GATE"},
			{"RF_EXTRACTION_READY","Extraction readiness","FinalEscape","RF_ACTIVATE_RESCUE_SIGNAL"},
			{"RF_RECOVER_INCIDENT_LEDGER","Recover the incident ledger","Secondary",""},
			{"RF_RESTORE_PUBLIC_LIGHTS","Restore public lights","Secondary",""},
		},
		objectiveRegions = {
			RF_FIND_MAINTENANCE_ACCESS = "RF_MAINTENANCE_TUNNEL",
			RF_RESTORE_FAIR_POWER = "RF_SERVICE_YARD",
			RF_RELEASE_PERIMETER_GATE = "RF_PERIMETER_GATE",
			RF_ACTIVATE_RESCUE_SIGNAL = "RF_PERIMETER_GATE",
			RF_EXTRACTION_READY = "RF_PERIMETER_GATE",
			RF_RECOVER_INCIDENT_LEDGER = "RF_FIRST_AID_PAVILION",
			RF_RESTORE_PUBLIC_LIGHTS = "RF_MIDWAY",
		},
		interactions = {
			{id="INT_RF_MAINTENANCE_ACCESS",objective="RF_FIND_MAINTENANCE_ACCESS",region="RF_MAINTENANCE_TUNNEL",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_RF_POWER_CONTROL",objective="RF_RESTORE_FAIR_POWER",region="RF_SERVICE_YARD",action="Repair",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_RF_PERIMETER_RELEASE",objective="RF_RELEASE_PERIMETER_GATE",region="RF_PERIMETER_GATE",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_RF_RESCUE_SIGNAL",objective="RF_ACTIVATE_RESCUE_SIGNAL",region="RF_PERIMETER_GATE",action="Deliver",roles={"Survivor"},phases={"FinalObjective"}},
			{id="INT_RF_INCIDENT_LEDGER",objective="RF_RECOVER_INCIDENT_LEDGER",region="RF_FIRST_AID_PAVILION",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_RF_PUBLIC_LIGHTS",objective="RF_RESTORE_PUBLIC_LIGHTS",region="RF_MIDWAY",action="Repair",roles={"Survivor"},phases={"Active","Escalation"}},
		},
		abilities = {"RF_TOLLING_BELL","RF_MIRROR_LURE","RF_RIDE_REVERSAL","RF_SHOWTIME"},
		resources = {
			{"RF_NODE_WOOD_01","MAT_WOOD","RF_SERVICE_YARD"},
			{"RF_NODE_SCRAP_01","MAT_SCRAP","RF_MAINTENANCE_TUNNEL"},
			{"RF_NODE_METAL_01","MAT_METAL","RF_SERVICE_YARD"},
			{"RF_NODE_CLOTH_01","MAT_CLOTH","RF_FIRST_AID_PAVILION"},
			{"RF_NODE_MEDICAL_01","SUPPLY_MEDICAL","RF_FIRST_AID_PAVILION"},
			{"RF_NODE_ELECTRICAL_01","MAT_ELECTRICAL","RF_MIDWAY"},
			{"RF_NODE_LEDGER_01","ITEM_INCIDENT_LEDGER","RF_MIRROR_PAVILION"},
		},
		shelters = {
			{id="RF_SHELTER_MAIN",region="RF_FIRST_AID_PAVILION",buildables={"KIT_CROWD_BARRIER","KIT_EMERGENCY_LIGHT","KIT_REINFORCED_SHELTER"}},
			{id="RF_SHELTER_SERVICE",region="RF_SERVICE_YARD",buildables={"KIT_CROWD_BARRIER","KIT_EMERGENCY_LIGHT"}},
		},
	},
	{
		id = "AshglassFoundry", display = "Ashglass Foundry", threat = "Breaker", mode = "EmbodiedHunter",
		regions = {
			{"AF_RECEIVING_YARD","ReceivingDock",-170,0,"Receiving yard"},
			{"AF_FURNACE_HALL","FoundryFurnace",-65,-105,"Furnace hall"},
			{"AF_CASTING_FLOOR","CastingFloor",70,-125,"Casting floor"},
			{"AF_PUMP_COOLING_PLANT","PumpPlant",165,-25,"Pump / cooling plant"},
			{"AF_MAINTENANCE_TUNNEL","MaintenanceTunnel",75,105,"Maintenance tunnel"},
			{"AF_CONTROL_LOFT","ControlLoft",-70,115,"Control loft"},
			{"AF_SHIPPING_BAY","ShippingBay",-170,105,"Shipping bay"},
			{"AF_BREAK_ROOM_SHELTER","BreakRoomShelter",170,115,"Break-room shelter"},
		},
		links = {
			{"AF_RECEIVING_YARD","AF_FURNACE_HALL"},{"AF_FURNACE_HALL","AF_CASTING_FLOOR"},
			{"AF_CASTING_FLOOR","AF_SHIPPING_BAY"},{"AF_SHIPPING_BAY","AF_RECEIVING_YARD"},
			{"AF_FURNACE_HALL","AF_PUMP_COOLING_PLANT"},{"AF_PUMP_COOLING_PLANT","AF_MAINTENANCE_TUNNEL"},
			{"AF_MAINTENANCE_TUNNEL","AF_CONTROL_LOFT"},{"AF_CONTROL_LOFT","AF_SHIPPING_BAY"},
			{"AF_RECEIVING_YARD","AF_BREAK_ROOM_SHELTER"},{"AF_BREAK_ROOM_SHELTER","AF_SHIPPING_BAY"},
		},
		spawns = { "AF_SURVIVOR_SPAWN_01", "AF_SURVIVOR_SPAWN_02", "AF_SURVIVOR_SPAWN_03", "AF_SURVIVOR_SPAWN_04", "AF_SURVIVOR_SPAWN_05", "AF_SURVIVOR_SPAWN_06", "AF_SURVIVOR_SPAWN_07", "AF_SURVIVOR_SPAWN_08", "AF_SURVIVOR_SPAWN_09", "AF_SURVIVOR_SPAWN_10", "AF_SURVIVOR_SPAWN_11" },
		protectedVolumes = { "AF_SPAWN_PROTECTION_VOLUME", "AF_FIRST_OBJECTIVE_PROTECTION_VOLUME" },
		threatSpawn = "AF_BREAKER_START_FURNACE", extraction = "AF_EXTRACTION_MARKER_01", extractionRegion = "AF_BREAK_ROOM_SHELTER",
		objectives = {
			{"AF_LOCATE_CONTROL_STATION","Locate the control station","Primary",""},
			{"AF_STABILIZE_FURNACE","Stabilize the primary furnace","Primary","AF_LOCATE_CONTROL_STATION"},
			{"AF_CLEAR_SHIPPING_ROUTE","Clear the shipping route","Primary","AF_LOCATE_CONTROL_STATION"},
			{"AF_RELEASE_SHIPPING_GATE","Release the shipping gate","Preparation","AF_STABILIZE_FURNACE,AF_CLEAR_SHIPPING_ROUTE"},
			{"AF_EXTRACTION_READY","Extraction readiness","FinalEscape","AF_RELEASE_SHIPPING_GATE"},
			{"AF_RESTORE_SAFETY_LIGHTS","Restore safety lights","Secondary",""},
			{"AF_RECOVER_SHIFT_RECORDS","Recover shift records","Secondary",""},
		},
		objectiveRegions = {
			AF_LOCATE_CONTROL_STATION = "AF_CONTROL_LOFT",
			AF_STABILIZE_FURNACE = "AF_FURNACE_HALL",
			AF_CLEAR_SHIPPING_ROUTE = "AF_SHIPPING_BAY",
			AF_RELEASE_SHIPPING_GATE = "AF_SHIPPING_BAY",
			AF_EXTRACTION_READY = "AF_SHIPPING_BAY",
			AF_RESTORE_SAFETY_LIGHTS = "AF_CASTING_FLOOR",
			AF_RECOVER_SHIFT_RECORDS = "AF_BREAK_ROOM_SHELTER",
		},
		interactions = {
			{id="INT_AF_CONTROL_STATION",objective="AF_LOCATE_CONTROL_STATION",region="AF_CONTROL_LOFT",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_AF_FURNACE_STABILIZE",objective="AF_STABILIZE_FURNACE",region="AF_FURNACE_HALL",action="Repair",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_AF_CLEAR_SHIPPING",objective="AF_CLEAR_SHIPPING_ROUTE",region="AF_SHIPPING_BAY",action="Repair",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_AF_SHIPPING_GATE",objective="AF_RELEASE_SHIPPING_GATE",region="AF_SHIPPING_BAY",action="Interact",roles={"Survivor"},phases={"FinalObjective"}},
			{id="INT_AF_SAFETY_LIGHTS",objective="AF_RESTORE_SAFETY_LIGHTS",region="AF_CASTING_FLOOR",action="Repair",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_AF_SHIFT_RECORDS",objective="AF_RECOVER_SHIFT_RECORDS",region="AF_BREAK_ROOM_SHELTER",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
		},
		abilities = {"AF_GROUNDING_BLOW","AF_RIPPER_CHARGE","AF_FORGE_LOCK","AF_TEMPERED_HIDE"},
		resources = {
			{"AF_NODE_WOOD_01","MAT_WOOD","AF_RECEIVING_YARD"},
			{"AF_NODE_SCRAP_01","MAT_SCRAP","AF_RECEIVING_YARD"},
			{"AF_NODE_METAL_01","MAT_METAL","AF_CASTING_FLOOR"},
			{"AF_NODE_CLOTH_01","MAT_CLOTH","AF_BREAK_ROOM_SHELTER"},
			{"AF_NODE_MEDICAL_01","SUPPLY_MEDICAL","AF_BREAK_ROOM_SHELTER"},
			{"AF_NODE_ELECTRICAL_01","MAT_ELECTRICAL","AF_CONTROL_LOFT"},
			{"AF_NODE_FUEL_01","MAT_FUEL","AF_PUMP_COOLING_PLANT"},
		},
		shelters = {
			{id="AF_SHELTER_BREAKROOM",region="AF_BREAK_ROOM_SHELTER",buildables={"KIT_COOLANT_LINE","KIT_WORKLIGHT","KIT_REINFORCED_SHELTER"}},
			{id="AF_SHELTER_CONTROL",region="AF_CONTROL_LOFT",buildables={"KIT_FIRE_SUPPRESSION","KIT_WORKLIGHT"}},
		},
	},
	{
		id = "CinderlineRidge", display = "Cinderline Ridge", threat = "Wildfire", mode = "EnvironmentController",
		regions = {
			{"CR_RANGER_STATION","RangerStation",-170,0,"Ranger station"},
			{"CR_WATER_TANK_CREEK","WaterTank",-65,-105,"Water tank / creek"},
			{"CR_NORTH_FIREBREAK","FirebreakClearing",70,-125,"North firebreak"},
			{"CR_QUARRY","Quarry",165,-25,"Quarry"},
			{"CR_RIDGE_ROAD","RidgeRoad",75,105,"Ridge road"},
			{"CR_LOOKOUT","Lookout",-70,115,"Lookout"},
			{"CR_CAMPGROUND_SHELTER","CampgroundShelter",-170,105,"Campground shelter"},
			{"CR_EVAC_STAGING","EvacStaging",170,115,"Evacuation staging"},
		},
		links = {
			{"CR_RANGER_STATION","CR_WATER_TANK_CREEK"},{"CR_WATER_TANK_CREEK","CR_NORTH_FIREBREAK"},
			{"CR_NORTH_FIREBREAK","CR_RIDGE_ROAD"},{"CR_RIDGE_ROAD","CR_EVAC_STAGING"},
			{"CR_EVAC_STAGING","CR_QUARRY"},{"CR_QUARRY","CR_WATER_TANK_CREEK"},
			{"CR_NORTH_FIREBREAK","CR_LOOKOUT"},{"CR_LOOKOUT","CR_RIDGE_ROAD"},
			{"CR_RANGER_STATION","CR_CAMPGROUND_SHELTER"},{"CR_CAMPGROUND_SHELTER","CR_QUARRY"},
		},
		spawns = { "CR_SURVIVOR_SPAWN_01", "CR_SURVIVOR_SPAWN_02", "CR_SURVIVOR_SPAWN_03", "CR_SURVIVOR_SPAWN_04", "CR_SURVIVOR_SPAWN_05", "CR_SURVIVOR_SPAWN_06", "CR_SURVIVOR_SPAWN_07", "CR_SURVIVOR_SPAWN_08", "CR_SURVIVOR_SPAWN_09", "CR_SURVIVOR_SPAWN_10", "CR_SURVIVOR_SPAWN_11" },
		protectedVolumes = { "CR_SPAWN_PROTECTION_VOLUME", "CR_FIRST_OBJECTIVE_PROTECTION_VOLUME" },
		controllerAnchor = "CR_CONTROLLER_ANCHOR", extraction = "CR_EXTRACTION_MARKER_01", extractionRegion = "CR_LOOKOUT",
		objectives = {
			{"CR_RESTORE_WATER_PUMP","Restore the water suppression system","Primary",""},
			{"CR_ESTABLISH_FIREBREAK","Establish the firebreak","Primary","CR_RESTORE_WATER_PUMP"},
			{"CR_CLEAR_RIDGE_ROUTE","Clear the ridge evacuation route","Primary","CR_RESTORE_WATER_PUMP"},
			{"CR_SIGNAL_EVACUATION","Signal evacuation","Preparation","CR_ESTABLISH_FIREBREAK,CR_CLEAR_RIDGE_ROUTE"},
			{"CR_EXTRACTION_READY","Extraction readiness","FinalEscape","CR_SIGNAL_EVACUATION"},
			{"CR_RESCUE_CAMPERS","Rescue campers","Secondary",""},
			{"CR_ACTIVATE_LOOKOUT_BEACON","Activate the lookout beacon","Secondary",""},
		},
		objectiveRegions = {
			CR_RESTORE_WATER_PUMP = "CR_WATER_TANK_CREEK",
			CR_ESTABLISH_FIREBREAK = "CR_NORTH_FIREBREAK",
			CR_CLEAR_RIDGE_ROUTE = "CR_RIDGE_ROAD",
			CR_SIGNAL_EVACUATION = "CR_EVAC_STAGING",
			CR_EXTRACTION_READY = "CR_EVAC_STAGING",
			CR_RESCUE_CAMPERS = "CR_CAMPGROUND_SHELTER",
			CR_ACTIVATE_LOOKOUT_BEACON = "CR_LOOKOUT",
		},
		interactions = {
			{id="INT_CR_WATER_PUMP",objective="CR_RESTORE_WATER_PUMP",region="CR_WATER_TANK_CREEK",action="Repair",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_CR_FIREBREAK",objective="CR_ESTABLISH_FIREBREAK",region="CR_NORTH_FIREBREAK",action="Repair",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_CR_RIDGE_ROUTE",objective="CR_CLEAR_RIDGE_ROUTE",region="CR_RIDGE_ROAD",action="Repair",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_CR_EVAC_SIGNAL",objective="CR_SIGNAL_EVACUATION",region="CR_EVAC_STAGING",action="Interact",roles={"Survivor"},phases={"FinalObjective"}},
			{id="INT_CR_RESCUE_CAMPERS",objective="CR_RESCUE_CAMPERS",region="CR_CAMPGROUND_SHELTER",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
			{id="INT_CR_LOOKOUT_BEACON",objective="CR_ACTIVATE_LOOKOUT_BEACON",region="CR_LOOKOUT",action="Interact",roles={"Survivor"},phases={"Active","Escalation"}},
		},
		abilities = {"CR_WIND_SHIFT","CR_SPOT_FIRE","CR_SMOKE_SURGE","CR_FALLING_TIMBER"},
		resources = {
			{"CR_NODE_WOOD_01","MAT_WOOD","CR_CAMPGROUND_SHELTER"},
			{"CR_NODE_SCRAP_01","MAT_SCRAP","CR_RANGER_STATION"},
			{"CR_NODE_METAL_01","MAT_METAL","CR_QUARRY"},
			{"CR_NODE_CLOTH_01","MAT_CLOTH","CR_RANGER_STATION"},
			{"CR_NODE_FOOD_01","SUPPLY_FOOD","CR_CAMPGROUND_SHELTER"},
			{"CR_NODE_MEDICAL_01","SUPPLY_MEDICAL","CR_RANGER_STATION"},
			{"CR_NODE_FUEL_01","MAT_FUEL","CR_RANGER_STATION"},
			{"CR_NODE_ELECTRICAL_01","MAT_ELECTRICAL","CR_WATER_TANK_CREEK"},
		},
		shelters = {
			{id="CR_SHELTER_CAMPGROUND",region="CR_CAMPGROUND_SHELTER",buildables={"KIT_SMOKE_FILTER","KIT_WATER_HOSE","KIT_REINFORCED_SHELTER"}},
			{id="CR_SHELTER_RANGER",region="CR_RANGER_STATION",buildables={"KIT_SMOKE_FILTER","KIT_EMERGENCY_BEACON"}},
		},
	},
}

local function addObjectiveDefinitions(model: Model, map)
	local definitions = makeFolder(model, "ObjectiveDefinitions")
	local points = makeFolder(model, "ObjectivePoints")
	local extraction = makeFolder(model, "ExtractionPoints")
	for _, row in ipairs(map.objectives) do
		local id, name, objectiveType, dependencies = row[1], row[2], row[3], row[4]
		local definition = Instance.new("Configuration")
		definition.Name = id
		setAttributes(definition, {
			ObjectiveId = id,
			Name = name,
			Description = "PROTOTYPE ONLY — author approved interaction, progress and fallback requirements.",
			ObjectiveType = objectiveType,
			RequiredPlayers = 1,
			Dependencies = dependencies,
			IsFinalEscape = objectiveType == "FinalEscape",
			PrototypeOnly = true,
		})
		definition.Parent = definitions
		if objectiveType == "FinalEscape" then
			local p = marker(extraction, map.extraction, Vector3.new(0, 3, 0), {ExtractionId = map.extraction, PrototypeOnly = true})
			p.CanQuery = true
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "PrototypeExtractionPrompt"
			prompt.ActionText = "Prototype extraction"
			prompt.ObjectText = "Not playable"
			prompt.Enabled = false
			prompt.Parent = p
		end
	end
	for _, interaction in ipairs(map.interactions or {}) do
		local p = marker(points, interaction.id, Vector3.new(0, 3, 0), {
			MarkerId = interaction.id,
			InteractionId = interaction.id,
			ObjectiveId = interaction.objective,
			RegionId = interaction.region,
			ActionType = interaction.action,
			AllowedRoles = table.concat(interaction.roles, ","),
			AllowedPhases = table.concat(interaction.phases, ","),
			ProgressAmountStatus = "TBD_SERVER_CATALOG",
			MaxInteractionDistanceStatus = "TBD_SERVER_RANGE",
			InteractionCooldownSecondsStatus = "TBD_SERVER_COOLDOWN",
			PrototypeOnly = true,
		})
		p.CanQuery = true
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "PrototypeObjectivePrompt"
		prompt.ActionText = "Prototype interaction"
		prompt.ObjectText = interaction.objective
		prompt.Enabled = false
		prompt.Parent = p
	end
	return definitions, points, extraction
end

local function buildMap(root: Folder, map)
	local model = Instance.new("Model")
	model.Name = map.id
	setAttributes(model, {
		MapId = map.id,
		DisplayName = map.display,
		ThreatId = map.threat,
		ControllerMode = map.mode,
		GreyboxRevision = REVISION,
		GeometryStatus = "ProvisionalReviewRequired",
		RuntimeReady = false,
		ManifestStatus = "DesignOnly",
		PrototypeOnly = true,
		MapVersion = "TBD",
		ContentRevision = "TBD",
		ObjectiveGraphVersion = "TBD",
		ItemCatalogVersion = "TBD",
		ResourceNodeSetVersion = "TBD",
		RecipeCatalogVersion = "TBD",
		ShelterRegionSetVersion = "TBD",
		ThreatAbilityCatalogVersion = "TBD",
		AccessibilityProfileVersion = "TBD",
		SurvivalPillar = if map.mode == "EmbodiedHunter" then "MonsterSurvival" else "DisasterSurvival",
		ThreatArchetypeId = string.upper(map.threat),
		ThreatRole = map.threat,
		NumericTuningApproved = false,
	})
	model.Parent = root
	local geometry = makeFolder(model, "GreyboxGeometry")
	local boundaries = makeFolder(model, "GreyboxBoundaries")
	local protectedVolumes = makeFolder(model, "ProtectedVolumes")
	local regions = makeFolder(model, "GreyboxRegions")
	local hazardZones = makeFolder(model, "HazardZones")
	local survivorSpawns = makeFolder(model, "SurvivorSpawns")
	local resourceSpawns = makeFolder(model, "ResourceSpawns")
	local shelterZones = makeFolder(model, "ShelterZones")
	local abilities = makeFolder(model, "ThreatAbilityDefinitions")

	makePart(geometry, "GreyboxGround", Vector3.new(470, 4, 360), CFrame.new(0, -3, 0), Enum.Material.Ground, BLOCKOUT_COLOR)
	for _, boundary in ipairs({
		{"NorthBoundary", Vector3.new(470, 24, 5), CFrame.new(0, 9, -180)},
		{"SouthBoundary", Vector3.new(470, 24, 5), CFrame.new(0, 9, 180)},
		{"WestBoundary", Vector3.new(5, 24, 360), CFrame.new(-235, 9, 0)},
		{"EastBoundary", Vector3.new(5, 24, 360), CFrame.new(235, 9, 0)},
	}) do
		local wall = makePart(boundaries, boundary[1], boundary[2], boundary[3], Enum.Material.Concrete, DARK_COLOR)
		setAttributes(wall, {PrototypeOnly = true, BoundaryReviewRequired = true})
	end
	local centers = {}
	for index, region in ipairs(map.regions) do
		local regionId, landmarkKind, x, z, label = region[1], region[2], region[3], region[4], region[5]
		local center = Vector3.new(x, 0, z)
		centers[regionId] = center
		local tile = makePart(geometry, regionId .. "_GreyboxFloor", Vector3.new(78, 2, 68), CFrame.new(center + Vector3.new(0, 0, 0)), Enum.Material.Concrete, BLOCKOUT_COLOR)
		setAttributes(tile, {RegionId = regionId, PrototypeOnly = true})
		addLabel(tile, label)
		local landmarkBase = landmark(geometry, landmarkKind, center)
		landmarkBase.Name = regionId .. "_LandmarkBase"
		setAttributes(landmarkBase, {RegionId = regionId, LandmarkKind = landmarkKind, PrototypeOnly = true})
		local regionFolder = makeFolder(regions, regionId)
		setAttributes(regionFolder, {RegionId = regionId, Purpose = label, PrototypeOnly = true})
		local volume = makePart(regionFolder, "RegionVolume", Vector3.new(82, 48, 72), CFrame.new(center + Vector3.new(0, 22, 0)), Enum.Material.ForceField, BLOCKOUT_COLOR)
		volume.Transparency = 0.92
		volume.CanCollide = false
		volume.CanTouch = false
		volume.CanQuery = false
		setAttributes(volume, {RegionId = regionId, PrototypeOnly = true})
		local hazardFolder = makeFolder(hazardZones, regionId)
		setAttributes(hazardFolder, {RegionId = regionId, PrototypeOnly = true})
		local hazardVolume = makePart(hazardFolder, "RegionVolume", Vector3.new(82, 48, 72), CFrame.new(center + Vector3.new(0, 22, 0)), Enum.Material.ForceField, DARK_COLOR)
		hazardVolume.Transparency = 0.95
		hazardVolume.CanCollide = false
		hazardVolume.CanTouch = false
		hazardVolume.CanQuery = false
		setAttributes(hazardVolume, {RegionId = regionId, PrototypeOnly = true})
	end

	local markerPositionsByRegion: {[string]: {{position: Vector3, label: string}}} = {}
	local function registerRegionMarker(regionId: string, position: Vector3, label: string)
		local occupied = markerPositionsByRegion[regionId]
		if occupied == nil then occupied = {}; markerPositionsByRegion[regionId] = occupied end
		for _, entry in ipairs(occupied) do
			local distance = (entry.position - position).Magnitude
			if distance < 10 then error(("SemanticMarkerSpacingUnder10Studs:%s:%s:%s:%.2f"):format(map.id, label, entry.label, distance)) end
		end
		table.insert(occupied, {position = position, label = label})
	end
	local candidatePositionsByRegion: {[string]: {Vector3}} = {}
	local function getBoundsClearCandidates(regionId: string): {Vector3}
		local cached = candidatePositionsByRegion[regionId]
		if cached ~= nil then return cached end
		local center = centers[regionId]
		if center == nil then error("SemanticMarkerRegionMissing:" .. tostring(regionId)) end
		local floorTile = geometry:FindFirstChild(regionId .. "_GreyboxFloor")
		local ground = geometry:FindFirstChild("GreyboxGround")
		if floorTile == nil or ground == nil then error("SemanticMarkerGroundMissing:" .. tostring(regionId)) end
		local overlapParams = OverlapParams.new()
		overlapParams.IncludeInstances = {model}
		overlapParams.ExcludeInstances = {floorTile, ground}
		overlapParams.RespectCanCollide = true
		local candidates = {}
		local xOffsets = {-35, -25, -15, -5, 5, 15, 25, 35}
		local zOffsets = {-30, -20, -10, 0, 10, 20, 30}
		for _, xOffset in ipairs(xOffsets) do
			for _, zOffset in ipairs(zOffsets) do
				local candidate = center + Vector3.new(xOffset, 2, zOffset)
				if #workspace:GetPartBoundsInBox(CFrame.new(candidate), Vector3.new(8, 6, 8), overlapParams) == 0 then
					table.insert(candidates, candidate)
				end
			end
		end
		candidatePositionsByRegion[regionId] = candidates
		return candidates
	end
	local function allocateRegionMarkerPosition(regionId: string, label: string): Vector3
		local candidates = getBoundsClearCandidates(regionId)
		local occupied = markerPositionsByRegion[regionId] or {}
		local bestPosition: Vector3? = nil
		local bestClearance = -1
		for _, candidate in ipairs(candidates) do
			local nearest = math.huge
			for _, entry in ipairs(occupied) do
				nearest = math.min(nearest, (entry.position - candidate).Magnitude)
			end
			if nearest >= 10 and nearest > bestClearance then bestClearance, bestPosition = nearest, candidate end
		end
		if bestPosition == nil then
			error(("NoBoundsClearSemanticMarkerSlot:%s:%s:ClearCandidates=%d:Reserved=%d"):format(map.id, regionId .. "/" .. label, #candidates, #occupied))
		end
		registerRegionMarker(regionId, bestPosition, label)
		return bestPosition
	end

	-- Provisional links form a readable traversal loop. Final paths require in-Studio traversal review.
	for index, link in ipairs(map.links) do
		local a = centers[link[1]]
		local b = centers[link[2]]
		if a == nil or b == nil then error("GreyboxLinkRegionMissing:" .. tostring(link[1]) .. ":" .. tostring(link[2])) end
		local delta = b - a
		local midpoint = (a + b) * 0.5
		local road = makePart(geometry, "PrototypeRoute_" .. index, Vector3.new(18, 1, math.max(12, delta.Magnitude)), CFrame.lookAt(midpoint + Vector3.new(0, 0.5, 0), b), Enum.Material.Asphalt, DARK_COLOR)
		road.CanCollide = true
		setAttributes(road, {PrototypeOnly = true, RouteReviewRequired = true, FromRegionId = link[1], ToRegionId = link[2]})
	end

	local firstObjectiveId = map.objectives[1][1]
	local firstObjectiveRegionId = map.objectiveRegions[firstObjectiveId]
	local firstObjectiveCenter = firstObjectiveRegionId and centers[firstObjectiveRegionId]
	if firstObjectiveCenter == nil then error("OpeningObjectiveRegionMissing:" .. map.id .. ":" .. tostring(firstObjectiveRegionId)) end
	if #map.spawns ~= 11 then error("SurvivorSpawnCountMismatch:" .. map.id) end
	local region = map.regions[1]
	for _, spawnName in ipairs(map.spawns) do
		local spawnPosition = allocateRegionMarkerPosition(region[1], "SurvivorSpawn:" .. spawnName)
		local spawn = marker(survivorSpawns, spawnName, spawnPosition, {
			SpawnRole = "Survivor", PrototypeOnly = true, MarkerPlacementStatus = "BoundsCheckedPrototype",
			FacingObjectiveId = firstObjectiveId, FacingRegionId = firstObjectiveRegionId, SpawnFacingStatus = "PrototypeFacing",
		})
		spawn.Name = spawnName
		local facingTarget = Vector3.new(firstObjectiveCenter.X, spawnPosition.Y, firstObjectiveCenter.Z)
		if (facingTarget - spawnPosition).Magnitude < 1 then error("OpeningObjectiveFacingVectorTooSmall:" .. map.id .. ":" .. spawnName) end
		spawn.CFrame = CFrame.lookAt(spawnPosition, facingTarget)
	end
	if map.threatSpawn then
		local spawnPosition = allocateRegionMarkerPosition(map.regions[2][1], "ThreatSpawn:" .. map.threatSpawn)
		local spawn = marker(model, "ThreatSpawn", spawnPosition, {SpawnRole = "Threat", MarkerId = map.threatSpawn, PrototypeOnly = true, MarkerPlacementStatus = "BoundsCheckedPrototype"})
		spawn.Name = "ThreatSpawn"
		addLabel(spawn, map.threatSpawn .. " / PROVISIONAL")
	else
		local anchorPosition = allocateRegionMarkerPosition(map.regions[2][1], "ControllerAnchor:" .. map.controllerAnchor)
		local anchor = marker(model, "ControllerAnchor", anchorPosition, {ControllerAnchorId = map.controllerAnchor, ControllerMode = "EnvironmentController", PrototypeOnly = true, MarkerPlacementStatus = "BoundsCheckedPrototype"})
		anchor.Name = "ControllerAnchor"
		addLabel(anchor, map.controllerAnchor .. " / COMMAND ONLY")
	end


	local definitions, objectivePoints, extractionPoints = addObjectiveDefinitions(model, map)
	local openingCenter = centers[map.regions[1][1]]
	if typeof(map.protectedVolumes) ~= "table" or #map.protectedVolumes ~= 2 then
		error("CanonicalProtectedVolumeIdsMissing:" .. map.id)
	end
	for index, protection in ipairs({
		{"SurvivorOpeningPocket", openingCenter, map.regions[1][1]},
		{"FirstObjectiveInteraction", firstObjectiveCenter, firstObjectiveRegionId},
	}) do
		local volumeId = map.protectedVolumes[index]
		if typeof(volumeId) ~= "string" or volumeId == "" then error("InvalidProtectedVolumeId:" .. map.id) end
		local volume = makePart(protectedVolumes, volumeId, Vector3.new(72, 44, 62), CFrame.new(protection[2] + Vector3.new(0, 22, 0)), Enum.Material.ForceField, LIGHT_COLOR)
		volume.Transparency = 0.96
		volume.CanCollide = false
		volume.CanTouch = false
		volume.CanQuery = false
		setAttributes(volume, {
			VolumeId = volumeId, ProtectionKind = protection[1], RegionId = protection[3],
			PrototypeOnly = true, GameplayProtectionImplemented = false,
		})
	end
	local objectivePointChildren = objectivePoints:GetChildren()
	table.sort(objectivePointChildren, function(a, b) return a.Name < b.Name end)
	for _, child in ipairs(objectivePointChildren) do
		local objectiveId = child:GetAttribute("ObjectiveId")
		local targetRegionId = child:GetAttribute("RegionId") or (map.objectiveRegions and map.objectiveRegions[objectiveId])
		if targetRegionId == nil or centers[targetRegionId] == nil then error("GreyboxObjectiveRegionMissing:" .. tostring(objectiveId)) end
		child.CFrame = CFrame.new(allocateRegionMarkerPosition(targetRegionId, "Objective:" .. child.Name))
		child:SetAttribute("ObjectiveRegionId", targetRegionId)
		child:SetAttribute("MarkerPlacementStatus", "BoundsCheckedPrototype")
	end
	local finalObjectiveId
	for _, objective in ipairs(map.objectives) do
		if objective[3] == "FinalEscape" then
			if finalObjectiveId ~= nil then error("MultipleFinalEscapeObjectives:" .. map.id) end
			finalObjectiveId = objective[1]
		end
	end
	if finalObjectiveId == nil then error("FinalEscapeObjectiveMissing:" .. map.id) end
	local extractionRegionId = map.extractionRegion
	if extractionRegionId == nil or centers[extractionRegionId] == nil then error("ExtractionRegionMissing:" .. map.id .. ":" .. tostring(extractionRegionId)) end
	for _, child in ipairs(extractionPoints:GetChildren()) do
		child.CFrame = CFrame.new(allocateRegionMarkerPosition(extractionRegionId, "Extraction:" .. child.Name))
		child:SetAttribute("MarkerPlacementStatus", "BoundsCheckedPrototype")
		child:SetAttribute("ObjectiveId", finalObjectiveId)
		child:SetAttribute("RegionId", extractionRegionId)
	end

	-- Canonical design-manifest resource nodes are represented as prototype-only markers.
	-- ResourceId, NodeInstanceId, Quantity and respawn policy remain unset until service-owner approval.
	for _, resourceDefinition in ipairs(map.resources or {}) do
		local nodeId, itemId, regionId = resourceDefinition[1], resourceDefinition[2], resourceDefinition[3]
		if centers[regionId] == nil then error("ResourceNodeRegionMissing:" .. tostring(nodeId) .. ":" .. tostring(regionId)) end
		local resourcePosition = allocateRegionMarkerPosition(regionId, "Resource:" .. nodeId)
		local resource = marker(resourceSpawns, nodeId, resourcePosition, {
			ManifestNodeId = nodeId, NodeInstanceId = nodeId, NodeIdentityStatus = "CanonicalDesignIdentityOnly",
			ItemId = itemId, RegionId = regionId, PrototypeOnly = true,
			ResourceIdMappingStatus = "OwnerReviewRequired", QuantityStatus = "Unapproved", RespawnStatus = "Unapproved",
			MarkerPlacementStatus = "BoundsCheckedPrototype",
		})
		resource.Material = Enum.Material.Slate
		addLabel(resource, nodeId .. " / " .. itemId .. " / PROTOTYPE")
	end
	for _, shelterDefinition in ipairs(map.shelters or {}) do
		local center = centers[shelterDefinition.region]
		if center == nil then error("ShelterZoneRegionMissing:" .. tostring(shelterDefinition.id)) end
		local shelterPosition = allocateRegionMarkerPosition(shelterDefinition.region, "Shelter:" .. shelterDefinition.id)
		local shelter = marker(shelterZones, shelterDefinition.id, shelterPosition, {
			ZoneId = shelterDefinition.id, RegionId = shelterDefinition.region,
			CandidateAllowedBuildables = table.concat(shelterDefinition.buildables, ","),
			FootprintBoundsStatus = "TBD_MAP_ASSET", StructureLimitStatus = "TBD_POSITIVE_INTEGER",
			PlacementValidationImplemented = false, PrototypeOnly = true, MarkerPlacementStatus = "BoundsCheckedPrototype",
		})
		shelter.Transparency = 0.55
		addLabel(shelter, shelterDefinition.id .. " / FOOTPRINT TBD")
	end

	for _, abilityId in ipairs(map.abilities) do
		local definition = Instance.new("Configuration")
		definition.Name = abilityId
		setAttributes(definition, {
			AbilityId = abilityId,
			PrototypeOnly = true,
			AuthoringStatus = "NeedsApprovedEffectAndNumericTuning",
		})
		definition.Parent = abilities
	end

	local overview = makePart(geometry, "MapIdentityMarker", Vector3.new(20, 8, 20), CFrame.new(0, 5, -155), Enum.Material.Slate, DARK_COLOR)
	addLabel(overview, map.display .. " | " .. REVISION .. " | NOT PLAYABLE")
	model.PrimaryPart = overview
	return model
end

local existing = workspace:FindFirstChild(ROOT_NAME)
if existing then existing:Destroy() end
local root = makeFolder(workspace, ROOT_NAME)
setAttributes(root, {
	GreyboxRevision = REVISION,
	Status = "PrototypeOnly",
	RuntimeReady = false,
	Notice = "Provisional geometry and topology. Review all routes, scale, sightlines and accessibility in Studio.",
})
for _, map in ipairs(maps) do
	buildMap(root, map)
end
print(("Built %d provisional Ruined Season V1 greyboxes in Workspace.%s"):format(#maps, ROOT_NAME))
print("Do not copy into ServerStorage/AfterlifeMaps or enable runtime admission before design, traversal, tuning and version approvals.")
