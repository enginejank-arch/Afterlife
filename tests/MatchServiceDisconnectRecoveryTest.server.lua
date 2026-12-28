--!strict
-- MatchService must not commit duplicate-disconnect state before canonical
-- participant persistence. Pending recovery reuses one stable request tuple.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MatchService = require(Services:WaitForChild("MatchService"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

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

local function makeService(outcomeHandler: (any, any, any) -> (string, any, string?),
	scheduleRecovery: (string, number, () -> ()) -> (boolean, string?))
	local participant = {
		StateChanged = { Event = eventSignal() },
		GetParticipantSnapshot = function()
			return "Found", { UserId = 7001, Role = "Survivor", ParticipationState = "Active" }, nil
		end,
		GetOutcomeSnapshot = function()
			return "Found", { Participants = {
				{ UserId = 7001, Role = "Survivor", ParticipationState = "Active" },
			} }, nil
		end,
	}
	local objectives = {
		ObjectiveChanged = { Event = eventSignal() },
		GetOutcomeSnapshot = function() return { ExtractionReady = false } end,
	}
	local returns = {
		ReturnReady = { Event = eventSignal() },
		ReturnCompleted = { Event = eventSignal() },
	}
	local expiryCalls = {}
	local nextOperation = 0
	local service = MatchService.new({
		Players = {},
		Config = { Validate = function() return true, nil end },
		RoleService = {},
		MapLoader = {},
		MapHazardService = {},
		WildfireSpreadService = {},
		DisasterEffectCatalog = { GetForMap = function() return {} end },
		MonsterEffectCatalog = { GetForMap = function() return {} end },
		ObjectiveService = objectives,
		RewardService = {},
		MatchResultsService = {},
		ReturnToHubCoordinator = returns,
		SurvivorStateService = participant,
		CombatService = {},
		ThreatService = { GetThreatSnapshot = function() return nil end },
		MatchOutcomeCoordinator = {
			HandleDisconnect = function(_self, context, player, request)
				return outcomeHandler(context, player, request)
			end,
		},
		CreateSignal = eventSignal,
		CreateSignal = eventSignal,
		SurvivorStateConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
		CombatConfigProvider = { GetConfig = function() return "Unavailable", nil, "NotUsed" end },
		ResultSnapshotBuilder = { Build = function() error("NotUsed") end },
		OperationIdFactory = function(matchId, userId, operation)
			nextOperation += 1
			return string.format("%s:%d:%s:%d", matchId, userId, operation, nextOperation)
		end,
		ScheduleDisconnectExpiry = function(matchId, userId, disconnectId, graceDeadline, callback)
			table.insert(expiryCalls, {
				MatchId = matchId,
				UserId = userId,
				DisconnectId = disconnectId,
				GraceDeadline = graceDeadline,
				Callback = callback,
			})
			return true
		end,
		ScheduleDisconnectRecoveryRetry = scheduleRecovery,
		ScheduleCleanupRetry = function() return true end,
		ScheduleResultRetry = function() return true end,
		EscapeCoordinator = { EscapeChanged = { Event = eventSignal() } },
		Clock = function() return 100 end,
	})
	service._snapshot = function()
		return { MatchId = "match-disconnect-recovery-test" }
	end
	service._match = {
		MatchId = "match-disconnect-recovery-test",
		MapId = "HollowForest",
		MapVersion = "HF_TEST_V1",
		RosterRevision = 9,
		Phase = "Active",
		PhaseRevision = 3,
		RuntimeContext = {
			MatchId = "match-disconnect-recovery-test",
			MapId = "HollowForest",
			MapVersion = "HF_TEST_V1",
			RosterRevision = 9,
			Phase = "Active",
			PhaseRevision = 3,
		},
		Assignments = { [7001] = { UserId = 7001, Role = "Survivor" } },
		DisconnectedUserIds = {},
		DisconnectEvents = {},
		PendingDisconnectRequests = {},
		DisconnectRecoveryPending = false,
		DisconnectRecoveryAttempts = 0,
		InfrastructureRecoveryPending = false,
		PausePropagationPending = false,
		InfrastructureTerminalFailure = false,
	}
	return service, expiryCalls, function() return nextOperation end
end

-- First call returns Pending after pinning the grace deadline. The scheduled
-- retry must use the exact same request identity and must not mark disconnect
-- committed until the canonical coordinator confirms the state transition.
do
	local scheduled = {}
	local attempts, operationIds = 0, {}
	local service, expiryCalls, operationCount = makeService(function(_context, _player, request)
		attempts += 1
		if attempts == 1 then
			request.GraceDeadline = 145
			request.PolicyRevision = "OWNER_POLICY_TEST_V1"
		end
		table.insert(operationIds, {
			Id = request.DisconnectId,
			OccurredAt = request.OccurredAt,
			GraceDeadline = request.GraceDeadline,
			PolicyRevision = request.PolicyRevision,
		})
		if attempts == 1 then
			return "Pending", request, "InjectedPolicyStoreUnavailable"
		end
		return "MarkDisconnectedPending", {
			UserId = request.UserId,
			DisconnectId = request.DisconnectId,
			OccurredAt = request.OccurredAt,
			GraceDeadline = request.GraceDeadline,
			PolicyRevision = request.PolicyRevision,
		}, nil
	end, function(key, attempt, callback)
		table.insert(scheduled, { Key = key, Attempt = attempt, Callback = callback })
		return true, nil
	end)

	local player = { UserId = 7001 }
	local firstOk, firstReason = service:_startDisconnectRecovery(7001, player)
	expect(firstOk, false, "first transition remains pending")
	expect(firstReason, "InjectedPolicyStoreUnavailable", "first pending reason")
	expect(service._match.DisconnectedUserIds[7001], nil, "duplicate marker is not committed while pending")
	expect(service._match.PendingDisconnectRequests[7001] ~= nil, true, "stable request retained")
	expect(service._match.DisconnectRecoveryPending, true, "disconnect recovery blocks outcomes")
	expect(#scheduled, 1, "one per-match retry scheduled")
	expect(scheduled[1].Key, "disconnect-recovery:match-disconnect-recovery-test", "dedicated retry key")
	expect(scheduled[1].Attempt, 1, "first bounded retry attempt")

	scheduled[1].Callback()
	expect(attempts, 2, "one automatic recovery retry")
	expect(operationIds[1].Id, operationIds[2].Id, "disconnect ID remains stable")
	expect(operationIds[1].OccurredAt, operationIds[2].OccurredAt, "occurrence time remains stable")
	expect(operationIds[1].GraceDeadline, operationIds[2].GraceDeadline, "grace deadline remains stable")
	expect(operationIds[1].PolicyRevision, operationIds[2].PolicyRevision, "policy revision remains stable")
	expect(operationCount(), 1, "operation ID factory called once")
	expect(service._match.DisconnectedUserIds[7001], true, "duplicate marker committed after canonical acceptance")
	expect(service._match.PendingDisconnectRequests[7001], nil, "pending request cleared")
	expect(service._match.DisconnectRecoveryPending, false, "recovery gate clears after persistence")
	expect(#expiryCalls, 1, "grace-expiry obligation scheduled after state commit")
	expect(expiryCalls[1].DisconnectId, operationIds[1].Id, "expiry uses same disconnect identity")
	expect(expiryCalls[1].GraceDeadline, 145, "expiry uses pinned grace deadline")
	service._match = nil
	service:Destroy()
end

-- If the bounded scheduler is exhausted, retain the pending request and expose
-- a manual retry entry point. A later successful call still reuses the same ID.
do
	local scheduleAttempts = 0
	local coordinatorAttempts = 0
	local service, expiryCalls, operationCount = makeService(function(_context, _player, request)
		coordinatorAttempts += 1
		if coordinatorAttempts == 1 then
			request.GraceDeadline = 150
			request.PolicyRevision = "OWNER_POLICY_TEST_V1"
			return "Pending", request, "InjectedStateStoreUnavailable"
		end
		return "MarkDisconnectedPending", {
			UserId = request.UserId,
			DisconnectId = request.DisconnectId,
			OccurredAt = request.OccurredAt,
			GraceDeadline = request.GraceDeadline,
			PolicyRevision = request.PolicyRevision,
		}, nil
	end, function(_key, _attempt, _callback)
		scheduleAttempts += 1
		return false, "RetryAttemptsExhausted"
	end)

	local firstOk = service:_startDisconnectRecovery(7001, { UserId = 7001 })
	expect(firstOk, false, "exhausted recovery remains pending")
	expect(service._match.DisconnectedUserIds[7001], nil, "exhaustion does not commit marker")
	expect(service._match.PendingDisconnectRequests[7001] ~= nil, true, "exhaustion preserves request")
	expect(service._match.DisconnectRecoveryRetryExhausted, true, "exhaustion is surfaced")
	expect(service._match.InfrastructureRecoveryPending, true, "exhaustion blocks outcomes")
	expect(scheduleAttempts, 1, "bounded scheduler invoked once")

	local manualOk, manualReason = service:RetryPendingDisconnects()
	expect(manualOk, true, "manual repair path completes later")
	expect(manualReason, nil, "manual repair reason")
	expect(coordinatorAttempts, 2, "manual retry repeats canonical transition")
	expect(operationCount(), 1, "manual retry reuses original operation ID")
	expect(service._match.DisconnectedUserIds[7001], true, "manual success commits marker")
	expect(service._match.PendingDisconnectRequests[7001], nil, "manual success clears pending request")
	expect(service._match.InfrastructureRecoveryPending, false, "manual success clears recovery gate")
	expect(#expiryCalls, 1, "manual success schedules grace expiry")
	service._match = nil
	service:Destroy()
end

-- A grace-expiry timer is also a durable obligation. If the policy/state
-- path is pending when the timer fires, the same expiry is retried and cannot
-- silently disappear after the scheduler callback has been consumed.
do
	local scheduled = {}
	local graceAttempts = 0
	local service, expiryCalls = makeService(function(_context, _player, request)
		request.GraceDeadline = 150
		request.PolicyRevision = "OWNER_POLICY_TEST_V1"
		return "MarkDisconnectedPending", {
			UserId = request.UserId,
			DisconnectId = request.DisconnectId,
			OccurredAt = request.OccurredAt,
			GraceDeadline = request.GraceDeadline,
			PolicyRevision = request.PolicyRevision,
		}, nil
	end, function(key, attempt, callback)
		table.insert(scheduled, { Key = key, Attempt = attempt, Callback = callback })
		return true, nil
	end)
	service._outcomes.HandleGraceExpired = function()
		graceAttempts += 1
		if graceAttempts == 1 then return "Pending", nil, "InjectedExpiryPolicyUnavailable" end
		return "MarkDisconnectedTerminal", nil, nil
	end
	service._outcomes.Evaluate = function() return "Continue", nil, nil end

	local accepted = service:_startDisconnectRecovery(7001, { UserId = 7001 })
	expect(accepted, true, "initial pending participant state accepted")
	expect(#expiryCalls, 1, "one grace expiry obligation created")
	expect(expiryCalls[1].Callback ~= nil, true, "expiry callback retained")
	expiryCalls[1].Callback()
	expect(graceAttempts, 1, "grace expiry first attempt")
	expect(service._match.DisconnectEvents[7001].GraceExpiryPending, true, "pending grace expiry retained")
	expect(service._match.DisconnectRecoveryPending, true, "pending expiry blocks match outcome")
	expect(#scheduled, 1, "bounded retry scheduled for pending expiry")

	scheduled[1].Callback()
	expect(graceAttempts, 2, "grace expiry retried")
	expect(service._match.DisconnectEvents[7001].ExpiryCompleted, true, "terminal grace obligation completed")
	expect(service._match.DisconnectEvents[7001].GraceExpiryPending, false, "pending expiry flag cleared")
	expect(service._match.DisconnectRecoveryPending, false, "outcome gate clears after terminal transition")
	service._match = nil
	service:Destroy()
end

-- Timer delivery can be early. A stale/early rejection must re-arm the
-- original grace deadline instead of marking the participant's expiry complete.
do
	local expiryAttempts = 0
	local service, expiryCalls = makeService(function(_context, _player, request)
		request.GraceDeadline = 150
		request.PolicyRevision = "OWNER_POLICY_TEST_V1"
		return "MarkDisconnectedPending", {
			UserId = request.UserId,
			DisconnectId = request.DisconnectId,
			OccurredAt = request.OccurredAt,
			GraceDeadline = request.GraceDeadline,
			PolicyRevision = request.PolicyRevision,
		}, nil
	end, function() return true, nil end)
	service._outcomes.HandleGraceExpired = function()
		expiryAttempts += 1
		if expiryAttempts == 1 then return "Rejected", nil, "StaleOrEarlyGraceExpiry" end
		return "MarkDisconnectedTerminal", nil, nil
	end
	service._outcomes.Evaluate = function() return "Continue", nil, nil end

	local accepted = service:_startDisconnectRecovery(7001, { UserId = 7001 })
	expect(accepted, true, "initial participant disconnect accepted")
	local event = service._match.DisconnectEvents[7001]
	expect(#expiryCalls, 1, "initial expiry scheduled")
	local firstId, firstDeadline = expiryCalls[1].DisconnectId, expiryCalls[1].GraceDeadline
	local firstResult = service:HandleDisconnectGraceExpired(7001, firstId, firstDeadline)
	expect(firstResult, false, "early expiry rejected without completion")
	expect(event.ExpiryCompleted, nil, "early timer is not terminal completion")
	expect(event.ExpiryScheduled, true, "early timer is re-armed")
	expect(#expiryCalls, 2, "same expiry obligation rescheduled")
	expect(expiryCalls[2].DisconnectId, firstId, "re-arm retains disconnect identity")
	expect(expiryCalls[2].GraceDeadline, firstDeadline, "re-arm retains grace deadline")

	local finalResult = service:HandleDisconnectGraceExpired(7001, firstId, firstDeadline)
	expect(finalResult, true, "subsequent due expiry completes")
	expect(expiryAttempts, 2, "canonical expiry policy retried")
	expect(event.ExpiryCompleted, true, "due expiry marked complete")
	service._match = nil
	service:Destroy()
end

print("MatchServiceDisconnectRecoveryTest: stable disconnect, grace-expiry retries and manual recovery passed")
