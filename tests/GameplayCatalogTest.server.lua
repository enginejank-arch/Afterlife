--!strict
-- Candidate identity/catalog contract tests. These do not approve tuning or
-- prove that the catalog can initialize live match services.

local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Catalog = require(Services:WaitForChild("GameplayCatalog"))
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

local mapIds = {
	"AshglassFoundry",
	"CinderlineRidge",
	"ForgottenValley",
	"HollowForest",
	"RookeryFairgrounds",
}

run("catalog remains explicitly design-only", function()
	local readiness = Catalog.GetReadiness()
	expect(Catalog.Status, "OwnerReviewRequired", "catalog status")
	expect(Catalog.RuntimeReady, false, "runtime readiness")
	expect(Catalog.NumericTuningApproved, false, "numeric tuning")
	expect(readiness.Ready, false, "readiness report")
	expect(readiness.ItemCount, 20, "candidate item count")
end)

run("legacy identifiers normalize to canonical shared-catalog identifiers", function()
	local aliases = Catalog.GetLegacyAliases()
	local expected = {
		ITEM_WOOD = "MAT_WOOD",
		ITEM_SCRAP = "MAT_SCRAP",
		ITEM_METAL = "MAT_METAL",
		ITEM_CLOTH = "MAT_CLOTH",
		ITEM_FOOD = "SUPPLY_FOOD",
		ITEM_MEDICAL_SUPPLY = "SUPPLY_MEDICAL",
		ITEM_ELECTRICAL_COMPONENT = "MAT_ELECTRICAL",
		ITEM_FUEL_CELL = "MAT_FUEL",
		ITEM_REPAIR_KIT = "TOOL_REPAIR_KIT",
		ITEM_FIELD_MEDKIT = "SUPPLY_MEDKIT",
		ITEM_BACKUP_BATTERY = "POWER_BACKUP_BATTERY",
		ITEM_FLOOD_BARRIER_KIT = "KIT_FLOOD_BARRIER",
		ITEM_SIGNAL_BEACON_KIT = "KIT_SIGNAL_BEACON",
		ITEM_NOISE_DAMPENER_KIT = "KIT_NOISE_DAMPENER",
		ITEM_FACILITY_COMPONENT = "KIT_FACILITY_COMPONENT",
	}
	for legacyId, canonicalId in pairs(expected) do
		expect(aliases[legacyId], canonicalId, "alias " .. legacyId)
		local normalized, reason = Catalog.NormalizeItemId(legacyId)
		expect(normalized, canonicalId, "normalized " .. legacyId)
		expect(reason, nil, "reason " .. legacyId)
	end
end)

run("canonical identifiers remain idempotent", function()
	for _, itemId in ipairs(Catalog.GetItemIds()) do
		local normalized, reason = Catalog.NormalizeItemId(itemId)
		expect(normalized, itemId, "canonical " .. itemId)
		expect(reason, nil, "reason " .. itemId)
	end
end)

run("unknown and malformed item identifiers are rejected", function()
	local normalized, reason = Catalog.NormalizeItemId("ITEM_NOT_REAL")
	expect(normalized, nil, "unknown item")
	expect(reason, "UnknownItemId", "unknown reason")
	normalized, reason = Catalog.NormalizeItemId("")
	expect(normalized, nil, "empty item")
	expect(reason, "InvalidItemId", "empty reason")
end)

