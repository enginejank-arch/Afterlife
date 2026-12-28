--!strict
-- RUIN SEASON | SurvivorClientSnapshotProviders contract tests.

local Providers = require(game:GetService("ServerScriptService")
	:WaitForChild("RuinedSeasonServices"):WaitForChild("SurvivorClientSnapshotProviders"))

local function expect(condition: boolean, message: string)
	if not condition then error("SurvivorClientSnapshotProvidersTest:" .. message) end
end

local player: any = { UserId = 123 }
local survivorCalls = {}
local combatCalls = {}
local dependencies = {
	IsPlayer = function(target) return target == player end,
	InventoryService = {
		GetInventorySnapshot = function(_, targetPlayer)
			expect(targetPlayer == player, "inventory provider must query invoking player")
			return {
				MatchId = "match-1",
				UserId = player.UserId,
				Revision = 6,
				CurrentWeight = 2.5,
				MaxWeight = 10,
				Items = {
					{ UniqueId = "private-instance-1", ItemId = "MEDKIT", Quantity = 2, Metadata = { Secret = true } },
				},
			}
		end,
	},
	SurvivorStateService = {
		GetParticipantSnapshot = function(_, matchId, userId)
			table.insert(survivorCalls, { MatchId = matchId, UserId = userId })
			return "Found", {
				UserId = userId,
				Role = "Survivor",
				ParticipationState = "Downed",
				StateRevision = 4,
				PhaseRevision = 3,
				ReasonCode = "PrivateInternalReason",
				RejoinEligible = true,
			}
		end,
	},
	CombatService = {
		GetParticipantCombatSnapshot = function(_, matchId, targetPlayer)
			table.insert(combatCalls, { MatchId = matchId, Player = targetPlayer })
			return "Found", {
				Health = 40,
				MaxHealth = 100,
				StatusEffects = { { StatusId = "Slow", RemainingSeconds = 4 } },
				ParticipationState = "Downed",
				ParticipantStateRevision = 4,
				ParticipantPhaseRevision = 3,
				CombatRevision = 9,
				PhaseRevision = 3,
				UserId = 123,
				PolicyVersion = "PRIVATE",
			}
		end,
	},
}
local originalInventoryGetter = dependencies.InventoryService.GetInventorySnapshot
local originalSurvivorGetter = dependencies.SurvivorStateService.GetParticipantSnapshot
local providers = Providers.new(dependencies)
local context = {
	MatchId = "match-1", MapId = "HollowForest", MapVersion = 3,
	MatchConfigVersion = "hollow-v1", PhaseRevision = 3,
}

local objectiveChanged = Instance.new("BindableEvent")
local shelterChanged = Instance.new("BindableEvent")
local combinedProviders = Providers.new({
	SurvivorStateService = dependencies.SurvivorStateService,
	CombatService = dependencies.CombatService,
	InventoryService = dependencies.InventoryService,
	ObjectiveService = {
		ObjectiveChanged = objectiveChanged,
		GetAllObjectiveSnapshots = function() return {} end,
	},
	RoleService = {
		IsSurvivor = function(_, targetPlayer) return targetPlayer == player end,
	},
	ShelterService = {
		StructureChanged = shelterChanged,
		GetStructuresInRegion = function() return {} end,
	},
	GetShelterRegionIds = function() return {} end,
	IsPlayer = function(targetPlayer) return targetPlayer == player end,
	MatchId = context.MatchId,
})
expect(combinedProviders.Objectives ~= nil,
	"optionally register the safe Survivor objective board provider")
local initialObjectiveBoard = combinedProviders.Objectives:GetSafeSnapshot(player, context)
expect(initialObjectiveBoard ~= nil and initialObjectiveBoard.DomainRevision == 0
	and initialObjectiveBoard.Payload.Eligible == true,
	"compose an empty initial Survivor objective board")
expect(combinedProviders.Shelters ~= nil,
	"optionally register the self-owned shelter board provider")
local initialShelterBoard = combinedProviders.Shelters:GetSafeSnapshot(player, context)
expect(initialShelterBoard ~= nil and initialShelterBoard.DomainRevision == 0
	and initialShelterBoard.Payload.Eligible == true
	and #initialShelterBoard.Payload.Structures == 0,
	"compose an empty initial self-owned shelter board")
combinedProviders.Objectives:Destroy()
combinedProviders.Shelters:Destroy()
objectiveChanged:Destroy()
shelterChanged:Destroy()

local survivor = providers.SurvivorState:GetSafeSnapshot(player, context)
expect(survivor ~= nil and survivor.SnapshotType == "SelfParticipantState", "build self participant snapshot")
expect(survivor.DomainRevision == 4 and survivor.Payload.ParticipationState == "Downed",
	"project participant state and revision")
expect(survivor.Payload.Role == "Survivor", "project only the invoking player's server-assigned role")
expect(survivor.Payload.UserId == nil and survivor.Payload.ReasonCode == nil
	and survivor.Payload.RejoinEligible == nil, "omit private participant fields")
expect(#survivorCalls == 1 and survivorCalls[1].UserId == player.UserId,
	"query only invoking player's participant state")
dependencies.SurvivorStateService.GetParticipantSnapshot = function()
	return "Found", { Role = "Threat", ParticipationState = "Active", StateRevision = 5, PhaseRevision = 3 }
