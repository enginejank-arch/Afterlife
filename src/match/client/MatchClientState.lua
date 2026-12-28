--!strict
-- RUIN SEASON | Match client snapshot state.
-- This module accepts only the approved envelope fields. Domain payload schemas remain
-- service-owner contracts and are deliberately treated as opaque data.

local MatchClientState = {}
MatchClientState.__index = MatchClientState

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

local ALLOWED_PHASE_TRANSITIONS = table.freeze({
	Lobby = { Preparation = true, Results = true },
	Preparation = { Active = true, Results = true },
	Active = { Escalation = true, Results = true },
	Escalation = { FinalObjective = true, Results = true },
	FinalObjective = { Results = true },
	Results = { Returning = true },
	Returning = { Closed = true },
	Closed = {},
})

local function getMinimumPhaseTransitionDistance(fromPhase: string, toPhase: string): number?
	if fromPhase == toPhase then return nil end
	local queue = { { Phase = fromPhase, Distance = 0 } }
	local visited = { [fromPhase] = true }
	local index = 1
	while index <= #queue do
		local current = queue[index]
		index += 1
		for nextPhase in pairs(ALLOWED_PHASE_TRANSITIONS[current.Phase] or {}) do
			if nextPhase == toPhase then return current.Distance + 1 end
			if not visited[nextPhase] then
				visited[nextPhase] = true
				table.insert(queue, { Phase = nextPhase, Distance = current.Distance + 1 })
			end
		end
	end
	return nil
end

local function isValidPhaseAdvance(currentPhase: string?, currentRevision: number, nextPhase: string, nextRevision: number): boolean
	if currentPhase == nil then return true end
	local distance = getMinimumPhaseTransitionDistance(currentPhase, nextPhase)
	return distance ~= nil and (nextRevision - currentRevision) >= distance
end

local VALID_STATUSES = table.freeze({
	Accepted = true,
	Succeeded = true,
	AlreadyApplied = true,
	Rejected = true,
	Conflict = true,
	Pending = true,
	Unavailable = true,
})

