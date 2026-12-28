--!strict
-- OD-065/066/067 durable party queue repository contract tests.
-- Run with test.project.json in Roblox Studio; no production DataStore is touched.

local ServerScriptService = game:GetService("ServerScriptService")
local RepositoryModule = require(ServerScriptService:WaitForChild("RuinedSeasonServices"):WaitForChild("MatchmakingQueueRepository"))

local now = 1000
local data = {}
local store = {}
function store:GetAsync(key: string)
	return data[key]
end
function store:UpdateAsync(key: string, transform: (any) -> any)
	local nextValue = transform(data[key])
	data[key] = nextValue
	return nextValue
end
local dataStoreService = {}
function dataStoreService:GetDataStore(_name: string)
	return store
end

local config = { MinimumPlayers = 2, PreferredPlayers = 12, MaximumPlayers = 12, MatchmakingFillSeconds = 30 }
local repository = RepositoryModule.new({
	DataStoreService = dataStoreService,
	Config = config,
	Clock = function() return now end,
	IsMapRuntimeReady = function(_mapId: string) return true end,
})

local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end
local function group(groupId: string, lobbyId: string, jobId: string, userId: number, size: number, mapId: string?)
	local members = {}
	for index = 1, size do
		table.insert(members, { UserId = userId + index - 1, JoinOrder = index * 2, JoinedAt = now + index })
	end
	local kind = if size == 1 then "Solo" else "Party"
	return {
		GroupId = groupId,
		GroupKind = kind,
		GroupGeneration = 1,
		GroupRevision = 2,
		RoleEligibility = if kind == "Solo" then "ControllerOrSurvivor" else "SurvivorOnly",
		LobbyId = lobbyId,
		LobbyRevision = 4,
		MapId = mapId or "HollowForest",
		SourcePlaceId = 100,
		SourceJobId = jobId,
		QueuedAt = now,
		Members = members,
	}
end
local function lockAck(groupRecord: any, token: string)
	return {
		SourceJobId = groupRecord.SourceJobId,
		StartToken = token,
		ExpectedLobbyRevision = groupRecord.LobbyRevision,
		LockedLobbyRevision = groupRecord.LobbyRevision + 1,
		ExpectedGroupRevision = groupRecord.GroupRevision,
		LockedGroupRevision = groupRecord.GroupRevision + 1,
		GroupGeneration = groupRecord.GroupGeneration,
		Members = groupRecord.Members,
	}
end
local function rosterEntry(groupRecord: any, member: any)
	return {
		UserId = member.UserId,
		GroupId = groupRecord.GroupId,
		GroupKind = groupRecord.GroupKind,
		GroupGeneration = groupRecord.GroupGeneration,
		RoleEligibility = groupRecord.RoleEligibility,
		JoinOrder = member.JoinOrder,
		JoinedAt = member.JoinedAt,
	}
end

