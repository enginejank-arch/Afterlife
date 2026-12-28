--!strict
-- AFTERLIFE | MatchPlaceStartupCoordinator
-- Enforces complete service composition and consumer-before-producer startup.
-- Constructed service instances are owned by MatchPlaceBootstrap; its single
-- cleanup transaction destroys them in reverse dependency order after any failure.

local Coordinator = {}
Coordinator.__index = Coordinator

local function validName(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function validateNameList(values: any, label: string)
	if typeof(values) ~= "table" then return false, label .. "Required" end
	local seen = {}
	for _, name in ipairs(values) do
		if not validName(name) or seen[name] then return false, label .. "Invalid" end
		seen[name] = true
	end
	return true, nil
end

function Coordinator.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.Services) == "table", "ServicesRequired")
	local required = dependencies.RequiredServiceNames
	local order = dependencies.StartOrder
	local requiredOk, requiredReason = validateNameList(required, "RequiredServiceNames")
	assert(requiredOk, requiredReason)
	local orderOk, orderReason = validateNameList(order, "StartOrder")
	assert(orderOk, orderReason)
	local admissionProducerName = dependencies.AdmissionProducerName
	if admissionProducerName ~= nil then
		assert(validName(admissionProducerName), "AdmissionProducerNameInvalid")
		assert(order[#order] == admissionProducerName, "AdmissionProducerMustStartLast")
	end
	return setmetatable({
		_services = dependencies.Services,
		_required = table.clone(required),
		_order = table.clone(order),
		_admissionProducerName = admissionProducerName,
		_startedNames = {},
		_started = false,
		_destroyed = false,
	}, Coordinator)
end

function Coordinator:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._started then return false, "AlreadyStarted" end

	local missing = {}
	for _, name in ipairs(self._required) do
		if self._services[name] == nil then table.insert(missing, name) end
	end
	if #missing > 0 then
		table.sort(missing)
		return false, "RequiredCompositionServicesMissing:" .. table.concat(missing, ",")
	end

	for _, name in ipairs(self._order) do
		local service = self._services[name]
		if service == nil or typeof(service.Start) ~= "function" then
			return false, "StartupServiceUnavailable:" .. name
		end
		local ok, started, reason = pcall(function() return service:Start() end)
		if not ok then return false, "StartupServiceError:" .. name .. ":" .. tostring(started) end
		if started ~= true then
			return false, "StartupServiceRejected:" .. name .. ":" .. tostring(reason or started)
		end
		table.insert(self._startedNames, name)
	end

	self._started = true
	return true, nil
end

function Coordinator:GetStartedServiceNames(): {string}
	return table.clone(self._startedNames)
end

function Coordinator:Destroy()
	if self._destroyed then return true, nil end
	self._destroyed = true
	local failures = {}
	for index = #self._startedNames, 1, -1 do
		local name = self._startedNames[index]
		local service = self._services[name]
		if service ~= nil and typeof(service.Destroy) == "function" then
			local ok, result, reason = pcall(function() return service:Destroy() end)
			if not ok or result == false then
				table.insert(failures, name .. ":" .. tostring(reason or result))
			end
		end
	end
	table.clear(self._startedNames)
	return #failures == 0, if #failures == 0 then nil else table.concat(failures, ";")
end

return Coordinator
