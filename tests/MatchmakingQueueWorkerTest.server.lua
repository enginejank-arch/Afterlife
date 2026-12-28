--!strict
-- Deterministic orchestration tests for MatchmakingQueueWorker.
local ServerScriptService = game:GetService("ServerScriptService")
local WorkerModule = require(ServerScriptService:WaitForChild("RuinedSeasonServices"):WaitForChild("MatchmakingQueueWorker"))

local function makeGroup(groupId: string, userId: number, roleEligibility: string, queuedAt: number)
	return {
		GroupId = groupId,
		GroupKind = "Solo",
		GroupGeneration = 1,
		GroupRevision = 2,
		RoleEligibility = roleEligibility,
		LobbyId = "LOBBY_A",
		LobbyRevision = 3,
		MapId = "HollowForest",
		SourcePlaceId = 100,
		SourceJobId = "JOB_SOURCE",
		QueuedAt = queuedAt,
		Members = { { UserId = userId, JoinOrder = userId, JoinedAt = queuedAt } },
	}
end

local function makeHarness(runtimeReady: boolean, queuedAt: number)
	local now = 100
	local guidCounter = 0
	local state = {
		Groups = {
			makeGroup("SOLO_1001", 1001, "ControllerOrSurvivor", queuedAt),
			makeGroup("SOLO_1002", 1002, "ControllerOrSurvivor", queuedAt + 1),
		},
		Reservations = {},
		UnlockOutbox = {},
		DispatchOutbox = {},
		WorkerLease = { OwnerId = "", Fence = 0, LeaseUntil = 0 },
	}
	local repository = {}
	function repository:Read() return state, nil end
	function repository:AcquireWorkerLease(workerId: string, leaseSeconds: number)
		if state.WorkerLease.LeaseUntil > now and state.WorkerLease.OwnerId ~= workerId then
			return false, state.WorkerLease, "LeaseHeld"
		end
		state.WorkerLease = {
			OwnerId = workerId,
			Fence = state.WorkerLease.Fence + 1,
			LeaseUntil = now + leaseSeconds,
		}
		return true, state.WorkerLease, nil
	end
	function repository:RenewWorkerLease(workerId: string, fence: number, leaseSeconds: number)
		if state.WorkerLease.OwnerId ~= workerId or state.WorkerLease.Fence ~= fence then
			return false, "WorkerFenceRejected"
		end
		state.WorkerLease.LeaseUntil = now + leaseSeconds
		return true, nil
	end
	function repository:GetPendingUnlocks() return {}, nil end
	function repository:GetPendingLockRequests(workerId: string, fence: number)
		local pending = {}
		for reservationId, reservation in pairs(state.Reservations) do
			if reservation.State == "Reserving" or reservation.State == "Forming" then
				for _, group in ipairs(reservation.SelectedGroups) do
					if reservation.LockAcks[group.GroupId] == nil then
						table.insert(pending, {
							ReservationId = reservationId,
							MatchId = reservation.MatchId,
							MapId = reservation.MapId,
							GroupId = group.GroupId,
							LobbyId = group.LobbyId,
							LobbyRevision = group.LobbyRevision,
							GroupRevision = group.GroupRevision,
							GroupGeneration = group.GroupGeneration,
							SourcePlaceId = group.SourcePlaceId,
							SourceJobId = group.SourceJobId,
							Members = group.Members,
						})
					end
				end
			end
		end
		return pending, nil
	end
	function repository:BeginReservation(workerId: string, fence: number, input: any)
		local selected, selectedSet = {}, {}
		for _, groupId in ipairs(input.GroupIds) do selectedSet[groupId] = true end
		local queued = {}
		local createdAt = now
		for _, group in ipairs(state.Groups) do
			if selectedSet[group.GroupId] then
				table.insert(selected, group)
				createdAt = math.min(createdAt, group.QueuedAt)
			else
				table.insert(queued, group)
			end
		end
		if #selected ~= #input.GroupIds then return false, nil, "ReservationConflict" end
		state.Groups = queued
		state.Reservations[input.ReservationId] = {
			ReservationId = input.ReservationId,
			MatchId = input.MatchId,
			MapId = input.MapId,
			State = "Reserving",
			QueueFence = fence,
			QueueGeneration = 1,
			CreatedAt = createdAt,
			SelectedGroups = selected,
			LockAcks = {},
		}
		return true, state.Reservations[input.ReservationId], nil
	end
	function repository:AcknowledgeGroupLock(workerId: string, fence: number, reservationId: string, groupId: string, lock: any)
		local reservation = state.Reservations[reservationId]
		if reservation == nil then return false, "ReservationNotFound" end
		reservation.LockAcks[groupId] = lock
		return true, nil
	end
	function repository:OpenFormingReservation(workerId: string, fence: number, reservationId: string)
		local reservation = state.Reservations[reservationId]
		if reservation == nil then return false, nil, "ReservationNotFound" end
		for _, group in ipairs(reservation.SelectedGroups) do
			if reservation.LockAcks[group.GroupId] == nil then return false, nil, "LocksPending" end
		end
		reservation.State = "Forming"
		return true, reservation, nil
	end
	function repository:AppendReservationGroups() return false, nil, "FormingAppendConflict" end
	function repository:CommitReservation(workerId: string, fence: number, reservationId: string, roster: {any})
		local reservation = state.Reservations[reservationId]
		if reservation == nil then return false, nil, "ReservationNotFound" end
		reservation.State = "Committed"
		reservation.Roster = roster
		return true, reservation, nil
	end
	function repository:AbortReservation(workerId: string, fence: number, reservationId: string, reason: string)
		local reservation = state.Reservations[reservationId]
		if reservation == nil then return false, nil, "ReservationNotFound" end
		reservation.State = "Aborted"
		reservation.AbortReason = reason
		return true, {}, nil
	end

	local mapCatalog = {
		GetIds = function() return { "HollowForest" } end,
		IsRuntimeReady = function(_mapId: string) return runtimeReady end,
	}
	local policy = {}
	function policy.SelectExistingFormingMatch() return false, nil, "NoCompatibleFormingMatch" end
	function policy.BuildRoster(groups: {any}, mapId: string, at: number, config: any)
		if #groups < 2 then return true, { RosterSize = 0, SelectedGroups = {} }, nil end
		local hasCandidate = false
		for _, group in ipairs(groups) do
			if group.RoleEligibility == "ControllerOrSurvivor" then hasCandidate = true end
		end
		if not hasCandidate then return true, { RosterSize = 0, SelectedGroups = {} }, nil end
		return true, {
			RosterSize = #groups,
			SelectedGroups = groups,
		}, nil
	end

	local messaging = {}
	function messaging:PublishUnlockRequest(_request: any) return true, nil end
	function messaging:PublishLockRequest(workerId: string, fence: number, request: any)
		return repository:AcknowledgeGroupLock(workerId, fence, request.ReservationId, request.GroupId, {
			GroupId = request.GroupId,
			SourceJobId = request.SourceJobId,
			StartToken = "START_" .. request.GroupId,
			ExpectedLobbyRevision = request.LobbyRevision,
			LockedLobbyRevision = request.LobbyRevision + 1,
			ExpectedGroupRevision = request.GroupRevision,
			LockedGroupRevision = request.GroupRevision + 1,
			GroupGeneration = request.GroupGeneration,
			Members = request.Members,
		})
	end

	local http = {}
	function http:GenerateGUID(_wrap: boolean)
		guidCounter += 1
		return "GUID_" .. tostring(guidCounter)
	end
	local worker = WorkerModule.new({
		Repository = repository,
		Policy = policy,
		MapCatalog = mapCatalog,
		HttpService = http,
		MessagingAdapter = messaging,
		Config = { MinimumPlayers = 2, PreferredPlayers = 12, MaximumPlayers = 12, MatchmakingFillSeconds = 30 },
		WorkerId = "WORKER_A",
		Clock = function() return now end,
		PollSeconds = 2,
	})
	return worker, repository, state, function(value: number) now = value end
