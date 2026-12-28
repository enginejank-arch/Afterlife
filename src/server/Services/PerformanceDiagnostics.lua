--!strict
-- AFTERLIFE | PerformanceDiagnostics
-- Opt-in, bounded runtime timings and MicroProfiler labels for server hot paths.
-- Enable from the server command bar:
-- require(ServerScriptService.Afterlife.Services.PerformanceDiagnostics).Enabled = true

local PerformanceDiagnostics = {
	Enabled = false,
}

local SAMPLE_CAPACITY = 120
local metrics = {}
local counters = {}

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function getMetric(label: string)
	local metric = metrics[label]
	if metric == nil then
		metric = {
			Count = 0,
			TotalSeconds = 0,
			MaxSeconds = 0,
			LastSeconds = 0,
			Samples = table.create(SAMPLE_CAPACITY),
			SampleCount = 0,
			NextSample = 1,
		}
		metrics[label] = metric
	end
	return metric
end

local function recordDuration(label: string, elapsedSeconds: number)
	local metric = getMetric(label)
	metric.Count += 1
	metric.TotalSeconds += elapsedSeconds
	metric.MaxSeconds = math.max(metric.MaxSeconds, elapsedSeconds)
	metric.LastSeconds = elapsedSeconds
	metric.Samples[metric.NextSample] = elapsedSeconds
	metric.SampleCount = math.min(SAMPLE_CAPACITY, metric.SampleCount + 1)
	metric.NextSample = (metric.NextSample % SAMPLE_CAPACITY) + 1
end

function PerformanceDiagnostics.Measure(label: string, operation: () -> ...any): ...any
	if not PerformanceDiagnostics.Enabled then
		return operation()
	end
	assert(typeof(label) == "string" and #label > 0 and #label <= 80, "InvalidMetricLabel")
	assert(typeof(operation) == "function", "InvalidMetricOperation")

	local profileOpen = false
	if typeof(debug) == "table" and typeof(debug.profilebegin) == "function" then
		debug.profilebegin("AFTERLIFE/" .. label)
		profileOpen = true
	end

	local startedAt = os.clock()
	local result = table.pack(pcall(operation))
	local elapsedSeconds = math.max(0, os.clock() - startedAt)

	if profileOpen then
		debug.profileend()
	end
	recordDuration(label, elapsedSeconds)

	if not result[1] then
		error(result[2], 2)
	end
	return table.unpack(result, 2, result.n)
end

function PerformanceDiagnostics.Increment(counterName: string, amount: number?)
	if not PerformanceDiagnostics.Enabled then return end
	assert(typeof(counterName) == "string" and #counterName > 0 and #counterName <= 80, "InvalidCounterName")
	local increment = if amount == nil then 1 else amount
	assert(isFiniteNumber(increment), "InvalidCounterAmount")
	counters[counterName] = (counters[counterName] or 0) + increment
end

function PerformanceDiagnostics.GetSnapshot()
	local metricSnapshots = {}
	for label, metric in pairs(metrics) do
		local samples = table.create(metric.SampleCount)
		for _, sample in pairs(metric.Samples) do
			table.insert(samples, sample)
		end
		table.sort(samples)
		local sampleCount = #samples
		local p50 = if sampleCount > 0 then samples[math.max(1, math.ceil(sampleCount * 0.50))] else 0
		local p95 = if sampleCount > 0 then samples[math.max(1, math.ceil(sampleCount * 0.95))] else 0
		metricSnapshots[label] = {
			Count = metric.Count,
			SampleCount = sampleCount,
			AverageMs = if metric.Count > 0 then (metric.TotalSeconds / metric.Count) * 1000 else 0,
			P50Ms = p50 * 1000,
			P95Ms = p95 * 1000,
			MaxMs = metric.MaxSeconds * 1000,
			LastMs = metric.LastSeconds * 1000,
		}
	end
	return {
		Enabled = PerformanceDiagnostics.Enabled,
		CapturedAtUnix = os.time(),
		Metrics = metricSnapshots,
		Counters = table.clone(counters),
	}
end

function PerformanceDiagnostics.GetDataStoreBudgetSnapshot(dataStoreService: any)
	assert(dataStoreService ~= nil, "DataStoreServiceRequired")
	local result = {
		CapturedAtUnix = os.time(),
		Budgets = {},
	}
	local requestTypes = {
		"StandardRead",
		"StandardWrite",
		"StandardList",
		"StandardRemove",
		"OrderedRead",
		"OrderedWrite",
		"OrderedList",
		"OrderedRemove",
	}
	for _, name in ipairs(requestTypes) do
		local requestType = Enum.DataStoreRequestType[name]
		if requestType ~= nil then
			local ok, budget = pcall(function()
				return dataStoreService:GetRequestBudgetForRequestType(requestType)
			end)
			if ok and isFiniteNumber(budget) then
				result.Budgets[name] = budget
			else
				result.Budgets[name] = nil
			end
		end
	end
	return result
end

function PerformanceDiagnostics.Reset()
	table.clear(metrics)
	table.clear(counters)
end

return PerformanceDiagnostics
