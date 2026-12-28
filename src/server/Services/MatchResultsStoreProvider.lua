--!strict
-- RUINED SEASON | MatchResultsStoreProvider
-- Lifecycle-compatible extension of the MatchPlace store-provider contract.
-- Store identity, scope, key prefix, schema, claim lease and policy are injected.
-- The provider also supplies key enumeration and DataStore budget adapters for
-- restart recovery; the repository remains the sole owner of aggregate records.

local Provider = {}
Provider.__index = Provider

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function isFinitePositive(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value < math.huge
end

local function validateConfig(config: any)
	if typeof(config) ~= "table" then return false, "MatchResultsStoreConfigurationRequired" end
	if not nonEmpty(config.StoreName) then return false, "MatchResultsStoreNameRequired" end
	if not nonEmpty(config.Scope) then return false, "MatchResultsStoreScopeRequired" end
	if not nonEmpty(config.KeyPrefix) then return false, "MatchResultsKeyPrefixRequired" end
	if not nonEmpty(config.SchemaVersion) then return false, "MatchResultsSchemaVersionRequired" end
	if not isFinitePositive(config.ClaimLeaseSeconds) then return false, "MatchResultsClaimLeaseSecondsRequired" end
	-- Required for ListKeysAsync recovery. Do not guess the MatchId encoding from
	-- a key suffix because that could reinterpret legacy/non-canonical records.
	if typeof(config.MatchIdFromKey) ~= "function" then return false, "MatchResultsKeyParserRequired" end
	if typeof(config.ReturnFailurePolicy) ~= "function" then return false, "ReturnFailurePolicyRequired" end
	return true, nil
end

function Provider.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.DataStoreService ~= nil, "DataStoreServiceRequired")
	assert(dependencies.Config ~= nil, "MatchResultsStoreConfigurationRequired")
	return setmetatable({
		_dataStoreService = dependencies.DataStoreService,
		_config = dependencies.Config,
		_clock = dependencies.Clock or os.time,
		_store = nil,
		_opened = false,
		_destroyed = false,
		_lastFailure = nil,
	}, Provider)
end

function Provider:Open()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._opened then return true, nil end
	local valid, reason = validateConfig(self._config)
	if not valid then
		self._lastFailure = reason
		return false, reason
	end
	if typeof(self._dataStoreService.GetDataStore) ~= "function"
		or typeof(self._dataStoreService.GetRequestBudgetForRequestType) ~= "function" then
		self._lastFailure = "DataStoreServiceUnavailable"
		return false, self._lastFailure
	end
	local ok, store = pcall(function()
		return self._dataStoreService:GetDataStore(self._config.StoreName, self._config.Scope)
	end)
	local contractOk, contractValid = pcall(function()
		return store ~= nil
			and typeof(store.GetAsync) == "function"
			and typeof(store.UpdateAsync) == "function"
			and typeof(store.ListKeysAsync) == "function"
	end)
	if not ok or not contractOk or contractValid ~= true then
		self._lastFailure = "MatchResultsDataStoreUnavailable"
		return false, self._lastFailure
	end
	self._store = store
	self._opened = true
	self._lastFailure = nil
	return true, nil
end

function Provider:GetReadiness()
	if self._destroyed then return false, "ServiceUnavailable" end
	if not self._opened or self._store == nil then
		return false, self._lastFailure or "MatchResultsStoreNotOpened"
	end
	local ok, valid = pcall(function()
		return typeof(self._store.GetAsync) == "function"
			and typeof(self._store.UpdateAsync) == "function"
			and typeof(self._store.ListKeysAsync) == "function"
	end)
	if not ok or not valid then return false, "MatchResultsStoreContractInvalid" end
	return true, nil
end

function Provider:GetRepositoryDependencies()
	local ready, reason = self:GetReadiness()
	if not ready then return nil, reason end
	local keyPrefix = self._config.KeyPrefix
	local schemaVersion = self._config.SchemaVersion
	local claimLeaseSeconds = self._config.ClaimLeaseSeconds
	return {
		Store = self._store,
		KeyBuilder = function(matchId: string)
			if not nonEmpty(matchId) or #matchId > 64 then return nil end
			return keyPrefix .. matchId
		end,
		SchemaVersion = schemaVersion,
		ClaimLeaseSeconds = claimLeaseSeconds,
		ReturnFailurePolicy = self._config.ReturnFailurePolicy,
		Clock = self._clock,
		ListKeyPrefix = keyPrefix,
		MatchIdFromKey = function(keyName: string)
			return self._config.MatchIdFromKey(keyName)
		end,
		GetReadRequestBudget = function()
			return self._dataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardRead)
		end,
		GetWriteRequestBudget = function()
			return self._dataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardWrite)
		end,
		GetListRequestBudget = function()
			return self._dataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardList)
		end,
	}, nil
end

function Provider:GetStoreIdentity()
	local valid, reason = validateConfig(self._config)
	if not valid then return nil, reason end
	return {
		StoreName = self._config.StoreName,
		Scope = self._config.Scope,
		KeyPrefix = self._config.KeyPrefix,
		SchemaVersion = self._config.SchemaVersion,
	}, nil
end

function Provider:Destroy()
	if self._destroyed then return true, nil end
	self._destroyed = true
	self._opened = false
	self._store = nil
	return true, nil
end

return Provider
