--!strict
-- RUIN SEASON | Service-owned self-only Survivor and Combat snapshot projections.
-- The providers deliberately expose only the invoking player's own state.

local Providers = {}

local function validRevision(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value % 1 == 0 and value < math.huge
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

	return table.freeze({
		SurvivorState = survivorProvider,
		Combat = combatProvider,
	})
end

return Providers
