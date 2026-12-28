--!strict
-- MatchClientPublicationCoordinator transaction/lifecycle integration tests.
local services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Coordinator = require(services:WaitForChild("MatchClientPublicationCoordinator"))

local function waitFor(predicate, message)
	local deadline = os.clock() + 3
	while not predicate() and os.clock() < deadline do task.wait() end
	assert(predicate(), message)
end

local function newSignal()
	local listeners = {}
	local signal = {}
	function signal:Connect(callback)
		table.insert(listeners, callback)
		local connected = true
		return { Disconnect = function()
			if not connected then return end
			connected = false
			for index, existing in ipairs(listeners) do
				if existing == callback then table.remove(listeners, index) break end
				end
			end }
		end
	function signal:Fire(...)
		for _, callback in ipairs(table.clone(listeners)) do callback(...) end
	end
	function signal:Destroy() table.clear(listeners) end
	return signal
end

local function safeProvider()
	return { GetSafeSnapshot = function() return {
		SnapshotType = "TestProjection", DomainRevision = 0, Payload = {},
	} end }
end

local player = { UserId = 501, Parent = nil }
local players = { byId = { [501] = player }, current = { player } }
player.Parent = players
function players:GetPlayerByUserId(userId) return self.byId[userId] end
function players:GetPlayers() return self.current end

local profileLoadedSignal = newSignal()
local phaseChangedSignal = newSignal()
-- Mirrors native BindableEvent: composition must subscribe to its .Event signal.
local profileLoaded = { Event = profileLoadedSignal }
local phaseChanged = { Event = phaseChangedSignal }
local snapshot = {
	MatchId = "publication-coordinator-match",
	MapId = "HollowForest",
	MapVersion = "HOLLOW-FOREST-V1",
	RosterRevision = 8,
	RosterUserIds = { player.UserId },
	Phase = "Lobby",
	PhaseRevision = 1,
}
local matchService = {
	PhaseChanged = phaseChanged,
	GetMatchSnapshot = function() return snapshot end,
}
local inventoryService = { InventoryChanged = { Event = newSignal() } }
local objectiveService = { ObjectiveChanged = { Event = newSignal() } }
local survivorStateService = { StateChanged = { Event = newSignal() } }
local combatService = { ParticipantChanged = { Event = newSignal() } }
local roleService = {}

local publisher = { providers = {}, publishCalls = 0, failNext = true, unregisterCalls = 0 }
function publisher:RegisterDomain(domain, provider)
	assert(self.providers[domain] == nil, "duplicate registration should not be attempted")
	self.providers[domain] = provider
	return true, nil
end
function publisher:UnregisterDomain(domain, provider)
	assert(self.providers[domain] == provider, "rollback must use exact provider identity")
	self.providers[domain] = nil
	self.unregisterCalls += 1
	return true, nil
end
function publisher:PublishAll(_player)
	self.publishCalls += 1
	if self.failNext then
		self.failNext = false
		return false, "InjectedSnapshotDeliveryFailure"
	end
	return true, nil
end
function publisher:PublishDomain() return true, nil end

local objectiveProviderDestroyCalls = 0
local matchProviderDestroyCalls = 0
local providerModule = {
	new = function()
		return {
			SurvivorState = safeProvider(),
			Combat = safeProvider(),
			Objectives = {
				GetSafeSnapshot = function() return { SnapshotType = "Objectives", DomainRevision = 0, Payload = {} } end,
				Destroy = function() objectiveProviderDestroyCalls += 1 return true end,
			},
			Inventory = safeProvider(),
		}
	end,
}
local bridgeCreateCalls, bridgeDestroyCalls = 0, 0
local bridgeModule = {
	new = function(deps)
		bridgeCreateCalls += 1
		return {
			PublishAll = function(_, target)
				assert(deps.GetPlayerMatchContext(target).MatchId == snapshot.MatchId,
					"bridge context must be derived from the exact admitted match")
				return deps.Publisher:PublishAll(target)
			end,
			Destroy = function() bridgeDestroyCalls += 1 return true end,
		}
	end,
}
local phaseProviderModule = {
	new = function()
		return {
			GetSafeSnapshot = safeProvider().GetSafeSnapshot,
			Destroy = function() matchProviderDestroyCalls += 1 return true end,
		}
	end,
}

