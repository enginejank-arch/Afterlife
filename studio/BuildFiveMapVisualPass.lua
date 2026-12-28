--!strict
-- RUINED SEASON | Five-map visual dressing pass
-- Run manually from Roblox Studio Command Bar after BuildFiveMapGreyboxes.lua.
-- Adds deterministic, asset-free themed set dressing to the prototype greyboxes.
-- This is NOT final art, a production map, or runtime-ready content.
-- Re-running replaces only each map's VisualPass_PrototypeOnly folder.

local RunService = game:GetService("RunService")
assert(RunService:IsStudio(), "VisualPassStudioOnly")

local ROOT_NAME = "AfterlifeGreyboxMaps"
local root = workspace:FindFirstChild(ROOT_NAME)
assert(root and root:IsA("Folder"), "RunBuildFiveMapGreyboxesFirst")

local PALETTES = {
	HollowForest = {
		primary = Color3.fromRGB(44, 67, 48),
		secondary = Color3.fromRGB(85, 94, 75),
		accent = Color3.fromRGB(150, 118, 78),
		light = Color3.fromRGB(170, 202, 151),
	},
	ForgottenValley = {
		primary = Color3.fromRGB(67, 83, 91),
		secondary = Color3.fromRGB(112, 121, 119),
		accent = Color3.fromRGB(196, 151, 93),
		light = Color3.fromRGB(151, 202, 214),
	},
	RookeryFairgrounds = {
		primary = Color3.fromRGB(77, 46, 57),
		secondary = Color3.fromRGB(133, 83, 65),
		accent = Color3.fromRGB(205, 159, 83),
		light = Color3.fromRGB(228, 190, 117),
	},
	AshglassFoundry = {
		primary = Color3.fromRGB(48, 54, 58),
		secondary = Color3.fromRGB(91, 99, 100),
		accent = Color3.fromRGB(186, 91, 48),
		light = Color3.fromRGB(235, 164, 91),
	},
	CinderlineRidge = {
		primary = Color3.fromRGB(53, 72, 55),
		secondary = Color3.fromRGB(102, 99, 83),
		accent = Color3.fromRGB(179, 82, 48),
		light = Color3.fromRGB(227, 157, 93),
	},
}

local function folder(parent: Instance, name: string): Folder
	local value = Instance.new("Folder")
	value.Name = name
	value.Parent = parent
	return value
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, material: Enum.Material, color: Color3, shape: Enum.PartType?): Part
	local value = Instance.new("Part")
	value.Name = name
	value.Anchored = true
	value.CanCollide = false
	value.CanTouch = false
	value.CanQuery = false
	value.Size = size
	value.CFrame = cf
	value.Material = material
	value.Color = color
	value.TopSurface = Enum.SurfaceType.Smooth
	value.BottomSurface = Enum.SurfaceType.Smooth
	if shape then value.Shape = shape end
	value:SetAttribute("PrototypeOnly", true)
	value.Parent = parent
	return value
end

local function lightOn(parent: Instance, name: string, position: Vector3, color: Color3, brightness: number, range: number)
	local housing = part(parent, name, Vector3.new(2, 2, 2), CFrame.new(position), Enum.Material.Neon, color)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Shadows = false
	light.Parent = housing
end

local function sign(parent: Instance, name: string, position: Vector3, message: string, palette)
	local board = part(parent, name, Vector3.new(16, 6, 1), CFrame.new(position), Enum.Material.Metal, palette.primary)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "PrototypeSign"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = palette.primary
	label.BackgroundTransparency = 0.08
	label.TextColor3 = palette.light
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = message
	label.Parent = gui
end

local function tree(parent: Instance, center: Vector3, index: number, palette)
	local x = ((index % 3) - 1) * 13
	local z = (math.floor(index / 3) - 1) * 14
	part(parent, "TreeTrunk_" .. index, Vector3.new(3, 17, 3), CFrame.new(center + Vector3.new(x, 8.5, z)), Enum.Material.Wood, palette.secondary, Enum.PartType.Cylinder)
	part(parent, "TreeCanopy_" .. index, Vector3.new(14, 15, 14), CFrame.new(center + Vector3.new(x, 19, z)), Enum.Material.Grass, palette.primary, Enum.PartType.Ball)
end

local function pipe(parent: Instance, name: string, center: Vector3, offset: Vector3, length: number, palette)
	part(parent, name, Vector3.new(2.5, 2.5, length), CFrame.new(center + offset) * CFrame.Angles(0, math.rad(90), 0), Enum.Material.Metal, palette.secondary, Enum.PartType.Cylinder)
end

