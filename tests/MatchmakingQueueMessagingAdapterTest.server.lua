--!strict
-- Contract tests for cross-server queue source lock/unlock transport.
local ServerScriptService = game:GetService("ServerScriptService")
local AdapterModule = require(ServerScriptService:WaitForChild("RuinedSeasonServices"):WaitForChild("MatchmakingQueueMessagingAdapter"))

local callbacks = {}
local published = {}
local messaging = {}
function messaging:SubscribeAsync(topic: string, callback: (any) -> ())
	callbacks[topic] = callback
	return { Disconnect = function() callbacks[topic] = nil end }
end
function messaging:PublishAsync(topic: string, payload: any)
	table.insert(published, { Topic = topic, Payload = payload })
end

local lockAck = nil
local unlockAck = nil
local partyService = {}
function partyService:LockQueueGroup(groupId: string, reservationId: string, lobbyRevision: number, groupRevision: number, generation: number)
	return true, {
		GroupId = groupId, ReservationId = reservationId, SourceJobId = "JOB_SOURCE",
		StartToken = "START_TOKEN", ExpectedLobbyRevision = lobbyRevision,
		LockedLobbyRevision = lobbyRevision + 1, ExpectedGroupRevision = groupRevision,
		LockedGroupRevision = groupRevision + 1, GroupGeneration = generation,
		Members = { { UserId = 5001, JoinOrder = 1, JoinedAt = 100 } },
	}, nil
end
function partyService:ReleaseQueueGroup(groupId: string, reservationId: string, startToken: string, lobbyRevision: number, groupRevision: number, generation: number)
	return true, {
		ShouldRequeue = true, UnlockedLobbyRevision = lobbyRevision + 1,
		UnlockedGroupRevision = groupRevision + 1, UnlockedGroupGeneration = generation,
	}, nil
end

local repository = {}
function repository:AcknowledgeGroupLock(workerId: string, fence: number, reservationId: string, groupId: string, lock: any)
	lockAck = { WorkerId = workerId, Fence = fence, ReservationId = reservationId, GroupId = groupId, Lock = lock }
	return true, nil
end
function repository:AcknowledgeUnlock(sourceJobId: string, unlockId: string, startToken: string, lobbyRevision: number, groupRevision: number, generation: number, shouldRequeue: boolean)
	unlockAck = { SourceJobId = sourceJobId, UnlockId = unlockId, StartToken = startToken, LobbyRevision = lobbyRevision, GroupRevision = groupRevision, Generation = generation, ShouldRequeue = shouldRequeue }
	return true, nil
end

local adapter = AdapterModule.new({
	MessagingService = messaging, Repository = repository, PartyService = partyService,
	SourcePlaceId = 100, SourceJobId = "JOB_SOURCE",
})

local function waitFor(predicate: () -> boolean): boolean
	for _ = 1, 100 do
		if predicate() then return true end
		task.wait(0.01)
	end
	return predicate()
end

local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual))) end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end

run("subscribes only to this source JobId lock and unlock topics", function()
	local started, reason = adapter:Start()
	expect(started, true, "adapter start")
	expect(reason, nil, "start reason")
	expect(callbacks.RS_QLOCK_JOB_SOURCE ~= nil, true, "lock subscription")
	expect(callbacks.RS_QUNLOCK_JOB_SOURCE ~= nil, true, "unlock subscription")
end)

