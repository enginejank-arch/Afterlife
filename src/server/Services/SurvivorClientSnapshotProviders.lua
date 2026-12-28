--!strict
-- RUIN SEASON | Service-owned self-only Survivor and Combat snapshot projections.
-- The providers deliberately expose only the invoking player's own state.

local Providers = {}
local SurvivorObjectiveSnapshotProvider = require(script.Parent:WaitForChild("SurvivorObjectiveSnapshotProvider"))
local SurvivorShelterSnapshotProvider = require(script.Parent:WaitForChild("SurvivorShelterSnapshotProvider"))

local function validRevision(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value % 1 == 0 and value < math.huge
end

local function validDomainRevision(value: any): boolean
	return typeof(value) == "number" and value == value and value >= 0
		and value % 1 == 0 and value < math.huge
end

local VALID_ROLES = table.freeze({ Threat = true, Survivor = true })
local VALID_PARTICIPATION_STATES = table.freeze({
	Active = true,
	Downed = true,
	Revived = true,
	Eliminated = true,
	Escaped = true,
	Disconnected = true,
	ReconnectPending = true,
})

local function finiteNumber(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

function Providers.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.SurvivorStateService) == "table", "SurvivorStateServiceRequired")
	assert(typeof(dependencies.SurvivorStateService.GetParticipantSnapshot) == "function",
		"GetParticipantSnapshotRequired")
	assert(typeof(dependencies.CombatService) == "table", "CombatServiceRequired")
	assert(typeof(dependencies.CombatService.GetParticipantCombatSnapshot) == "function",
		"GetParticipantCombatSnapshotRequired")
	assert(dependencies.IsPlayer == nil or typeof(dependencies.IsPlayer) == "function", "IsPlayerInvalid")
	local isPlayer = dependencies.IsPlayer or function(player)
		return typeof(player) == "Instance" and player:IsA("Player")
	end

	local survivorProvider = {}
	function survivorProvider:GetSafeSnapshot(player: Player, matchContext: any)
		if not isPlayer(player) or not validRevision(player.UserId)
			or typeof(matchContext) ~= "table" then return nil end
		local status, participant = dependencies.SurvivorStateService:GetParticipantSnapshot(
			matchContext.MatchId, player.UserId
		)
		if status ~= "Found" or typeof(participant) ~= "table"
			or not VALID_ROLES[participant.Role]
			or not VALID_PARTICIPATION_STATES[participant.ParticipationState]
			or participant.PhaseRevision ~= matchContext.PhaseRevision
			or not validRevision(participant.StateRevision) then
			return nil
		end
		return {
			SnapshotType = "SelfParticipantState",
			DomainRevision = participant.StateRevision,
			Payload = {
				Role = participant.Role,
				ParticipationState = participant.ParticipationState,
				StateRevision = participant.StateRevision,
				PhaseRevision = participant.PhaseRevision,
			},
		}
	end

	local combatProvider = {}
	function combatProvider:GetSafeSnapshot(player: Player, matchContext: any)
		if not isPlayer(player) or not validRevision(player.UserId)
			or typeof(matchContext) ~= "table" then return nil end
		local status, combat = dependencies.CombatService:GetParticipantCombatSnapshot(
			matchContext.MatchId, player
		)
		if status ~= "Found" or typeof(combat) ~= "table"
			or not finiteNumber(combat.Health) or not finiteNumber(combat.MaxHealth)
			or combat.MaxHealth <= 0 or combat.Health < 0 or combat.Health > combat.MaxHealth
			or not VALID_PARTICIPATION_STATES[combat.ParticipationState]
			or not validRevision(combat.ParticipantStateRevision)
			or typeof(combat.StatusEffects) ~= "table"
			or combat.PhaseRevision ~= matchContext.PhaseRevision
			or combat.ParticipantPhaseRevision ~= matchContext.PhaseRevision
			or not validRevision(combat.CombatRevision) then
			return nil
		end
		local statusEffects = {}
		for _, effect in ipairs(combat.StatusEffects) do
			if typeof(effect) ~= "table" or typeof(effect.StatusId) ~= "string"
				or effect.StatusId == "" or not finiteNumber(effect.RemainingSeconds)
				or effect.RemainingSeconds <= 0 then
				return nil
			end
			table.insert(statusEffects, {
				StatusId = effect.StatusId,
				RemainingSeconds = effect.RemainingSeconds,
			})
		end
		return {
			SnapshotType = "SelfCombatStatus",
			DomainRevision = combat.CombatRevision,
			Payload = {
				Health = combat.Health,
				MaxHealth = combat.MaxHealth,
				StatusEffects = statusEffects,
				ParticipationState = combat.ParticipationState,
				ParticipantStateRevision = combat.ParticipantStateRevision,
				ParticipantPhaseRevision = combat.ParticipantPhaseRevision,
				CombatRevision = combat.CombatRevision,
				PhaseRevision = combat.PhaseRevision,
			},
		}
	end

	local providers = {
		SurvivorState = survivorProvider,
		Combat = combatProvider,
	}
	if dependencies.ObjectiveService ~= nil or dependencies.RoleService ~= nil then
		assert(dependencies.ObjectiveService ~= nil and dependencies.RoleService ~= nil,
			"ObjectiveServiceAndRoleServiceRequired")
		providers.Objectives = SurvivorObjectiveSnapshotProvider.new({
			ObjectiveService = dependencies.ObjectiveService,
			RoleService = dependencies.RoleService,
			IsPlayer = isPlayer,
			MatchId = dependencies.MatchId,
		})
	end
	if dependencies.InventoryService ~= nil then
		assert(typeof(dependencies.InventoryService) == "table", "InventoryServiceInvalid")
		assert(typeof(dependencies.InventoryService.GetInventorySnapshot) == "function",
			"GetInventorySnapshotRequired")
		local inventoryProvider = {}
		function inventoryProvider:GetSafeSnapshot(player: Player, matchContext: any)
			if not isPlayer(player) or not validRevision(player.UserId)
				or typeof(matchContext) ~= "table" then return nil end
			-- Threat participants intentionally have no Survivor inventory. Return
			-- an explicit empty/hidden projection so PublishAll remains complete
			-- without querying or revealing another domain's inventory.
			local roleOk, isSurvivor = pcall(dependencies.RoleService.IsSurvivor, dependencies.RoleService, player)
			if not roleOk or typeof(isSurvivor) ~= "boolean" then return nil end
			if not isSurvivor then
				return {
					SnapshotType = "SelfInventory",
					DomainRevision = 0,
					Payload = { Eligible = false, Items = {}, CurrentWeight = 0, MaxWeight = 1, Revision = 0 },
				}
			end
			local inventory = dependencies.InventoryService:GetInventorySnapshot(player)
			if typeof(inventory) ~= "table" or inventory.MatchId ~= matchContext.MatchId
				or inventory.UserId ~= player.UserId or not validDomainRevision(inventory.Revision)
				or typeof(inventory.Items) ~= "table"
				or not finiteNumber(inventory.CurrentWeight) or inventory.CurrentWeight < 0
				or not finiteNumber(inventory.MaxWeight) or inventory.MaxWeight <= 0
				or inventory.CurrentWeight > inventory.MaxWeight then
				return nil
			end
			local items = {}
			for _, stack in ipairs(inventory.Items) do
				if typeof(stack) ~= "table" or typeof(stack.ItemId) ~= "string"
					or stack.ItemId == "" or not validRevision(stack.Quantity) then
					return nil
				end
				table.insert(items, { ItemId = stack.ItemId, Quantity = stack.Quantity })
			end
			return {
				SnapshotType = "SelfInventory",
				DomainRevision = inventory.Revision,
				Payload = {
					Eligible = true,
					Items = items,
					CurrentWeight = inventory.CurrentWeight,
					MaxWeight = inventory.MaxWeight,
					Revision = inventory.Revision,
				},
			}
		end
		providers.Inventory = inventoryProvider
	end
	if dependencies.ShelterService ~= nil or dependencies.GetShelterRegionIds ~= nil then
		assert(dependencies.ShelterService ~= nil and dependencies.RoleService ~= nil
			and typeof(dependencies.GetShelterRegionIds) == "function",
			"ShelterServiceRoleServiceAndRegionResolverRequired")
		providers.Shelters = SurvivorShelterSnapshotProvider.new({
			ShelterService = dependencies.ShelterService,
			RoleService = dependencies.RoleService,
			GetShelterRegionIds = dependencies.GetShelterRegionIds,
			MatchId = dependencies.MatchId,
			IsPlayer = isPlayer,
		})
	end
	return table.freeze(providers)
end

return Providers
