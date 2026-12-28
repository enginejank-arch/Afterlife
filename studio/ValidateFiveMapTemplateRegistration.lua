--!strict
-- AFTERLIFE | Validate Five Map ServerStorage Template Registration
-- Run from Roblox Studio Command Bar after the prototype installer.

local ServerStorage = game:GetService("ServerStorage")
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

local root = ServerStorage:FindFirstChild("RuinedSeasonMaps")
assert(root and root:IsA("Folder"), "RuinedSeasonMapsMissing")
local expected = {}
for _, id in ipairs(MAP_IDS) do expected[id] = true end
local found = {}

for _, child in ipairs(root:GetChildren()) do
	assert(child:IsA("Model"), "UnexpectedTemplateChild:" .. child.Name)
	assert(expected[child.Name], "UnexpectedMapTemplate:" .. child.Name)
	assert(not found[child.Name], "DuplicateMapTemplate:" .. child.Name)
	found[child.Name] = true
end

for _, mapId in ipairs(MAP_IDS) do
	local model = root:FindFirstChild(mapId)
	assert(model and model:IsA("Model"), "MapTemplateMissing:" .. mapId)
	assert(model:GetAttribute("MapId") == mapId, "MapTemplateIdentityMismatch:" .. mapId)
	assert(model:GetAttribute("AuthoringSource") == "AfterlifeGreybox", "MapTemplateAuthoringSourceMismatch:" .. mapId)
	assert(model:GetAttribute("PrototypeOnly") == true, "PrototypeOnlyFlagMissing:" .. mapId)
	assert(model:GetAttribute("RuntimeReady") == false, "RuntimeReadyMustRemainFalse:" .. mapId)
	assert(model:GetAttribute("ManifestStatus") == "DesignOnly", "ManifestMustRemainDesignOnly:" .. mapId)
	assert(model:GetAttribute("MapVersion") == "TBD", "MapVersionMustRemainTBD:" .. mapId)

	for _, folderName in ipairs(REQUIRED_FOLDERS) do
		local folder = model:FindFirstChild(folderName)
		assert(folder and folder:IsA("Folder") and #folder:GetChildren() > 0,
			"TemplateContentMissing:" .. mapId .. ":" .. folderName)
	end
	assert(#model.SurvivorSpawns:GetChildren() == 11, "SurvivorSpawnCountMismatch:" .. mapId)
	assert(#model.ProtectedVolumes:GetChildren() == 2, "ProtectedVolumeCountMismatch:" .. mapId)
	assert(#model.ObjectivePoints:GetChildren() == 6, "ObjectiveInteractionCountMismatch:" .. mapId)
	assert(#model.ExtractionPoints:GetChildren() == 1, "ExtractionPointCountMismatch:" .. mapId)

	local mode = model:GetAttribute("ControllerMode")
	if mode == "EmbodiedHunter" then
		assert(model:FindFirstChild("ThreatSpawn") and model.ThreatSpawn:IsA("BasePart"), "ThreatSpawnMissing:" .. mapId)
		assert(model:FindFirstChild("ControllerAnchor") == nil, "UnexpectedControllerAnchor:" .. mapId)
	elseif mode == "EnvironmentController" then
		assert(model:FindFirstChild("ControllerAnchor") and model.ControllerAnchor:IsA("BasePart"), "ControllerAnchorMissing:" .. mapId)
		assert(model:FindFirstChild("ThreatSpawn") == nil, "UnexpectedThreatSpawn:" .. mapId)
	else
		error("InvalidControllerMode:" .. mapId)
	end
	print("PASS TEMPLATE REGISTRATION", mapId)
end

assert(#root:GetChildren() == #MAP_IDS, "CanonicalFiveMapTemplateSetMismatch")
print("PASS: all five canonical ServerStorage templates are registered as design-only prototypes.")
