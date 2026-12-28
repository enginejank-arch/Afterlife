--!strict
-- MatchRuntimeService admission/removal race regression tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local MatchRuntimeService = require(Services:WaitForChild("MatchRuntimeService"))

local function newSignal()
	local listeners = {}
	local signal = {}
	signal.Event = signal
	function signal:Connect(callback)
		table.insert(listeners, callback)
		local connected = true
		return {
			Disconnect = function()
				if not connected then return end
				connected = false
				for index, candidate in ipairs(listeners) do
					if candidate == callback then table.remove(listeners, index) break end
				end
			end,
		}
	end
	function signal:Fire(...)
		for _, callback in ipairs(table.clone(listeners)) do callback(...) end
	end
	return signal
end

local function waitUntil(predicate, message)
	assert(predicate(), message)
end

local function newRetryScheduler()
	local state = { LastAttempt = 0 }
	return {
		GetStatus = function() return state end,
		ScheduleStartRetry = function(_, _, attempt, callback)
			state.LastAttempt = attempt
			callback()
			return true
		end,
		CancelMatch = function() return true end,
	}
end

-- A departure during a yielding InitializeMatch must be reconciled before StartMatch.
do
	local players = { PlayerRemoving = newSignal(), ByUserId = {} }
	function players:GetPlayerByUserId(userId) return self.ByUserId[userId] end
	local player = { UserId = 4101, Parent = players }
	players.ByUserId[player.UserId] = player
	local arrival = { RosterCompleted = newSignal() }
	local profiles = { ProfileLoaded = newSignal() }
	function profiles:IsLoaded(candidate) return candidate == player end
	local order = {}
	local matchService = {}
	function matchService:ResumePendingFinalization() return true, "NotFound" end
	function matchService:InitializeMatch()
		player.Parent = nil
		players.ByUserId[player.UserId] = nil
		players.PlayerRemoving:Fire(player)
		return true
	end
	function matchService:HandlePlayerRemoving(candidate)
		assert(candidate == player, "Wrong participant reconciled")
		table.insert(order, "remove")
		return true
	end
	function matchService:GetPhase() return "Lobby" end
	function matchService:StartMatch()
		table.insert(order, "start")
		return true
	end
	local runtime = MatchRuntimeService.new({
		Players = players,
		MatchArrivalService = arrival,
		ProfileSessionService = profiles,
		MatchService = matchService,
		Spawn = function(callback) callback() end,
		GameplayRuntimeService = {
			InitializeMatch = function() return true, {} end,
			DestroyMatch = function() return true end,
		},
		StartRetryScheduler = newRetryScheduler(),
	})
	assert(runtime:Start() == true, "Runtime failed to start")
	arrival.RosterCompleted:Fire({ MatchId = "race-match-01", RosterUserIds = { player.UserId } })
	waitUntil(function() return #order >= 2 end, "Match did not finish admission")
	assert(order[1] == "remove" and order[2] == "start",
		"Player removal must be applied before StartMatch")
	runtime:Destroy()
end

-- A departure while the per-match gameplay graph is yielding is queued and reconciled before StartMatch.
do
	local players = { PlayerRemoving = newSignal(), ByUserId = {} }
	function players:GetPlayerByUserId(userId) return self.ByUserId[userId] end
	local player = { UserId = 4151, Parent = players }
	players.ByUserId[player.UserId] = player
	local arrival = { RosterCompleted = newSignal() }
	local profiles = { ProfileLoaded = newSignal() }
	function profiles:IsLoaded(candidate) return candidate == player end
	local order = {}
	local matchService = {}
	function matchService:ResumePendingFinalization() return true, "NotFound" end
	function matchService:InitializeMatch() return true end
	function matchService:HandlePlayerRemoving(candidate)
		assert(candidate == player, "Wrong participant reconciled after gameplay initialization")
		table.insert(order, "remove")
		return true
	end
	function matchService:GetPhase() return "Lobby" end
	function matchService:StartMatch()
		table.insert(order, "start")
		return true
	end
	local runtime = MatchRuntimeService.new({
		Players = players,
		MatchArrivalService = arrival,
		ProfileSessionService = profiles,
		MatchService = matchService,
		Spawn = function(callback) callback() end,
		GameplayRuntimeService = {
			InitializeMatch = function()
				player.Parent = nil
				players.ByUserId[player.UserId] = nil
				players.PlayerRemoving:Fire(player)
				return true, {}
			end,
			DestroyMatch = function() return true end,
		},
		StartRetryScheduler = newRetryScheduler(),
	})
	assert(runtime:Start() == true, "Runtime failed to start")
	arrival.RosterCompleted:Fire({ MatchId = "race-match-gameplay", RosterUserIds = { player.UserId } })
	waitUntil(function() return #order >= 2 end, "Gameplay admission did not finish")
	assert(order[1] == "remove" and order[2] == "start",
		"Gameplay initialization departure must be applied before StartMatch")
	runtime:Destroy()
end

-- A departure before initialization invalidates the complete-roster barrier.
do
	local players = { PlayerRemoving = newSignal(), ByUserId = {} }
	function players:GetPlayerByUserId(userId) return self.ByUserId[userId] end
	local player = { UserId = 4201, Parent = players }
	local arrival = { RosterCompleted = newSignal() }
	local profiles = { ProfileLoaded = newSignal(), Loaded = false }
	function profiles:IsLoaded() return self.Loaded end
	local initializeCalls = 0
	local matchService = {}
	function matchService:ResumePendingFinalization() return true, "NotFound" end
	function matchService:InitializeMatch()
		initializeCalls += 1
		return true
	end
	function matchService:HandlePlayerRemoving() return true end
	function matchService:GetPhase() return "Lobby" end
	function matchService:StartMatch() return true end
	local runtime = MatchRuntimeService.new({
		Players = players,
		MatchArrivalService = arrival,
		ProfileSessionService = profiles,
		MatchService = matchService,
		GameplayRuntimeService = {
			InitializeMatch = function() return true, {} end,
			DestroyMatch = function() return true end,
		},
		Spawn = function(callback) callback() end,
		StartRetryScheduler = newRetryScheduler(),
	})
	assert(runtime:Start() == true, "Runtime failed to start")
	arrival.RosterCompleted:Fire({ MatchId = "race-match-02", RosterUserIds = { player.UserId } })
	player.Parent = nil
	players.PlayerRemoving:Fire(player)
	assert(initializeCalls == 0, "A partial roster must never initialize a match")
	runtime:Destroy()
end


-- A terminal gameplay-runtime failure must unwind both the per-match runtime and MatchService.
do
	local players = { PlayerRemoving = newSignal(), ByUserId = {} }
	function players:GetPlayerByUserId(userId) return self.ByUserId[userId] end
	local player = { UserId = 4301, Parent = players, Kicked = false }
	function player:Kick() self.Kicked = true end
	players.ByUserId[player.UserId] = player
	local arrival = { RosterCompleted = newSignal() }
	local profiles = { ProfileLoaded = newSignal() }
	function profiles:IsLoaded(candidate) return candidate == player end
	local matchDestroyCalls, gameplayDestroyCalls, startCalls = 0, 0, 0
	local matchService = {}
	function matchService:ResumePendingFinalization() return true, "NotFound" end
	function matchService:InitializeMatch() return true end
	function matchService:GetPhase() return "Lobby" end
	function matchService:StartMatch() startCalls += 1 return true end
	function matchService:Destroy() matchDestroyCalls += 1 return true end
	local gameplayRuntime = {
		InitializeMatch = function() return false, nil, "InvalidDurableGameplayContext" end,
		DestroyMatch = function()
			gameplayDestroyCalls += 1
			if gameplayDestroyCalls == 1 then return false, "InjectedUnwindFailure" end
			return true
		end,
	}
	local runtime = MatchRuntimeService.new({
		Players = players,
		MatchArrivalService = arrival,
		ProfileSessionService = profiles,
		MatchService = matchService,
		Spawn = function(callback) callback() end,
		GameplayRuntimeService = gameplayRuntime,
		StartRetryScheduler = newRetryScheduler(),
	})
	assert(runtime:Start() == true, "Runtime failed to start")
	arrival.RosterCompleted:Fire({ MatchId = "terminal-gameplay-failure", RosterUserIds = { player.UserId } })
	waitUntil(function() return matchDestroyCalls == 1 and gameplayDestroyCalls == 1 end,
		"Terminal gameplay failure did not unwind both service layers")
	assert(player.Kicked == true, "Roster must be rejected after terminal startup failure")
	assert(startCalls == 0, "Match must not start after gameplay runtime failure")
	local destroyed, destroyReason = runtime:Destroy()
	assert(destroyed == true, "Second unwind attempt should complete: " .. tostring(destroyReason))
	assert(matchDestroyCalls == 2 and gameplayDestroyCalls == 2, "Failed unwind must remain retryable and then complete")
end

-- A durable terminal result is resumed after the complete domain graph exists and before StartMatch.
do
	local players = { PlayerRemoving = newSignal(), ByUserId = {} }
	function players:GetPlayerByUserId(userId) return self.ByUserId[userId] end
	local player = { UserId = 4401, Parent = players }
	players.ByUserId[player.UserId] = player
	local arrival = { RosterCompleted = newSignal() }
	local profiles = { ProfileLoaded = newSignal() }
	function profiles:IsLoaded(candidate) return candidate == player end
	local order = {}
	local matchService = {}
	function matchService:InitializeMatch()
		table.insert(order, "core")
		return true
	end
	function matchService:ResumePendingFinalization()
		table.insert(order, "recover")
		self.Phase = "Results"
		return true, nil
	end
	function matchService:GetPhase() return self.Phase or "Lobby" end
	function matchService:StartMatch()
		table.insert(order, "start")
		return true
	end
	local runtime = MatchRuntimeService.new({
		Players = players,
		MatchArrivalService = arrival,
		ProfileSessionService = profiles,
		MatchService = matchService,
		Spawn = function(callback) callback() end,
		GameplayRuntimeService = {
			InitializeMatch = function()
				table.insert(order, "gameplay")
				return true, {}
			end,
			DestroyMatch = function() return true end,
		},
		StartRetryScheduler = newRetryScheduler(),
	})
	assert(runtime:Start() == true, "Runtime failed to start")
	arrival.RosterCompleted:Fire({ MatchId = "recovered-terminal-match", RosterUserIds = { player.UserId } })
	waitUntil(function() return runtime._started end, "Recovered Results session did not finish startup")
	assert(order[1] == "core" and order[2] == "gameplay" and order[3] == "recover",
		"Recovery must run after all match domains initialize")
	assert(not table.find(order, "start"), "Recovered Results match must never start fresh gameplay")
	runtime:Destroy()
end

-- An uncertain durable intent keeps gameplay disabled and uses the bounded retry scheduler.
do
	local players = { PlayerRemoving = newSignal(), ByUserId = {} }
	function players:GetPlayerByUserId(userId) return self.ByUserId[userId] end
	local player = { UserId = 4402, Parent = players, Kicked = false }
	function player:Kick() self.Kicked = true end
	players.ByUserId[player.UserId] = player
	local arrival = { RosterCompleted = newSignal() }
	local profiles = { ProfileLoaded = newSignal() }
	function profiles:IsLoaded(candidate) return candidate == player end
	local recoverCalls, startCalls, retryCallback = 0, 0, nil
	local scheduler = {
		GetStatus = function() return { LastAttempt = 0 } end,
		ScheduleStartRetry = function(_, _matchId, _attempt, callback)
			retryCallback = callback
			return true
		end,
		CancelMatch = function() return true end,
	}
	local matchService = {}
	function matchService:InitializeMatch() return true end
	function matchService:ResumePendingFinalization()
		recoverCalls += 1
		return false, "FinalizationIntentStoreWritePending"
	end
	function matchService:GetPhase() return "Lobby" end
	function matchService:StartMatch() startCalls += 1 return true end
	function matchService:Destroy() return true end
	local gameplayRuntime = {
		InitializeMatch = function() return true, {} end,
		DestroyMatch = function() return true end,
	}
	local runtime = MatchRuntimeService.new({
		Players = players,
		MatchArrivalService = arrival,
		ProfileSessionService = profiles,
		MatchService = matchService,
		Spawn = function(callback) callback() end,
		GameplayRuntimeService = gameplayRuntime,
		StartRetryScheduler = scheduler,
	})
	assert(runtime:Start() == true, "Runtime failed to start")
	arrival.RosterCompleted:Fire({ MatchId = "pending-terminal-intent", RosterUserIds = { player.UserId } })
	waitUntil(function() return retryCallback ~= nil end, "Finalization retry was not scheduled")
	assert(recoverCalls == 1, "One startup recovery attempt should run before retry")
	assert(startCalls == 0, "Gameplay must remain disabled while terminal intent is uncertain")
	assert(runtime._started == false, "Runtime must not report started while recovery is pending")
	assert(player.Kicked == false, "Transient recovery uncertainty must not reject the admitted roster")
	runtime:Destroy()
end

print("[MatchRuntimeServiceTest] PASS")
