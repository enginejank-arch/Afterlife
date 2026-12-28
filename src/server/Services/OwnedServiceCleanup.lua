--!strict
-- AFTERLIFE | OwnedServiceCleanup
-- Retains a dependency graph across partial teardown failures. A failed owner
-- blocks destruction of every dependency that follows it in DestroyOrder.

local Cleanup = {}
Cleanup.__index = Cleanup

local function validName(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

function Cleanup.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.Steps) == "table", "CleanupStepsRequired")
	assert(typeof(dependencies.OnComplete) == "function", "CleanupCompletionCallbackRequired")
	local seen = {}
	local steps = {}
	for index, step in ipairs(dependencies.Steps) do
		assert(typeof(step) == "table" and validName(step.Name), "CleanupStepNameRequired")
		assert(not seen[step.Name], "DuplicateCleanupStep:" .. step.Name)
		assert(typeof(step.GetService) == "function", "CleanupServiceGetterRequired:" .. step.Name)
		assert(typeof(step.ClearService) == "function", "CleanupServiceClearerRequired:" .. step.Name)
		assert(step.Destroy == nil or typeof(step.Destroy) == "function", "CleanupDestroyOverrideInvalid:" .. step.Name)
		seen[step.Name] = true
		steps[index] = {
			Name = step.Name,
			GetService = step.GetService,
			ClearService = step.ClearService,
			Destroy = step.Destroy,
		}
	end
	assert(#steps > 0, "CleanupStepsEmpty")
	return setmetatable({
		_steps = steps,
		_nextIndex = 1,
		_onComplete = dependencies.OnComplete,
		_complete = false,
		_completedNames = {},
		_failureCount = 0,
	}, Cleanup)
end

function Cleanup:Destroy(getRemainingSeconds: (() -> number)?): (boolean, string?)
	if self._complete then return true, nil end
	for index = self._nextIndex, #self._steps do
		local step = self._steps[index]
		local getOk, service = pcall(step.GetService)
		if not getOk then
			self._failureCount += 1
			return false, step.Name .. ":ServiceLookupFailed"
		end
		if service ~= nil then
			local ok, result, reason = pcall(function()
				if step.Destroy ~= nil then return step.Destroy(service, getRemainingSeconds) end
				return service:Destroy()
			end)
			if not ok or result == false then
				self._failureCount += 1
				return false, step.Name .. ":" .. tostring(if ok then reason or result or "DestroyUnconfirmed" else result)
			end
			local clearOk, clearReason = pcall(step.ClearService)
			if not clearOk then
				self._failureCount += 1
				return false, step.Name .. ":ReferenceClearFailed:" .. tostring(clearReason)
			end
		end
		table.insert(self._completedNames, step.Name)
		self._nextIndex = index + 1
	end

	local completeOk, completeResult, completeReason = pcall(self._onComplete)
	if not completeOk or completeResult == false then
		self._failureCount += 1
		return false, "CleanupCompletion:" .. tostring(if completeOk then completeReason or completeResult else completeResult)
	end
	self._complete = true
	return true, nil
end

function Cleanup:GetStatus()
	return {
		Complete = self._complete,
		NextIndex = self._nextIndex,
		CompletedNames = table.clone(self._completedNames),
		FailureCount = self._failureCount,
	}
end

return table.freeze(Cleanup)
