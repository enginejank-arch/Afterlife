--!strict
-- RUIN SEASON | Match phase safe snapshot projection.
-- The publisher owns envelope identity; this provider exposes only the
-- recipient's own role and public match-phase progress.

local Provider = {}
Provider.__index = Provider

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value < math.huge and value % 1 == 0
end

function Provider.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.MatchService ~= nil, "MatchServiceRequired")
	assert(typeof(dependencies.MatchService.GetMatchSnapshot) == "function", "MatchSnapshotReaderRequired")
	return setmetatable({
		_matchService = dependencies.MatchService,
		_destroyed = false,
	}, Provider)
end

function Provider:GetSafeSnapshot(player: any, matchContext: any)
	if self._destroyed then return nil, "ServiceUnavailable" end
	if typeof(player) ~= "table" and typeof(player) ~= "Instance" then
		return nil, "InvalidPlayer"
	end
	local userId = player.UserId
	if not positiveInteger(userId) or typeof(matchContext) ~= "table"
		or not nonEmpty(matchContext.MatchId) or not nonEmpty(matchContext.MapId)
		or not nonEmpty(matchContext.Phase) or not positiveInteger(matchContext.PhaseRevision) then
		return nil, "InvalidMatchContext"
	end

	local ok, snapshot = pcall(function()
		return self._matchService:GetMatchSnapshot()
	end)
	if not ok or typeof(snapshot) ~= "table" then return nil, "MatchSnapshotUnavailable" end
	if snapshot.MatchId ~= matchContext.MatchId or snapshot.MapId ~= matchContext.MapId
		or snapshot.MapVersion ~= matchContext.MapVersion
		or snapshot.Phase ~= matchContext.Phase
		or snapshot.PhaseRevision ~= matchContext.PhaseRevision then
		return nil, "MatchSnapshotIdentityMismatch"
	end

	local assignment = if typeof(snapshot.Assignments) == "table"
		then snapshot.Assignments[userId] else nil
	if typeof(assignment) ~= "table"
		or assignment.UserId ~= userId
		or (assignment.Role ~= "Threat" and assignment.Role ~= "Survivor") then
		return nil, "ParticipantAssignmentUnavailable"
	end

	return {
		SnapshotType = "MatchPhase",
		DomainRevision = snapshot.PhaseRevision,
		Payload = {
			PhaseStartedAt = snapshot.PhaseStartedAt,
			PhaseDeadline = snapshot.PhaseDeadline,
			Outcome = snapshot.Outcome,
			ActiveSurvivorCount = snapshot.ActiveSurvivorCount,
			ExtractionReady = snapshot.ExtractionReady == true,
			EscapedCount = snapshot.EscapedCount or 0,
			OwnRole = assignment.Role,
			OwnThreatRole = if assignment.Role == "Threat" then assignment.ThreatRole else nil,
		},
	}, nil
end

function Provider:ProjectSafeNotification(_player: any, matchContext: any, notification: any)
	if self._destroyed then return nil, "ServiceUnavailable" end
	if typeof(matchContext) ~= "table" or not positiveInteger(matchContext.PhaseRevision)
		or typeof(notification) ~= "table" or notification.EventType ~= "PhaseChanged" then
		return nil, "UnsupportedMatchNotification"
	end
	return {
		EventType = "PhaseChanged",
		DomainRevision = matchContext.PhaseRevision,
		Payload = { Phase = matchContext.Phase },
	}, nil
end

function Provider:Destroy()
	self._destroyed = true
	return true
end

return Provider
