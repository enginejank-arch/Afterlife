--!strict
-- AFTERLIFE | Install Five Map Greyboxes as ServerStorage Templates
-- Run from Roblox Studio Command Bar after BuildFiveMapGreyboxes.lua.
-- Installs prototype-only templates for inspection; never promotes production readiness.

local ServerStorage = game:GetService("ServerStorage")
local sourceRoot = workspace:FindFirstChild("AfterlifeGreyboxMaps")
assert(sourceRoot and sourceRoot:IsA("Folder"), "AfterlifeGreyboxMapsMissing")

local MAP_IDS = {
	"HollowForest",
	"ForgottenValley",
	"RookeryFairgrounds",
	"AshglassFoundry",
	"CinderlineRidge",
}

local REQUIRED_FOLDERS = {
	"GreyboxGeometry",
	"GreyboxBoundaries",
	"ProtectedVolumes",
	"GreyboxRegions",
	"HazardZones",
	"SurvivorSpawns",
	"ResourceSpawns",
	"ShelterZones",
	"ThreatAbilityDefinitions",
	"ObjectiveDefinitions",
	"ObjectivePoints",
	"ExtractionPoints",
}

local expectedMapIds = {}
for _, mapId in ipairs(MAP_IDS) do expectedMapIds[mapId] = true end
local seenSourceIds = {}
for _, child in ipairs(sourceRoot:GetChildren()) do
	assert(child:IsA("Model"), "UnexpectedGreyboxRootChild:" .. child.Name)
	assert(expectedMapIds[child.Name], "UnexpectedGreyboxMap:" .. child.Name)
	assert(not seenSourceIds[child.Name], "DuplicateGreyboxMap:" .. child.Name)
	seenSourceIds[child.Name] = true
end
assert(#sourceRoot:GetChildren() == #MAP_IDS, "CanonicalFiveGreyboxSetMismatch")

local targetRoot = ServerStorage:FindFirstChild("RuinedSeasonMaps")
if targetRoot == nil then
	targetRoot = Instance.new("Folder")
	targetRoot.Name = "RuinedSeasonMaps"
	targetRoot.Parent = ServerStorage
end
assert(targetRoot:IsA("Folder"), "RuinedSeasonMapsMustBeFolder")
for _, child in ipairs(targetRoot:GetChildren()) do
	assert(expectedMapIds[child.Name], "UnexpectedExistingMapTemplate:" .. child.Name)
	assert(child:IsA("Model"), "ExistingTemplateMustBeModel:" .. child.Name)
end

local sources = {}
for _, mapId in ipairs(MAP_IDS) do
	local source = sourceRoot:FindFirstChild(mapId)
	assert(source and source:IsA("Model"), "GreyboxMapMissing:" .. mapId)
	assert(source:GetAttribute("MapId") == mapId, "GreyboxMapIdentityMismatch:" .. mapId)
	assert(source:GetAttribute("PrototypeOnly") == true, "RefusingNonPrototypeSource:" .. mapId)
	assert(source:GetAttribute("RuntimeReady") == false, "RefusingRuntimeReadySource:" .. mapId)
	assert(source:GetAttribute("ManifestStatus") == "DesignOnly", "RefusingNonDesignSource:" .. mapId)
	assert(source:GetAttribute("MapVersion") == "TBD", "UnexpectedPrototypeVersion:" .. mapId)

	for _, folderName in ipairs(REQUIRED_FOLDERS) do
		local child = source:FindFirstChild(folderName)
		assert(child and child:IsA("Folder"), "RequiredTemplateFolderMissing:" .. mapId .. ":" .. folderName)
		assert(#child:GetChildren() > 0, "RequiredTemplateFolderEmpty:" .. mapId .. ":" .. folderName)
	end

	local mode = source:GetAttribute("ControllerMode")
	if mode == "EmbodiedHunter" then
		local spawn = source:FindFirstChild("ThreatSpawn")
		assert(spawn and spawn:IsA("BasePart"), "ThreatSpawnMissing:" .. mapId)
		assert(source:FindFirstChild("ControllerAnchor") == nil, "UnexpectedControllerAnchor:" .. mapId)
	elseif mode == "EnvironmentController" then
		local anchor = source:FindFirstChild("ControllerAnchor")
		assert(anchor and anchor:IsA("BasePart"), "ControllerAnchorMissing:" .. mapId)
		assert(source:FindFirstChild("ThreatSpawn") == nil, "UnexpectedThreatSpawn:" .. mapId)
	else
		error("InvalidControllerMode:" .. mapId)
	end

	local existing = targetRoot:FindFirstChild(mapId)
	if existing ~= nil then
		assert(existing:IsA("Model"), "ExistingTemplateNameCollision:" .. mapId)
		assert(existing:GetAttribute("AuthoringSource") == "AfterlifeGreybox"
			and existing:GetAttribute("PrototypeOnly") == true
			and existing:GetAttribute("RuntimeReady") == false,
			"RefusingToReplaceNonGreyboxTemplate:" .. mapId)
	end
	sources[mapId] = source
end

for _, mapId in ipairs(MAP_IDS) do
	local old = targetRoot:FindFirstChild(mapId)
	if old ~= nil then old:Destroy() end
	local template = sources[mapId]:Clone()
	template:SetAttribute("AuthoringSource", "AfterlifeGreybox")
	template:SetAttribute("PrototypeOnly", true)
	template:SetAttribute("RuntimeReady", false)
	template:SetAttribute("ManifestStatus", "DesignOnly")
	template.Parent = targetRoot
	print("INSTALLED PROTOTYPE TEMPLATE", mapId, template:GetAttribute("GreyboxRevision"))
end

print("Five prototype-only map templates installed under ServerStorage/RuinedSeasonMaps.")
print("This does not change MapCatalog readiness, MapVersion=TBD, or MatchPlace admission.")
