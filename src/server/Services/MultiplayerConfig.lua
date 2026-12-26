--!strict
-- AFTERLIFE | MultiplayerConfig
-- Central server-only configuration. Values marked PROVISIONAL require owner review.

local Config = {
	MinimumPlayers = 8,
	PreferredPlayers = 10,
	MaximumPlayers = 12,
	ThreatCount = 1,

	-- PROVISIONAL: selected to make the initial lobby flow explicit.
	-- Replace only through an approved design decision.
	ReadinessPolicy = "AllReady",
	ReadinessPolicyStatus = "Provisional",

	-- PROVISIONAL default; keep centralized so it can be changed without
	-- editing service logic.
	InviteTtlSeconds = 120,

	-- Must be replaced with the published experience's actual MatchPlace ID.
	-- Zero is an intentional invalid sentinel; production startup must reject it.
	MatchPlaceId = 0,

	LobbyPrivacy = table.freeze({
		Public = "Public",
		Private = "Private",
	}),

	LobbyStates = table.freeze({
		Open = "Open",
		Locked = "Locked",
		Transferring = "Transferring",
		Closed = "Closed",
	}),
}

function Config.Validate(config: any?): (boolean, string?)
	local value = config or Config
	if typeof(value) ~= "table" then return false, "InvalidConfig" end
	local numericFields = {
		"MinimumPlayers",
		"PreferredPlayers",
		"MaximumPlayers",
		"ThreatCount",
		"InviteTtlSeconds",
		"MatchPlaceId",
	}
	for _, field in ipairs(numericFields) do
		local number = value[field]
		if typeof(number) ~= "number" or number ~= number or number == math.huge or number == -math.huge then
			return false, "InvalidConfig:" .. field
		end
	end
	if value.MinimumPlayers ~= 8 or value.PreferredPlayers ~= 10 or value.MaximumPlayers ~= 12 then
		return false, "InvalidPlayerConfiguration"
	end
	if value.ThreatCount ~= 1 then return false, "InvalidThreatCount" end
	if value.InviteTtlSeconds <= 0 then return false, "InvalidInviteTtl" end
	if value.ReadinessPolicy ~= "AllReady" then return false, "ReadinessPolicyRequired" end
	if value.MatchPlaceId <= 0 or value.MatchPlaceId % 1 ~= 0 then
		return false, "MatchPlaceIdRequired"
	end
	return true, nil
end

return table.freeze(Config)
