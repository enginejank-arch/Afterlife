--!strict
-- MatchResultsStoreProvider must bind explicit persistent contracts and budget types.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Provider = require(Services:WaitForChild("MatchResultsStoreProvider"))

local store = {
	GetAsync = function() return nil end,
	UpdateAsync = function() return nil end,
	ListKeysAsync = function() return nil end,
}
local requestedName, requestedScope = nil, nil
local budgetValues = {
	[Enum.DataStoreRequestType.StandardRead] = 12,
	[Enum.DataStoreRequestType.StandardWrite] = 7,
	[Enum.DataStoreRequestType.StandardList] = 3,
}
local seenBudgetTypes = {}
local dataStoreService = {}
function dataStoreService:GetDataStore(name, scope, options)
	requestedName, requestedScope = name, scope
	assert(options == nil, "unexpected options")
	return store
end
function dataStoreService:GetRequestBudgetForRequestType(requestType)
	table.insert(seenBudgetTypes, requestType)
	return budgetValues[requestType] or 0
end

local config = {
	ResultStoreName = "AFTERLIFE_TEST_RESULTS",
	ResultStoreScope = "test-scope",
	ResultSchemaVersion = "result-schema-test",
	ResultClaimLeaseSeconds = 45,
	ResultKeyPrefix = "R_",
	BuildResultKey = function(matchId) return "R_" .. matchId end,
	MatchIdFromResultKey = function(key) return string.match(key, "^R_(.+)$") end,
	ReturnFailurePolicy = function() return false end,
}
local provider = Provider.new({
	DataStoreService = dataStoreService,
	Config = config,
	Clock = function() return 100 end,
})
assert(requestedName == config.ResultStoreName and requestedScope == config.ResultStoreScope,
	"provider must use the configured store name and scope")
local identity = provider:GetStoreIdentity()
assert(identity.StoreName == config.ResultStoreName, "store identity name")
assert(identity.StoreScope == config.ResultStoreScope, "store identity scope")
assert(identity.SchemaVersion == config.ResultSchemaVersion, "store schema version")
assert(identity.KeyPrefix == config.ResultKeyPrefix, "store key prefix")

local dependencies, dependencyReason = provider:GetRepositoryDependencies()
assert(dependencies ~= nil and dependencyReason == nil, "repository dependencies must be available")
assert(dependencies.Store == store, "repository and provider must share the same store instance")
assert(dependencies.KeyBuilder("MATCH_1") == "R_MATCH_1", "provider must use configured key builder")
assert(dependencies.MatchIdFromKey("R_MATCH_1") == "MATCH_1", "provider must use configured key parser")
assert(dependencies.SchemaVersion == config.ResultSchemaVersion, "schema must not be invented")
assert(dependencies.ClaimLeaseSeconds == 45, "claim lease must be injected")
assert(dependencies.GetReadRequestBudget() == 12, "StandardRead budget callback")
assert(dependencies.GetWriteRequestBudget() == 7, "StandardWrite budget callback")
assert(dependencies.GetListRequestBudget() == 3, "StandardList budget callback")
assert(seenBudgetTypes[1] == Enum.DataStoreRequestType.StandardRead, "modern StandardRead enum")
assert(seenBudgetTypes[2] == Enum.DataStoreRequestType.StandardWrite, "modern StandardWrite enum")
assert(seenBudgetTypes[3] == Enum.DataStoreRequestType.StandardList, "modern StandardList enum")

local missingConfig = table.clone(config)
missingConfig.ResultStoreScope = nil
local missingOk = pcall(function()
	Provider.new({ DataStoreService = dataStoreService, Config = missingConfig })
end)
assert(not missingOk, "missing persisted scope must fail closed")

local failedStoreService = {
	GetDataStore = function() error("DataStoreServiceUnavailable") end,
}
local storeOk = pcall(function()
	Provider.new({ DataStoreService = failedStoreService, Config = config })
end)
assert(not storeOk, "store acquisition failure must fail closed")

provider:Destroy()
local afterDestroy, afterDestroyReason = provider:GetRepositoryDependencies()
assert(afterDestroy == nil and afterDestroyReason == "ProviderUnavailable", "destroyed provider must stop exposing dependencies")

print("MatchResultsStoreProvider self-test: passed")
