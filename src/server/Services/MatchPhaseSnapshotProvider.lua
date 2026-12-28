--!strict
-- RUIN SEASON | Match phase self-context projection.
-- Only public phase counters and the invoking player's own role are projected.
-- The publisher adds the trusted match/map/config identity envelope.

local Provider = {}
Provider.__index = Provider

local VALID_PHASES = table.freeze({
	Lobby = true,
	Preparation = true,
	Active = true,
	Escalation = true,
	FinalObjective = true,
	Results = true,
	Returning = true,
	Closed = true,
})
local VALID_ROLES = table.freeze({ Survivor = true, Threat = true })
local VALID_OUTCOMES = table.freeze({
	SurvivorVictory = true,
	ThreatVictory = true,
	Draw = true,
	InvalidMatch = true,
	AbortedNoContest = true,
})

local function nonEmpty(value: any, maxLength: number): boolean
	return typeof(value) == "string" and value ~= "" and #value <= maxLength
end

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function nonNegativeInteger(value: any): boolean
	return finite(value) and value >= 0 and value % 1 == 0
end

local function positiveInteger(value: any): boolean
	return finite(value) and value > 0 and value % 1 == 0
end

local function isPlayerInstance(player: any): boolean
	return typeof(player) == "Instance" and player:IsA("Player")
end

function Provider.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.MatchService) == "table"
		and typeof(dependencies.MatchService.GetMatchSnapshot) == "function", "MatchServiceRequired")
	assert(typeof(dependencies.IsPlayer) == "function", "IsPlayerRequired")
	return setmetatable({
		_matchService = dependencies.MatchService,
		_isPlayer = dependencies.IsPlayer or isPlayerInstance,
		_matchId = dependencies.MatchId,
		_mapId = dependencies.MapId,
		_mapVersion = dependencies.MapVersion,
		_rosterRevision = dependencies.RosterRevision,
		_destroyed = false,
	}, Provider)
end

function Provider:GetSafeSnapshot(player: Player, matchContext: any)
	if self._destroyed or not self._isPlayer(player) or not positiveInteger(player.UserId)
		or typeof(matchContext) ~= "table"
		or not nonEmpty(matchContext.MatchId, 128)
		or not nonEmpty(matchContext.MapId, 64)
		or not nonEmpty(matchContext.MapVersion, 64)
		or not nonEmpty(matchContext.MatchConfigVersion, 64)
		or not positiveInteger(matchContext.PhaseRevision) then
		return nil
	end
	if (self._matchId ~= nil and self._matchId ~= matchContext.MatchId)
		or (self._mapId ~= nil and self._mapId ~= matchContext.MapId)
		or (self._mapVersion ~= nil and self._mapVersion ~= matchContext.MapVersion) then
		return nil
	end

	local ok, snapshot = pcall(function()
		return self._matchService:GetMatchSnapshot()
	end)
	if not ok or typeof(snapshot) ~= "table"
		or snapshot.MatchId ~= matchContext.MatchId
		or snapshot.MapId ~= matchContext.MapId
		or snapshot.MapVersion ~= matchContext.MapVersion
		or snapshot.Phase ~= matchContext.Phase
		or snapshot.PhaseRevision ~= matchContext.PhaseRevision
		or not positiveInteger(snapshot.RosterRevision)
		or (self._rosterRevision ~= nil and snapshot.RosterRevision ~= self._rosterRevision)
		or typeof(snapshot.RosterUserIds) ~= "table"
		or typeof(snapshot.Assignments) ~= "table"
		or not VALID_PHASES[snapshot.Phase]
		or typeof(snapshot.IsPaused) ~= "boolean"
		or not nonNegativeInteger(snapshot.ActiveSurvivorCount)
		or not nonNegativeInteger(snapshot.EscapedCount)
		or typeof(snapshot.ExtractionReady) ~= "boolean" then
		return nil
	end

	local admitted = false
	local seen = {}
	for _, userId in ipairs(snapshot.RosterUserIds) do
		if not positiveInteger(userId) or seen[userId] then return nil end
		seen[userId] = true
		if userId == player.UserId then admitted = true end
	end
	if not admitted then return nil end

	local assignment = snapshot.Assignments[player.UserId]
	if typeof(assignment) ~= "table" or assignment.UserId ~= player.UserId
		or not VALID_ROLES[assignment.Role] then
		return nil
	end
	if snapshot.Outcome ~= nil and not VALID_OUTCOMES[snapshot.Outcome] then
		return nil
	end
	if snapshot.PhaseStartedAt ~= nil and not finite(snapshot.PhaseStartedAt) then return nil end
	if snapshot.PhaseDeadline ~= nil and not finite(snapshot.PhaseDeadline) then return nil end

	local payload = {
		PhaseStartedAt = snapshot.PhaseStartedAt,
		PhaseDeadline = snapshot.PhaseDeadline,
		Outcome = snapshot.Outcome,
		ActiveSurvivorCount = snapshot.ActiveSurvivorCount,
		ExtractionReady = snapshot.ExtractionReady,
		EscapedCount = snapshot.EscapedCount,
		OwnRole = assignment.Role,
		IsPaused = snapshot.IsPaused,
	}
	return {
		SnapshotType = "MatchPhase",
		DomainRevision = snapshot.PhaseRevision,
		Payload = payload,
	}
end

function Provider:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	return true
end

return Provider
