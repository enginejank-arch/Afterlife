--!strict
-- RUIN SEASON | Service-owned self-only Survivor and Combat snapshot projections.
-- The providers deliberately expose only the invoking player's own state.

local Providers = {}

local function validRevision(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value % 1 == 0 and value < math.huge
end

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
			or combat.PhaseRevision ~= matchContext.PhaseRevision
			or combat.ParticipantPhaseRevision ~= matchContext.PhaseRevision
			or not validRevision(combat.CombatRevision) then
			return nil
		end
		return {
			SnapshotType = "SelfCombatStatus",
			DomainRevision = combat.CombatRevision,
			Payload = {
				Health = combat.Health,
				MaxHealth = combat.MaxHealth,
				StatusEffects = combat.StatusEffects,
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
	if dependencies.InventoryService ~= nil then
		assert(typeof(dependencies.InventoryService) == "table", "InventoryServiceInvalid")
		assert(typeof(dependencies.InventoryService.GetInventorySnapshot) == "function",
			"GetInventorySnapshotRequired")
		local inventoryProvider = {}
		function inventoryProvider:GetSafeSnapshot(player: Player, matchContext: any)
			if not isPlayer(player) or not validRevision(player.UserId)
				or typeof(matchContext) ~= "table" then return nil end
			local inventory = dependencies.InventoryService:GetInventorySnapshot(player)
			if typeof(inventory) ~= "table" or inventory.MatchId ~= matchContext.MatchId
				or inventory.UserId ~= player.UserId or not validRevision(inventory.Revision)
				or typeof(inventory.Items) ~= "table"
				or not finiteNumber(inventory.CurrentWeight) or inventory.CurrentWeight < 0
				or not finiteNumber(inventory.MaxWeight) or inventory.MaxWeight <= 0 then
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
					Items = items,
					CurrentWeight = inventory.CurrentWeight,
					MaxWeight = inventory.MaxWeight,
					Revision = inventory.Revision,
				},
			}
		end
		providers.Inventory = inventoryProvider
	end
	return table.freeze(providers)
end

return Providers
