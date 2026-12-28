--!strict
-- RUINED SEASON | Owner-approved match outcome policy provider.
-- No victory threshold, disconnect grace or forfeit policy is defaulted here.
-- Proposed/candidate policy versions are rejected for production use.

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
	return string.find(string.upper(value), "CANDIDATE", 1, true) ~= nil
		or string.find(string.upper(value), "PROVISIONAL", 1, true) ~= nil
end

function Provider.new(configuration: any)
	assert(typeof(configuration) == "table", "OutcomePolicyConfigurationRequired")
	return setmetatable({
		_configuration = table.freeze(table.clone(configuration)),
		_destroyed = false,
	}, Provider)
end

function Provider:GetPolicies(mapId: string, mapVersion: string)
	if self._destroyed then return "Unavailable", nil, "PolicyProviderDestroyed" end
	local config = self._configuration
	if config.ApprovalStatus ~= "Approved"
		or not nonEmpty(config.PolicyRevision)
		or not nonEmpty(config.SurvivorVictoryPolicyVersion)
		or not nonEmpty(config.DisconnectPolicyVersion)
		or not nonEmpty(config.ResultDefinitionVersion)
		or not positive(config.DisconnectGraceSeconds)
		or candidateVersion(config.SurvivorVictoryPolicyVersion)
		or candidateVersion(config.DisconnectPolicyVersion) then
		return "Unavailable", nil, "OwnerApprovedOutcomePoliciesRequired"
	end
	if config.MapId ~= nil and config.MapId ~= mapId then
		return "Rejected", nil, "OutcomePolicyMapMismatch"
	end
	if config.MapVersion ~= nil and config.MapVersion ~= mapVersion then
		return "Rejected", nil, "OutcomePolicyMapVersionMismatch"
	end
	return "Found", {
		PolicyRevision = config.PolicyRevision,
		SurvivorVictoryPolicyVersion = config.SurvivorVictoryPolicyVersion,
		DisconnectPolicyVersion = config.DisconnectPolicyVersion,
		DisconnectGraceSeconds = config.DisconnectGraceSeconds,
		ResultDefinitionVersion = config.ResultDefinitionVersion,
	}, nil
end

function Provider:Destroy()
	self._destroyed = true
	return true
end

return Provider
