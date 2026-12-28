--!strict
-- MatchClientPublicationFactory composes transport and per-match providers once.
local Factory = require(game:GetService("ServerScriptService")
	:WaitForChild("RuinedSeasonServices"):WaitForChild("MatchClientPublicationFactory"))
local Adapter = require(game:GetService("ServerScriptService")
	:WaitForChild("RuinedSeasonServices"):WaitForChild("MatchSnapshotPublisherLifecycleAdapter"))

local trace = {}
local provisionedFolder = {}
local remotes = {
	MatchSnapshot = {},
	MatchNotification = {},
	MatchIntent = {},
	MatchStatusRequest = {},
	MatchStatusResponse = {},
}
local remoteProvisioner = {
	GetOrCreate = function(storage)
		assert(storage == "ReplicatedStorage", "provisioner receives the exact server container")
		table.insert(trace, "remotes")
		return provisionedFolder, remotes, nil
	end,
}
local capturedPublisherDependencies
local publisher = {
	RegisterDomain = function() return true, nil end,
	UnregisterDomain = function() return true, nil end,
	PublishDomain = function() return true, nil end,
	PublishAll = function() return true, nil end,
	Destroy = function()
		table.insert(trace, "publisher-destroy")
		return true, nil
	end,
}
local publisherModule = {
	new = function(dependencies)
		capturedPublisherDependencies = dependencies
		table.insert(trace, "publisher-create")
		return publisher
	end,
}
local coordinatorDependencies
local coordinatorDestroyAttempts = 0
local coordinator = {
	Prepare = function(_, record, matchService, gameplayRuntime)
		return true, function() return true end, nil
	end,
	GetPlayerMatchContext = function(_, player)
		return { MatchId = "factory-match", UserId = player.UserId }
	end,
	Destroy = function()
		coordinatorDestroyAttempts += 1
		table.insert(trace, "coordinator-destroy")
		if coordinatorDestroyAttempts == 1 then return false, "ProviderCleanupPending" end
		return true, nil
	end,
}
local coordinatorModule = {
	new = function(dependencies)
		coordinatorDependencies = dependencies
		table.insert(trace, "coordinator-create")
		return coordinator
	end,
}
local modules = {
	MatchRemoteProvisioner = remoteProvisioner,
	MatchSnapshotPublisher = publisherModule,
	MatchSnapshotPublisherLifecycleAdapter = Adapter,
	MatchClientPublicationCoordinator = coordinatorModule,
	SurvivorClientSnapshotProviders = {},
	SurvivorClientPublicationBridge = {},
	MatchPhaseSnapshotProvider = {},
}
local factory = assert(Factory.new({
	Modules = modules,
	ReplicatedStorage = "ReplicatedStorage",
	HttpService = {},
	Players = {},
	ProfileSessionService = {},
	SurvivorStateService = {},
	CombatService = {},
	ObjectiveService = {},
	RoleService = {},
	ProtocolVersion = "protocol.v1",
	MatchConfigVersion = "match-config.v1",
	Clock = function() return 100 end,
}))
assert(trace[1] == "remotes" and trace[2] == "publisher-create" and trace[3] == "coordinator-create",
	"factory must provision remotes before publisher and coordinator construction")
assert(capturedPublisherDependencies.MatchSnapshotRemote == remotes.MatchSnapshot
	and capturedPublisherDependencies.MatchNotificationRemote == remotes.MatchNotification,
	"only the correct projection remotes are bound to snapshot publisher")
assert(capturedPublisherDependencies.ProtocolVersion == "protocol.v1"
	and capturedPublisherDependencies.MatchConfigVersion == nil,
	"protocol version must be explicit; client context derives MatchConfigVersion from coordinator")
assert(coordinatorDependencies.Publisher ~= nil
	and coordinatorDependencies.SnapshotProvidersModule == modules.SurvivorClientSnapshotProviders
	and coordinatorDependencies.PublicationBridgeModule == modules.SurvivorClientPublicationBridge,
	"the composed coordinator receives the owner modules and lifecycle publisher")
local getContext = capturedPublisherDependencies.GetPlayerMatchContext
local context = getContext({ UserId = 7001 })
assert(context.MatchId == "factory-match" and context.UserId == 7001,
	"publisher context delegates to the same coordinator instance")
assert(factory:Start() == true, "factory starts its publisher lifecycle")
local prepared, cleanup = factory:PrepareGameplay({ MatchId = "factory-match" }, {}, {})
assert(prepared == true and typeof(cleanup) == "function", "factory delegates per-match preparation")

local firstDestroy, firstReason = factory:Destroy()
assert(firstDestroy == false and firstReason == "ProviderCleanupPending",
	"publisher remains available while provider cleanup is pending")
assert(trace[#trace] == "coordinator-destroy", "publisher must not be destroyed before coordinator cleanup")
local secondDestroy = factory:Destroy()
assert(secondDestroy == true, "factory cleanup can retry")
assert(trace[#trace] == "publisher-destroy", "publisher is destroyed after provider cleanup succeeds")
assert(factory:Destroy() == true, "factory Destroy is idempotent")

print("MatchClientPublicationFactoryTest: passed")
