--!strict
-- MapInteractionManifestResolver stable identity and version-fencing tests.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Resolver = require(Services:WaitForChild("MapInteractionManifestResolver"))

local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual)) end
end
local function fixture()
	local model = Instance.new("Model")
	local points = Instance.new("Folder")
	points.Name = "ObjectivePoints"
	points.Parent = model
	local marker = Instance.new("Part")
	marker.Name = "NotUsedForLookup"
	marker.Anchored = true
	marker:SetAttribute("MarkerId", "INT_HF_ACCESS")
	marker.Parent = points
	local resourceSpawns = Instance.new("Folder")
	resourceSpawns.Name = "ResourceSpawns"
	local node = Instance.new("Part")
	node.Name = "ResourceNode"
	node.Anchored = true
	node:SetAttribute("NodeInstanceId", "HF_NODE_WOOD_01")
	node.Parent = resourceSpawns
	local mapData = { MapId = "HollowForest", MapVersion = "HF-V1", Model = model, ResourceSpawns = resourceSpawns, ObjectivePoints = points }
	local manifest = {
		MapId = "HollowForest", MapVersion = "HF-V1",
		Interactions = {
			INT_HF_ACCESS = {
				TargetStableId = "INT_HF_ACCESS", IntentType = "Objective",
				ObjectiveId = "HF_DISCOVER_ACCESS", ProgressAmount = 1,
				AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" },
				MaxDistance = 12, CooldownSeconds = 1,
			},
		},
	}
	return mapData, manifest, model, resourceSpawns, marker
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end

run("resolves objective marker by MarkerId and returns role/phase sets", function()
	local mapData, manifest, model, resources, marker = fixture()
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(reason, nil, "reason")
	assert(result ~= nil, "result")
	expect(result.InteractionCount, 1, "count")
	expect(result.Interactions.INT_HF_ACCESS.Instance, marker, "resolved instance")
	expect(result.Interactions.INT_HF_ACCESS.AllowedRoles.Survivor, true, "role set")
	expect(result.Interactions.INT_HF_ACCESS.AllowedPhases.Active, true, "phase set")
	model:Destroy()
	resources:Destroy()
end)

run("rejects map version mismatch", function()
	local mapData, manifest, model, resources = fixture()
	manifest.MapVersion = "HF-V2"
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(result, nil, "result")
	expect(reason, "InteractionMapIdentityMismatch", "reason")
	model:Destroy()
	resources:Destroy()
end)

run("rejects missing stable marker rather than searching by instance name", function()
	local mapData, manifest, model, resources = fixture()
	manifest.Interactions.INT_HF_ACCESS.TargetStableId = "INT_NOT_PRESENT"
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(result, nil, "result")
	expect(reason, "InteractionMarkerMissing:INT_NOT_PRESENT", "reason")
	model:Destroy()
	resources:Destroy()
end)

run("rejects objective marker outside ObjectivePoints", function()
	local mapData, manifest, model, resources = fixture()
	local marker = model:FindFirstChild("ObjectivePoints"):FindFirstChild("NotUsedForLookup")
	marker.Parent = model
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(result, nil, "result")
	expect(reason, "ObjectiveMarkerOutsideObjectivePoints:INT_HF_ACCESS", "reason")
	model:Destroy()
	resources:Destroy()
end)

run("rejects duplicate MarkerId across the active map clone", function()
	local mapData, manifest, model, resources = fixture()
	local duplicate = Instance.new("Part")
	duplicate:SetAttribute("MarkerId", "INT_HF_ACCESS")
	duplicate.Parent = model
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(result, nil, "result")
	expect(reason, "DuplicateMarkerId:INT_HF_ACCESS", "reason")
	model:Destroy()
	resources:Destroy()
end)

run("rejects two interactions targeting the same stable marker", function()
	local mapData, manifest, model, resources = fixture()
	local second = table.clone(manifest.Interactions.INT_HF_ACCESS)
	manifest.Interactions.INT_HF_ACCESS_COPY = second
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(result, nil, "result")
	expect(reason, "DuplicateInteractionTarget:INT_HF_ACCESS", "reason")
	model:Destroy()
	resources:Destroy()
end)

run("rejects invalid role and phase allowlists", function()
	local mapData, manifest, model, resources = fixture()
	manifest.Interactions.INT_HF_ACCESS.AllowedRoles = { "Client" }
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(result, nil, "result")
	expect(reason, "InvalidAllowedRoles", "reason")
	model:Destroy()
	resources:Destroy()
end)