end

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

run("worker opens a 1v1 Forming reservation and waits until the fill deadline", function()
	local worker, _, state, setNow = makeHarness(true, 90)
	local first, firstReason = worker:RunOnce()
	expect(first, true, "first cycle")
	expect(firstReason, nil, "first cycle reason")
	local reservation = nil
	for _, candidate in pairs(state.Reservations) do reservation = candidate end
	expect(reservation ~= nil, true, "reservation created")
	expect(reservation.State, "Reserving", "initial reservation state")
	expect(next(reservation.LockAcks) ~= nil, true, "source lock requests published")

	local second = worker:RunOnce()
	expect(second, true, "second cycle")
	expect(reservation.State, "Forming", "reservation opened after source locks")
	expect(reservation.Roster, nil, "underfilled roster is not committed early")

	setNow(120)
	local third = worker:RunOnce()
	expect(third, true, "deadline cycle")
	expect(reservation.State, "Committed", "valid 1v1 commits at fill deadline")
	expect(#reservation.Roster, 2, "exact 1v1 roster frozen")
	worker:Destroy()
end)

run("worker fails closed when every map is not runtime-ready", function()
	local worker, _, state = makeHarness(false, 90)
	local ok, reason = worker:RunOnce()
	expect(ok, true, "worker cycle succeeds without launch")
	expect(reason, nil, "worker reason")
	expect(#state.Groups, 2, "queue groups remain intact")
	expect(next(state.Reservations), nil, "no match reservation created")
	worker:Destroy()
end)

run("worker never starts a reservation without at least two participants", function()
	local worker, _, state = makeHarness(true, 90)
	state.Groups = { makeGroup("SOLO_ONLY", 1001, "ControllerOrSurvivor", 90) }
	local ok = worker:RunOnce()
	expect(ok, true, "worker cycle")
	expect(next(state.Reservations), nil, "single player remains queued")
	expect(#state.Groups, 1, "single player ticket retained")
	worker:Destroy()
end)

print(string.format("MatchmakingQueueWorker self-test: %d/3 passed", passed))
