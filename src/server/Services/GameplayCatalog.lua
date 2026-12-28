--!strict
-- AFTERLIFE | GameplayCatalog
-- Canonical identity layer for the current candidate item/recipe/buildable bank.
--
-- This deliberately separates stable identifiers from balance data. The
-- gameplay services require positive weights, stack limits, quantities, recipes
-- and buildable health. Those are not approved in the current vault contracts,
-- so this module does NOT manufacture them or return production definitions.

local Catalog = {}

Catalog.Version = "AFTERLIFE_ITEM_CATALOG_CANDIDATES_V1"
Catalog.Status = "OwnerReviewRequired"
Catalog.RuntimeReady = false
Catalog.NumericTuningApproved = false

local ALL_MAPS = table.freeze({
	HollowForest = true,
	ForgottenValley = true,
	RookeryFairgrounds = true,
	AshglassFoundry = true,
	CinderlineRidge = true,
})

local function mapSet(...)
	local result = {}
	for _, mapId in ipairs({ ... }) do result[mapId] = true end
	return table.freeze(result)
end

local itemCandidates = {
	MAT_WOOD = { Category = "Material", DisplayName = "Wood", AllowedMaps = ALL_MAPS },
	MAT_SCRAP = { Category = "Material", DisplayName = "Scrap", AllowedMaps = ALL_MAPS },
	MAT_METAL = { Category = "Material", DisplayName = "Metal", AllowedMaps = ALL_MAPS },
	MAT_CLOTH = { Category = "Material", DisplayName = "Cloth", AllowedMaps = ALL_MAPS },
	SUPPLY_FOOD = { Category = "Supply", DisplayName = "Food", AllowedMaps = ALL_MAPS },
	SUPPLY_MEDICAL = { Category = "Supply", DisplayName = "Medical Supplies", AllowedMaps = ALL_MAPS },
	MAT_ELECTRICAL = { Category = "Material", DisplayName = "Electrical Components", AllowedMaps = ALL_MAPS },
	MAT_FUEL = { Category = "Material", DisplayName = "Fuel Cell", AllowedMaps = mapSet("ForgottenValley", "AshglassFoundry") },
	TOOL_REPAIR_KIT = { Category = "Tool", DisplayName = "Repair Kit", AllowedMaps = mapSet("AshglassFoundry", "CinderlineRidge") },
	SUPPLY_MEDKIT = { Category = "Consumable", DisplayName = "Field Medkit", AllowedMaps = ALL_MAPS },
	POWER_BACKUP_BATTERY = { Category = "Utility", DisplayName = "Backup Battery", AllowedMaps = mapSet("HollowForest", "ForgottenValley") },

	KIT_FLOOD_BARRIER = { Category = "BuildableKit", DisplayName = "Flood Barrier Kit", AllowedMaps = mapSet("ForgottenValley") },
	KIT_SIGNAL_BEACON = { Category = "BuildableKit", DisplayName = "Signal Beacon Kit", AllowedMaps = mapSet("ForgottenValley") },
	KIT_EMERGENCY_LIGHT = { Category = "BuildableKit", DisplayName = "Emergency Light Kit", AllowedMaps = mapSet("ForgottenValley") },
	KIT_REINFORCED_SHELTER = { Category = "BuildableKit", DisplayName = "Reinforced Shelter Kit", AllowedMaps = mapSet("ForgottenValley") },
	ITEM_RESEARCH_SAMPLE = { Category = "Collectible", DisplayName = "Research Sample", AllowedMaps = mapSet("HollowForest") },
	ITEM_NOISE_DECOY = { Category = "Utility", DisplayName = "Noise Decoy", AllowedMaps = mapSet("HollowForest") },
	KIT_FACILITY_COMPONENT = { Category = "Material", DisplayName = "Facility Component", AllowedMaps = mapSet("HollowForest") },
	KIT_NOISE_DAMPENER = { Category = "BuildableKit", DisplayName = "Noise Dampener Kit", AllowedMaps = mapSet("HollowForest") },
	KIT_CONCEALED_SHELTER = { Category = "BuildableKit", DisplayName = "Concealed Shelter Kit", AllowedMaps = mapSet("HollowForest") },
}

