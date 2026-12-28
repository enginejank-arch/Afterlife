--!strict
-- RUINED SEASON | Versioned Threat ability configuration provider.
-- Production profiles are injected from owner-approved configuration. This module
-- intentionally ships with no numeric defaults or implicit fallback profiles.

local Provider = {}
Provider.__index = Provider

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function positive(value: any): boolean
	return finite(value) and value > 0
end

local function nonNegative(value: any): boolean
	return finite(value) and value >= 0
end

local function cloneSafe(value: any): any
	if typeof(value) ~= "table" then return value end
	local output = {}
	for key, child in pairs(value) do output[key] = cloneSafe(child) end
	return output
end

local function freezeDeep(value: any): any
	if typeof(value) ~= "table" then return value end
	for _, child in pairs(value) do freezeDeep(child) end
	return table.freeze(value)
end

local function key(mapId: string, mapVersion: string, suffix: string): string
	return mapId .. "|" .. mapVersion .. "|" .. suffix
end

local function validateResourcePolicy(policy: any, mapId: string, mapVersion: string): (boolean, string?)
	if typeof(policy) ~= "table" or policy.MapId ~= mapId or policy.MapVersion ~= mapVersion
		or policy.PolicyStatus ~= "Approved" or policy.NumericTuningApproved ~= true
		or not nonEmpty(policy.PolicyVersion) or not nonNegative(policy.InitialBalance)
		or not positive(policy.MaximumBalance) or policy.InitialBalance > policy.MaximumBalance
		or not nonNegative(policy.RegenerationPerSecond) then
		return false, "ThreatResourcePolicyNotApprovedOrIncomplete"
	end
	return true, nil
end

local function validateAbilityProfile(profile: any, mapId: string, mapVersion: string,
	abilityId: string, catalogVersion: string, definitionVersion: any): (boolean, string?)
	if typeof(profile) ~= "table" or profile.MapId ~= mapId or profile.MapVersion ~= mapVersion
		or profile.AbilityId ~= abilityId or profile.CatalogVersion ~= catalogVersion
		or profile.DefinitionVersion ~= definitionVersion or profile.CatalogStatus ~= "Approved"
		or profile.NumericTuningApproved ~= true or not nonEmpty(profile.ProfileVersion)
		or not positive(profile.CooldownSeconds) or not nonNegative(profile.ResourceCost)
		or not positive(profile.TelegraphSeconds) or not positive(profile.ActiveSeconds)
		or not positive(profile.RangeStuds) or not positive(profile.MaxTargets)
		or profile.MaxTargets % 1 ~= 0 or typeof(profile.RequireLineOfSight) ~= "boolean"
		or (profile.CooldownStartPolicy ~= "OnReservation" and profile.CooldownStartPolicy ~= "OnTelegraphStart" and profile.CooldownStartPolicy ~= "OnEffectCommit")
		or (profile.ResourceConsumptionPolicy ~= "OnReservation" and profile.ResourceConsumptionPolicy ~= "OnTelegraphStart" and profile.ResourceConsumptionPolicy ~= "OnEffectCommit")
		or typeof(profile.AllowedRegionIds) ~= "table" or #profile.AllowedRegionIds == 0
		or not nonEmpty(profile.TelegraphEffectDefinitionId)
		or not nonEmpty(profile.TelegraphEffectDefinitionVersion) then
		return false, "ThreatAbilityProfileNotApprovedOrIncomplete"
	end
	return true, nil
end

function Provider.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	local profiles = {}
	local sharedCooldownStartPolicy = nil
	for _, profile in ipairs(dependencies.Profiles or {}) do
		assert(typeof(profile) == "table" and nonEmpty(profile.MapId)
			and nonEmpty(profile.MapVersion) and nonEmpty(profile.AbilityId), "InvalidThreatAbilityProfile")
		if profile.CooldownStartPolicy ~= nil then
			if sharedCooldownStartPolicy == nil then
				sharedCooldownStartPolicy = profile.CooldownStartPolicy
			else
				assert(sharedCooldownStartPolicy == profile.CooldownStartPolicy,
					"ThreatCooldownChargePointMustBeSharedAcrossArchetypes")
			end
		end
		local profileKey = key(profile.MapId, profile.MapVersion, profile.AbilityId)
		assert(profiles[profileKey] == nil, "DuplicateThreatAbilityProfile")
		profiles[profileKey] = freezeDeep(cloneSafe(profile))
	end
	local resourcePolicies = {}
	for _, policy in ipairs(dependencies.ResourcePolicies or {}) do
		assert(typeof(policy) == "table" and nonEmpty(policy.MapId)
			and nonEmpty(policy.MapVersion) and finite(policy.ThreatUserId), "InvalidThreatResourcePolicy")
		local policyKey = key(policy.MapId, policy.MapVersion, tostring(policy.ThreatUserId))
		assert(resourcePolicies[policyKey] == nil, "DuplicateThreatResourcePolicy")
		resourcePolicies[policyKey] = freezeDeep(cloneSafe(policy))
	end
	return setmetatable({
		_profiles = profiles,
		_resourcePolicies = resourcePolicies,
		_sharedCooldownStartPolicy = sharedCooldownStartPolicy,
		_destroyed = false,
	}, Provider)
end

function Provider:GetAbilityProfile(mapId: string, mapVersion: string, abilityId: string,
	catalogVersion: string, definitionVersion: any)
	if self._destroyed then return "Unavailable", nil, "ProviderDestroyed" end
	local profile = self._profiles[key(mapId, mapVersion, abilityId)]
	if profile == nil then return "Unavailable", nil, "ThreatAbilityProfileMissing:" .. tostring(abilityId) end
	local valid, reason = validateAbilityProfile(profile, mapId, mapVersion,
		abilityId, catalogVersion, definitionVersion)
	if not valid then return "Unavailable", nil, reason end
	return "Found", profile, nil
end

function Provider:GetResourcePolicy(mapId: string, mapVersion: string, threatUserId: number)
	if self._destroyed then return "Unavailable", nil, "ProviderDestroyed" end
	local policy = self._resourcePolicies[key(mapId, mapVersion, tostring(threatUserId))]
	if policy == nil then return "Unavailable", nil, "ThreatResourcePolicyMissing" end
	local valid, reason = validateResourcePolicy(policy, mapId, mapVersion)
	if not valid then return "Unavailable", nil, reason end
	return "Found", policy, nil
end

function Provider:ValidateMapReadiness(mapId: string, mapVersion: string, definitions: {any},
	catalogVersion: string, threatUserId: number): (boolean, string?)
	if self._destroyed then return false, "ProviderDestroyed" end
	if typeof(definitions) ~= "table" or #definitions == 0 then
		return false, "ThreatAbilityDefinitionsMissing"
	end
	local resourceStatus, resourcePolicy, resourceReason = self:GetResourcePolicy(mapId, mapVersion, threatUserId)
	if resourceStatus ~= "Found" or resourcePolicy == nil then
		return false, resourceReason or "ThreatResourcePolicyUnavailable"
	end
	for _, definition in ipairs(definitions) do
		local status, _, reason = self:GetAbilityProfile(
			mapId, mapVersion, definition.AbilityId, catalogVersion, definition.DefinitionVersion
		)
		if status ~= "Found" then return false, reason or ("ThreatAbilityProfileUnavailable:" .. tostring(definition.AbilityId)) end
	end
	return true, nil
end

function Provider:Destroy()
	self._destroyed = true
	return true
end

return Provider
