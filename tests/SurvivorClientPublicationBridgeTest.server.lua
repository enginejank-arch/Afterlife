--!strict
-- RUIN SEASON | SurvivorClientPublicationBridge contract tests.

local Bridge = require(game:GetService("ServerScriptService")
	:WaitForChild("RuinedSeasonServices"):WaitForChild("SurvivorClientPublicationBridge"))

local function expect(condition: boolean, message: string)
	if not condition then error("SurvivorClientPublicationBridgeTest:" .. message) end
end

local playerA = { UserId = 1001 }
local playerB = { UserId = 1002 }
local playerC = { UserId = 1003 }
local notAdmitted = { UserId = 1004 }
local contexts = {
	[playerA] = { MatchId = "match-1", MapId = "HollowForest" },
	[playerB] = { MatchId = "match-1", MapId = "HollowForest" },
	[playerC] = { MatchId = "match-2", MapId = "ForgottenValley" },
}
local inventoryChanged = Instance.new("BindableEvent")
local objectiveChanged = Instance.new("BindableEvent")
local survivorStateChanged = Instance.new("BindableEvent")
local combatParticipantChanged = Instance.new("BindableEvent")
local shelterChanged = Instance.new("BindableEvent")
local calls = {}
local publisher = {
	PublishDomain = function(_, player, domainType)
		table.insert(calls, { Kind = "Domain", Player = player, DomainType = domainType })
		return "Published", { DomainType = domainType }, nil
	end,
	PublishAll = function(_, player)
		table.insert(calls, { Kind = "All", Player = player })
		return "Published", {}, nil
	end,
}
local bridge = Bridge.new({
	Publisher = publisher,
	InventoryService = { InventoryChanged = inventoryChanged },
	ObjectiveService = { ObjectiveChanged = objectiveChanged },
	SurvivorStateService = { StateChanged = survivorStateChanged },
	CombatService = { ParticipantChanged = combatParticipantChanged },
	ShelterService = { StructureChanged = shelterChanged },
	MatchId = "match-1",
	GetPlayerMatchContext = function(player) return contexts[player] end,
	GetPlayersForMatch = function(matchId)
		if matchId == "match-1" then return { playerA, playerB, playerC, notAdmitted } end
		if matchId == "match-2" then return { playerC } end
		return {}
	end,
	IsPlayer = function(player)
		return player == playerA or player == playerB or player == playerC or player == notAdmitted
	end,
})

inventoryChanged:Fire(playerA, {}, "inventory-op-1", "ResourceService")
expect(#calls == 1 and calls[1].Player == playerA and calls[1].DomainType == "Inventory",
	"publish inventory change only for the changed admitted player")
inventoryChanged:Fire(notAdmitted, {}, "inventory-op-2", "CraftingService")
expect(#calls == 1, "ignore inventory changes for players without match context")

objectiveChanged:Fire("ProgressUpdated", "match-1", {})
expect(#calls == 3 and calls[2].Player == playerA and calls[2].DomainType == "Objectives"
	and calls[3].Player == playerB and calls[3].DomainType == "Objectives",
	"publish objective changes only to admitted players in the matching match")

shelterChanged:Fire("StructureDamaged", { MatchId = "match-1", OwnerUserId = 1001 })
expect(#calls == 5 and calls[4].Player == playerA and calls[4].DomainType == "Shelters"
	and calls[5].Player == playerB and calls[5].DomainType == "Shelters",
	"publish shelter changes only to admitted players in the matching match")
shelterChanged:Fire("PlacementReserved", { MatchId = "match-1" })
expect(#calls == 5, "ignore uncommitted shelter placement reservations")

local participantStatus = bridge:PublishParticipant(playerA, "Combat")
expect(participantStatus == "Published" and calls[6].DomainType == "Combat",
	"publish committed combat mutations")
local stateStatus = bridge:PublishParticipant(playerB, "SurvivorState")
expect(stateStatus == "Published" and calls[7].DomainType == "SurvivorState",
	"publish committed participant-state mutations")
local invalidStatus, _, invalidReason = bridge:PublishParticipant(playerA, "Objectives")
expect(invalidStatus == false and invalidReason == "UnsupportedParticipantDomain",
	"restrict call-site publication to participant-owned domains")

survivorStateChanged:Fire("match-1", 1001, {}, "MarkDowned")
expect(calls[8].Player == playerA and calls[8].DomainType == "SurvivorState",
	"publish participant-state commits from the authoritative service event")
combatParticipantChanged:Fire("match-1", 1002, "EffectApplied")
expect(calls[9].Player == playerB and calls[9].DomainType == "Combat",
	"publish combat commits from the authoritative service event")
combatParticipantChanged:Fire("match-2", 1003, "EffectApplied")
expect(#calls == 9, "ignore participant events for another match")

local allStatus = bridge:PublishAll(playerA)
expect(allStatus == "Published" and calls[10].Kind == "All",
	"publish the initial/reconnect snapshot after admission")
local rejectedAll, _, rejectedReason = bridge:PublishAll(notAdmitted)
expect(rejectedAll == false and rejectedReason == "PlayerNotAdmittedToMatch",
	"reject initial snapshots before match admission")

expect(bridge:Destroy(), "disconnect publication event listeners")
inventoryChanged:Fire(playerA, {}, "inventory-op-3", "ResourceService")
objectiveChanged:Fire("ProgressUpdated", "match-1", {})
shelterChanged:Fire("StructureDamaged", { MatchId = "match-1", OwnerUserId = 1001 })
survivorStateChanged:Fire("match-1", 1001, {}, "MarkRevived")
combatParticipantChanged:Fire("match-1", 1002, "ReviveCommitted")
expect(#calls == 10, "do not publish after bridge destruction")
local destroyedStatus, _, destroyedReason = bridge:PublishAll(playerA)
expect(destroyedStatus == false and destroyedReason == "BridgeDestroyed",
	"reject explicit publication after bridge destruction")

inventoryChanged:Destroy()
objectiveChanged:Destroy()
shelterChanged:Destroy()
survivorStateChanged:Destroy()
combatParticipantChanged:Destroy()
print("SurvivorClientPublicationBridgeTest: passed")
