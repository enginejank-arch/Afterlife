--!strict
-- AFTERLIFE | GameplayRuntimeService lifecycle contract tests.

local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local GameplayRuntimeService = require(Services:WaitForChild("GameplayRuntimeService"))

local function expect(condition: boolean, message: string)
	if not condition then error("GameplayRuntimeServiceTest:" .. message) end
end

local versionBundle = {
	MapVersion = "hollow-forest-test-v1",
	ContentRevision = "content-test-v1",
	ObjectiveGraphVersion = "objective-test-v1",
	ItemCatalogVersion = "items-test-v1",
	ResourceNodeSetVersion = "resources-test-v1",
	RecipeCatalogVersion = "recipes-test-v1",
	ShelterRegionSetVersion = "shelters-test-v1",
	ThreatAbilityCatalogVersion = "threats-test-v1",
	AccessibilityProfileVersion = "accessibility-test-v1",
}
local matchRecord = {
	MatchId = "gameplay-runtime-test",
	MapId = "HollowForest",
	MapVersion = versionBundle.MapVersion,
	MapVersionBundle = versionBundle,
	RosterRevision = 1,
	State = "Completed",
	RosterUserIds = { 101, 202 },
}
local matchService = {
	GetMatchSnapshot = function()
		return {
			MatchId = matchRecord.MatchId,
			MapId = matchRecord.MapId,
			MapVersion = versionBundle.MapVersion,
			MapVersionBundle = table.clone(versionBundle),
			RosterRevision = matchRecord.RosterRevision,
			Assignments = {
				[101] = { UserId = 101, Role = "Threat" },
				[202] = { UserId = 202, Role = "Survivor" },
			},
			Phase = "Lobby",
		}
	end,
}

local createCalls = 0
local startCalls = 0
local destroyCalls = 0
local readiness = { Status = "Ready", DomainCount = 4 }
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

local duplicate = service:InitializeMatch(matchRecord, matchService)
expect(duplicate == true and createCalls == 1, "same match initialization is idempotent")

local otherRecord = table.clone(matchRecord)
otherRecord.MatchId = "other-match"
local otherStarted, otherReason = service:InitializeMatch(otherRecord, matchService)
expect(not otherStarted and otherReason == "ReservedServerGameplayRuntimeAlreadyOwned", "reserved server owns one match graph")

local destroyed, destroyReason = service:DestroyMatch(matchRecord.MatchId)
expect(destroyed and destroyReason == nil and destroyCalls == 1, "match graph destroys once")
expect(service:GetReadiness(matchRecord.MatchId) == nil, "readiness clears after destroy")
local reused, reuseReason = service:InitializeMatch(otherRecord, matchService)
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
		return { MatchId = "wrong", MapId = "HollowForest", MapVersion = versionBundle.MapVersion, MapVersionBundle = table.clone(versionBundle), RosterRevision = matchRecord.RosterRevision, Assignments = { [101] = { UserId = 101 }, [202] = { UserId = 202 } }, Phase = "Lobby" }
	end,
}
local rejected = invalid:InitializeMatch(matchRecord, invalidMatchService)
expect(not rejected and invalidFactoryCalls == 0, "mismatched authoritative context blocks factory")
invalid:Destroy()

print("GameplayRuntimeServiceTest: passed")
