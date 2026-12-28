--!strict
-- RUINED SEASON | Owner-approved CombatService configuration provider.
-- Health, damage, revive and status-effect values are supplied only by approved
-- per-map configuration. This module intentionally contains no numeric defaults.

local Provider = {}
Provider.__index = Provider

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function positive(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge and value > 0
end

local function candidateVersion(value: string): boolean
	local upper = string.upper(value)
	return string.find(upper, "CANDIDATE", 1, true) ~= nil
		or string.find(upper, "PROVISIONAL", 1, true) ~= nil
end

function Provider.new(configurations: {any})
	local byMap = {}
	for _, config in ipairs(configurations or {}) do
		assert(typeof(config) == "table" and nonEmpty(config.MapId)
			and nonEmpty(config.MapVersion), "InvalidCombatConfiguration")
		local key = config.MapId .. "|" .. config.MapVersion
		assert(byMap[key] == nil, "DuplicateCombatConfiguration")
		byMap[key] = table.freeze(table.clone(config))
	end
	return setmetatable({ _byMap = byMap, _destroyed = false }, Provider)
end

function Provider:GetConfig(matchContext: any, _roster: {Player}, _assignments: any, stateConfig: any)
	if self._destroyed then return "Unavailable", nil, "ProviderDestroyed" end
	if typeof(matchContext) ~= "table" or not nonEmpty(matchContext.MapId)
		or not nonEmpty(matchContext.MapVersion) or typeof(stateConfig) ~= "table" then
		return "Rejected", nil, "InvalidCombatMatchContext"
	end
	local config = self._byMap[matchContext.MapId .. "|" .. matchContext.MapVersion]
	if config == nil then return "Unavailable", nil, "ApprovedCombatConfigurationMissing" end
	if config.ApprovalStatus ~= "Approved" or not nonEmpty(config.PolicyVersion)
		or candidateVersion(config.PolicyVersion)
		or not positive(config.MaxHealth) or not positive(config.InitialHealth)
		or config.InitialHealth > config.MaxHealth or not positive(config.MaxDamagePerEffect)
		or typeof(config.DownedEnabled) ~= "boolean" or typeof(config.ReviveEnabled) ~= "boolean"
		or config.DownedEnabled ~= stateConfig.DownedEnabled
		or config.ReviveEnabled and not config.DownedEnabled
		or typeof(config.EffectCatalog) ~= "table" or typeof(config.EffectCatalog.Get) ~= "function"
		or typeof(config.Authorization) ~= "table" or typeof(config.Authorization.ValidateEffect) ~= "function"
		or typeof(config.OperationIdFactory) ~= "function"
		or (config.ReviveEnabled and (not positive(config.ReviveDurationSeconds)
			or not positive(config.ReviveHealth) or config.ReviveHealth > config.MaxHealth
			or typeof(config.ReviveValidator) ~= "function")) then
		return "Unavailable", nil, "OwnerApprovedCombatConfigurationRequired"
	end
	return "Found", {
		PolicyVersion = config.PolicyVersion,
		MaxHealth = config.MaxHealth,
		InitialHealth = config.InitialHealth,
		MaxDamagePerEffect = config.MaxDamagePerEffect,
		DownedEnabled = config.DownedEnabled,
		ReviveEnabled = config.ReviveEnabled,
		ReviveDurationSeconds = config.ReviveDurationSeconds,
		ReviveHealth = config.ReviveHealth,
		EffectCatalog = config.EffectCatalog,
		Authorization = config.Authorization,
		ReviveValidator = config.ReviveValidator,
		OperationIdFactory = config.OperationIdFactory,
	}, nil
end

function Provider:Destroy()
	self._destroyed = true
	table.clear(self._byMap)
	return true
end

return Provider
