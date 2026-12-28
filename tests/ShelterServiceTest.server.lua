--!strict
-- Deterministic buildable/manifest/state-classifier cases. Not executed automatically.
local services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local ShelterService = require(services:WaitForChild("ShelterService"))

local versionBundle = { MapVersion = "map-v1", ShelterRegionSetVersion = "catalog-v1" }
local mismatchBundle = { MapVersion = "map-v2", ShelterRegionSetVersion = "catalog-v1" }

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

local function validBuildable()
	return {
		BuildableId = "BUILDABLE_CONCEALED_SHELTER",
		DefinitionVersion = "buildable-v1",
		StructureTemplateId = "SHELTER_CONCEALED_TEMPLATE",
		BuildableTokenItemId = "ITEM_CONCEALED_SHELTER_KIT",
		RepairTokenItemId = "ITEM_REPAIR_KIT",
		MaximumHealth = 100,
		RepairAmount = 20,
		MaxPerMatch = 4,
		MaxPerPlayer = 1,
		AllowedRoles = { "Survivor" },
		AllowedPhases = { "Active", "Escalation" },
		AllowedMaps = { "HollowForest" },
		AllowedRegions = { "HF_SHELTER_CLEARINGS" },
	}
end

run("valid buildable definition normalizes", function()
	local result, reason = ShelterService.ValidateBuildableDefinition(validBuildable())
	expect(reason, nil, "reason")
	expect(result.BuildableId, "BUILDABLE_CONCEALED_SHELTER", "id")
	expect(result.AllowedRegions[1], "HF_SHELTER_CLEARINGS", "region")
end)

run("missing structure template is rejected", function()
	local definition = validBuildable()
	definition.StructureTemplateId = nil
	local result, reason = ShelterService.ValidateBuildableDefinition(definition)
	expect(result, nil, "result")
	expect(reason, "InvalidBuildableIdentity", "reason")
end)

run("non-finite maximum health is rejected", function()
	local definition = validBuildable()
	definition.MaximumHealth = 0 / 0
	local result, reason = ShelterService.ValidateBuildableDefinition(definition)
	expect(result, nil, "result")
	expect(reason, "InvalidBuildableHealthPolicy", "reason")
end)

run("zero structure limits are rejected", function()
	local definition = validBuildable()
	definition.MaxPerPlayer = 0
	local result, reason = ShelterService.ValidateBuildableDefinition(definition)
	expect(result, nil, "result")
	expect(reason, "InvalidMaxPerPlayer", "reason")
end)

run("duplicate role identifiers are rejected", function()
	local definition = validBuildable()
	definition.AllowedRoles = { "Survivor", "Survivor" }
	local result, reason = ShelterService.ValidateBuildableDefinition(definition)
	expect(result, nil, "result")
	expect(reason, "DuplicateStringArrayValue", "reason")
end)

run("unsupported match phase is rejected", function()
	local definition = validBuildable()
	definition.AllowedPhases = { "Lobby" }
	local result, reason = ShelterService.ValidateBuildableDefinition(definition)
	expect(result, nil, "result")
	expect(reason, "UnsupportedValue", "reason")
end)

run("empty allowed region list is rejected", function()
	local definition = validBuildable()
	definition.AllowedRegions = {}
	local result, reason = ShelterService.ValidateBuildableDefinition(definition)
	expect(result, nil, "result")
	expect(reason, "InvalidStringArray", "reason")
end)

run("duplicate buildable IDs are rejected", function()
	local definition = validBuildable()
	local result, reason = ShelterService.ValidateBuildableCatalog({
		Buildables = { definition, table.clone(definition) },
	})
	expect(result, nil, "result")
	expect(reason, "DuplicateBuildableId", "reason")
end)

run("design-only buildable manifest cannot initialize runtime", function()
	local valid = ShelterService.ValidateProductionHeader(
		{ MapId = "HollowForest", MapVersion = "map-v1", MapVersionBundle = versionBundle },
		{
			MapId = "HollowForest", MapVersion = "map-v1", VersionBundle = versionBundle,
			CatalogStatus = "OwnerReviewRequired", RuntimeReady = false,
			NumericTuningApproved = false, Purpose = "Authoring",
			SchemaVersion = 1, CatalogVersion = "catalog-v1", VersionBundle = versionBundle,
		}
	)
	expect(valid, false, "valid")
end)

run("buildable manifest map version mismatch is rejected", function()
	local valid, reason = ShelterService.ValidateProductionHeader(
		{ MapId = "HollowForest", MapVersion = "map-v2", MapVersionBundle = mismatchBundle },
		{
			MapId = "HollowForest", MapVersion = "map-v1", VersionBundle = versionBundle,
			CatalogStatus = "Approved", RuntimeReady = true,
			NumericTuningApproved = true, Purpose = "Production",
			SchemaVersion = 1, CatalogVersion = "catalog-v1", VersionBundle = versionBundle,
		}
	)
	expect(valid, false, "valid")
	expect(reason, "BuildableManifestIdentityMismatch", "reason")
end)

run("matching approved production buildable manifest is accepted", function()
	local valid, reason = ShelterService.ValidateProductionHeader(
		{ MapId = "HollowForest", MapVersion = "map-v1", MapVersionBundle = versionBundle },
		{
			MapId = "HollowForest", MapVersion = "map-v1", VersionBundle = versionBundle,
			CatalogStatus = "Approved", RuntimeReady = true,
			NumericTuningApproved = true, Purpose = "Production",
			SchemaVersion = 1, CatalogVersion = "catalog-v1", VersionBundle = versionBundle,
		}
	)
	expect(valid, true, "valid")
	expect(reason, nil, "reason")
end)

run("reserved previews do not reconcile inventory", function()
	expect(ShelterService.GetNonReconcileStatus("Reserved"), "Reserved", "reserved status")
end)

run("successful placement is returned as already applied", function()
	expect(ShelterService.GetNonReconcileStatus("Succeeded"), "AlreadyApplied", "success status")
end)

run("pending placement remains eligible for reconciliation", function()
	expect(ShelterService.GetNonReconcileStatus("Pending"), nil, "pending status")
end)

run("compensation obligation remains eligible for reconciliation", function()
	expect(ShelterService.GetNonReconcileStatus("CompensationRequired"), nil, "compensation status")
end)

run("cancelled placement is terminal", function()
	expect(ShelterService.GetNonReconcileStatus("Cancelled"), "Cancelled", "cancelled status")
end)

run("successful repair is returned as already applied", function()
	expect(ShelterService.GetNonReconcileRepairStatus("Succeeded"), "AlreadyApplied", "repair success")
end)

run("rejected repair remains terminal", function()
	expect(ShelterService.GetNonReconcileRepairStatus("Rejected"), "Rejected", "repair rejected")
end)

run("conflicted repair remains terminal", function()
	expect(ShelterService.GetNonReconcileRepairStatus("Conflict"), "Conflict", "repair conflict")
end)

run("pending repair remains eligible for reconciliation", function()
	expect(ShelterService.GetNonReconcileRepairStatus("Pending"), nil, "repair pending")
end)

print(string.format("ShelterService schema self-test: %d/20 passed", passed))
