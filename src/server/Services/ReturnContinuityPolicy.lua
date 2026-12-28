--!strict
-- RUINED SEASON | ReturnContinuityPolicy
-- A verified return creates a fresh public lobby for the participant. Repeated
-- calls are idempotent because an existing lobby is treated as restored.

local LobbyPolicy = {}

function LobbyPolicy.new(dependencies: any)
	assert(dependencies.LobbyService ~= nil, "LobbyServiceRequired")
	assert(typeof(dependencies.Config) == "table", "ConfigRequired")
	local lobbies = dependencies.LobbyService
	local config = dependencies.Config
	return table.freeze({
		Idempotent = true,
		Restore = function(player: any, _context: any, _entry: any, _aggregate: any)
			local existing = lobbies:GetPlayerLobbyId(player)
			if existing ~= nil then return "Restored", nil end
			local created, _, reason = lobbies:CreateLobby(player, {
				Privacy = config.LobbyPrivacy.Public,
				Capacity = config.LobbyMaximumMembers,
			})
			if created then return "Restored", nil end
			if reason == "AlreadyInLobby" then return "Restored", nil end
			return "Pending", reason or "PublicLobbyRestorePending"
		end,
	})
end

return LobbyPolicy