local function isNonEmptyString(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function isRevision(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value % 1 == 0 and value < math.huge
end

-- Initial read-only domains can legitimately begin at revision zero (empty inventory).
-- Notifications describe committed changes and remain positive-revision only.
local function isDomainRevision(value: any): boolean
	return typeof(value) == "number" and value == value
		and value >= 0 and value % 1 == 0 and value < math.huge
end

function MatchClientState.new()
	return setmetatable({
		_protocolVersion = nil,
		_matchId = nil,
		_mapId = nil,
		_mapVersion = nil,
		_matchConfigVersion = nil,
		_phase = nil,
		_phaseRevision = 0,
		_domainRevisions = {},
		_domainSnapshots = {},
		_seenEvents = {},
		_seenEventOrder = {},
		_lastNotification = nil,
		_lastResponse = nil,
	}, MatchClientState)
end

function MatchClientState:ApplySnapshot(envelope: any): (boolean, string?)
	if typeof(envelope) ~= "table"
		or not isNonEmptyString(envelope.ProtocolVersion)
		or not isNonEmptyString(envelope.SnapshotType)
		or not isNonEmptyString(envelope.MatchId)
		or not isNonEmptyString(envelope.MapId)
		or not isNonEmptyString(envelope.MapVersion)
		or not isNonEmptyString(envelope.MatchConfigVersion)
		or not isNonEmptyString(envelope.Phase) or not VALID_PHASES[envelope.Phase]
		or not isRevision(envelope.PhaseRevision)
		or not isNonEmptyString(envelope.DomainType)
		or not isDomainRevision(envelope.DomainRevision)
		or typeof(envelope.ServerTimestamp) ~= "number"
		or envelope.ServerTimestamp ~= envelope.ServerTimestamp
		or envelope.ServerTimestamp == math.huge
		or envelope.ServerTimestamp == -math.huge then
		return false, "InvalidSnapshotEnvelope"
	end

	if self._matchId ~= nil then
		if envelope.MatchId ~= self._matchId then return false, "MatchIdentityMismatch" end
		if envelope.MapId ~= self._mapId or envelope.MapVersion ~= self._mapVersion then
			return false, "MapIdentityMismatch"
		end
		if envelope.ProtocolVersion ~= self._protocolVersion
			or envelope.MatchConfigVersion ~= self._matchConfigVersion then
			return false, "ProtocolOrConfigMismatch"
		end
	end

	if envelope.PhaseRevision < self._phaseRevision then return false, "StalePhaseRevision" end
	if envelope.PhaseRevision == self._phaseRevision and self._phase ~= nil and envelope.Phase ~= self._phase then
		return false, "PhaseRevisionConflict"
	end
	if envelope.PhaseRevision > self._phaseRevision
		and not isValidPhaseAdvance(self._phase, self._phaseRevision, envelope.Phase, envelope.PhaseRevision) then
		return false, "InvalidPhaseTransition"
	end
	local previousDomainRevision = self._domainRevisions[envelope.DomainType] or 0
	if envelope.DomainRevision < previousDomainRevision then return false, "StaleDomainRevision" end

	if self._matchId == nil then
		self._protocolVersion = envelope.ProtocolVersion
		self._matchId = envelope.MatchId
		self._mapId = envelope.MapId
		self._mapVersion = envelope.MapVersion
		self._matchConfigVersion = envelope.MatchConfigVersion
	end

	if envelope.PhaseRevision >= self._phaseRevision then
		self._phaseRevision = envelope.PhaseRevision
		self._phase = envelope.Phase
	end
	self._domainRevisions[envelope.DomainType] = envelope.DomainRevision
	self._domainSnapshots[envelope.DomainType] = {
		SnapshotType = envelope.SnapshotType,
		DomainRevision = envelope.DomainRevision,
		ServerTimestamp = envelope.ServerTimestamp,
		Payload = envelope.Payload,
	}
	return true, nil
end

function MatchClientState:ApplyNotification(envelope: any): (boolean, string?)
	if typeof(envelope) ~= "table"
		or not isNonEmptyString(envelope.ProtocolVersion)
		or not isNonEmptyString(envelope.EventId)
		or not isNonEmptyString(envelope.MatchId)
		or not isNonEmptyString(envelope.MapId)
		or not isNonEmptyString(envelope.MapVersion)
		or not isNonEmptyString(envelope.MatchConfigVersion)
		or not isNonEmptyString(envelope.Phase) or not VALID_PHASES[envelope.Phase]
		or not isRevision(envelope.PhaseRevision)
		or not isNonEmptyString(envelope.DomainType)
		or not isNonEmptyString(envelope.EventType)
		or typeof(envelope.Payload) ~= "table"
		or (envelope.OperationId ~= nil and not isNonEmptyString(envelope.OperationId))
		or not isRevision(envelope.DomainRevision)
		or typeof(envelope.ServerTimestamp) ~= "number"
		or envelope.ServerTimestamp ~= envelope.ServerTimestamp
		or envelope.ServerTimestamp == math.huge
		or envelope.ServerTimestamp == -math.huge then
		return false, "InvalidNotificationEnvelope"
	end
	if self._matchId == nil then return false, "MatchSnapshotRequired" end
	if envelope.ProtocolVersion ~= self._protocolVersion
		or envelope.MatchId ~= self._matchId
		or envelope.MapId ~= self._mapId
		or envelope.MapVersion ~= self._mapVersion
		or envelope.MatchConfigVersion ~= self._matchConfigVersion then
		return false, "NotificationIdentityMismatch"
	end
	if envelope.PhaseRevision < self._phaseRevision then return false, "StalePhaseRevision" end
	if envelope.PhaseRevision == self._phaseRevision and self._phase ~= nil and envelope.Phase ~= self._phase then
		return false, "PhaseRevisionConflict"
	end
	if envelope.PhaseRevision > self._phaseRevision
		and not isValidPhaseAdvance(self._phase, self._phaseRevision, envelope.Phase, envelope.PhaseRevision) then
		return false, "InvalidPhaseTransition"
	end
	if self._seenEvents[envelope.EventId] then return false, "DuplicateEvent" end
	local previousRevision = self._domainRevisions[envelope.DomainType] or 0
	if envelope.DomainRevision < previousRevision then return false, "StaleDomainRevision" end

	self._seenEvents[envelope.EventId] = true
	table.insert(self._seenEventOrder, envelope.EventId)
	if #self._seenEventOrder > 256 then
		local expired = table.remove(self._seenEventOrder, 1)
		self._seenEvents[expired] = nil
	end
	if envelope.PhaseRevision > self._phaseRevision then
		self._phaseRevision = envelope.PhaseRevision
		self._phase = envelope.Phase
	end
	self._domainRevisions[envelope.DomainType] = envelope.DomainRevision
	self._lastNotification = {
		DomainType = envelope.DomainType,
		DomainRevision = envelope.DomainRevision,
		EventId = envelope.EventId,
		EventType = envelope.EventType,
		OperationId = envelope.OperationId,
		Payload = envelope.Payload,
		ServerTimestamp = envelope.ServerTimestamp,
	}
	return true, nil
end

function MatchClientState:ApplyResponse(envelope: any): (boolean, string?)
	if typeof(envelope) ~= "table"
		or not isNonEmptyString(envelope.ProtocolVersion)
		or not isNonEmptyString(envelope.RequestId)
		or not isNonEmptyString(envelope.Status)
		or not VALID_STATUSES[envelope.Status] then
		return false, "InvalidResponseEnvelope"
	end
	if self._protocolVersion ~= nil and envelope.ProtocolVersion ~= self._protocolVersion then
		return false, "ProtocolVersionMismatch"
	end
	-- Record the validated envelope for client diagnostics. Mutation requests remain
	-- disabled until domain schemas and limits are approved by their owning services.
	self._lastResponse = {
		RequestId = envelope.RequestId,
		OperationId = envelope.OperationId,
		Status = envelope.Status,
		ReasonCode = envelope.ReasonCode,
		RetryHint = envelope.RetryHint,
	}
	return true, nil
end

local function copyPayload(value: any): any
	if typeof(value) ~= "table" then return value end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = copyPayload(child)
	end
	return copy
end

function MatchClientState:GetDomainSnapshot(domainType: string)
	if not isNonEmptyString(domainType) then return nil end
	local snapshot = self._domainSnapshots[domainType]
	if snapshot == nil then return nil end
	return table.freeze({
		SnapshotType = snapshot.SnapshotType,
		DomainRevision = snapshot.DomainRevision,
		ServerTimestamp = snapshot.ServerTimestamp,
		Payload = copyPayload(snapshot.Payload),
	})
end

function MatchClientState:GetView()
	local domains = {}
	for domainType, snapshot in pairs(self._domainSnapshots) do
		domains[domainType] = {
			SnapshotType = snapshot.SnapshotType,
			DomainRevision = snapshot.DomainRevision,
			ServerTimestamp = snapshot.ServerTimestamp,
		}
	end
	local lastNotification = nil
	if self._lastNotification ~= nil then
		lastNotification = table.freeze({
			DomainType = self._lastNotification.DomainType,
			DomainRevision = self._lastNotification.DomainRevision,
			EventId = self._lastNotification.EventId,
			EventType = self._lastNotification.EventType,
			OperationId = self._lastNotification.OperationId,
			Payload = copyPayload(self._lastNotification.Payload),
			ServerTimestamp = self._lastNotification.ServerTimestamp,
		})
	end
	local lastResponse = if self._lastResponse ~= nil then table.freeze(table.clone(self._lastResponse)) else nil
	return table.freeze({
		MatchId = self._matchId,
		MapId = self._mapId,
		MapVersion = self._mapVersion,
		Phase = self._phase,
		PhaseRevision = self._phaseRevision,
		DomainRevisions = table.freeze(table.clone(self._domainRevisions)),
		Domains = table.freeze(domains),
		LastNotification = lastNotification,
		LastResponse = lastResponse,
	})
end

return MatchClientState
