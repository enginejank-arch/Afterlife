--!strict
-- AFTERLIFE | GameplayRuntimeService
-- Owns the per-match gameplay service graph. The factory is injected because
-- map catalogs, approved tuning and domain-specific adapters are authoritative inputs.

local Service = {}
Service.__index = Service

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0 and value < math.huge and value % 1 == 0
end

local function mapsEqual(left: any, right: any): boolean
	if typeof(left) ~= "table" or typeof(right) ~= "table" then return false end
	for key, value in pairs(left) do if right[key] ~= value then return false end end
	for key, value in pairs(right) do if left[key] ~= value then return false end end
	return true
end

local function destroyPartial(runtime: any)
	if typeof(runtime) == "table" and typeof(runtime.Destroy) == "function" then
		pcall(function() runtime:Destroy() end)
	end
end

function Service.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.CreateRuntime) == "function", "GameplayRuntimeFactoryRequired")
	return setmetatable({
		_createRuntime = dependencies.CreateRuntime,
		_active = nil,
		_ownedMatchId = nil,
		_destroyed = false,
	}, Service)
end

function Service:InitializeMatch(matchRecord: any, matchService: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(matchRecord) ~= "table" or not nonEmpty(matchRecord.MatchId)
		or not nonEmpty(matchRecord.MapId) or not nonEmpty(matchRecord.MapVersion)
		or typeof(matchRecord.MapVersionBundle) ~= "table"
		or not positiveInteger(matchRecord.RosterRevision)
		or typeof(matchRecord.RosterUserIds) ~= "table" or #matchRecord.RosterUserIds < 2
		or typeof(matchService) ~= "table"
		or typeof(matchService.GetMatchSnapshot) ~= "function" then
		return false, nil, "InvalidGameplayRuntimeContext"
	end
	if self._ownedMatchId ~= nil then
		if self._ownedMatchId == matchRecord.MatchId and self._active ~= nil then
			return true, self._active.Readiness, nil
		end
		return false, nil, "ReservedServerGameplayRuntimeAlreadyOwned"
	end

	local snapshotOk, snapshot, snapshotReason = pcall(function()
		return matchService:GetMatchSnapshot()
	end)
	if not snapshotOk or typeof(snapshot) ~= "table"
		or snapshot.MatchId ~= matchRecord.MatchId
		or snapshot.MapId ~= matchRecord.MapId
		or snapshot.MapVersion ~= matchRecord.MapVersion
		or not mapsEqual(snapshot.MapVersionBundle, matchRecord.MapVersionBundle)
		or snapshot.RosterRevision ~= matchRecord.RosterRevision
		or snapshot.Phase ~= "Lobby"
		or typeof(snapshot.Assignments) ~= "table" then
		return false, nil, snapshotReason or "AuthoritativeMatchContextNotReady"
	end

	-- Only dereference the assignment map after the snapshot envelope has passed
	-- its identity/type checks. Previously this loop was nested in the invalid
	-- branch and could throw when GetMatchSnapshot returned nil or malformed data.
	for _, userId in ipairs(matchRecord.RosterUserIds) do
		local assignment = snapshot.Assignments[userId]
		if typeof(assignment) ~= "table" or assignment.UserId ~= userId then
			return false, nil, "AuthoritativeRosterAssignmentMismatch"
		end
	end

	local factoryOk, runtime, factoryReason = pcall(
		self._createRuntime,
		matchRecord,
		matchService,
		snapshot
	)
	if not factoryOk or typeof(runtime) ~= "table"
		or typeof(runtime.Start) ~= "function"
		or typeof(runtime.Destroy) ~= "function" then
		destroyPartial(runtime)
		return false, nil, factoryReason or "GameplayRuntimeFactoryFailed"
	end

	local startOk, started, readiness, startReason = pcall(function()
		return runtime:Start()
	end)
	if not startOk or started ~= true then
		destroyPartial(runtime)
		return false, nil, startReason or readiness or "GameplayRuntimeStartFailed"
	end

	self._ownedMatchId = matchRecord.MatchId
	self._active = {
		MatchId = matchRecord.MatchId,
		MapId = matchRecord.MapId,
		MapVersion = snapshot.MapVersion,
		MapVersionBundle = table.clone(snapshot.MapVersionBundle),
		RosterRevision = snapshot.RosterRevision,
		Runtime = runtime,
		Readiness = readiness,
	}
	return true, readiness, nil
end

function Service:GetReadiness(matchId: string)
	if self._active == nil or self._active.MatchId ~= matchId then
		return nil, "GameplayRuntimeNotInitialized"
	end
	return self._active.Readiness, nil
end

function Service:DestroyMatch(matchId: string)
	if self._active == nil then return true, nil end
	if self._active.MatchId ~= matchId then return false, "GameplayRuntimeMatchMismatch" end
	local runtime = self._active.Runtime
	local ok, destroyed, reason = pcall(function() return runtime:Destroy() end)
	if not ok or destroyed == false then
		return false, reason or "GameplayRuntimeDestroyUnconfirmed"
	end
	self._active = nil
	return true, nil
end

function Service:Destroy()
	if self._destroyed then return true, nil end
	if self._active ~= nil then
		local destroyed, reason = self:DestroyMatch(self._active.MatchId)
		if not destroyed then return false, reason end
	end
	self._destroyed = true
	return true, nil
end

return Service