local coordinator = Coordinator.new({
	Players = players,
	ProfileSessionService = { ProfileLoaded = profileLoaded },
	Publisher = publisher,
	SnapshotProvidersModule = providerModule,
	PublicationBridgeModule = bridgeModule,
	MatchPhaseProviderModule = phaseProviderModule,
	SurvivorStateService = survivorStateService,
	CombatService = combatService,
	ObjectiveService = objectiveService,
	RoleService = roleService,
	MatchConfigVersion = "match-config.v1",
	IsPlayer = function(value) return value == player end,
})
local record = {
	MatchId = snapshot.MatchId,
	MapId = snapshot.MapId,
	MapVersion = snapshot.MapVersion,
	RosterRevision = snapshot.RosterRevision,
	RosterUserIds = table.clone(snapshot.RosterUserIds),
}
local gameplayRuntime = {
	GetService = function(_, matchId, serviceName)
		assert(matchId == record.MatchId and serviceName == "InventoryService",
			"factory service lookup must use exact match ownership")
		return inventoryService, nil
	end,
}

local prepared, cleanup, pendingReason = coordinator:Prepare(record, matchService, gameplayRuntime)
assert(prepared == false and typeof(cleanup) == "function" and pendingReason == "GameplayPublicationPending",
	"initial partial publication must remain pending and retain cleanup")
assert(bridgeCreateCalls == 1 and publisher.publishCalls == 1,
	"first preparation should create one bridge and attempt one full publication")
assert(#(function() local result = {}; for _ in pairs(publisher.providers) do table.insert(result, true) end; return result end)() == 5,
	"all required domains must be registered before first publication")

prepared, cleanup = coordinator:Prepare(record, matchService, gameplayRuntime)
assert(prepared == true and typeof(cleanup) == "function",
	"retry should reuse the existing publication graph and finish the snapshot")
assert(bridgeCreateCalls == 1 and publisher.publishCalls == 2,
	"retry must not duplicate bridge or domain construction")

snapshot.Phase = "Preparation"
snapshot.PhaseRevision = 2
phaseChangedSignal:Fire("Preparation", table.clone(snapshot))
waitFor(function() return publisher.publishCalls == 3 end,
	"committed phase transition should publish all domains after phase fan-out")
profileLoadedSignal:Fire(player)
assert(publisher.publishCalls == 4, "profile reconnect should trigger an authoritative full snapshot")

assert(cleanup() == true, "publication transaction should clean up")
assert(cleanup() == true, "publication cleanup callback must be idempotent")
assert(next(publisher.providers) == nil and publisher.unregisterCalls == 5,
	"cleanup must unregister every provider")
assert(bridgeDestroyCalls == 1 and objectiveProviderDestroyCalls == 1 and matchProviderDestroyCalls == 1,
	"bridge and owned provider event subscriptions should be destroyed exactly once")
local callsAfterCleanup = publisher.publishCalls
phaseChangedSignal:Fire("Active", table.clone(snapshot))
profileLoaded:Fire(player)
task.wait()
assert(publisher.publishCalls == callsAfterCleanup, "no publication should occur after cleanup")

coordinator:Destroy()
inventoryService.InventoryChanged.Event:Destroy()
objectiveService.ObjectiveChanged.Event:Destroy()
survivorStateService.StateChanged.Event:Destroy()
combatService.ParticipantChanged.Event:Destroy()
profileLoadedSignal:Destroy()
phaseChangedSignal:Destroy()
print("MatchClientPublicationCoordinatorTest: passed")
