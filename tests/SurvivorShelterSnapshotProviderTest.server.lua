--!strict
-- RUIN SEASON | SurvivorShelterSnapshotProvider contract tests.

local Provider = require(game:GetService("ServerScriptService")
	:WaitForChild("RuinedSeasonServices"):WaitForChild("SurvivorShelterSnapshotProvider"))

local function expect(condition: boolean, message: string)
	if not condition then error("SurvivorShelterSnapshotProviderTest:" .. message) end
end

local survivorA = { UserId = 1001 }
local survivorB = { UserId = 1002 }
local threat = { UserId = 2001 }
local structureA = {
	MatchId = "match-1", StructureId = "match-1:s:1001:a", OwnerUserId = 1001,
	BuildableId = "WOOD_BARRICADE", RegionId = "forest", Health = 75,
	MaximumHealth = 100, State = "Damaged", Revision = 2,
	DefinitionVersion = "v1", Transform = CFrame.new(1, 2, 3), CreatedAt = 123,
}
local structureB = {
	MatchId = "match-1", StructureId = "match-1:s:1002:b", OwnerUserId = 1002,
	BuildableId = "WOOD_BARRICADE", RegionId = "forest", Health = 100,
	MaximumHealth = 100, State = "Active", Revision = 1,
	Transform = CFrame.new(4, 5, 6),
}
local structureC = {
	MatchId = "match-1", StructureId = "match-1:s:1001:c", OwnerUserId = 1001,
	BuildableId = "STEEL_BARRICADE", RegionId = "facility", Health = 0,
	MaximumHealth = 100, State = "Destroyed", Revision = 3,
	Transform = CFrame.new(7, 8, 9),
}
local wrongMatchStructure = {
	MatchId = "match-2", StructureId = "match-2:s:1001:d", OwnerUserId = 1001,
	BuildableId = "WOOD_BARRICADE", RegionId = "facility", Health = 100,
	MaximumHealth = 100, State = "Active", Revision = 1,
}
local structuresByRegion = {
	forest = { structureA, structureB },
	facility = { structureC, wrongMatchStructure },
}
local structureChanged = Instance.new("BindableEvent")
local shelterService = {
	StructureChanged = structureChanged,
	GetStructuresInRegion = function(_, regionId)
		return structuresByRegion[regionId] or {}, nil
	end,
}
local provider = Provider.new({
	ShelterService = shelterService,
	RoleService = {
		IsSurvivor = function(_, player) return player == survivorA or player == survivorB end,
	},
	GetShelterRegionIds = function() return { "forest", "facility" } end,
	MatchId = "match-1",
	IsPlayer = function(player)
		return player == survivorA or player == survivorB or player == threat
	end,
})
local context = {
	MatchId = "match-1", MapId = "HollowForest", MapVersion = "v1",
	MatchConfigVersion = "hollow-v1", PhaseRevision = 2,
}
local initial = provider:GetSafeSnapshot(survivorA, context)
expect(initial ~= nil and initial.SnapshotType == "SurvivorShelterBoard"
	and initial.DomainRevision == 0, "create initial self-owned shelter board")
expect(initial.Payload.Eligible == true and #initial.Payload.Structures == 2,
	"include only the invoking Survivor's structures")
expect(initial.Payload.DamagedCount == 1 and initial.Payload.DestroyedCount == 1
	and initial.Payload.ActiveCount == 0, "aggregate owned structure states")
local first = initial.Payload.Structures[1]
expect(first.OwnerUserId == nil and first.StructureId == nil and first.Transform == nil
	and first.CreatedAt == nil and first.DefinitionVersion == nil,
	"omit owner identity, structure identity, transform and internal metadata")
expect(first.BuildableId ~= nil and first.RegionId ~= nil and first.Health ~= nil
	and first.MaximumHealth ~= nil and first.State ~= nil and first.Revision ~= nil,
	"expose only approved shelter status fields")

local threatBoard = provider:GetSafeSnapshot(threat, context)
expect(threatBoard ~= nil and threatBoard.DomainRevision == 0
	and threatBoard.Payload.Eligible == false and #threatBoard.Payload.Structures == 0,
	"do not expose shelter board to Threat role")

local sparseProvider = Provider.new({
	ShelterService = shelterService,
	RoleService = {
		IsSurvivor = function(_, targetPlayer) return targetPlayer == survivorA end,
	},
	GetShelterRegionIds = function()
		return { [1] = "forest", [3] = "facility" }
	end,
	MatchId = "match-1",
	IsPlayer = function(targetPlayer) return targetPlayer == survivorA end,
})
expect(sparseProvider:GetSafeSnapshot(survivorA, context) == nil,
	"reject sparse shelter region arrays")
sparseProvider:Destroy()

structureChanged:Fire("StructureDamaged", {
	MatchId = "match-1", OwnerUserId = 1002, RegionId = "forest",
})
local unaffected = provider:GetSafeSnapshot(survivorA, context)
expect(unaffected ~= nil and unaffected.DomainRevision == 0,
	"do not advance another player's shelter revision")
local ownerUpdated = provider:GetSafeSnapshot(survivorB, context)
expect(ownerUpdated ~= nil and ownerUpdated.DomainRevision == 1,
	"advance the changed structure owner's private revision")
structureChanged:Fire("StructureDamaged", {
	MatchId = "other-match", OwnerUserId = 1001, RegionId = "forest",
})
local wrongMatchIgnored = provider:GetSafeSnapshot(survivorA, context)
expect(wrongMatchIgnored ~= nil and wrongMatchIgnored.DomainRevision == 0,
	"ignore shelter events from a different match")
structureChanged:Fire("StructureRepaired", {
	MatchId = "match-1", OwnerUserId = 1001, RegionId = "forest",
})
local repaired = provider:GetSafeSnapshot(survivorA, context)
expect(repaired ~= nil and repaired.DomainRevision == 1,
	"advance only the owner's revision on repair")
structureChanged:Fire("PlacementReserved", {
	MatchId = "match-1", OwnerUserId = 1001, RegionId = "forest",
})
local reserved = provider:GetSafeSnapshot(survivorA, context)
expect(reserved ~= nil and reserved.DomainRevision == 1,
	"do not expose pending placement reservations as committed shelters")
structureChanged:Fire("StructureDamaged", {
	MatchId = "match-1", OwnerUserId = 1001, RegionId = "facility",
})
local damaged = provider:GetSafeSnapshot(survivorA, context)
expect(damaged ~= nil and damaged.DomainRevision == 2,
	"advance owner revision on committed structure damage")

local wrongMap = table.clone(context)
wrongMap.MapId = "ForgottenValley"
expect(provider:GetSafeSnapshot(survivorA, wrongMap) == nil,
	"fail closed on MapId mismatch")
local wrongMapVersion = table.clone(context)
wrongMapVersion.MapVersion = 2
expect(provider:GetSafeSnapshot(survivorA, wrongMapVersion) == nil,
	"fail closed on MapVersion mismatch")
local wrongConfig = table.clone(context)
wrongConfig.MatchConfigVersion = "hollow-v2"
expect(provider:GetSafeSnapshot(survivorA, wrongConfig) == nil,
	"fail closed on MatchConfigVersion mismatch")

expect(provider:DestroyMatch("match-1"), "clear match-local shelter provider state")
expect(provider:Destroy(), "disconnect shelter change listener")
structureChanged:Destroy()
print("SurvivorShelterSnapshotProviderTest: passed")
