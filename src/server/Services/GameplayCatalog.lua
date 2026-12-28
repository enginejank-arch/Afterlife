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
			AllowedMaps = table.clone(candidate.AllowedMaps),
			Usable = tuning.Usable == true,
		}
	end
	for itemId in pairs(approval.Items) do
		if itemCandidates[itemId] == nil then return nil, "UnknownApprovedItem:" .. tostring(itemId) end
	end
	return table.freeze(compiled), nil
end

local VALID_PHASES = table.freeze({
	Preparation = true,
	Active = true,
	Escalation = true,
	FinalObjective = true,
})

local function validPositiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
		and value > 0 and value % 1 == 0
end

local function compileRecipeDefinition(recipeId: string, recipe: any, mapId: string)
	local candidate = recipeCandidates[recipeId]
	if candidate == nil or candidate.MapIds[mapId] ~= true or typeof(recipe) ~= "table" then
		return nil, "UnknownOrDisallowedRecipe:" .. recipeId
	end
	if typeof(recipe.RecipeVersion) ~= "string" or recipe.RecipeVersion == ""
		or typeof(recipe.Inputs) ~= "table" or #recipe.Inputs == 0
		or typeof(recipe.Outputs) ~= "table" or #recipe.Outputs == 0 then
		return nil, "InvalidRecipeDefinition:" .. recipeId
	end

	local function normalizeLines(lines: {any})
		local normalized = {}
		for _, line in ipairs(lines) do
			if typeof(line) ~= "table" or not validPositiveInteger(line.Quantity) then
				return nil, "InvalidRecipeLine:" .. recipeId
			end
			local itemId, itemReason = Catalog.NormalizeItemId(line.ItemId)
			if itemId == nil then return nil, itemReason .. ":" .. recipeId end
			if itemCandidates[itemId].AllowedMaps[mapId] ~= true then
				return nil, "RecipeItemNotAllowedOnMap:" .. itemId
			end
			table.insert(normalized, { ItemId = itemId, Quantity = line.Quantity })
		end
		table.sort(normalized, function(a, b)
			if a.ItemId == b.ItemId then return a.Quantity < b.Quantity end
			return a.ItemId < b.ItemId
		end)
		return normalized, nil
	end

	local inputs, inputReason = normalizeLines(recipe.Inputs)
	if inputs == nil then return nil, inputReason end
	local outputs, outputReason = normalizeLines(recipe.Outputs)
	if outputs == nil then return nil, outputReason end

	local allowedPhases = {}
	if typeof(recipe.AllowedPhases) ~= "table" then return nil, "RecipeAllowedPhasesRequired:" .. recipeId end
	for phase, enabled in pairs(recipe.AllowedPhases) do
		if VALID_PHASES[phase] ~= true or enabled ~= true then
			return nil, "InvalidRecipeAllowedPhase:" .. recipeId
		end
		allowedPhases[phase] = true
	end
	if next(allowedPhases) == nil then return nil, "RecipeAllowedPhasesEmpty:" .. recipeId end

	if recipe.RequiredStationTag ~= nil and
		(typeof(recipe.RequiredStationTag) ~= "string" or recipe.RequiredStationTag == "") then
		return nil, "InvalidRecipeStationTag:" .. recipeId
	end
	return {
		RecipeId = recipeId,
		RecipeVersion = recipe.RecipeVersion,
		DisplayName = if typeof(recipe.DisplayName) == "string" then recipe.DisplayName else recipeId,
		Description = if typeof(recipe.Description) == "string" then recipe.Description else "",
		Category = if typeof(recipe.Category) == "string" then recipe.Category else "General",
		Inputs = inputs,
		Outputs = outputs,
		AllowedPhases = allowedPhases,
		RequiredStationTag = recipe.RequiredStationTag,
	}, nil
end

