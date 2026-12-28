--!strict
-- Deterministic recipe/catalog schema tests. Not executed automatically.
local services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local CraftingService = require(services:WaitForChild("CraftingService"))

local versionBundle = { MapVersion = "map-v1", RecipeCatalogVersion = "catalog-v1" }
local mismatchBundle = { MapVersion = "map-v2", RecipeCatalogVersion = "catalog-v1" }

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

local function validRecipe()
	return {
		RecipeId = "RECIPE_FIELD_MEDKIT",
		RecipeVersion = "v1",
		OperationSchemaVersion = 1,
		CraftMode = "InstantAtomic",
		StationType = "MedicalBench",
		AllowedPhases = { "Active" },
		AllowedRoles = { "Survivor" },
		AllowedMaps = { "ForgottenValley", "HollowForest" },
		Inputs = {
			{ ItemId = "ITEM_CLOTH", Quantity = 1 },
			{ ItemId = "ITEM_MEDICAL_SUPPLY", Quantity = 1 },
		},
		Outputs = { { ItemId = "ITEM_FIELD_MEDKIT", Quantity = 1 } },
	}
end

run("valid instant recipe normalizes", function()
	local result, reason = CraftingService.ValidateRecipeDefinition(validRecipe(), "catalog-v1")
	expect(reason, nil, "reason")
	expect(result.RecipeId, "RECIPE_FIELD_MEDKIT", "recipe")
	expect(result.CatalogVersion, "catalog-v1", "catalog version")
	expect(result.Inputs[1].ItemId, "ITEM_CLOTH", "sorted first input")
end)

run("duplicate recipe item lines aggregate deterministically", function()
	local recipe = validRecipe()
	recipe.Inputs = {
		{ ItemId = "ITEM_CLOTH", Quantity = 1 },
		{ ItemId = "ITEM_CLOTH", Quantity = 2 },
	}
	local result = CraftingService.ValidateRecipeDefinition(recipe, "catalog-v1")
	expect(result.Inputs[1].Quantity, 3, "aggregated input")
end)

run("invalid item quantities are rejected", function()
	local recipe = validRecipe()
	recipe.Outputs = { { ItemId = "ITEM_FIELD_MEDKIT", Quantity = 0 } }
	local result, reason = CraftingService.ValidateRecipeDefinition(recipe, "catalog-v1")
	expect(result, nil, "result")
	expect(reason, "InvalidRecipeItemLine", "reason")
end)

run("missing item inputs are rejected", function()
	local recipe = validRecipe()
	recipe.Inputs = {}
	local result, reason = CraftingService.ValidateRecipeDefinition(recipe, "catalog-v1")
	expect(result, nil, "result")
	expect(reason, "InvalidRecipeItemLines", "reason")
end)

run("timed crafting is rejected from the V1 atomic lane", function()
	local recipe = validRecipe()
	recipe.CraftMode = "Timed"
	local result, reason = CraftingService.ValidateRecipeDefinition(recipe, "catalog-v1")
	expect(result, nil, "result")
	expect(reason, "UnsupportedCraftMode", "reason")
end)

run("unsupported phase is rejected", function()
	local recipe = validRecipe()
	recipe.AllowedPhases = { "Lobby" }
	local result, reason = CraftingService.ValidateRecipeDefinition(recipe, "catalog-v1")
	expect(result, nil, "result")
	expect(reason, "UnsupportedValue", "reason")
end)

run("duplicate role values are rejected", function()
	local recipe = validRecipe()
	recipe.AllowedRoles = { "Survivor", "Survivor" }
	local result, reason = CraftingService.ValidateRecipeDefinition(recipe, "catalog-v1")
	expect(result, nil, "result")
	expect(reason, "DuplicateStringArrayValue", "reason")
end)

