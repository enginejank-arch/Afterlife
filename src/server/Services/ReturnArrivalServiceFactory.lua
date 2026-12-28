--!strict
-- AFTERLIFE | ReturnArrivalServiceFactory
-- Constructs the LobbyPlace-side return verifier only from an approved durable
-- result repository, destination policy, idempotent continuity owner, bounded
-- retry scheduler and trusted place/job identities. No fallback policy exists.

local Factory = {}
Factory.__index = Factory

local function nonEmpty(value: any, maxLength: number): boolean
	return typeof(value) == "string" and value ~= "" and #value <= maxLength
end

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

local function requiredModule(modules: any, name: string, member: string): boolean
	return typeof(modules[name]) == "table" and typeof(modules[name][member]) == "function"
end

function Factory.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.Modules) == "table", "ReturnArrivalModulesRequired")
	local modules = dependencies.Modules
	assert(requiredModule(modules, "ReturnArrivalService", "new"), "ReturnArrivalServiceModuleRequired")
	assert(requiredModule(modules, "ReturnArrivalRetryAdapter", "new"), "ReturnArrivalRetryAdapterModuleRequired")
	assert(requiredModule(modules, "ReturnDestinationPolicyAdapter", "new"), "ReturnDestinationPolicyAdapterModuleRequired")
	assert(dependencies.Players ~= nil, "PlayersServiceRequired")
	assert(typeof(dependencies.Repository) == "table"
		and typeof(dependencies.Repository.GetResult) == "function"
		and typeof(dependencies.Repository.RecordReturnArrival) == "function",
		"DurableReturnRepositoryRequired")
	assert(typeof(dependencies.DestinationPolicy) == "table"
		and nonEmpty(dependencies.DestinationPolicy.Version, 128)
		and dependencies.DestinationPolicy.Deterministic == true
		and typeof(dependencies.DestinationPolicy.ResolveDestination) == "function",
		"ApprovedBaseReturnDestinationPolicyRequired")
	assert(typeof(dependencies.ContinuityPolicy) == "table"
		and typeof(dependencies.ContinuityPolicy.Restore) == "function"
		and dependencies.ContinuityPolicy.Idempotent == true,
		"IdempotentReturnContinuityPolicyRequired")
	assert(typeof(dependencies.RetryScheduler) == "table"
		and typeof(dependencies.RetryScheduler.Schedule) == "function",
		"BoundedReturnArrivalRetrySchedulerRequired")
	assert(positiveInteger(dependencies.PlaceId), "LobbyDestinationPlaceIdRequired")
	assert(positiveInteger(dependencies.ExpectedMatchPlaceId), "ExpectedMatchPlaceIdRequired")
	assert(dependencies.PlaceId ~= dependencies.ExpectedMatchPlaceId, "ReturnPlaceIdsMustDiffer")
	assert(positiveInteger(dependencies.GameId), "UniverseGameIdRequired")
	assert(nonEmpty(dependencies.JobId, 128), "LobbyJobIdRequired")

	local destinationOk, destinationPolicy = pcall(function()
		return modules.ReturnDestinationPolicyAdapter.new(dependencies.DestinationPolicy)
	end)
	if not destinationOk or typeof(destinationPolicy) ~= "table"
		or typeof(destinationPolicy.ValidateArrival) ~= "function" then
		return nil, "ReturnDestinationPolicyAdapterConstructionFailed"
	end

	local retryOk, retryAdapter = pcall(function()
		return modules.ReturnArrivalRetryAdapter.new(dependencies.RetryScheduler)
	end)
	if not retryOk or typeof(retryAdapter) ~= "table"
		or typeof(retryAdapter.GetCallback) ~= "function" then
		return nil, "ReturnArrivalRetryAdapterConstructionFailed"
	end

	local serviceOk, service = pcall(function()
		return modules.ReturnArrivalService.new({
			Players = dependencies.Players,
			Repository = dependencies.Repository,
			PlaceId = dependencies.PlaceId,
			ExpectedMatchPlaceId = dependencies.ExpectedMatchPlaceId,
			GameId = dependencies.GameId,
			JobId = dependencies.JobId,
			DestinationPolicy = destinationPolicy,
			ContinuityPolicy = dependencies.ContinuityPolicy,
			ScheduleRetry = retryAdapter:GetCallback(),
		})
	end)
	if not serviceOk or typeof(service) ~= "table"
		or typeof(service.Start) ~= "function" or typeof(service.Destroy) ~= "function" then
		pcall(function() retryAdapter:Destroy() end)
		return nil, "ReturnArrivalServiceConstructionFailed"
	end

	return setmetatable({
		_Service = service,
		_RetryAdapter = retryAdapter,
		_DestinationPolicy = destinationPolicy,
		_Started = false,
		_Destroyed = false,
	}, Factory), nil
end

function Factory:Start()
	if self._Destroyed then return false, "ServiceUnavailable" end
	if self._Started then return false, "AlreadyStarted" end
	local ok, started, reason = pcall(function() return self._Service:Start() end)
	if not ok or started ~= true then
		return false, tostring(reason or started or "ReturnArrivalStartFailed")
	end
	self._Started = true
	return true, nil
end

function Factory:GetService()
	if self._Destroyed then return nil end
	return self._Service
end

function Factory:Destroy()
	if self._Destroyed then return true, nil end
	-- Stop PlayerAdded processing before releasing the retry adapter. The
	-- scheduler itself is injected/borrowed and remains owned by its caller.
	local serviceOk, serviceDestroyed, serviceReason = pcall(function()
		return self._Service:Destroy()
	end)
	if not serviceOk or serviceDestroyed == false then
		return false, tostring(serviceReason or serviceDestroyed or "ReturnArrivalDestroyUnconfirmed")
	end
	local retryOk, retryDestroyed, retryReason = pcall(function()
		return self._RetryAdapter:Destroy()
	end)
	if not retryOk or retryDestroyed == false then
		return false, tostring(retryReason or retryDestroyed or "ReturnArrivalRetryAdapterDestroyUnconfirmed")
	end
	self._Service = nil
	self._RetryAdapter = nil
	self._DestinationPolicy = nil
	self._Started = false
	self._Destroyed = true
	return true, nil
end

return Factory