local function addForest(parent: Instance, center: Vector3, palette, rng: Random, regionName: string)
	if string.find(regionName, "FOREST") or string.find(regionName, "WOODLAND") or string.find(regionName, "SHELTER") then
		for i = 1, 4 do tree(parent, center + Vector3.new(rng:NextNumber(-7, 7), 0, rng:NextNumber(-7, 7)), i, palette) end
	end
	if string.find(regionName, "FACILITY") then
		for i = 1, 3 do
			part(parent, "ResearchEquipment_" .. i, Vector3.new(5, 4, 4), CFrame.new(center + Vector3.new(-19 + i * 7, 2, -20)), Enum.Material.Metal, palette.secondary)
		end
		sign(parent, "FacilityWarning", center + Vector3.new(0, 7, -25), "RESEARCH FACILITY // RESTRICTED", palette)
	end
	if string.find(regionName, "UNDERGROUND") then
		pipe(parent, "ContainmentPipe", center, Vector3.new(0, 10, -18), 28, palette)
		lightOn(parent, "ContainmentWarning", center + Vector3.new(20, 6, 16), palette.light, 0.8, 18)
	end
end

local function addValley(parent: Instance, center: Vector3, palette, regionName: string)
	if string.find(regionName, "RESIDENTIAL") then
		for i = 1, 4 do
			part(parent, "Sandbag_" .. i, Vector3.new(8, 3, 4), CFrame.new(center + Vector3.new(-20 + i * 9, 1.5, 20)), Enum.Material.Fabric, palette.secondary)
		end
		for i = 1, 3 do
			part(parent, "FloodDebris_" .. i, Vector3.new(7, 1.5, 2), CFrame.new(center + Vector3.new(18, 1, -18 + i * 7)) * CFrame.Angles(0, math.rad(i * 17), 0), Enum.Material.Wood, palette.accent)
		end
	elseif string.find(regionName, "CIVIC") then
		sign(parent, "EmergencyBoard", center + Vector3.new(0, 8, -22), "CIVIL DEFENCE // SHELTER & MEDICAL", palette)
		lightOn(parent, "EmergencyLamp", center + Vector3.new(22, 8, 18), palette.light, 1.2, 28)
	elseif string.find(regionName, "UTILITY") then
		pipe(parent, "UtilityMain", center, Vector3.new(0, 7, -18), 30, palette)
		for i = 1, 3 do part(parent, "GeneratorCabinet_" .. i, Vector3.new(5, 6, 4), CFrame.new(center + Vector3.new(-16 + i * 10, 3, 18)), Enum.Material.Metal, palette.primary) end
	elseif string.find(regionName, "FLOOD") then
		for i = 1, 5 do part(parent, "FloodGauge_" .. i, Vector3.new(1, 8, 1), CFrame.new(center + Vector3.new(-24 + i * 10, 4, 0)), Enum.Material.Metal, palette.accent) end
		sign(parent, "FloodRoute", center + Vector3.new(0, 7, 24), "HIGH WATER // USE MARKED ROUTE", palette)
	else
		sign(parent, "EvacuationBoard", center + Vector3.new(-18, 7, -24), "EVACUATION ROUTE // HIGH GROUND", palette)
		lightOn(parent, "RouteBeacon", center + Vector3.new(22, 8, 18), palette.light, 1, 26)
	end
end

