--!strict
-- RUINED SEASON | MatchResultsStoreProvider
-- Constructs the single configured DataStore adapter for MatchResultsRepository.
-- Store identity, scope, key format, schema, lease duration and return-failure
-- policy are explicit inputs; this module does not invent persistent contracts.

local Provider = {}
Provider.__index = Provider

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function isFinitePositive(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value ~= math.huge and value ~= -math.huge
end

function Provider.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.DataStoreService ~= nil, "DataStoreServiceRequired")
	assert(typeof(dependencies.Config) == "table", "MatchResultsStoreConfigRequired")

	local dataStoreService = dependencies.DataStoreService
	local config = dependencies.Config
	assert(nonEmpty(config.ResultStoreName), "ResultStoreNameRequired")
	assert(nonEmpty(config.ResultStoreScope), "ResultStoreScopeRequired")
	assert(nonEmpty(config.ResultSchemaVersion), "ResultSchemaVersionRequired")
	assert(isFinitePositive(config.ResultClaimLeaseSeconds), "ResultClaimLeaseSecondsRequired")
	assert(nonEmpty(config.ResultKeyPrefix), "ResultKeyPrefixRequired")
	assert(typeof(config.BuildResultKey) == "function", "ResultKeyBuilderRequired")
	assert(typeof(config.MatchIdFromResultKey) == "function", "ResultKeyParserRequired")
	assert(typeof(config.ReturnFailurePolicy) == "function", "ReturnFailurePolicyRequired")

	local storeOk, store = pcall(function()
		if config.ResultStoreOptions ~= nil then
			return dataStoreService:GetDataStore(
				config.ResultStoreName,
				config.ResultStoreScope,
				config.ResultStoreOptions
			)
		end
		return dataStoreService:GetDataStore(config.ResultStoreName, config.ResultStoreScope)
	end)
	assert(storeOk and store ~= nil, "MatchResultsDataStoreUnavailable")
	assert(typeof(store.GetAsync) == "function", "ResultStoreGetAsyncRequired")
	assert(typeof(store.UpdateAsync) == "function", "ResultStoreUpdateAsyncRequired")
	assert(typeof(store.ListKeysAsync) == "function", "ResultStoreListKeysAsyncRequired")

	local result = setmetatable({
		_dataStoreService = dataStoreService,
		_store = store,
		_dependencies = {
			Store = store,
			StoreName = config.ResultStoreName,
			StoreScope = config.ResultStoreScope,
			KeyBuilder = function(matchId)
				return config.BuildResultKey(matchId)
			end,
			SchemaVersion = config.ResultSchemaVersion,
			ClaimLeaseSeconds = config.ResultClaimLeaseSeconds,
			ReturnFailurePolicy = config.ReturnFailurePolicy,
			Clock = dependencies.Clock,
			ListKeyPrefix = config.ResultKeyPrefix,
			MatchIdFromKey = function(keyName)
				return config.MatchIdFromResultKey(keyName)
			end,
			GetReadRequestBudget = function()
				return dataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardRead)
			end,
			GetWriteRequestBudget = function()
				return dataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardWrite)
			end,
			GetListRequestBudget = function()
				return dataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardList)
			end,
		},
		_destroyed = false,
	}, Provider)
	return result
end

function Provider:GetRepositoryDependencies()
	if self._destroyed then return nil, "ProviderUnavailable" end
	return table.clone(self._dependencies), nil
end

function Provider:GetStoreIdentity()
	if self._destroyed then return nil, "ProviderUnavailable" end
	return {
		StoreName = self._dependencies.StoreName,
		StoreScope = self._dependencies.StoreScope,
		SchemaVersion = self._dependencies.SchemaVersion,
		KeyPrefix = self._dependencies.ListKeyPrefix,
	}, nil
end

function Provider:Destroy()
	self._destroyed = true
	-- DataStore instances are owned by Roblox. Destroying the provider only
	-- prevents further construction through this adapter; it never mutates data.
	return true
end

return Provider
