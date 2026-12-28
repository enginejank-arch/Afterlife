--!strict
-- MatchService must gate Cinderline outcomes on unresolved Wildfire operations,
-- without blocking maps that do not have the Wildfire simulation.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MatchService = require(Services:WaitForChild("MatchService"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local function eventSignal()
	return { Connect = function() return { Disconnect = function() end } end }
end

local wildfire = {
	Ready = false,
	Snapshot = {
		MatchId = "MATCH_WILDFIRE_RECOVERY_TEST",
		MapVersion = "CR_TEST_V1",
		PendingSpreadCount = 1,
		RecoveryErrorCount = 1,
		RecoveryErrors = { TARGET = "WildfireOwnEffectOutcomeUncertain" },
	},
}
function wildfire:GetReadiness(_matchId: string)
	if not self.Ready then return false, self.Snapshot, "WildfireRecoveryRequired" end
	return true, {
		MatchId = "MATCH_WILDFIRE_RECOVERY_TEST",
		MapVersion = "CR_TEST_V1",
		PendingSpreadCount = 1,
		RecoveryErrorCount = 0,
	}, nil
end
function wildfire:SetMatchPaused(_matchId: string, _paused: boolean) return true, nil end
function wildfire:DestroyMatch(_matchId: string) return true, nil end
function wildfire:Destroy() return true, nil end

local function domain()
	local value = {
		ObjectiveChanged = { Event = eventSignal() },
		StateChanged = { Event = eventSignal() },
	}
	function value:GetReadiness(_matchId: string) return true, nil end
	function value:GetOutcomeSnapshot(matchId: string)
		return "Found", { MatchId = matchId, Participants = {} }, nil
	end
	function value:GetThreatSnapshot(_matchId: string)
		return nil
	end
	function value:SetMatchPaused(_matchId: string, _paused: boolean) return true, nil end
	function value:ApplyMatchPhase(_matchId: string, _phase: string, _revision: number) return "Succeeded", nil, nil end
	function value:DestroyMatch(_matchId: string) return true, nil end
	function value:Destroy() return true, nil end
	return value
end

local objectives = domain()
function objectives:GetOutcomeSnapshot(matchId: string)
	return {
		MatchId = matchId,
		MapId = "CinderlineRidge",
		MapVersion = "CR_TEST_V1",
		RosterRevision = 1,
		IsPaused = false,
		ExtractionReady = false,
	}
end
local participants = domain()
local combat = domain()
local threats = domain()
local hazards = domain()
function hazards:GetReadiness(_matchId: string)
	return {
		PendingEffectCount = 0,
	}, nil
end
function hazards:DestroyMatch(_matchId: string, _reason: string?) return true, nil end

local controller = domain()
local outcomeCalls = {}
local outcomes = {
	GetReadiness = function() return true, nil end,
	Evaluate = function(_self, _context, flags)
		table.insert(outcomeCalls, flags)
		if flags.InfrastructureRecoveryPending then
			return "Pending", nil, "WildfireRecoveryRequired"
		end
		return "Continue", nil, nil
	end,
}
local returns = {
	ReturnReady = { Event = eventSignal() },
	ReturnCompleted = { Event = eventSignal() },
}
local service = MatchService.new({
	Players = {},
	Config = { Validate = function() return true, nil end },
	RoleService = {},
	MapLoader = {},
	MapHazardService = hazards,
	WildfireSpreadService = wildfire,
	DisasterEffectCatalog = { GetForMap = function() return {} end },
	MonsterEffectCatalog = { GetForMap = function() return {} end },
	ObjectiveService = objectives,
	RewardService = {},
	MatchResultsService = {},
	ReturnToHubCoordinator = returns,
	SurvivorStateService = participants,
	CombatService = combat,
	ThreatService = threats,
	MatchOutcomeCoordinator = outcomes,
	SurvivorStateConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	CombatConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	ResultSnapshotBuilder = { Build = function() error("NotUsed") end },
	OperationIdFactory = function() return "wildfire-recovery-test-operation" end,
	ScheduleDisconnectExpiry = function() return true end,
	ScheduleCleanupRetry = function() return true end,
	ScheduleResultRetry = function() return true end,
	EscapeCoordinator = {
		EscapeChanged = { Event = eventSignal() },
		SetMatchPaused = function() return true, nil end,
		DestroyMatch = function() return true, nil end,
	},
	Clock = function() return 100 end,
})

local cinderlineMatch = {
	MatchId = "MATCH_WILDFIRE_RECOVERY_TEST",
	MapId = "CinderlineRidge",
	MapData = { MapVersion = "CR_TEST_V1" },
	MapVersion = "CR_TEST_V1",
	RosterRevision = 1,
	Phase = "Lobby",
	PhaseRevision = 1,
	PhaseHistory = {},
	RosterUserIds = { 1001, 2001 },
	Assignments = {},
	ControllerMode = "EnvironmentController",
	RuntimeContext = {
		MatchId = "MATCH_WILDFIRE_RECOVERY_TEST",
		MapId = "CinderlineRidge",
		MapVersion = "CR_TEST_V1",
		RosterRevision = 1,
		Phase = "Lobby",
		PhaseRevision = 1,
	},
}
service._match = cinderlineMatch
service._setPhase = function(self, phase: string)
	self._match.Phase = phase
	self._match.PhaseRevision += 1
	return true, nil
end

local wildfireReady, _, wildfireReason = service:_wildfireReadiness()
expect(wildfireReady, false, "Cinderline recovery readiness")
expect(wildfireReason, "WildfireRecoveryRequired", "Cinderline recovery reason")
local startOk, _, startReason = service:StartMatch()
expect(startOk, false, "Cinderline start remains blocked")
expect(startReason, "WildfireRecoveryRequired", "Cinderline start blocker")
expect(cinderlineMatch.Phase, "Lobby", "Cinderline remains in Lobby")

local outcomeOk, outcomeReason = service:EvaluateMatchOutcome()
expect(outcomeOk, false, "Cinderline outcome remains pending")
expect(outcomeReason, "WildfireRecoveryRequired", "Cinderline outcome blocker")
expect(outcomeCalls[#outcomeCalls].InfrastructureRecoveryPending, true, "unresolved spread enters infrastructure recovery flags")

wildfire.Ready = true
local recoveredStartOk, recoveredSnapshot = service:StartMatch()
expect(recoveredStartOk, true, "Cinderline start after hazard owner recovery")
expect(cinderlineMatch.Phase, "Preparation", "Cinderline preparation phase after recovery")
expect(recoveredSnapshot.WildfireRecoveryPending, false, "snapshot exposes cleared wildfire recovery gate")

local nonWildfireReadiness, notApplicable, nonWildfireReason = service:_wildfireReadiness()
expect(nonWildfireReadiness, true, "non-Wildfire map is not blocked")
expect(notApplicable.Applicable, false, "non-Wildfire snapshot is not applicable")
expect(nonWildfireReason, nil, "non-Wildfire readiness reason")

service._match = nil
expect(service:Destroy(), true, "service cleanup")
print("MatchServiceWildfireRecoveryTest: Cinderline recovery gates and non-Wildfire map behavior passed")
