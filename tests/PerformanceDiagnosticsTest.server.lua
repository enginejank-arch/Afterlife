--!strict
-- Verifies bounded timing samples, counters and multi-return/error preservation.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("Afterlife"):WaitForChild("Services")
local Diagnostics = require(Services:WaitForChild("PerformanceDiagnostics"))

local previousEnabled = Diagnostics.Enabled
Diagnostics.Reset()
Diagnostics.Enabled = false

local passthrough = Diagnostics.Measure("Tests.DisabledPassthrough", function()
	return "unmeasured"
end)
assert(passthrough == "unmeasured", "Disabled Measure must preserve callback results")
assert(next(Diagnostics.GetSnapshot().Metrics) == nil, "Disabled Measure must not record samples")

Diagnostics.Enabled = true
local first, second = Diagnostics.Measure("Tests.MultiReturn", function()
	return "preserved", 42
end)
assert(first == "preserved" and second == 42, "Measure must preserve multiple return values")

local errorCaught = pcall(function()
	Diagnostics.Measure("Tests.ExpectedError", function()
		error("InjectedDiagnosticError")
	end)
end)
assert(not errorCaught, "Measure must rethrow operation errors")

Diagnostics.Increment("Tests.Counter", 3)
local snapshot = Diagnostics.GetSnapshot()
local measured = snapshot.Metrics["Tests.MultiReturn"]
local failed = snapshot.Metrics["Tests.ExpectedError"]
assert(measured ~= nil and measured.Count == 1 and measured.SampleCount == 1, "Successful duration must be recorded")
assert(measured.P95Ms >= 0 and measured.MaxMs >= measured.LastMs, "Duration percentiles must be valid")
assert(failed ~= nil and failed.Count == 1, "Failed duration must also be recorded")
assert(snapshot.Counters["Tests.Counter"] == 3, "Counters must aggregate values")

for _ = 1, 125 do
	Diagnostics.Measure("Tests.BoundedRing", function() end)
end
local ringMetric = Diagnostics.GetSnapshot().Metrics["Tests.BoundedRing"]
assert(ringMetric ~= nil and ringMetric.Count == 125, "Ring metric must track total operation count")
assert(ringMetric.SampleCount == 120, "Timing samples must stay within the bounded ring capacity")

Diagnostics.Reset()
Diagnostics.Enabled = previousEnabled
print("PerformanceDiagnosticsTest: result preservation, error visibility, bounded sample stats and counters passed")
