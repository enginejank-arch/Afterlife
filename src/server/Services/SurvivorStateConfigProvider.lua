--!strict
-- RUINED SEASON | Owner-approved participant-state policy configuration.
-- No downed, revive, reconnect or timing behavior is defaulted.

local Provider = {}
Provider.__index = Provider

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function candidateVersion(value: string): boolean
	local upper = string.upper(value)
	return string.find(upper, "CANDIDATE", 1, true) ~= nil
		or string.find(upper, "PROVISIONAL", 1, true) ~= nil
end

function Provider.new(configuration: any)
	assert(typeof(configuration) == "table", "SurvivorStateConfigurationRequired")
	return setmetatable({ _configuration = table.freeze(table.clone(configuration)), _destroyed = false }, Provider)
end

function Provider:GetConfig(matchContext: any)
	if self._destroyed then return "Unavailable", nil, "ProviderDestroyed" end
	local config = self._configuration
	if config.ApprovalStatus ~= "Approved" or not nonEmpty(config.PolicyVersion)
		or candidateVersion(config.PolicyVersion) or typeof(config.DownedEnabled) ~= "boolean" or typeof(config.ReconnectEnabled) ~= "boolean"
		or (config.ReconnectEnabled and typeof(config.RejoinValidator) ~= "function")
		or typeof(config.OperationIdFactory) ~= "function" then
		return "Unavailable", nil, "OwnerApprovedSurvivorStatePolicyRequired"
	end
	if typeof(matchContext) ~= "table" or not nonEmpty(matchContext.MatchId)
		or not nonEmpty(matchContext.MapId) or not nonEmpty(matchContext.MapVersion) then
		return "Rejected", nil, "InvalidSurvivorStateMatchContext"
	end
	return "Found", {
		PolicyVersion = config.PolicyVersion,
		DownedEnabled = config.DownedEnabled,
		ReconnectEnabled = config.ReconnectEnabled,
		RejoinValidator = config.RejoinValidator,
		OperationIdFactory = config.OperationIdFactory,
	}, nil
end

function Provider:Destroy()
	self._destroyed = true
	return true
end

return Provider