local function addFairground(parent: Instance, center: Vector3, palette, regionName: string)
	if string.find(regionName, "MAIN_GATE") then
		sign(parent, "FairgroundMarquee", center + Vector3.new(0, 13, -27), "ROOKERY // LAST SHOW", palette)
		for i = 1, 4 do lightOn(parent, "GateBulb_" .. i, center + Vector3.new(-18 + i * 12, 10, 12), palette.light, 0.7, 16) end
	elseif string.find(regionName, "MIDWAY") then
		for i = 1, 5 do
			local x = -24 + i * 10
			part(parent, "TicketBooth_" .. i, Vector3.new(7, 7, 7), CFrame.new(center + Vector3.new(x, 3.5, 18)), Enum.Material.WoodPlanks, palette.secondary)
			part(parent, "BoothCanopy_" .. i, Vector3.new(9, 1.5, 9), CFrame.new(center + Vector3.new(x, 8, 18)), Enum.Material.Fabric, if i % 2 == 0 then palette.accent else palette.primary)
			lightOn(parent, "MarqueeLamp_" .. i, center + Vector3.new(x, 10, 12), palette.light, 0.65, 14)
		end
	elseif string.find(regionName, "MIRROR") then
		for i = 1, 4 do
			part(parent, "MirrorPanel_" .. i, Vector3.new(1, 12, 8), CFrame.new(center + Vector3.new(-21 + i * 11, 6, -20)) * CFrame.Angles(0, math.rad(i * 13), 0), Enum.Material.Glass, palette.light)
		end
	elseif string.find(regionName, "CAROUSEL") then
		for i = 1, 6 do lightOn(parent, "RideBulb_" .. i, center + Vector3.new(math.cos(math.rad(i * 60)) * 16, 9, math.sin(math.rad(i * 60)) * 16), palette.light, 0.55, 12) end
	elseif string.find(regionName, "SERVICE") then
		for i = 1, 4 do part(parent, "PropCrate_" .. i, Vector3.new(7, 5, 6), CFrame.new(center + Vector3.new(-18 + i * 10, 2.5, 18)), Enum.Material.WoodPlanks, palette.secondary) end
	elseif string.find(regionName, "MAINTENANCE") then
		pipe(parent, "FairgroundPowerCable", center, Vector3.new(0, 8, -18), 30, palette)
		lightOn(parent, "TunnelExitLight", center + Vector3.new(0, 7, 23), palette.light, 0.8, 20)
	elseif string.find(regionName, "FIRST_AID") then
		sign(parent, "FirstAidSign", center + Vector3.new(0, 8, -22), "FIRST AID // SAFE ASSEMBLY", palette)
		lightOn(parent, "AidLamp", center + Vector3.new(18, 7, 18), palette.light, 0.8, 22)
	else
		sign(parent, "PerimeterSign", center + Vector3.new(0, 8, -22), "PERIMETER // EVACUATION GATE", palette)
		lightOn(parent, "GateBeacon", center + Vector3.new(20, 9, 18), palette.light, 1, 28)
	end
end

local function addFoundry(parent: Instance, center: Vector3, palette, regionName: string)
	if string.find(regionName, "FURNACE") or string.find(regionName, "PUMP_COOLING") then
		for i = 1, 4 do pipe(parent, "CoolingPipe_" .. i, center, Vector3.new(-20 + i * 10, 10 + (i % 2) * 4, -18), 28, palette) end
		for i = 1, 3 do
			local tank = part(parent, "PressureTank_" .. i, Vector3.new(9, 15, 9), CFrame.new(center + Vector3.new(-18 + i * 18, 7.5, -25)), Enum.Material.Metal, palette.primary, Enum.PartType.Cylinder)
			lightOn(parent, "TankWarning_" .. i, tank.Position + Vector3.new(0, 9, 0), palette.light, 0.8, 16)
		end
	elseif string.find(regionName, "CASTING") then
		for i = 1, 4 do part(parent, "CastingCrate_" .. i, Vector3.new(8, 6, 8), CFrame.new(center + Vector3.new(-20 + i * 10, 3, 18)), Enum.Material.DiamondPlate, palette.secondary) end
	elseif string.find(regionName, "RECEIVING") or string.find(regionName, "SHIPPING") then
		for i = 1, 4 do part(parent, "CargoCrate_" .. i, Vector3.new(8, 7, 8), CFrame.new(center + Vector3.new(-20 + i * 10, 3.5, 20)), Enum.Material.Metal, palette.secondary) end
		sign(parent, "ShippingRoute", center + Vector3.new(0, 9, -24), "AUTHORIZED SHIPPING ROUTE", palette)
	elseif string.find(regionName, "CONTROL") then
		sign(parent, "ControlBoard", center + Vector3.new(0, 8, -22), "PLANT CONTROL // SAFETY SYSTEMS", palette)
		lightOn(parent, "ControlBeacon", center + Vector3.new(20, 7, 18), palette.light, 0.8, 20)
	elseif string.find(regionName, "MAINTENANCE") then
		pipe(parent, "MaintenanceConduit", center, Vector3.new(0, 8, -18), 32, palette)
	else
		sign(parent, "BreakRoomSign", center + Vector3.new(0, 8, -22), "BREAK ROOM // FIRST AID", palette)
	end
end

