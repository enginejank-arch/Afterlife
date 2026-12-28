--!strict
-- RUINED SEASON | DisconnectPolicy
-- A disconnected Threat Controller forfeits the active match to Survivors.
-- Survivor disconnects are handled by MatchService's bounded grace state.

local Policy = {}
Policy.Version = "RS_THREAT_DISCONNECT_V1"

function Policy.Resolve(_matchId: string, _userId: number, phase: string): string
	if phase == "Preparation" or phase == "Active" or phase == "Escalation" or phase == "FinalObjective" then
		return "SurvivorVictory"
	end
	return "Draw"
end

return table.freeze(Policy)