end
local threatRoleSnapshot = providers.SurvivorState:GetSafeSnapshot(player, context)
expect(threatRoleSnapshot ~= nil and threatRoleSnapshot.Payload.Role == "Threat",
	"project a server-assigned Threat role without enabling Survivor-only UI")

dependencies.SurvivorStateService.GetParticipantSnapshot = function()
	return "Found", { Role = "InventedRole", ParticipationState = "Active", StateRevision = 5, PhaseRevision = 3 }
end
expect(providers.SurvivorState:GetSafeSnapshot(player, context) == nil,
	"reject unknown self role")
dependencies.SurvivorStateService.GetParticipantSnapshot = originalSurvivorGetter

local combat = providers.Combat:GetSafeSnapshot(player, context)
expect(combat ~= nil and combat.SnapshotType == "SelfCombatStatus", "build self combat snapshot")
expect(combat.DomainRevision == 9 and combat.Payload.Health == 40
	and combat.Payload.MaxHealth == 100, "project health and combat revision")
expect(combat.Payload.UserId == nil and combat.Payload.PolicyVersion == nil,
	"omit combat identity and policy fields")
expect(#combatCalls == 1 and combatCalls[1].Player == player,
	"query combat state using invoking player")
expect(combat.Payload.StatusEffects[1].SourceEffectId == nil,
	"copy only approved status presentation fields")

dependencies.CombatService.GetParticipantCombatSnapshot = function()
	return "Found", {
		Health = math.huge, MaxHealth = 100, StatusEffects = {},
		ParticipationState = "Active", ParticipantStateRevision = 4,
		ParticipantPhaseRevision = 3, CombatRevision = 10, PhaseRevision = 3,
	}
end
expect(providers.Combat:GetSafeSnapshot(player, context) == nil,
	"reject non-finite combat health")

dependencies.CombatService.GetParticipantCombatSnapshot = function()
	return "Found", {
		Health = 40, MaxHealth = 100, StatusEffects = { { StatusId = "Slow", RemainingSeconds = 0 } },
		ParticipationState = "Active", ParticipantStateRevision = 4,
		ParticipantPhaseRevision = 3, CombatRevision = 10, PhaseRevision = 3,
	}
end
expect(providers.Combat:GetSafeSnapshot(player, context) == nil,
	"reject expired or malformed status presentation")

dependencies.CombatService.GetParticipantCombatSnapshot = function()
	return "Found", {
		Health = 40, MaxHealth = 100, StatusEffects = {},
		ParticipationState = "InventedState", ParticipantStateRevision = 4,
		ParticipantPhaseRevision = 3, CombatRevision = 10, PhaseRevision = 3,
	}
end
expect(providers.Combat:GetSafeSnapshot(player, context) == nil,
	"reject unknown participation state")
local inventory = providers.Inventory:GetSafeSnapshot(player, context)
expect(inventory ~= nil and inventory.SnapshotType == "SelfInventory" and inventory.DomainRevision == 6,
	"build self inventory snapshot")
expect(inventory.Payload.CurrentWeight == 2.5 and inventory.Payload.MaxWeight == 10
	and inventory.Payload.Items[1].ItemId == "MEDKIT" and inventory.Payload.Items[1].Quantity == 2,
	"project inventory items and capacity")

dependencies.InventoryService.GetInventorySnapshot = function()
	return {
		MatchId = context.MatchId, UserId = player.UserId, Revision = 7,
		CurrentWeight = 11, MaxWeight = 10, Items = {},
	}
end
expect(providers.Inventory:GetSafeSnapshot(player, context) == nil,
	"reject inventory weight beyond its authoritative capacity")
dependencies.InventoryService.GetInventorySnapshot = originalInventoryGetter
expect(inventory.Payload.UserId == nil and inventory.Payload.Items[1].UniqueId == nil
	and inventory.Payload.Items[1].Metadata == nil, "omit inventory private identity and metadata")
dependencies.InventoryService.GetInventorySnapshot = function()
	return {
		MatchId = "other-match", UserId = player.UserId, Revision = 7,
		CurrentWeight = 1, MaxWeight = 10, Items = {},
	}
end
expect(providers.Inventory:GetSafeSnapshot(player, context) == nil,
	"reject inventory from another match")

dependencies.InventoryService.GetInventorySnapshot = function()
	return {
		MatchId = context.MatchId, UserId = player.UserId, Revision = 0,
		CurrentWeight = 0, MaxWeight = 10, Items = {},
	}
end
local initialInventory = providers.Inventory:GetSafeSnapshot(player, context)
expect(initialInventory ~= nil and initialInventory.DomainRevision == 0
	and #initialInventory.Payload.Items == 0,
	"publish the empty inventory at its canonical zero initial revision")
expect(providers.SurvivorState:GetSafeSnapshot({ UserId = 999 }, context) == nil,
	"reject a caller that is not the invoking player")

dependencies.CombatService.GetParticipantCombatSnapshot = function()
	return "Found", { CombatRevision = 10, PhaseRevision = 2 }
end
expect(providers.Combat:GetSafeSnapshot(player, context) == nil,
	"reject combat snapshot with stale phase revision")

dependencies.SurvivorStateService.GetParticipantSnapshot = function()
	return "Found", { Role = "Survivor", ParticipationState = "Active", StateRevision = 4, PhaseRevision = 2 }
end
expect(providers.SurvivorState:GetSafeSnapshot(player, context) == nil,
	"reject participant snapshot with stale phase revision")

print("SurvivorClientSnapshotProvidersTest: passed")
