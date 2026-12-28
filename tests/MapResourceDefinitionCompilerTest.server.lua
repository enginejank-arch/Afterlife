--!strict
-- MapResourceDefinitionCompiler tests use temporary in-memory instances.
-- They do not imply authored production map templates or Studio validation.

local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Compiler = require(Services:WaitForChild("MapResourceDefinitionCompiler"))
local MapManifestCatalog = require(Services:WaitForChild("MapManifestCatalog"))
local MapCatalog = require(Services:WaitForChild("MapCatalog"))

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

local function fixture()
	local model = Instance.new("Model")
	model.Name = "CompilerTestMap"
	local folder = Instance.new("Folder")
	folder.Name = "ResourceSpawns"
	folder.Parent = model
	local part = Instance.new("Part")
	part.Name = "WoodNode"
	part.Anchored = true
	part:SetAttribute("NodeInstanceId", "HF_NODE_WOOD_01")
	part:SetAttribute("ResourceId", "HF_WOOD_CACHE")
	part:SetAttribute("ItemId", "ITEM_WOOD")
	part:SetAttribute("RegionId", "HF_FOREST_EDGE")
	part:SetAttribute("RegionId", "HF_FOREST_EDGE")
	part:SetAttribute("Quantity", 2)
	part.Parent = folder

	local context = {
		MapId = "HollowForest",
		MapVersion = "TBD",
		Model = model,
		ResourceSpawns = folder,
		VersionBundle = MapCatalog.GetVersionBundle("HollowForest"),
	}
	return model, folder, part, context
end

run("authoring compiler emits exact ResourceService tuple and canonicalizes item", function()
	local model, _, part, context = fixture()
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"), { Purpose = "Authoring" })
	expect(reason, nil, "reason")
	expect(result.Purpose, "Authoring", "purpose")
	expect(result.RuntimeReady, false, "runtime gate")
	expect(result.NodeCount, 1, "node count")
	expect(result.Definitions[1].NodeInstanceId, "HF_NODE_WOOD_01", "node id")
	expect(result.Definitions[1].ItemId, "MAT_WOOD", "canonical item id")
	expect(result.Definitions[1].Quantity, 2, "quantity")
	expect(result.Definitions[1].Instance, part, "server part instance")
	expect(result.Definitions[1].DefinitionVersion, "AUTHORING_ONLY", "authoring version")
	model:Destroy()
end)

run("node identities must be present in the map manifest", function()
	local model, _, part, context = fixture()
	part:SetAttribute("NodeInstanceId", "HF_NODE_UNREGISTERED")
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"))
	expect(result, nil, "result")
	expect(reason, "ResourceNodeIdNotInManifest:HF_NODE_UNREGISTERED", "reason")
	model:Destroy()
end)

run("resource node region must match its canonical resource group", function()
	local model, _, part, context = fixture()
	part:SetAttribute("RegionId", "HF_FACILITY_EXTERIOR")
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"))
	expect(result, nil, "result")
	expect(reason, "ResourceNodeRegionMismatch:HF_NODE_WOOD_01", "reason")
	model:Destroy()
end)

run("node identities must be present in the map manifest", function()
	local model, _, part, context = fixture()
	part:SetAttribute("NodeInstanceId", "HF_NODE_UNREGISTERED")
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"))
	expect(result, nil, "result")
	expect(reason, "ResourceNodeIdNotInManifest:HF_NODE_UNREGISTERED", "reason")
	model:Destroy()
end)

run("resource node region must match its canonical resource group", function()
	local model, _, part, context = fixture()
	part:SetAttribute("RegionId", "HF_FACILITY_EXTERIOR")
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"))
	expect(result, nil, "result")
	expect(reason, "ResourceNodeRegionMismatch:HF_NODE_WOOD_01", "reason")
	model:Destroy()
end)

run("resource IDs must be present in the map manifest", function()
	local model, _, part, context = fixture()
	part:SetAttribute("ResourceId", "HF_NOT_REGISTERED")
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"))
	expect(result, nil, "result")
	expect(reason, "ResourceIdNotInManifest:HF_NOT_REGISTERED", "reason")
	model:Destroy()
end)

run("resource nodes cannot grant items outside their resource entry", function()
	local model, _, part, context = fixture()
	part:SetAttribute("ItemId", "ITEM_MEDICAL_SUPPLY")
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"))
	expect(result, nil, "result")
	expect(reason, "ItemNotAllowedForResource:HF_WOOD_CACHE:SUPPLY_MEDICAL", "reason")
	model:Destroy()
end)

run("node identities must be unique", function()
	local model, folder, _, context = fixture()
	local second = Instance.new("Part")
	second.Name = "DuplicateWoodNode"
	second.Anchored = true
	second:SetAttribute("NodeInstanceId", "HF_NODE_WOOD_01")
	second:SetAttribute("ResourceId", "HF_WOOD_CACHE")
	second:SetAttribute("ItemId", "ITEM_WOOD")
	second:SetAttribute("RegionId", "HF_FOREST_EDGE")
	second:SetAttribute("RegionId", "HF_FOREST_EDGE")
	second:SetAttribute("Quantity", 1)
	second.Parent = folder
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"))
	expect(result, nil, "result")
	expect(reason, "DuplicateNodeInstanceId:HF_NODE_WOOD_01", "reason")
	model:Destroy()
end)

run("resource nodes must be anchored", function()
	local model, _, part, context = fixture()
	part.Anchored = false
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"))
	expect(result, nil, "result")
	expect(reason, "ResourceNodeMustBeAnchored", "reason")
	model:Destroy()
end)

run("resource yield must be explicitly authored as a positive integer", function()
	local model, _, part, context = fixture()
	part:SetAttribute("Quantity", 0)
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"))
	expect(result, nil, "result")
	expect(reason, "InvalidAuthoredResourceNodeAttributes", "reason")
	model:Destroy()
end)

run("unsupported timed respawn policy fails closed", function()
	local model, _, part, context = fixture()
	part:SetAttribute("RespawnPolicy", "Timed")
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"))
	expect(result, nil, "result")
	expect(reason, "UnsupportedResourceRespawnPolicy", "reason")
	model:Destroy()
end)

run("runtime compilation requires approved item and map version bundles", function()
	local model, _, _, context = fixture()
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"), { Purpose = "Runtime" })
	expect(result, nil, "result")
	expect(reason, "GameplayCatalogNotApproved", "reason")
	model:Destroy()
end)

run("wrong map identity is rejected", function()
	local model, _, _, context = fixture()
	context.MapId = "ForgottenValley"
	local result, reason = Compiler.Compile(context, MapManifestCatalog.Get("HollowForest"))
	expect(result, nil, "result")
	expect(reason, "InvalidMapResourceCompileContext", "reason")
	model:Destroy()
end)

print(string.format("MapResourceDefinitionCompiler self-test: %d/11 passed", passed))
