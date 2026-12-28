--!strict
-- MatchRuntimeService publication preparation and cleanup ordering tests.
local services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MatchRuntimeService = require(services:WaitForChild("MatchRuntimeService"))

local function signal()
	local handlers = {}
	local value = {}
	value.Event = value
	function value:Connect(callback)
		table.insert(handlers, callback)
		local connected = true
		return { Disconnect = function()
			if not connected then return end
			connected = false
			for i, existing in ipairs(handlers) do
				if existing == callback then table.remove(handlers, i) break end
			end
		end }
	end
	function value:Fire(...)
		for _, callback in ipairs(table.clone(handlers)) do callback(...) end
	end
	return value
end

local function waitFor(predicate, message)
	local deadline = os.clock() + 3
	while not predicate() and os.clock() < deadline do task.wait() end
	assert(predicate(), message)
end

local function retryScheduler()
	local status = { LastAttempt = 0 }
	return {
		GetStatus = function() return status end,
		ScheduleStartRetry = function(_, _, attempt, callback)
			status.LastAttempt = attempt
			callback()
			return true
		end,
		CancelMatch = function() return true end,
	}
end

-- Publication services are constructed only after the gameplay factory succeeds,
-- and before the authoritative match phase is advanced.
do
	local order = {}
	local players = { PlayerRemoving = signal(), byId = {} }
	function players:GetPlayerByUserId(userId) return self.byId[userId] end
	local player = { UserId = 91001, Parent = players, kicked = false }
	function player:Kick() self.kicked = true end
	players.byId[player.UserId] = player

	local arrival = { RosterCompleted = signal() }
	local profiles = { ProfileLoaded = signal() }
	function profiles:IsLoaded(candidate) return candidate == player end
	local matchService = {}
	function matchService:ResumePendingFinalization() return true, "NotFound" end
	function matchService:InitializeMatch() table.insert(order, "match-init") return true end
	function matchService:GetPhase() return "Lobby" end
	function matchService:StartMatch() table.insert(order, "match-start") return true end
	function matchService:Destroy() table.insert(order, "match-destroy") return true end
	local gameplay = {
		InitializeMatch = function()
			table.insert(order, "gameplay-init")
			return true, {}
		end,
		DestroyMatch = function()
			table.insert(order, "gameplay-destroy")
			return true
		end,
	}

	local cleanupAttempts = 0
	local runtime = MatchRuntimeService.new({
		Players = players,
		MatchArrivalService = arrival,
		ProfileSessionService = profiles,
		MatchService = matchService,
		GameplayRuntimeService = gameplay,
		PrepareGameplay = function(record, owner, gameplayOwner)
			assert(record.MatchId == "publication-order-match" and owner == matchService and gameplayOwner == gameplay,
				"preparation callback must receive the exact owners")
			table.insert(order, "publication-prepare")
			return true, function()
				cleanupAttempts += 1
				table.insert(order, "publication-cleanup")
				if cleanupAttempts == 1 then return false, "InjectedCleanupPending" end
				return true, nil
			end
		end,
		StartRetryScheduler = retryScheduler(),
		Spawn = function(callback) callback() end,
	})
	assert(runtime:Start() == true, "runtime listener should start")
	arrival.RosterCompleted:Fire({ MatchId = "publication-order-match", RosterUserIds = { player.UserId } })
	waitFor(function() return table.find(order, "match-start") ~= nil end, "match should start after publication setup")
	local expected = { "match-init", "gameplay-init", "publication-prepare", "match-start" }
	for index, expectedValue in ipairs(expected) do
		assert(order[index] == expectedValue, "startup order mismatch at " .. tostring(index))
	end

	local firstDestroy, firstReason = runtime:Destroy()
	assert(firstDestroy == false and firstReason == "GameplayPublication:InjectedCleanupPending",
		"cleanup failure must be surfaced without destroying its dependencies")
	assert(table.find(order, "gameplay-destroy") == nil, "gameplay graph must remain while publication cleanup is pending")
	local secondDestroy = runtime:Destroy()
	assert(secondDestroy == true, "a later cleanup attempt should finish")
	local cleanupIndexes = {}
	local gameplayDestroyIndex = table.find(order, "gameplay-destroy")
	local matchDestroyIndex = table.find(order, "match-destroy")
	for index, event in ipairs(order) do if event == "publication-cleanup" then table.insert(cleanupIndexes, index) end end
	assert(#cleanupIndexes == 2 and cleanupIndexes[2] < gameplayDestroyIndex,
		"publication cleanup must retry before gameplay teardown")
	assert(gameplayDestroyIndex < matchDestroyIndex, "gameplay runtime must unwind before MatchService")
end