run("party and solo queue groups are stored independently from their social lobby", function()
	local party = group("PARTY_ABC", "LOBBY_SHARED", "JOB_PARTY", 2000, 3, "HollowForest")
	local solo = group("SOLO_2003", "LOBBY_SHARED", "JOB_SOLO", 2003, 1, "HollowForest")
	expect(repository:EnqueueGroup(party), true, "party enqueue")
	expect(repository:EnqueueGroup(solo), true, "solo enqueue")
	local queued = repository:GetQueuedGroups()
	expect(#queued, 2, "two independent groups")
	expect(queued[1].LobbyId, "LOBBY_SHARED", "social lobby identity")
	expect(queued[1].GroupId ~= queued[1].LobbyId, true, "party id differs from lobby id")
end)

run("social lobby cannot be enqueued as a 24-member matchmaking group", function()
	local invalid = group("LOBBY_24", "LOBBY_24", "JOB_24", 3000, 24, "RookeryFairgrounds")
	local ok, _, reason = repository:EnqueueGroup(invalid)
	expect(ok, false, "24-member social lobby enqueue")
	expect(reason, "InvalidQueueGroup", "social lobby rejection")
end)

run("duplicate users cannot be queued in another party or solo group", function()
	local ok, _, reason = repository:EnqueueGroup(group("SOLO_DUP", "LOBBY_DUP", "JOB_DUP", 2000, 1, "AshglassFoundry"))
	expect(ok, false, "duplicate user enqueue")
	expect(reason, "GroupAlreadyQueuedOrReservedOrCapacityReached", "duplicate reason")
end)

run("worker lease fencing rejects a stale worker", function()
	local okA, leaseA = repository:AcquireWorkerLease("WORKER_A", 30)
	expect(okA, true, "worker A lease")
	local okB, _, reasonB = repository:AcquireWorkerLease("WORKER_B", 30)
	expect(okB, false, "worker B blocked")
	expect(reasonB, "LeaseHeld", "worker B reason")
	now += 31
	local okC, leaseC = repository:AcquireWorkerLease("WORKER_C", 30)
	expect(okC, true, "worker C takeover")
	expect(leaseC.Fence > leaseA.Fence, true, "fence increments")
	local staleRenewal, staleReason = repository:RenewWorkerLease("WORKER_A", leaseA.Fence, 30)
	expect(staleRenewal, false, "stale worker renewal")
	expect(staleReason, "WorkerFenceRejected", "stale fence reason")
end)

run("reservation cannot commit before every source group lock is acknowledged", function()
	local g1 = group("SOLO_A", "LOBBY_A", "JOB_A", 4001, 1)
	local g2 = group("SOLO_B", "LOBBY_B", "JOB_B", 4002, 1)
	expect(repository:EnqueueGroup(g1), true, "enqueue solo A")
	expect(repository:EnqueueGroup(g2), true, "enqueue solo B")
	local lease = repository:Read().WorkerLease
	local begun, reservation = repository:BeginReservation(lease.OwnerId, lease.Fence, {
		ReservationId = "RES_1", MatchId = "MATCH_1", MapId = "HollowForest",
		GroupIds = { "SOLO_A", "SOLO_B" },
	})
	expect(begun, true, "begin reservation")
	local renewed = repository:RenewWorkerLease(lease.OwnerId, lease.Fence, 31)
	expect(renewed, true, "lease renewed for lock-gate assertion")
	now = reservation.CreatedAt + 30
	local incompleteRoster = {
		rosterEntry(reservation.SelectedGroups[1], reservation.SelectedGroups[1].Members[1]),
		rosterEntry(reservation.SelectedGroups[2], reservation.SelectedGroups[2].Members[1]),
	}
	local premature, _, prematureReason = repository:CommitReservation(
		lease.OwnerId, lease.Fence, reservation.ReservationId, incompleteRoster
	)
	expect(premature, false, "commit rejected before every source group lock is acknowledged")
	expect(prematureReason, "ReservationNotReadyOrInvalidRoster", "missing lock acknowledgement reason")
end)

run("exact group locks and frozen party metadata permit a valid 1v1 commit", function()
	local oldLease = repository:Read().WorkerLease
	local reservation = repository:Read().Reservations.RES_1
	local a = reservation.SelectedGroups[1]
	local b = reservation.SelectedGroups[2]
	local ackA = repository:AcknowledgeGroupLock(oldLease.OwnerId, oldLease.Fence, "RES_1", a.GroupId, lockAck(a, "TOKEN_A"))
	expect(ackA, true, "ack solo A")
	now += 31
	local takeover, newLease = repository:AcquireWorkerLease("WORKER_D", 30)
	expect(takeover, true, "replacement worker lease")
	local pendingLocks = repository:GetPendingLockRequests(newLease.OwnerId, newLease.Fence)
	expect(#pendingLocks, 1, "only unacknowledged group lock is replayed")
	expect(pendingLocks[1].GroupId, b.GroupId, "pending group identity")
	local ackB = repository:AcknowledgeGroupLock(newLease.OwnerId, newLease.Fence, "RES_1", b.GroupId, lockAck(b, "TOKEN_B"))
	expect(ackB, true, "ack solo B after worker restart")
	local roster = {
		rosterEntry(a, a.Members[1]),
		rosterEntry(b, b.Members[1]),
	}
	local committed, saved = repository:CommitReservation(newLease.OwnerId, newLease.Fence, "RES_1", roster)
	expect(committed, true, "commit reservation")
	expect(saved.State, "Committed", "committed state")
	expect(saved.Roster[1].RoleEligibility, "ControllerOrSurvivor", "solo role eligibility persisted")
	local outbox = repository:GetPendingDispatches(newLease.OwnerId, newLease.Fence)
	expect(#outbox, 2, "one dispatch per source group")
end)

run("dispatch acknowledgements are source-job and attempt fenced", function()
	local lease = repository:Read().WorkerLease
	local outbox = repository:GetPendingDispatches(lease.OwnerId, lease.Fence)
	local item = outbox[1]
	local claimed = repository:ClaimDispatch(lease.OwnerId, lease.Fence, item.OutboxId, "ATTEMPT_A", 30)
	expect(claimed, true, "dispatch claim")
	local wrongSource = repository:AcknowledgeDispatch("OTHER_JOB", item.OutboxId, "ATTEMPT_A", "TRANSFER_A")
	expect(wrongSource, false, "wrong source rejected")
	local acknowledged = repository:AcknowledgeDispatch(item.SourceJobId, item.OutboxId, "ATTEMPT_A", "TRANSFER_A")
	expect(acknowledged, true, "valid acknowledgement")
	local replay = repository:AcknowledgeDispatch(item.SourceJobId, item.OutboxId, "ATTEMPT_A", "TRANSFER_A")
	expect(replay, true, "idempotent acknowledgement")
end)

run("abort creates unlock work for every selected group including an unacknowledged lock", function()
	local party = group("PARTY_ABORT", "LOBBY_ABORT", "JOB_PARTY_ABORT", 5001, 2, "ForgottenValley")
	local solo = group("SOLO_ABORT", "LOBBY_ABORT", "JOB_SOLO_ABORT", 5003, 1, "ForgottenValley")
	expect(repository:EnqueueGroup(party), true, "enqueue abort party")
	expect(repository:EnqueueGroup(solo), true, "enqueue abort solo")
	local lease = repository:Read().WorkerLease
	local begun, reservation = repository:BeginReservation(lease.OwnerId, lease.Fence, {
		ReservationId = "RES_ABORT", MatchId = "MATCH_ABORT", MapId = "ForgottenValley",
		GroupIds = { "PARTY_ABORT", "SOLO_ABORT" },
	})
	expect(begun, true, "begin abort reservation")
	local savedParty = reservation.SelectedGroups[1]
	expect(repository:AcknowledgeGroupLock(lease.OwnerId, lease.Fence, "RES_ABORT", "PARTY_ABORT", lockAck(savedParty, "TOKEN_ABORT")), true, "ack party lock")
	local aborted, unlocks = repository:AbortReservation(lease.OwnerId, lease.Fence, "RES_ABORT", "SourceRevisionConflict")
	expect(aborted, true, "abort reservation")
	expect(#unlocks, 2, "unlock outbox includes both selected groups")
	local queuedBeforeUnlock = repository:GetQueuedGroups()
	local presentBeforeUnlock = false
	for _, candidate in ipairs(queuedBeforeUnlock) do
		if candidate.GroupId == "PARTY_ABORT" or candidate.GroupId == "SOLO_ABORT" then presentBeforeUnlock = true end
	end
	expect(presentBeforeUnlock, false, "groups withheld until source unlock")
	local partyUnlock = unlocks[1]
	local soloUnlock = unlocks[2]
	expect(repository:AcknowledgeUnlock("JOB_PARTY_ABORT", partyUnlock.UnlockId, "TOKEN_ABORT",
		savedParty.LobbyRevision + 1, savedParty.GroupRevision + 1, savedParty.GroupGeneration, true), true, "party unlock ack")
	local savedSolo = reservation.SelectedGroups[2]
	expect(repository:AcknowledgeUnlock("JOB_SOLO_ABORT", soloUnlock.UnlockId, "",
		savedSolo.LobbyRevision, savedSolo.GroupRevision, savedSolo.GroupGeneration, true), true, "unacknowledged solo no-op unlock ack")
	local queuedAfterUnlock = repository:GetQueuedGroups()
	local restoredParty, restoredSolo = nil, nil
	for _, candidate in ipairs(queuedAfterUnlock) do
		if candidate.GroupId == "PARTY_ABORT" then restoredParty = candidate end
		if candidate.GroupId == "SOLO_ABORT" then restoredSolo = candidate end
	end
	expect(restoredParty ~= nil, true, "party restored")
	expect(restoredSolo ~= nil, true, "solo restored")
	expect(restoredParty.QueuedAt, party.QueuedAt, "party queue age preserved")
	expect(restoredSolo.QueuedAt, solo.QueuedAt, "solo queue age preserved")
end)

run("one solo participant can open a Forming match and append a whole party", function()
	local solo = group("SOLO_FORMING", "LOBBY_FORMING", "JOB_FORMING", 7001, 1)
	expect(repository:EnqueueGroup(solo), true, "enqueue initial solo")
	local lease = repository:Read().WorkerLease
	local begun, reservation = repository:BeginReservation(lease.OwnerId, lease.Fence, {
		ReservationId = "RES_FORMING", MatchId = "MATCH_FORMING", MapId = "HollowForest",
		GroupIds = { solo.GroupId },
	})
	expect(begun, true, "begin one-player Forming reservation")
	local soloSnapshot = reservation.SelectedGroups[1]
	local prematureOpen = repository:OpenFormingReservation(lease.OwnerId, lease.Fence, "RES_FORMING")
	expect(prematureOpen, false, "Forming state waits for source lock acknowledgement")
	expect(repository:AcknowledgeGroupLock(lease.OwnerId, lease.Fence, "RES_FORMING", solo.GroupId, lockAck(soloSnapshot, "TOKEN_FORMING_SOLO")), true, "ack initial solo lock")
	local opened, forming = repository:OpenFormingReservation(lease.OwnerId, lease.Fence, "RES_FORMING")
	expect(opened, true, "open Forming reservation")
	expect(forming.State, "Forming", "Forming state")
	expect(forming.QueueGeneration, 1, "initial queue generation")

	local party = group("PARTY_FORMING", "LOBBY_FORMING", "JOB_FORMING_PARTY", 7100, 2)
	expect(repository:EnqueueGroup(party), true, "enqueue complete party")
	local renewed = repository:RenewWorkerLease(lease.OwnerId, lease.Fence, 90)
	expect(renewed, true, "renew worker lease across fill window")
	local appended, saved = repository:AppendReservationGroups(
		lease.OwnerId, lease.Fence, "RES_FORMING", forming.QueueGeneration, { party.GroupId }
	)
	expect(appended, true, "append party to existing Forming match")
	expect(#saved.SelectedGroups, 2, "both groups remain intact")
	local pending = repository:GetPendingLockRequests(lease.OwnerId, lease.Fence)
	local partyLock = nil
	for _, request in ipairs(pending) do if request.GroupId == party.GroupId then partyLock = request end end
	expect(partyLock ~= nil, true, "appended group requires source lock acknowledgement")
	expect(partyLock.GroupRevision, party.GroupRevision, "lock request carries expected group revision")
	expect(partyLock.GroupGeneration, party.GroupGeneration, "lock request carries expected group generation")
	local partySnapshot = saved.SelectedGroups[2]
	expect(repository:AcknowledgeGroupLock(lease.OwnerId, lease.Fence, "RES_FORMING", party.GroupId, lockAck(partySnapshot, "TOKEN_FORMING_PARTY")), true, "ack appended party lock")

	local roster = {}
	for _, selectedGroup in ipairs(saved.SelectedGroups) do
		for _, member in ipairs(selectedGroup.Members) do table.insert(roster, rosterEntry(selectedGroup, member)) end
	end
	local early, _, earlyReason = repository:CommitReservation(lease.OwnerId, lease.Fence, "RES_FORMING", roster)
	expect(early, false, "underfilled match cannot commit before deadline")
	expect(earlyReason, "ReservationNotReadyOrInvalidRoster", "early commit reason")
	now = saved.CreatedAt + 30
	local committed, committedReservation = repository:CommitReservation(lease.OwnerId, lease.Fence, "RES_FORMING", roster)
	expect(committed, true, "underfilled match commits at fill deadline")
	expect(committedReservation.State, "Committed", "Forming reservation committed")
end)

run("Forming reservation preserves the solo Threat-candidate slot", function()
	local partyA = group("PARTY_ONLY_A", "LOBBY_PARTY_ONLY", "JOB_PARTY_ONLY", 8000, 3)
	local partyB = group("PARTY_ONLY_B", "LOBBY_PARTY_ONLY", "JOB_PARTY_ONLY_B", 8100, 3)
	local partyC = group("PARTY_ONLY_C", "LOBBY_PARTY_ONLY", "JOB_PARTY_ONLY_C", 8200, 3)
	for _, party in ipairs({ partyA, partyB, partyC }) do
		expect(repository:EnqueueGroup(party), true, "enqueue Survivor-only party")
	end
	local lease = repository:Read().WorkerLease
	local begun, reservation = repository:BeginReservation(lease.OwnerId, lease.Fence, {
		ReservationId = "RES_PARTY_ONLY", MatchId = "MATCH_PARTY_ONLY", MapId = "HollowForest",
		GroupIds = { partyA.GroupId, partyB.GroupId, partyC.GroupId },
	})
	expect(begun, true, "begin party-only Forming reservation")
	for _, selectedGroup in ipairs(reservation.SelectedGroups) do
		expect(repository:AcknowledgeGroupLock(lease.OwnerId, lease.Fence, "RES_PARTY_ONLY",
			selectedGroup.GroupId, lockAck(selectedGroup, "TOKEN_" .. selectedGroup.GroupId)), true, "ack party lock")
	end
	local opened, forming = repository:OpenFormingReservation(lease.OwnerId, lease.Fence, "RES_PARTY_ONLY")
	expect(opened, true, "open party-only Forming match")

	local finalParty = group("PARTY_FINAL_SLOT", "LOBBY_PARTY_ONLY", "JOB_PARTY_FINAL", 8300, 3)
	local solo = group("SOLO_FINAL_SLOT", "LOBBY_PARTY_ONLY", "JOB_SOLO_FINAL", 8400, 1)
	expect(repository:EnqueueGroup(finalParty), true, "enqueue party candidate")
	expect(repository:EnqueueGroup(solo), true, "enqueue solo candidate")
	local partyAppend = repository:AppendReservationGroups(
		lease.OwnerId, lease.Fence, "RES_PARTY_ONLY", forming.QueueGeneration, { finalParty.GroupId }
	)
	expect(partyAppend, false, "party cannot occupy twelfth slot without a solo candidate")
	local soloAppend, saved = repository:AppendReservationGroups(
		lease.OwnerId, lease.Fence, "RES_PARTY_ONLY", forming.QueueGeneration, { solo.GroupId }
	)
	expect(soloAppend, true, "solo may occupy reserved candidate slot")
	expect(#saved.SelectedGroups, 4, "only complete parties and solo are selected")
	local stillQueued = repository:GetQueuedGroups()
	local partyStillQueued = false
	for _, queued in ipairs(stillQueued) do if queued.GroupId == finalParty.GroupId then partyStillQueued = true end end
	expect(partyStillQueued, true, "deferred party remains queued intact")
end)

repository:Destroy()
print(string.format("MatchmakingQueueRepository V2 self-test: %d/10 passed", passed))
