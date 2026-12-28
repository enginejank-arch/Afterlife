--!strict
-- AFTERLIFE | MatchService phase revision contract test.

local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local MatchService = require(Services:WaitForChild("MatchService"))

local function expect(condition: boolean, message: string)
	if not condition then error("MatchServicePhaseRevisionTest:" .. message) end
end

local config = {
	MatchTimings = {
		PreparationSeconds = 3600,
		ActiveSeconds = 3600,
		EscalationSeconds = 3600,
		FinalObjectiveSeconds = 3600,
		ResultsSeconds = 3600,
		ReturningSeconds = 3600,
	},
	Validate = function()
		return true, nil
	end,
}

local function newSignal()
	local listeners = {}
	local signal = {}
	signal.Event = signal
	function signal:Connect(callback)
		table.insert(listeners, callback)
		return { Disconnect = function()
			for i, candidate in ipairs(listeners) do
				if candidate == callback then table.remove(listeners, i) break end
			end
		end }
	end
	function signal:Fire(...)
		for _, callback in ipairs(table.clone(listeners)) do callback(...) end
	end
	function signal:Destroy() table.clear(listeners) end
	return signal
end

local objectiveChanged = newSignal()
local returnReady = newSignal()
local returnCompleted = newSignal()
local objectiveService = {
	ObjectiveChanged = objectiveChanged,
	GetOutcomeSnapshot = function()
		return {
			ExtractionReady = false,
			EscapedUserIds = {},
			EscapedCount = 0,
		}
	end,
}

local participantService = {
	StateChanged = { Event = newSignal() },
	ApplyMatchPhase = function() return "Succeeded", nil, nil end,
	GetOutcomeSnapshot = function()
		return "Found", { Participants = {} }, nil
	end,
}
local phaseDomain = { ApplyMatchPhase = function() return "Succeeded", nil, nil end }
local service = MatchService.new({
	Players = {},
	Config = config,
	RoleService = { ClearAssignments = function() end },
	MapLoader = { DestroyMap = function() end },
	MapHazardService = { DestroyMatch = function() end },
	WildfireSpreadService = { DestroyMatch = function() end },
	DisasterEffectCatalog = {},
	MonsterEffectCatalog = {},
	ObjectiveService = objectiveService,
	SurvivorStateService = participantService,
	CombatService = phaseDomain,
	ThreatService = {
		ApplyMatchPhase = function() return "Succeeded", nil, nil end,
		GetThreatSnapshot = function() return nil end,
	},
	MatchOutcomeCoordinator = {},
	SurvivorStateConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	CombatConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	ResultSnapshotBuilder = { Build = function() error("NotUsed") end },
	OperationIdFactory = function() return "phase-revision-test-operation" end,
	ScheduleDisconnectExpiry = function() return true end,
	ScheduleCleanupRetry = function() return true end,
	RewardService = {},
	MatchResultsService = {},
	ReturnToHubCoordinator = { ReturnReady = returnReady, ReturnCompleted = returnCompleted },
	ScheduleResultRetry = function() end,
	DisconnectPolicy = function() return "Draw" end,
	Clock = function() return 100 end,
	CreateSignal = newSignal,
	ScheduleCleanupRetry = function() return true end,
	ScheduleDisconnectExpiry = function() return true end,
	ScheduleResultRetry = function() return true end,
})

service._match = {
	PhaseHistory = {},
	MatchId = "phase-revision-test",
	MapId = "HollowForest",
	RuntimeContext = {
		MatchId = "phase-revision-test",
		MapId = "HollowForest",
		MapVersion = "map-test-v1",
		RosterRevision = 1,
		Phase = "Lobby",
		PhaseRevision = 1,
	},
	Phase = "Lobby",
	PhaseRevision = 1,
	PhaseStartedAt = 100,
	PhaseDeadline = nil,
	PhaseHistory = {},
	Outcome = nil,
	RosterUserIds = {},
	Assignments = {},
	ThreatUserId = nil,
	ActiveSurvivorCount = 0,
	DisconnectedUserIds = {},
	MapData = { MapVersion = "map-test-v1" },
}

local initial = service:GetMatchSnapshot()
expect(initial.PhaseRevision == 1, "initial revision is positive")

local preparationChanged = service:SetPhase("Preparation")
expect(preparationChanged == true, "Lobby to Preparation transition succeeds")
local preparation = service:GetMatchSnapshot()
expect(preparation.Phase == "Preparation", "Preparation phase is visible")
expect(preparation.PhaseRevision == 2, "first phase transition increments revision")

local activeChanged = service:SetPhase("Active")
expect(activeChanged == true, "Preparation to Active transition succeeds")
local active = service:GetMatchSnapshot()
expect(active.Phase == "Active", "Active phase is visible")
expect(active.PhaseRevision == 3, "second phase transition increments revision")

service._destroyed = true
service:_stopTimer()
service._objectiveConnection:Disconnect()
service._returnReadyConnection:Disconnect()
service._returnConnection:Disconnect()
service.PhaseChanged:Destroy()
objectiveChanged:Destroy()
returnReady:Destroy()
returnCompleted:Destroy()

print("MatchServicePhaseRevisionTest: passed")