-- Legacy identifiers in the first code projection / Research 63. They remain
-- accepted at content-ingestion boundaries but are normalized before inventory.
local legacyAliases = {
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

local recipeCandidates = {
	RECIPE_FV_REPAIR_KIT = { MapIds = ALL_MAPS, Status = "Draft" },
	RECIPE_FV_BACKUP_BATTERY = { MapIds = mapSet("ForgottenValley", "HollowForest"), Status = "Draft" },
	RECIPE_FV_FLOOD_BARRIER = { MapIds = mapSet("ForgottenValley"), Status = "Draft" },
	RECIPE_FV_SIGNAL_BEACON = { MapIds = mapSet("ForgottenValley"), Status = "Draft" },
	RECIPE_FV_EMERGENCY_LIGHT = { MapIds = mapSet("ForgottenValley"), Status = "Draft" },
	RECIPE_FV_REINFORCED_SHELTER = { MapIds = mapSet("ForgottenValley"), Status = "Draft" },
	RECIPE_HF_FACILITY_COMPONENT = { MapIds = mapSet("HollowForest"), Status = "Draft" },
	RECIPE_HF_NOISE_DECOY = { MapIds = mapSet("HollowForest"), Status = "Draft" },
	RECIPE_HF_NOISE_DAMPENER = { MapIds = mapSet("HollowForest"), Status = "Draft" },
	RECIPE_HF_CONCEALED_SHELTER = { MapIds = mapSet("HollowForest"), Status = "Draft" },
}

local buildableCandidates = {
	KIT_FLOOD_BARRIER = { MapIds = mapSet("ForgottenValley"), Status = "Draft" },
	KIT_SIGNAL_BEACON = { MapIds = mapSet("ForgottenValley"), Status = "Draft" },
	KIT_EMERGENCY_LIGHT = { MapIds = mapSet("ForgottenValley"), Status = "Draft" },
	KIT_REINFORCED_SHELTER = { MapIds = mapSet("ForgottenValley"), Status = "Draft" },
	ITEM_NOISE_DECOY = { MapIds = mapSet("HollowForest"), Status = "Draft" },
	KIT_NOISE_DAMPENER = { MapIds = mapSet("HollowForest"), Status = "Draft" },
	KIT_CONCEALED_SHELTER = { MapIds = mapSet("HollowForest"), Status = "Draft" },
}

local function sortedKeys(source: {[string]: any}): {string}
	local result = {}
	for key in pairs(source) do table.insert(result, key) end
	table.sort(result)
	return result
end

local function safeCopy(source: any): any
	if typeof(source) ~= "table" then return source end
	local result = {}
	for key, value in pairs(source) do
		if key == "AllowedMaps" or key == "MapIds" then
			result[key] = table.clone(value)
		else
			result[key] = safeCopy(value)
		end
	end
	return result
end

function Catalog.GetItemIds(): {string}
	return sortedKeys(itemCandidates)
end

function Catalog.GetLegacyAliases(): {[string]: string}
	return table.clone(legacyAliases)
end

function Catalog.NormalizeItemId(itemId: string): (string?, string?)
	if typeof(itemId) ~= "string" or itemId == "" then return nil, "InvalidItemId" end
	local canonicalId = legacyAliases[itemId] or itemId
	if itemCandidates[canonicalId] == nil then return nil, "UnknownItemId" end
	return canonicalId, nil
end

function Catalog.GetItemCandidate(itemId: string)
	local canonicalId, reason = Catalog.NormalizeItemId(itemId)
	if canonicalId == nil then return nil, reason end
	local candidate = safeCopy(itemCandidates[canonicalId])
	candidate.ItemId = canonicalId
	candidate.CatalogVersion = Catalog.Version
	candidate.Status = Catalog.Status
	candidate.RuntimeReady = false
	return candidate, nil
end

function Catalog.GetResourceCandidates(mapId: string, resourceDefinitions: any)
	if ALL_MAPS[mapId] ~= true then return nil, "UnknownMap" end
	if typeof(resourceDefinitions) ~= "table" then return nil, "ResourceDefinitionsRequired" end
	local result = {}
	local seenResourceIds = {}
	for _, resource in ipairs(resourceDefinitions) do
		if typeof(resource) ~= "table" or typeof(resource.ResourceId) ~= "string"
			or resource.ResourceId == "" or seenResourceIds[resource.ResourceId]
			or typeof(resource.RegionId) ~= "string" or resource.RegionId == ""
			or typeof(resource.ItemIds) ~= "table" or #resource.ItemIds == 0 then
			return nil, "InvalidResourceCandidateDefinition"
		end
		seenResourceIds[resource.ResourceId] = true
		local seenItems = {}
		for _, authoredId in ipairs(resource.ItemIds) do
			local canonicalId, reason = Catalog.NormalizeItemId(authoredId)
			if canonicalId == nil then return nil, reason end
			local definition = itemCandidates[canonicalId]
			if definition.AllowedMaps[mapId] ~= true then
				return nil, "ItemNotAllowedOnMap:" .. canonicalId
			end
			if seenItems[canonicalId] then return nil, "DuplicateResourceItem:" .. canonicalId end
			seenItems[canonicalId] = true
			table.insert(result, {
				ResourceId = resource.ResourceId,
				RegionId = resource.RegionId,
				ItemId = canonicalId,
				CandidateNodeId = resource.ResourceId .. ":" .. canonicalId,
				CatalogVersion = Catalog.Version,
				Status = "DesignOnly",
				Quantity = nil,
				Instance = nil,
			})
		end
	end
	table.sort(result, function(a, b) return a.CandidateNodeId < b.CandidateNodeId end)
	return result, nil
end

function Catalog.GetRecipeIds(mapId: string?): {string}
	local result = {}
	for recipeId, definition in pairs(recipeCandidates) do
		if mapId == nil or definition.MapIds[mapId] == true then
			table.insert(result, recipeId)
		end
	end
	table.sort(result)
	return result
end

function Catalog.GetBuildableIds(mapId: string?): {string}
	local result = {}
	for buildableId, definition in pairs(buildableCandidates) do
		if mapId == nil or definition.MapIds[mapId] == true then
			table.insert(result, buildableId)
		end
	end
	table.sort(result)
	return result
end

-- InventoryService cannot be constructed from identity-only candidates. This
-- function requires an explicitly approved, version-matched tuning payload and
-- remains blocked while the catalog is Draft/RuntimeReady=false.
function Catalog.CompileInventoryDefinitions(approval: any)
	if Catalog.RuntimeReady ~= true or Catalog.Status ~= "Approved"
		or Catalog.NumericTuningApproved ~= true then
		return nil, "GameplayCatalogNotApproved"
	end
	if typeof(approval) ~= "table" or approval.ApprovalStatus ~= "Approved"
		or approval.CatalogVersion ~= Catalog.Version or typeof(approval.Items) ~= "table" then
		return nil, "ApprovedItemTuningRequired"
	end

	local compiled = {}
	for itemId, candidate in pairs(itemCandidates) do
		local tuning = approval.Items[itemId]
		if typeof(tuning) ~= "table"
			or typeof(tuning.StackLimit) ~= "number" or tuning.StackLimit < 1 or tuning.StackLimit % 1 ~= 0
			or typeof(tuning.Weight) ~= "number" or tuning.Weight ~= tuning.Weight
			or tuning.Weight == math.huge or tuning.Weight == -math.huge or tuning.Weight < 0
			or typeof(tuning.MaxTransactionQuantity) ~= "number"
			or tuning.MaxTransactionQuantity < 1 or tuning.MaxTransactionQuantity % 1 ~= 0 then
			return nil, "InvalidApprovedItemTuning:" .. itemId
		end
		compiled[itemId] = {
			ItemId = itemId,
			Name = candidate.DisplayName,
			Category = candidate.Category,
			StackLimit = tuning.StackLimit,
			Weight = tuning.Weight,
			MaxTransactionQuantity = tuning.MaxTransactionQuantity,
			Usable = tuning.Usable == true,
		}
	end
	for itemId in pairs(approval.Items) do
		if itemCandidates[itemId] == nil then return nil, "UnknownApprovedItem:" .. tostring(itemId) end
	end
	return table.freeze(compiled), nil
end

function Catalog.GetReadiness()
	return {
		Ready = Catalog.RuntimeReady == true
			and Catalog.Status == "Approved"
			and Catalog.NumericTuningApproved == true,
			CatalogVersion = Catalog.Version,
			Status = Catalog.Status,
			NumericTuningApproved = Catalog.NumericTuningApproved,
			ItemCount = #Catalog.GetItemIds(),
			RecipeCount = #Catalog.GetRecipeIds(),
			BuildableCount = #Catalog.GetBuildableIds(),
			Reason = if Catalog.RuntimeReady then nil else "OwnerApprovalAndNumericTuningRequired",
	}
end

return table.freeze(Catalog)
