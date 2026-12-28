--!strict
-- The match owner must pause/resume every gameplay domain as one fail-closed operation.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MatchService = require(Services:WaitForChild("MatchService"))

local function eventSignal()
	local listeners = {}
	local signal = {}
	signal.Event = signal
	function signal:Connect(callback)
		table.insert(listeners, callback)
		local connected = true
		return { Disconnect = function()
			if not connected then return end
			connected = false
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
local function fakeDomain(name)
	local domain = { Name = name, IsPaused = false, Calls = {} }
	function domain:SetMatchPaused(matchId, paused)
		table.insert(self.Calls, { MatchId = matchId, Paused = paused })
		if self.FailResume == true and paused == false then return false, "InjectedResumeFailure" end
		self.IsPaused = paused
		return true, nil
	end
	return domain
end

local threat = fakeDomain("ThreatService")
local objectives = fakeDomain("ObjectiveService")
objectives.ObjectiveChanged = { Event = eventSignal() }
local escape = fakeDomain("EscapeCoordinator")
escape.EscapeChanged = { Event = eventSignal() }
local combat = fakeDomain("CombatService")
local hazards = fakeDomain("MapHazardService")
local wildfire = fakeDomain("WildfireSpreadService")
local participants = fakeDomain("SurvivorStateService")
participants.StateChanged = { Event = eventSignal() }
local returns = { ReturnReady = { Event = eventSignal() }, ReturnCompleted = { Event = eventSignal() } }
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
	ThreatService = threat,
	MatchOutcomeCoordinator = {},
	CreateSignal = eventSignal,
	SurvivorStateConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	CombatConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
	ResultSnapshotBuilder = { Build = function() error("NotUsed") end },
	OperationIdFactory = function() return "pause-test-id" end,
	ScheduleDisconnectExpiry = function() return true end,
	ScheduleCleanupRetry = function() return true end,
	ScheduleResultRetry = function() return true end,
	EscapeCoordinator = escape,
	Clock = os.clock,
})
service._match = { MatchId = "match-pause-propagation-test" }

local paused, pauseReason = service:_setGameplayPaused(true)
assert(paused == true, "All domains should accept pause: " .. tostring(pauseReason))
for _, domain in ipairs({ threat, objectives, escape, combat, participants, hazards, wildfire }) do
	assert(domain.IsPaused == true, domain.Name .. " did not enter paused state")
end

local resumed, resumeReason = service:_setGameplayPaused(false)
assert(resumed == true, "All domains should resume atomically: " .. tostring(resumeReason))
for _, domain in ipairs({ threat, objectives, escape, combat, participants, hazards, wildfire }) do
	assert(domain.IsPaused == false, domain.Name .. " did not resume")
end

combat.FailResume = true
local rejectedResume = service:_setGameplayPaused(false)
assert(rejectedResume == false, "Injected resume failure must fail closed")
for _, domain in ipairs({ threat, objectives, escape, combat, participants, hazards, wildfire }) do
	assert(domain.IsPaused == true, domain.Name .. " was left partially resumed")
end
assert(service._match.PausePropagationPending == true, "Pause propagation failure must remain visible")

service._match = nil
service:Destroy()
print("MatchServicePausePropagationTest: all domains paused and resume failure rolled back")