run("all five map resource projections normalize without inventing runtime fields", function()
	for _, mapId in ipairs(mapIds) do
		local manifest = MapManifestCatalog.Get(mapId)
		local candidates, reason = Catalog.GetResourceCandidates(mapId, manifest.Resources)
		expect(reason, nil, mapId .. " reason")
		expect(typeof(candidates), "table", mapId .. " candidates")
		expect(#candidates > 0, true, mapId .. " has resources")
		for _, candidate in ipairs(candidates) do
			expect(typeof(candidate.CandidateNodeId), "string", "stable candidate id")
			expect(candidate.Status, "DesignOnly", "candidate status")
			expect(candidate.Quantity, nil, "quantity remains unapproved")
			expect(candidate.Instance, nil, "world instance remains unauthored")
			local item, itemReason = Catalog.GetItemCandidate(candidate.ItemId)
			expect(itemReason, nil, "candidate item reason")
			expect(item.ItemId, candidate.ItemId, "canonical item id")
		end
	end
end)

run("map-specific items cannot leak into another map", function()
	local candidates, reason = Catalog.GetResourceCandidates("RookeryFairgrounds", {
		{ ResourceId = "BAD_CACHE", RegionId = "RF_MAIN_GATE", ItemIds = { "ITEM_RESEARCH_SAMPLE" } },
	})
	expect(candidates, nil, "cross-map candidates")
	expect(reason, "ItemNotAllowedOnMap:ITEM_RESEARCH_SAMPLE", "cross-map reason")
end)

run("duplicate resource identities and duplicate normalized item ids are rejected", function()
	local candidates, reason = Catalog.GetResourceCandidates("HollowForest", {
		{ ResourceId = "HF_CACHE", RegionId = "HF_FOREST_EDGE", ItemIds = { "ITEM_WOOD", "MAT_WOOD" } },
	})
	expect(candidates, nil, "duplicate normalized item")
	expect(reason, "DuplicateResourceItem:MAT_WOOD", "duplicate reason")
	candidates, reason = Catalog.GetResourceCandidates("HollowForest", {
		{ ResourceId = "HF_CACHE", RegionId = "HF_FOREST_EDGE", ItemIds = { "MAT_WOOD" } },
		{ ResourceId = "HF_CACHE", RegionId = "HF_DEEP_WOODLAND", ItemIds = { "MAT_SCRAP" } },
	})
	expect(candidates, nil, "duplicate resource id")
	expect(reason, "InvalidResourceCandidateDefinition", "duplicate resource reason")
end)

run("unknown maps are rejected", function()
	local candidates, reason = Catalog.GetResourceCandidates("UnapprovedMap", {})
	expect(candidates, nil, "unknown map")
	expect(reason, "UnknownMap", "unknown map reason")
end)

run("runtime inventory definitions fail closed without approval", function()
	local definitions, reason = Catalog.CompileInventoryDefinitions({
		ApprovalStatus = "Approved",
		CatalogVersion = Catalog.Version,
		Items = {},
	})
	expect(definitions, nil, "definitions")
	expect(reason, "GameplayCatalogNotApproved", "runtime block reason")
end)

run("recipe and buildable IDs are stable candidate inventories", function()
	local recipes = Catalog.GetRecipeIds("HollowForest")
	local buildables = Catalog.GetBuildableIds("HollowForest")
	expect(#recipes, 6, "Hollow Forest recipes")
	expect(#buildables, 3, "Hollow Forest buildables")
	expect(Catalog.GetRecipeIds("ForgottenValley")[1], "RECIPE_FV_BACKUP_BATTERY", "sorted recipe id")
	local allBuildables = Catalog.GetBuildableIds()
	expect(#allBuildables, 7, "all buildable candidates")
end)

run("recipe and buildable compilers remain blocked pending approval", function()
	local approval = {
		ApprovalStatus = "Approved",
		CatalogVersion = Catalog.Version,
		Recipes = {},
		Buildables = {},
	}
	local recipes, recipeReason = Catalog.CompileRecipeCatalog(approval, "HollowForest")
	expect(recipes, nil, "recipes")
	expect(recipeReason, "GameplayCatalogNotApproved", "recipe gate")
	local buildables, buildableReason = Catalog.CompileBuildableDefinitions(approval, "HollowForest")
	expect(buildables, nil, "buildables")
	expect(buildableReason, "GameplayCatalogNotApproved", "buildable gate")
end)

run("inventory compiler requires approved tuning and stays runtime-disabled", function()
	local definitions, reason = Catalog.CompileInventoryDefinitions({
		ApprovalStatus = "Approved",
		CatalogVersion = Catalog.Version,
		Items = {},
	})
	expect(definitions, nil, "definitions")
	expect(reason, "GameplayCatalogNotApproved", "inventory approval gate")
end)

print(string.format("GameplayCatalog self-test: %d/12 passed", passed))
