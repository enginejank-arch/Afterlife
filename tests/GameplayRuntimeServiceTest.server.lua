--!strict
-- AFTERLIFE | GameplayRuntimeService lifecycle contract tests.

local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local GameplayRuntimeService = require(Services:WaitForChild("GameplayRuntimeService"))

local function expect(condition: boolean, message: string)
	if not condition then error("GameplayRuntimeServiceTest:" .. message) end
end

local matchRecord = {
	MatchId = "gameplay-runtime-test",
	MapId = "HollowForest",
	State = "Completed",
	RosterUserIds = { 101, 202 },
}
local matchService = {
	GetMatchSnapshot = function()
		return {
			MatchId = matchRecord.MatchId,
			MapId = matchRecord.MapId,
			MapVersion = "hollow-forest-test-v1",
			Phase = "Lobby",
		}
	end,
}

local createCalls = 0
local startCalls = 0
local destroyCalls = 0
local readiness = { Status = "Ready", DomainCount = 4 }
local inventoryService = { ServiceName = "InventoryService" }
local service = GameplayRuntimeService.new({
	CreateRuntime = function(record, owner, snapshot)
		createCalls += 1
		expect(record == matchRecord and owner == matchService, "factory receives exact match owners")
		expect(snapshot.MapVersion == "hollow-forest-test-v1", "factory receives authoritative map version")
		return {
			Start = function()
				startCalls += 1
				return true, readiness, nil
			end,
			GetService = function(_, name)
				if name == "InventoryService" then return inventoryService, nil end
				return nil, "RuntimeServiceUnavailable:" .. tostring(name)
			end,
			Destroy = function()
				destroyCalls += 1
				return true, nil
			end,
		}
	end,
})

local initialized, actualReadiness = service:InitializeMatch(matchRecord, matchService)
expect(initialized and actualReadiness == readiness, "gameplay graph starts")
expect(createCalls == 1 and startCalls == 1, "factory and start each execute once")
local ownedInventory, inventoryReason = service:GetService(matchRecord.MatchId, "InventoryService")
expect(ownedInventory == inventoryService and inventoryReason == nil, "active per-match service is exposed by exact match identity")
local wrongMatchService = service:GetService("wrong-match", "InventoryService")
expect(wrongMatchService == nil, "service lookup rejects another match identity")

local duplicate = service:InitializeMatch(matchRecord, matchService)
expect(duplicate == true and createCalls == 1, "same match initialization is idempotent")

local otherRecord = table.clone(matchRecord)
otherRecord.MatchId = "other-match"
local otherStarted, _, otherReason = service:InitializeMatch(otherRecord, matchService)
expect(not otherStarted and otherReason == "ReservedServerGameplayRuntimeAlreadyOwned", "reserved server owns one match graph")

local destroyed, destroyReason = service:DestroyMatch(matchRecord.MatchId)
expect(destroyed and destroyReason == nil and destroyCalls == 1, "match graph destroys once")
local serviceAfterDestroy = service:GetService(matchRecord.MatchId, "InventoryService")
expect(serviceAfterDestroy == nil, "per-match service lookup closes after cleanup")
expect(service:GetReadiness(matchRecord.MatchId) == nil, "readiness clears after destroy")
local reused, _, reuseReason = service:InitializeMatch(otherRecord, matchService)
expect(not reused and reuseReason == "ReservedServerGameplayRuntimeAlreadyOwned", "reserved server cannot be reused for another match")
service:Destroy()

local partialDestroyed = 0
local failing = GameplayRuntimeService.new({
	CreateRuntime = function()
		return {
			Start = function() return false, nil, "CatalogNotReady" end,
			Destroy = function() partialDestroyed += 1 return true end,
		}
	end,
})
local failed, _, failedReason = failing:InitializeMatch(matchRecord, matchService)
expect(not failed and failedReason == "CatalogNotReady", "runtime start failure is propagated")
expect(partialDestroyed == 1, "partially constructed graph is unwound")
failing:Destroy()

local invalidFactoryCalls = 0
local invalid = GameplayRuntimeService.new({
	CreateRuntime = function()
		invalidFactoryCalls += 1
		return {}
	end,
})
local invalidMatchService = {
	GetMatchSnapshot = function()
		return { MatchId = "wrong", MapId = "HollowForest", MapVersion = "map-v1", Phase = "Lobby" }
	end,
}
local rejected = invalid:InitializeMatch(matchRecord, invalidMatchService)
expect(not rejected and invalidFactoryCalls == 0, "mismatched authoritative context blocks factory")
invalid:Destroy()


local cleanupFailure = GameplayRuntimeService.new({
	CreateRuntime = function()
		return {
			Start = function() return false, nil, "RuntimeInitializationFailed" end,
			Destroy = function() return false, "DurableCleanupPending" end,
		}
	end,
})
local cleanupStarted, _, cleanupReason = cleanupFailure:InitializeMatch(matchRecord, matchService)
expect(not cleanupStarted, "cleanup failure does not report runtime startup")
expect(cleanupReason == "RuntimeInitializationFailed;Cleanup:DurableCleanupPending", "partial unwind failure is surfaced")
cleanupFailure:Destroy()

print("GameplayRuntimeServiceTest: passed")