-- A projection setup failure blocks StartMatch; no partial publication runtime is
-- assumed successful simply because the gameplay factory itself became ready.
do
	local players = { PlayerRemoving = signal(), byId = {} }
	function players:GetPlayerByUserId(userId) return self.byId[userId] end
	local player = { UserId = 91002, Parent = players, kicked = false }
	function player:Kick() self.kicked = true end
	players.byId[player.UserId] = player
	local arrival = { RosterCompleted = signal() }
	local profiles = { ProfileLoaded = signal() }
	function profiles:IsLoaded(candidate) return candidate == player end
	local startCalls, gameplayDestroyCalls, matchDestroyCalls = 0, 0, 0
	local matchService = {
		ResumePendingFinalization = function() return true, "NotFound" end,
		InitializeMatch = function() return true end,
		GetPhase = function() return "Lobby" end,
		StartMatch = function() startCalls += 1 return true end,
		Destroy = function() matchDestroyCalls += 1 return true end,
	}
	local gameplay = {
		InitializeMatch = function() return true, {} end,
		DestroyMatch = function() gameplayDestroyCalls += 1 return true end,
	}
	local runtime = MatchRuntimeService.new({
		Players = players,
		MatchArrivalService = arrival,
		ProfileSessionService = profiles,
		MatchService = matchService,
		GameplayRuntimeService = gameplay,
		PrepareGameplay = function() return false, nil, "ProjectionProviderUnavailable" end,
		StartRetryScheduler = retryScheduler(),
		Spawn = function(callback) callback() end,
	})
	assert(runtime:Start() == true, "runtime listener should start")
	arrival.RosterCompleted:Fire({ MatchId = "publication-failure-match", RosterUserIds = { player.UserId } })
	waitFor(function() return matchDestroyCalls == 1 end, "failed projection setup should unwind")
	assert(startCalls == 0, "MatchService must not enter gameplay before projection readiness")
	assert(player.kicked == true, "admitted roster must be rejected on terminal projection setup failure")
	assert(gameplayDestroyCalls == 1 and matchDestroyCalls == 1, "both runtime owners must be unwound")
	runtime:Destroy()
end


-- A failed preparation that returns a partial cleanup callback must retain that
-- callback and unwind the publication graph before its gameplay dependencies.
do
	local order = {}
	local players = { PlayerRemoving = signal(), byId = {} }
	function players:GetPlayerByUserId(userId) return self.byId[userId] end
	local player = { UserId = 91003, Parent = players, kicked = false }
	function player:Kick() self.kicked = true end
	players.byId[player.UserId] = player
	local arrival = { RosterCompleted = signal() }
	local profiles = { ProfileLoaded = signal() }
	function profiles:IsLoaded(candidate) return candidate == player end
	local matchService = {
		ResumePendingFinalization = function() return true, "NotFound" end,
		InitializeMatch = function() table.insert(order, "match-init") return true end,
		GetPhase = function() return "Lobby" end,
		StartMatch = function() table.insert(order, "match-start") return true end,
		Destroy = function() table.insert(order, "match-destroy") return true end,
	}
	local gameplay = {
		InitializeMatch = function() table.insert(order, "gameplay-init") return true, {} end,
		DestroyMatch = function() table.insert(order, "gameplay-destroy") return true end,
	}
	local runtime = MatchRuntimeService.new({
		Players = players,
		MatchArrivalService = arrival,
		ProfileSessionService = profiles,
		MatchService = matchService,
		GameplayRuntimeService = gameplay,
		PrepareGameplay = function()
			table.insert(order, "publication-partial-prepare")
			return false, function()
				table.insert(order, "publication-partial-cleanup")
				return true, nil
			end, "ProjectionOwnerContractRejected"
		end,
		StartRetryScheduler = retryScheduler(),
		Spawn = function(callback) callback() end,
	})
	assert(runtime:Start() == true, "runtime listener should start for partial setup case")
	arrival.RosterCompleted:Fire({ MatchId = "publication-partial-cleanup-match", RosterUserIds = { player.UserId } })
	waitFor(function() return table.find(order, "match-destroy") ~= nil end,
		"terminal publication setup failure should unwind")
	assert(table.find(order, "match-start") == nil, "match must not start when publication preparation rejects")
	local publicationCleanup = table.find(order, "publication-partial-cleanup")
	local gameplayDestroy = table.find(order, "gameplay-destroy")
	local matchDestroy = table.find(order, "match-destroy")
	assert(publicationCleanup ~= nil and publicationCleanup < gameplayDestroy and gameplayDestroy < matchDestroy,
		"partial publication cleanup must run before gameplay and MatchService teardown")
	runtime:Destroy()
end

print("MatchRuntimePublicationPreparationTest: passed")