run("missing station type is rejected", function()
	local recipe = validRecipe()
	recipe.StationType = nil
	local result, reason = CraftingService.ValidateRecipeDefinition(recipe, "catalog-v1")
	expect(result, nil, "result")
	expect(reason, "InvalidRecipeIdentity", "reason")
end)

run("unsupported operation schema is rejected", function()
	local recipe = validRecipe()
	recipe.OperationSchemaVersion = 99
	local result, reason = CraftingService.ValidateRecipeDefinition(recipe, "catalog-v1")
	expect(result, nil, "result")
	expect(reason, "UnsupportedOperationSchemaVersion", "reason")
end)

run("duplicate recipe identifiers are rejected", function()
	local recipe = validRecipe()
	local result, reason = CraftingService.ValidateRecipeCatalog({
		CatalogVersion = "catalog-v1",
		Recipes = { recipe, table.clone(recipe) },
	})
	expect(result, nil, "result")
	expect(reason, "DuplicateRecipeId", "reason")
end)

run("design-only recipe catalog cannot be admitted", function()
	local ok, reason = CraftingService.ValidateProductionManifestHeader(
		{ MapId = "ForgottenValley", MapVersion = "map-v1", MapVersionBundle = versionBundle },
		{
			MapId = "ForgottenValley", MapVersion = "map-v1", VersionBundle = versionBundle,
			CatalogStatus = "DesignOnly", RuntimeReady = false,
			NumericTuningApproved = false, Purpose = "Authoring",
			SchemaVersion = 1, CatalogVersion = "catalog-v1", VersionBundle = versionBundle,
		}
	)
	expect(ok, false, "valid")
	expect(reason, "RecipeCatalogNotProductionReady", "reason")
end)

run("recipe catalog map identity must match", function()
	local ok, reason = CraftingService.ValidateProductionManifestHeader(
		{ MapId = "ForgottenValley", MapVersion = "map-v2", MapVersionBundle = mismatchBundle },
		{
			MapId = "ForgottenValley", MapVersion = "map-v1", VersionBundle = versionBundle,
			CatalogStatus = "Approved", RuntimeReady = true,
			NumericTuningApproved = true, Purpose = "Production",
			SchemaVersion = 1, CatalogVersion = "catalog-v1", VersionBundle = versionBundle,
		}
	)
	expect(ok, false, "valid")
	expect(reason, "RecipeManifestIdentityMismatch", "reason")
end)

run("approved production recipe catalog is accepted", function()
	local ok, reason = CraftingService.ValidateProductionManifestHeader(
		{ MapId = "ForgottenValley", MapVersion = "map-v1", MapVersionBundle = versionBundle },
		{
			MapId = "ForgottenValley", MapVersion = "map-v1", VersionBundle = versionBundle,
			CatalogStatus = "Approved", RuntimeReady = true,
			NumericTuningApproved = true, Purpose = "Production",
			SchemaVersion = 1, CatalogVersion = "catalog-v1", VersionBundle = versionBundle,
		}
	)
	expect(ok, true, "valid")
	expect(reason, nil, "reason")
end)

run("empty item lines cannot be normalized", function()
	local result, reason = CraftingService.NormalizeItemLines({})
	expect(result, nil, "result")
	expect(reason, "InvalidRecipeItemLines", "reason")
end)

run("status query leaves a Ready preview non-reconciling", function()
	expect(CraftingService.GetNonReconcileStatus("Ready"), "Ready", "ready preview status")
end)

run("successful status is reported as already applied without a new commit", function()
	expect(CraftingService.GetNonReconcileStatus("Succeeded"), "AlreadyApplied", "successful status")
end)

run("terminal rejection remains terminal", function()
	expect(CraftingService.GetNonReconcileStatus("Rejected"), "Rejected", "rejected status")
end)

run("pending operations remain eligible for transaction reconciliation", function()
	expect(CraftingService.GetNonReconcileStatus("Pending"), nil, "pending status")
end)

print(string.format("CraftingService schema self-test: %d/18 passed", passed))
