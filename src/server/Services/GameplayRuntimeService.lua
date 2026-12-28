--!strict
-- AFTERLIFE | GameplayRuntimeService
-- Owns the per-match gameplay service graph. The factory is injected because
-- map catalogs, approved tuning and domain-specific adapters are authoritative inputs.

local Service = {}
Service.__index = Service

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function destroyPartial(runtime: any): (boolean, string?)
	if typeof(runtime) ~= "table" or typeof(runtime.Destroy) ~= "function" then
		return true, nil
	end
	local ok, destroyed, reason = pcall(function() return runtime:Destroy() end)
	if not ok or destroyed == false then
		return false, tostring(reason or destroyed or "PartialRuntimeDestroyUnconfirmed")
	end
	return true, nil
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
		or not nonEmpty(matchRecord.MapId) or typeof(matchService) ~= "table"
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
		or snapshot.Phase ~= "Lobby"
		or not nonEmpty(snapshot.MapVersion) then
		return false, nil, snapshotReason or "AuthoritativeMatchContextNotReady"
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
		local cleaned, cleanupReason = destroyPartial(runtime)
		if not cleaned then
			return false, nil, tostring(factoryReason or "GameplayRuntimeFactoryFailed") .. ";Cleanup:" .. tostring(cleanupReason)
		end
		return false, nil, factoryReason or "GameplayRuntimeFactoryFailed"
	end

	local startOk, started, readiness, startReason = pcall(function()
		return runtime:Start()
	end)
	if not startOk or started ~= true then
		local cleaned, cleanupReason = destroyPartial(runtime)
		if not cleaned then
			return false, nil, tostring(startReason or readiness or "GameplayRuntimeStartFailed") .. ";Cleanup:" .. tostring(cleanupReason)
		end
		return false, nil, startReason or readiness or "GameplayRuntimeStartFailed"
	end

	self._ownedMatchId = matchRecord.MatchId
	self._active = {
		MatchId = matchRecord.MatchId,
		MapId = matchRecord.MapId,
		MapVersion = snapshot.MapVersion,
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

function Service:GetService(matchId: string, serviceName: string)
	if self._destroyed then return nil, "ServiceUnavailable" end
	if self._active == nil or self._active.MatchId ~= matchId then
		return nil, "GameplayRuntimeMatchMismatch"
	end
	local runtime = self._active.Runtime
	if typeof(runtime.GetService) ~= "function" then
		return nil, "RuntimeServiceLookupUnavailable"
	end
	local ok, service, reason = pcall(function()
		return runtime:GetService(serviceName)
	end)
	if not ok then return nil, "RuntimeServiceLookupFailed" end
	return service, reason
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