function Catalog.CompileRecipeCatalog(approval: any, mapId: string)
	if Catalog.RuntimeReady ~= true or Catalog.Status ~= "Approved"
		or Catalog.NumericTuningApproved ~= true then
		return nil, "GameplayCatalogNotApproved"
	end
	if ALL_MAPS[mapId] ~= true then return nil, "UnknownMap" end
	if typeof(approval) ~= "table" or approval.ApprovalStatus ~= "Approved"
		or approval.CatalogVersion ~= Catalog.Version or typeof(approval.Recipes) ~= "table" then
		return nil, "ApprovedRecipeCatalogRequired"
	end

	local compiled = {}
	for _, recipeId in ipairs(Catalog.GetRecipeIds(mapId)) do
		local recipe, reason = compileRecipeDefinition(recipeId, approval.Recipes[recipeId], mapId)
		if recipe == nil then return nil, reason end
		compiled[recipeId] = recipe
	end
	for recipeId in pairs(approval.Recipes) do
		if recipeCandidates[recipeId] == nil or recipeCandidates[recipeId].MapIds[mapId] ~= true then
			return nil, "UnknownOrDisallowedRecipe:" .. tostring(recipeId)
		end
	end
	return table.freeze(compiled), nil
end

function Catalog.CompileBuildableDefinitions(approval: any, mapId: string)
	if Catalog.RuntimeReady ~= true or Catalog.Status ~= "Approved"
		or Catalog.NumericTuningApproved ~= true then
		return nil, "GameplayCatalogNotApproved"
	end
	if ALL_MAPS[mapId] ~= true then return nil, "UnknownMap" end
	if typeof(approval) ~= "table" or approval.ApprovalStatus ~= "Approved"
		or approval.CatalogVersion ~= Catalog.Version or typeof(approval.Buildables) ~= "table" then
		return nil, "ApprovedBuildableCatalogRequired"
	end

	local recipes, recipeReason = Catalog.CompileRecipeCatalog(approval, mapId)
	if recipes == nil then return nil, recipeReason end
	local compiled = {}
	for _, buildableId in ipairs(Catalog.GetBuildableIds(mapId)) do
		local candidate = buildableCandidates[buildableId]
		local definition = approval.Buildables[buildableId]
		if typeof(definition) ~= "table" or candidate.MapIds[mapId] ~= true
			or typeof(definition.RequiredRecipeId) ~= "string"
			or typeof(definition.BuildableTokenItemId) ~= "string"
			or typeof(definition.RepairTokenItemId) ~= "string"
			or typeof(definition.DefinitionVersion) ~= "string"
			or definition.DefinitionVersion == ""
			or typeof(definition.MaximumHealth) ~= "number"
			or definition.MaximumHealth ~= definition.MaximumHealth
			or definition.MaximumHealth == math.huge or definition.MaximumHealth == -math.huge
			or definition.MaximumHealth <= 0
			or typeof(definition.RepairAmount) ~= "number"
			or definition.RepairAmount ~= definition.RepairAmount
			or definition.RepairAmount == math.huge or definition.RepairAmount == -math.huge
			or definition.RepairAmount <= 0 then
			return nil, "InvalidApprovedBuildable:" .. buildableId
		end

		local recipe = recipes[definition.RequiredRecipeId]
		local tokenId = Catalog.NormalizeItemId(definition.BuildableTokenItemId)
		local repairTokenId = Catalog.NormalizeItemId(definition.RepairTokenItemId)
		if recipe == nil or tokenId == nil or repairTokenId == nil
			or #recipe.Outputs ~= 1 or recipe.Outputs[1].ItemId ~= tokenId
			or recipe.Outputs[1].Quantity ~= 1
			or itemCandidates[repairTokenId].AllowedMaps[mapId] ~= true then
			return nil, "BuildableRecipeTokenMismatch:" .. buildableId
		end

		compiled[buildableId] = {
			BuildableId = buildableId,
			DefinitionVersion = definition.DefinitionVersion,
			RequiredRecipeId = definition.RequiredRecipeId,
			BuildableTokenItemId = tokenId,
			RepairTokenItemId = repairTokenId,
			MaximumHealth = definition.MaximumHealth,
			RepairAmount = definition.RepairAmount,
		}
	end
	for buildableId in pairs(approval.Buildables) do
		if buildableCandidates[buildableId] == nil or buildableCandidates[buildableId].MapIds[mapId] ~= true then
			return nil, "UnknownOrDisallowedBuildable:" .. tostring(buildableId)
		end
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
