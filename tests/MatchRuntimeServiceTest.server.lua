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
	local deadline = os.clock() + 3
	while not predicate() and os.clock() < deadline do task.wait() end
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
		GameplayRuntimeCoordinator = {
			Initialize = function() return true, nil, nil end,
			DestroyMatch = function() return true, nil end,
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
		GameplayRuntimeCoordinator = {
			Initialize = function() return true, nil, nil end,
			DestroyMatch = function() return true, nil end,
		},
		StartRetryScheduler = newRetryScheduler(),
	})
	assert(runtime:Start() == true, "Runtime failed to start")
	arrival.RosterCompleted:Fire({ MatchId = "race-match-02", RosterUserIds = { player.UserId } })
	task.wait(0.05)
	player.Parent = nil
	players.PlayerRemoving:Fire(player)
	task.wait(0.1)
	assert(initializeCalls == 0, "A partial roster must never initialize a match")
	runtime:Destroy()
end

-- Gameplay graph readiness is mandatory before the match can start.
do
	local players = { PlayerRemoving = newSignal(), ByUserId = {} }
	function players:GetPlayerByUserId(userId) return self.ByUserId[userId] end
	local player = { UserId = 4301, Parent = players, Kicked = false }
	function player:Kick() self.Kicked = true end
	players.ByUserId[player.UserId] = player
	local arrival = { RosterCompleted = newSignal() }
	local profiles = { ProfileLoaded = newSignal(), Loaded = true }
	function profiles:IsLoaded() return self.Loaded end
	local startCalls = 0
	local matchDestroyed = false
	local matchService = {}
	function matchService:InitializeMatch() return true end
	function matchService:GetPhase() return "Lobby" end
	function matchService:StartMatch() startCalls += 1; return true end
	function matchService:HandlePlayerRemoving() return true end
	function matchService:Destroy() matchDestroyed = true; return true end
	local graphDestroyed = false
	local runtime = MatchRuntimeService.new({
		Players = players,
		MatchArrivalService = arrival,
		ProfileSessionService = profiles,
		MatchService = matchService,
		GameplayRuntimeCoordinator = {
			Initialize = function() return false, nil, "MapContentNotReady" end,
			DestroyMatch = function() graphDestroyed = true; return true, nil end,
		},
		StartRetryScheduler = newRetryScheduler(),
	})
	assert(runtime:Start() == true, "Runtime failed to start")
	arrival.RosterCompleted:Fire({ MatchId = "gameplay-gate-match", RosterUserIds = { player.UserId } })
	waitUntil(function() return runtime._failed == true end, "Gameplay graph failure did not reject match")
	assert(startCalls == 0, "MatchStart must not run when gameplay graph is unready")
	assert(matchDestroyed == true, "MatchService must unwind after gameplay graph failure")
	assert(graphDestroyed == true, "Gameplay graph must unwind after initialization failure")
	assert(player.Kicked == true, "Roster must be rejected after gameplay graph failure")
	runtime:Destroy()
end

print("[MatchRuntimeServiceTest] PASS")