local function addRidge(parent: Instance, center: Vector3, palette, rng: Random, regionName: string)
	if string.find(regionName, "CAMPGROUND") or string.find(regionName, "RANGER") then
		for i = 1, 4 do tree(parent, center + Vector3.new(rng:NextNumber(-9, 9), 0, rng:NextNumber(-8, 8)), i, palette) end
	end
	if string.find(regionName, "WATER_TANK") then
		pipe(parent, "WaterMain", center, Vector3.new(0, 4, -22), 32, palette)
		for i = 1, 3 do part(parent, "WaterValve_" .. i, Vector3.new(4, 4, 4), CFrame.new(center + Vector3.new(-12 + i * 10, 2, 18)), Enum.Material.Metal, palette.light) end
	elseif string.find(regionName, "FIREBREAK") then
		for i = 1, 6 do part(parent, "FirebreakStake_" .. i, Vector3.new(1, 7, 1), CFrame.new(center + Vector3.new(-25 + i * 10, 3.5, 18)), Enum.Material.Wood, palette.accent) end
	elseif string.find(regionName, "QUARRY") then
		for i = 1, 4 do
			local rock = part(parent, "RidgeBoulder_" .. i, Vector3.new(9 + i, 6 + (i % 2) * 3, 8 + i), CFrame.new(center + Vector3.new(-23 + i * 12, 3, 22)), Enum.Material.Rock, palette.secondary, Enum.PartType.Ball)
			rock.Orientation = Vector3.new(i * 7, i * 19, i * 11)
		end
	elseif string.find(regionName, "LOOKOUT") then
		sign(parent, "LookoutSign", center + Vector3.new(0, 8, -22), "LOOKOUT // FIRE OBSERVATION", palette)
		lightOn(parent, "LookoutBeacon", center + Vector3.new(20, 10, 18), palette.light, 1, 30)
	elseif string.find(regionName, "RIDGE_ROAD") or string.find(regionName, "EVAC_STAGING") then
		sign(parent, "FireEvacuationSign", center + Vector3.new(0, 8, 25), "FIRE RESPONSE // KEEP ROUTE CLEAR", palette)
		lightOn(parent, "EmergencyBeacon", center + Vector3.new(22, 10, -18), palette.light, 1.1, 30)
	elseif string.find(regionName, "CAMPGROUND") then
		sign(parent, "CampgroundShelterSign", center + Vector3.new(0, 8, -22), "CAMPGROUND SHELTER // SAFE ASSEMBLY", palette)
	else
		sign(parent, "RangerStationSign", center + Vector3.new(0, 8, -22), "RANGER STATION // EMERGENCY RADIO", palette)
	end
end

local function dressMap(mapModel: Model)
	local mapId = mapModel:GetAttribute("MapId")
	local palette = PALETTES[mapId]
	if palette == nil then return 0 end
	local old = mapModel:FindFirstChild("VisualPass_PrototypeOnly")
	if old then old:Destroy() end
	local output = folder(mapModel, "VisualPass_PrototypeOnly")
	output:SetAttribute("PrototypeOnly", true)
	output:SetAttribute("RuntimeReady", false)
	output:SetAttribute("VisualPassRevision", "Visual-0.1")
	local regions = mapModel:FindFirstChild("GreyboxRegions")
	if not regions then return 0 end
	local count = 0
	local rng = Random.new(({HollowForest = 101, ForgottenValley = 202, RookeryFairgrounds = 303, AshglassFoundry = 404, CinderlineRidge = 505})[mapId])
	for _, regionFolder in ipairs(regions:GetChildren()) do
		local volume = regionFolder:FindFirstChild("RegionVolume")
		if not volume or not volume:IsA("BasePart") then
			warn("[RuinedSeasonVisualPass] Missing RegionVolume:", mapId, regionFolder.Name)
			continue
		end
		local center = volume.Position - Vector3.new(0, 22, 0)
		local regionOutput = folder(output, regionFolder.Name)
		if mapId == "HollowForest" then
			addForest(regionOutput, center, palette, rng, regionFolder.Name)
		elseif mapId == "ForgottenValley" then
			addValley(regionOutput, center, palette, regionFolder.Name)
		elseif mapId == "RookeryFairgrounds" then
			addFairground(regionOutput, center, palette, regionFolder.Name)
		elseif mapId == "AshglassFoundry" then
			addFoundry(regionOutput, center, palette, regionFolder.Name)
		elseif mapId == "CinderlineRidge" then
			addRidge(regionOutput, center, palette, rng, regionFolder.Name)
		end
		count += #regionOutput:GetDescendants()
	end
	mapModel:SetAttribute("VisualPassStatus", "PrototypeOnly")
	mapModel:SetAttribute("RuntimeReady", false)
	return count
end

local mapCount = 0
local partCount = 0
for _, child in ipairs(root:GetChildren()) do
	if child:IsA("Model") and PALETTES[child:GetAttribute("MapId")] then
		partCount += dressMap(child)
		mapCount += 1
	end
end

assert(mapCount == 5, "ExpectedExactlyFiveV1Greyboxes")
print(string.format("[RuinedSeasonVisualPass] Added %d prototype visual instances across %d maps.", partCount, mapCount))
print("This is a visual greybox pass only. Do not promote these models into ServerStorage or mark RuntimeReady.")
