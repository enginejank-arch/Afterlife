--!strict
-- Deterministic schema tests for ResourceService. Not executed automatically.
local services = game:GetService("ServerScriptService"):FindFirstChild("AfterlifeServices")
if services == nil then
	services = game:GetService("ServerScriptService"):WaitForChild("Afterlife"):WaitForChild("Services")
end
local ResourceService = require(services:WaitForChild("ResourceService"))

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
local function validNode()
	return {
		NodeInstanceId = "FV_RESIDENTIAL_WOOD_01",
		NodeId = "NODE_WOOD_PILE",
		RegionId = "FV_RESIDENTIAL_DISTRICT",
		InteractionRadius = 8,
		AllowedPhases = { "Active", "Preparation" },
		Outputs = { { ItemId = "ITEM_WOOD", Quantity = 3 } },
	}
end

run("valid authored node definition is normalized", function()
	local result, reason = ResourceService.ValidateNodeDefinition(
		validNode(), { "FV_RESIDENTIAL_DISTRICT" }
	)
	expect(reason, nil, "reason")
	expect(result.NodeInstanceId, "FV_RESIDENTIAL_WOOD_01", "node id")
	expect(#result.AllowedPhases, 2, "phase count")
	expect(result.Outputs[1].ItemId, "ITEM_WOOD", "output item")
end)

run("unknown resource region is rejected", function()
	local result, reason = ResourceService.ValidateNodeDefinition(
		validNode(), { "FV_UTILITY_DISTRICT" }
	)
	expect(result, nil, "result")
	expect(reason, "InvalidResourceNodeRegion", "reason")
end)

run("missing numeric tuning is rejected instead of defaulted", function()
	local definition = validNode()
	definition.InteractionRadius = nil
	local result, reason = ResourceService.ValidateNodeDefinition(
		definition, { "FV_RESIDENTIAL_DISTRICT" }
	)
	expect(result, nil, "result")
	expect(reason, "InvalidResourceInteractionRadius", "reason")
end)

run("non-finite interaction radius is rejected", function()
	local definition = validNode()
	definition.InteractionRadius = 0 / 0
	local result, reason = ResourceService.ValidateNodeDefinition(
		definition, { "FV_RESIDENTIAL_DISTRICT" }
	)
	expect(result, nil, "result")
	expect(reason, "InvalidResourceInteractionRadius", "reason")
end)

run("unsupported phases are rejected", function()
	local definition = validNode()
	definition.AllowedPhases = { "Lobby" }
	local result, reason = ResourceService.ValidateNodeDefinition(
		definition, { "FV_RESIDENTIAL_DISTRICT" }
	)
	expect(result, nil, "result")
	expect(reason, "UnsupportedValue", "reason")
end)

run("duplicate phases are rejected", function()
	local definition = validNode()
	definition.AllowedPhases = { "Active", "Active" }
	local result, reason = ResourceService.ValidateNodeDefinition(
		definition, { "FV_RESIDENTIAL_DISTRICT" }
	)
	expect(result, nil, "result")
	expect(reason, "DuplicateStringArrayValue", "reason")
end)

run("duplicate item outputs aggregate deterministically", function()
	local normalized, reason = ResourceService.NormalizeOutputs({
		{ ItemId = "ITEM_WOOD", Quantity = 2 },
		{ ItemId = "ITEM_SCRAP", Quantity = 1 },
		{ ItemId = "ITEM_WOOD", Quantity = 3 },
	})
	expect(reason, nil, "reason")
	expect(#normalized, 2, "normalized output count")
	expect(normalized[1].ItemId, "ITEM_SCRAP", "sorted item")
	expect(normalized[2].Quantity, 5, "aggregated quantity")
end)

run("invalid output quantities are rejected", function()
	local normalized, reason = ResourceService.NormalizeOutputs({
		{ ItemId = "ITEM_WOOD", Quantity = 1.5 },
	})
	expect(normalized, nil, "normalized")
	expect(reason, "InvalidResourceOutputLine", "reason")
end)

run("empty output transactions are rejected", function()
	local normalized, reason = ResourceService.NormalizeOutputs({})
	expect(normalized, nil, "normalized")
	expect(reason, "InvalidResourceOutputs", "reason")
end)

run("duplicate node instance identity is rejected", function()
	local definition = validNode()
	local result, reason = ResourceService.ValidateNodeDefinitions(
		{ definition, table.clone(definition) },
		{ "FV_RESIDENTIAL_DISTRICT" }
	)
	expect(result, nil, "result")
	expect(reason, "DuplicateResourceNodeInstanceId", "reason")
end)

run("sparse node manifests are rejected", function()
	local definition = validNode()
	local result, reason = ResourceService.ValidateNodeDefinitions(
		{ [1] = definition, [3] = table.clone(definition) },
		{ "FV_RESIDENTIAL_DISTRICT" }
	)
	expect(result, nil, "result")
	expect(reason, "InvalidResourceNodes", "reason")
end)

run("design-only manifest cannot initialize runtime collection", function()
	local ok, reason = ResourceService.ValidateProductionManifestHeader(
		{ MapId = "ForgottenValley", MapVersion = 1 },
		{
			MapId = "ForgottenValley", MapVersion = 1,
			ManifestStatus = "DesignOnly", RuntimeReady = false,
			NumericTuningApproved = false, Purpose = "Authoring", VersionBundle = {},
		}
	)
	expect(ok, false, "valid")
	expect(reason, "ResourceManifestNotProductionReady", "reason")
end)

run("manifest map identity must match the admitted match", function()
	local ok, reason = ResourceService.ValidateProductionManifestHeader(
		{ MapId = "ForgottenValley", MapVersion = 2 },
		{
			MapId = "HollowForest", MapVersion = 1,
			ManifestStatus = "Approved", RuntimeReady = true,
			NumericTuningApproved = true, Purpose = "Production", VersionBundle = {},
		}
	)
	expect(ok, false, "valid")
	expect(reason, "ManifestIdentityMismatch", "reason")
end)

run("only matching approved production manifest header is accepted", function()
	local ok, reason = ResourceService.ValidateProductionManifestHeader(
		{ MapId = "ForgottenValley", MapVersion = 1 },
		{
			MapId = "ForgottenValley", MapVersion = 1,
			ManifestStatus = "Approved", RuntimeReady = true,
			NumericTuningApproved = true, Purpose = "Production", VersionBundle = {},
		}
	)
	expect(ok, true, "valid")
	expect(reason, nil, "reason")
end)

run("manifest map version must match the admitted match", function()
	local ok, reason = ResourceService.ValidateProductionManifestHeader(
		{ MapId = "ForgottenValley", MapVersion = 2 },
		{
			MapId = "ForgottenValley", MapVersion = 1,
			ManifestStatus = "Approved", RuntimeReady = true,
			NumericTuningApproved = true, Purpose = "Production", VersionBundle = {},
		}
	)
	expect(ok, false, "valid")
	expect(reason, "ManifestIdentityMismatch", "reason")
end)

print(string.format("ResourceService schema self-test: %d/14 passed", passed))
