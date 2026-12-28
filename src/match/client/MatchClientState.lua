--!strict
-- RUIN SEASON | Match client snapshot state.
-- This module accepts only the approved envelope fields. Domain payload schemas remain
-- service-owner contracts and are deliberately treated as opaque data.

local MatchClientState = {}
MatchClientState.__index = MatchClientState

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

local function isVersionValue(value: any): boolean
	if typeof(value) == "string" then return value ~= "" end
	return typeof(value) == "number" and value == value and value > 0
		and value < math.huge and value > -math.huge
end

local function isRevision(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value % 1 == 0 and value < math.huge
end

local function isDomainRevision(value: any): boolean
	return typeof(value) == "number" and value == value
		and value >= 0 and value % 1 == 0 and value < math.huge
end

local function freezeDeep(value: any): any
	if typeof(value) ~= "table" then return value end
	for _, child in pairs(value) do freezeDeep(child) end
	if not table.isfrozen(value) then table.freeze(value) end
	return value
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
		or not isVersionValue(envelope.MapVersion)
		or not isNonEmptyString(envelope.MatchConfigVersion)
		or not isNonEmptyString(envelope.Phase)
		or not isRevision(envelope.PhaseRevision)
		or not isNonEmptyString(envelope.DomainType)
		or not isDomainRevision(envelope.DomainRevision)
		or typeof(envelope.Payload) ~= "table"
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
	local previousDomainRevision = self._domainRevisions[envelope.DomainType] or 0
	if envelope.DomainRevision < previousDomainRevision then return false, "StaleDomainRevision" end
	local existingDomainSnapshot = self._domainSnapshots[envelope.DomainType]
	local duplicateDomainSnapshot = existingDomainSnapshot ~= nil
		and envelope.DomainRevision == existingDomainSnapshot.DomainRevision
	if duplicateDomainSnapshot and existingDomainSnapshot.SnapshotType ~= envelope.SnapshotType then
		return false, "SnapshotTypeConflict"
	end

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
	if duplicateDomainSnapshot then return true, nil end
	self._domainRevisions[envelope.DomainType] = envelope.DomainRevision
	self._domainSnapshots[envelope.DomainType] = {
		SnapshotType = envelope.SnapshotType,
		DomainRevision = envelope.DomainRevision,
		ServerTimestamp = envelope.ServerTimestamp,
		Payload = freezeDeep(envelope.Payload),
	}
	return true, nil
end

function MatchClientState:ApplyNotification(envelope: any): (boolean, string?)
	if typeof(envelope) ~= "table"
		or not isNonEmptyString(envelope.ProtocolVersion)
		or not isNonEmptyString(envelope.EventId)
		or not isNonEmptyString(envelope.MatchId)
		or not isNonEmptyString(envelope.MapId)
		or not isVersionValue(envelope.MapVersion)
		or not isNonEmptyString(envelope.MatchConfigVersion)
		or not isRevision(envelope.PhaseRevision)
		or not isNonEmptyString(envelope.DomainType)
		or not isRevision(envelope.DomainRevision)
		or not isNonEmptyString(envelope.EventType)
		or typeof(envelope.Payload) ~= "table"
		or (envelope.OperationId ~= nil and not isNonEmptyString(envelope.OperationId)) then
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
	if envelope.PhaseRevision > self._phaseRevision then return false, "FuturePhaseRevision" end
	if self._seenEvents[envelope.EventId] then return false, "DuplicateEvent" end
	local previousRevision = self._domainRevisions[envelope.DomainType] or 0
	if envelope.DomainRevision < previousRevision then return false, "StaleDomainRevision" end

	self._seenEvents[envelope.EventId] = true
	self._domainRevisions[envelope.DomainType] = envelope.DomainRevision
	self._lastNotification = table.freeze({
		DomainType = envelope.DomainType,
		DomainRevision = envelope.DomainRevision,
		EventId = envelope.EventId,
		EventType = envelope.EventType,
		Payload = freezeDeep(envelope.Payload),
		OperationId = envelope.OperationId,
	})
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
	self._lastResponse = table.freeze({
		RequestId = envelope.RequestId,
		OperationId = envelope.OperationId,
		Status = envelope.Status,
		ReasonCode = envelope.ReasonCode,
		RetryHint = envelope.RetryHint,
	})
	return true, nil
end

function MatchClientState:GetDomainSnapshot(domainType: string)
	local snapshot = self._domainSnapshots[domainType]
	if snapshot == nil then return nil end
	return table.freeze({
		SnapshotType = snapshot.SnapshotType,
		DomainRevision = snapshot.DomainRevision,
		ServerTimestamp = snapshot.ServerTimestamp,
		Payload = snapshot.Payload,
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
	return table.freeze({
		MatchId = self._matchId,
		MapId = self._mapId,
		MapVersion = self._mapVersion,
		Phase = self._phase,
		PhaseRevision = self._phaseRevision,
		DomainRevisions = table.freeze(table.clone(self._domainRevisions)),
		Domains = table.freeze(domains),
		LastNotification = self._lastNotification,
		LastResponse = self._lastResponse,
	})
end

return MatchClientState