run("resolves resource identity against server-only source node definitions", function()
	local mapData, manifest, model, resources = fixture()
	manifest.Interactions = {
		HF_NODE_WOOD_01 = {
			TargetStableId = "HF_NODE_WOOD_01", IntentType = "Resource",
			ResourceNodeId = "HF_NODE_WOOD_01",
			AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
			MaxDistance = 10, CooldownSeconds = 0,
		},
	}
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(reason, nil, "reason")
	expect(result.InteractionCount, 1, "count")
	expect(result.Interactions.HF_NODE_WOOD_01.Instance, nil, "resource instance remains service-resolved")
	model:Destroy()
	resources:Destroy()
end)

run("resolves CraftBegin and ShelterPlace stable markers", function()
	local mapData, manifest, model, resources = fixture()
	local craftingStations = Instance.new("Folder")
	craftingStations.Name = "CraftingStations"
	craftingStations.Parent = model
	local station = Instance.new("Part")
	station.Name = "Station"
	station:SetAttribute("MarkerId", "INT_HF_CRAFT_STATION")
	station.Parent = craftingStations
	local shelterPoints = Instance.new("Folder")
	shelterPoints.Name = "ShelterInteractionPoints"
	shelterPoints.Parent = model
	local shelterMarker = Instance.new("Part")
	shelterMarker.Name = "ShelterAnchor"
	shelterMarker:SetAttribute("MarkerId", "INT_HF_SHELTER_PLACE")
	shelterMarker.Parent = shelterPoints
	manifest.Interactions = {
		INT_HF_CRAFT_STATION = {
			TargetStableId = "INT_HF_CRAFT_STATION", IntentType = "CraftBegin",
			RecipeId = "RECIPE_TEST", StationContext = { StationTag = "TEST_STATION" },
			AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
			MaxDistance = 10, CooldownSeconds = 1,
		},
		INT_HF_SHELTER_PLACE = {
			TargetStableId = "INT_HF_SHELTER_PLACE", IntentType = "ShelterPlace",
			BuildableId = "KIT_TEST", Placement = { ZoneId = "TEST_ZONE" },
			AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
			MaxDistance = 10, CooldownSeconds = 1,
		},
	}
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(reason, nil, "reason")
	expect(result.Interactions.INT_HF_CRAFT_STATION.Instance, station, "craft station instance")
	expect(result.Interactions.INT_HF_SHELTER_PLACE.Instance, shelterMarker, "shelter marker instance")
	expect(result.Interactions.INT_HF_SHELTER_PLACE.BuildableId, "KIT_TEST", "buildable identity")
	model:Destroy()
	resources:Destroy()
end)

run("rejects CraftBegin without station context", function()
	local mapData, manifest, model, resources = fixture()
	manifest.Interactions = {
		INT_HF_CRAFT_STATION = {
			TargetStableId = "INT_HF_ACCESS", IntentType = "CraftBegin", RecipeId = "RECIPE_TEST",
			AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
			MaxDistance = 10, CooldownSeconds = 1,
		},
	}
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(result, nil, "result")
	expect(reason, "InvalidCraftInteraction:INT_HF_CRAFT_STATION", "reason")
	model:Destroy()
	resources:Destroy()
end)

run("rejects ShelterPlace without BuildableId", function()
	local mapData, manifest, model, resources = fixture()
	manifest.Interactions = {
		INT_HF_SHELTER_PLACE = {
			TargetStableId = "INT_HF_ACCESS", IntentType = "ShelterPlace",
			AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
			MaxDistance = 10, CooldownSeconds = 1,
		},
	}
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(result, nil, "result")
	expect(reason, "InvalidShelterInteraction:INT_HF_SHELTER_PLACE", "reason")
	model:Destroy()
	resources:Destroy()
end)

run("rejects missing server-only resource node identity", function()
	local mapData, manifest, model, resources = fixture()
	manifest.Interactions = {
		HF_NODE_MISSING = {
			TargetStableId = "HF_NODE_MISSING", IntentType = "Resource",
			ResourceNodeId = "HF_NODE_MISSING",
			AllowedRoles = { "Survivor" }, AllowedPhases = { "Active" },
			MaxDistance = 10, CooldownSeconds = 0,
		},
	}
	local result, reason = Resolver.Resolve(mapData, manifest)
	expect(result, nil, "result")
	expect(reason, "ResourceNodeReferenceMissing:HF_NODE_MISSING", "reason")
	model:Destroy()
	resources:Destroy()
end)

print(string.format("MapInteractionManifestResolver self-test: %d/12 passed", passed))
