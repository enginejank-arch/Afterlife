--!strict
-- RUINED SEASON | ReturnContinuityPolicy
-- A verified return creates a fresh public lobby for the participant. Repeated
-- calls are idempotent because an existing lobby is treated as restored.

local LobbyPolicy = {}
LobbyPolicy.__index = LobbyPolicy

function LobbyPolicy.new(dependencies: any)
	assert(dependencies.LobbyService ~= nil, "LobbyServiceRequired")
	assert(typeof(dependencies.Config) == "table", "ConfigRequired")
	return setmetatable({
		_lobbies = dependencies.LobbyService,
		_config = dependencies.Config,
		Idempotent = true,
	}, LobbyPolicy)
end

function LobbyPolicy:Restore(player: any, _context: any, _entry: any, _aggregate: any)
	local existing = self._lobbies:GetPlayerLobbyId(player)
	if existing ~= nil then return "Restored", nil end
	local created, _, reason = self._lobbies:CreateLobby(player, {
		Privacy = self._config.LobbyPrivacy.Public,
		Capacity = self._config.LobbyMaximumMembers,
	})
	if created then return "Restored", nil end
	if reason == "AlreadyInLobby" then return "Restored", nil end
	return "Pending", reason or "PublicLobbyRestorePending"
end

function LobbyPolicy:Destroy()
	return true
end

return LobbyPolicy