run("publishes lock request to exact source JobId topic with worker fencing", function()
	local request = {
		SourcePlaceId = 101, SourceJobId = "JOB_TARGET", ReservationId = "RES_A",
		MatchId = "MATCH_A", MapId = "HollowForest", GroupId = "GROUP_A",
		LobbyId = "LOBBY_A", LobbyRevision = 4, GroupRevision = 5, GroupGeneration = 2,
	}
	local ok, reason = adapter:PublishLockRequest("WORKER_A", 7, request)
	expect(ok, true, "publish lock")
	expect(reason, nil, "publish reason")
	expect(published[1].Topic, "RS_QLOCK_JOB_TARGET", "target topic")
	expect(published[1].Payload.WorkerId, "WORKER_A", "worker id")
	expect(published[1].Payload.Fence, 7, "worker fence")
	local unlockOk, unlockReason = adapter:PublishUnlockRequest({
		SourceJobId = "JOB_TARGET", UnlockId = "UNLOCK_B", ReservationId = "RES_B",
		GroupId = "GROUP_B", ExpectedLobbyRevision = 7, ExpectedGroupRevision = 8,
		GroupGeneration = 2,
	})
	expect(unlockOk, true, "publish unlock")
	expect(unlockReason, nil, "unlock publish reason")
	expect(published[2].Topic, "RS_QUNLOCK_JOB_TARGET", "unlock target topic")
end)

run("valid source lock message calls PartyService and persists fenced acknowledgement", function()
	callbacks.RS_QLOCK_JOB_SOURCE({ Data = {
		SourcePlaceId = 100, SourceJobId = "JOB_SOURCE", WorkerId = "WORKER_B", Fence = 8,
		ReservationId = "RES_A", MatchId = "MATCH_A", MapId = "HollowForest",
		GroupId = "GROUP_B", LobbyId = "LOBBY_B", LobbyRevision = 9,
		GroupRevision = 10, GroupGeneration = 3,
	} })
	expect(waitFor(function() return lockAck ~= nil end), true, "lock acknowledgement written")
	expect(lockAck.WorkerId, "WORKER_B", "worker identity")
	expect(lockAck.Fence, 8, "fencing token")
	expect(lockAck.Lock.SourceJobId, "JOB_SOURCE", "source job proof")
end)

run("wrong source JobId lock messages are ignored", function()
	lockAck = nil
	callbacks.RS_QLOCK_JOB_SOURCE({ Data = {
		SourcePlaceId = 100, SourceJobId = "JOB_OTHER", WorkerId = "WORKER_B", Fence = 8,
		ReservationId = "RES_A", MatchId = "MATCH_A", MapId = "HollowForest",
		GroupId = "GROUP_B", LobbyId = "LOBBY_B", LobbyRevision = 9,
		GroupRevision = 10, GroupGeneration = 3,
	} })
	expect(waitFor(function() return lockAck == nil end), true, "foreign job rejected")
end)

run("valid unlock message releases local group and acknowledges durable unlock", function()
	callbacks.RS_QUNLOCK_JOB_SOURCE({ Data = {
		SourceJobId = "JOB_SOURCE", UnlockId = "UNLOCK_A", ReservationId = "RES_A",
		GroupId = "GROUP_B", StartToken = "START_TOKEN", ExpectedLobbyRevision = 9,
		ExpectedGroupRevision = 10, GroupGeneration = 3,
	} })
	expect(waitFor(function() return unlockAck ~= nil end), true, "unlock acknowledgement written")
	expect(unlockAck.SourceJobId, "JOB_SOURCE", "unlock source job")
	expect(unlockAck.UnlockId, "UNLOCK_A", "unlock identity")
	expect(unlockAck.ShouldRequeue, true, "requeue outcome preserved")
end)

run("destroy disconnects subscriptions and prevents later publish", function()
	local destroyed = adapter:Destroy()
	expect(destroyed, true, "adapter destroyed")
	expect(callbacks.RS_QLOCK_JOB_SOURCE, nil, "lock disconnected")
	expect(callbacks.RS_QUNLOCK_JOB_SOURCE, nil, "unlock disconnected")
	local ok, reason = adapter:PublishUnlockRequest({ SourceJobId = "JOB_SOURCE" })
	expect(ok, false, "publish after destroy rejected")
	expect(reason, "AdapterUnavailable", "destroyed publish reason")
end)

print(string.format("MatchmakingQueueMessagingAdapter self-test: %d/6 passed", passed))
