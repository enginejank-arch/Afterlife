--!strict
-- RUINED SEASON | Process-wide bounded shutdown drain owner.
-- Exactly one instance owns BindToClose. Unresolved work is always reported as pending/failed.

local Coordinator = {}
Coordinator.__index = Coordinator

type DrainCallback = (getRemainingSeconds: () -> number) -> (boolean, string?)
type DrainHook = {
	Name: string,
	Priority: number,
	Callback: DrainCallback,
}

local singleton: any = nil

local function copyArray<T>(source: {T}): {T}
	local result = {}
	for index, value in ipairs(source) do result[index] = value end
	return result
end

function Coordinator.new(dependencies: any)
	if singleton ~= nil then return singleton, "AlreadyCreated" end
	assert(typeof(dependencies) == "table", "ShutdownCoordinatorDependenciesRequired")
	assert(typeof(dependencies.BindToClose) == "function", "BindToCloseOwnerRequired")
	assert(typeof(dependencies.DrainBudgetSeconds) == "number"
		and dependencies.DrainBudgetSeconds > 0, "PositiveShutdownDrainBudgetRequired")

	local taskApi = dependencies.Task or task
	assert(typeof(taskApi.spawn) == "function" and typeof(taskApi.wait) == "function", "TaskSchedulerRequired")
	local clock = dependencies.Clock or os.clock
	assert(typeof(clock) == "function", "MonotonicClockRequired")

	local self = setmetatable({
		_bindToClose = dependencies.BindToClose,
		_budgetSeconds = dependencies.DrainBudgetSeconds,
		_task = taskApi,
		_clock = clock,
		_warn = dependencies.Warn or warn,
		_hooks = {} :: {DrainHook},
		_hookNames = {} :: {[string]: boolean},
		_bindRegistered = false,
		_state = "Open",
		_deadline = nil,
		_completed = {},
		_pending = {},
		_failed = {},
		_failureReasons = {},
	}, Coordinator)
	singleton = self
	return self, nil
end

function Coordinator:RegisterDrain(name: string, priority: number, callback: DrainCallback)
	if self._state ~= "Open" or self._bindRegistered then return false, "ShutdownAlreadyStarted" end
	if typeof(name) ~= "string" or name == "" then return false, "InvalidDrainName" end
	if typeof(priority) ~= "number" then return false, "InvalidDrainPriority" end
	if typeof(callback) ~= "function" then return false, "InvalidDrainCallback" end
	if self._hookNames[name] then return false, "DuplicateDrainName" end
	self._hookNames[name] = true
	table.insert(self._hooks, { Name = name, Priority = priority, Callback = callback })
	return true, nil
end

function Coordinator:Start()
	if self._bindRegistered then return true, "AlreadyRegistered" end
	if self._state ~= "Open" then return false, "ShutdownAlreadyStarted" end
	local ok = pcall(function()
		self._bindToClose(function()
			self:Drain()
		end)
	end)
	if not ok then return false, "BindToCloseRegistrationFailed" end
	self._bindRegistered = true
	return true, nil
end

function Coordinator:GetStatus()
	return {
		State = self._state,
		Deadline = self._deadline,
		DrainBudgetSeconds = self._budgetSeconds,
		Completed = copyArray(self._completed),
		Pending = copyArray(self._pending),
		Failed = copyArray(self._failed),
		FailureReasons = table.clone(self._failureReasons),
	}
end

function Coordinator:Drain()
	if not self._bindRegistered then return false, "NotStarted" end
	if self._state == "Complete" then return true, self:GetStatus() end
	if self._state == "Draining" or self._state == "Incomplete" then
		return false, self:GetStatus()
	end

	self._state = "Draining"
	self._deadline = self._clock() + self._budgetSeconds
	table.sort(self._hooks, function(left: DrainHook, right: DrainHook)
		if left.Priority == right.Priority then return left.Name < right.Name end
		return left.Priority < right.Priority
	end)

	for _, hook in ipairs(self._hooks) do
		local remaining = self._deadline - self._clock()
		if remaining <= 0 then
			table.insert(self._pending, hook.Name)
			continue
		end

		local finished = false
		local getRemainingSeconds = function(): number
			return math.max(0, self._deadline - self._clock())
		end
		local callbackSucceeded = false
		local callbackFailed = false
		local callbackReason: string? = nil
		local spawnOk = pcall(function()
			self._task.spawn(function()
				local ok, result, reason = pcall(hook.Callback, getRemainingSeconds)
				if not ok then
					callbackFailed = true
					callbackReason = tostring(result)
				elseif result == true then
					callbackSucceeded = true
				else
					callbackReason = if typeof(reason) == "string" then reason else "DrainNotConfirmed"
				end
				finished = true
			end)
		end)
		if not spawnOk then
			table.insert(self._failed, hook.Name)
			self._failureReasons[hook.Name] = "DrainTaskSpawnFailed"
			continue
		end

		while not finished do
			local timeLeft = self._deadline - self._clock()
			if timeLeft <= 0 then break end
			self._task.wait(math.min(0.05, timeLeft))
		end

		if not finished or self._clock() > self._deadline then
			table.insert(self._pending, hook.Name)
		elseif callbackFailed then
			table.insert(self._failed, hook.Name)
			self._failureReasons[hook.Name] = callbackReason or "DrainCallbackFailed"
		elseif callbackSucceeded then
			table.insert(self._completed, hook.Name)
		else
			table.insert(self._pending, hook.Name)
			self._failureReasons[hook.Name] = callbackReason or "DrainNotConfirmed"
		end
	end

	self._state = if #self._pending == 0 and #self._failed == 0 then "Complete" else "Incomplete"
	local status = self:GetStatus()
	if self._state ~= "Complete" then
		local details = "pending=" .. table.concat(self._pending, ",") .. ";failed=" .. table.concat(self._failed, ",")
		self._warn("[ShutdownCoordinator] Drain incomplete: " .. details)
	end
	return self._state == "Complete", status
end

function Coordinator.GetProcessInstance()
	return singleton
end

return table.freeze(Coordinator)
