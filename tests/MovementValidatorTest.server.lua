--!strict
-- Deterministic pure-policy tests. This file is authored for Studio execution;
-- it is not automatically run until the repository's test-place/runner is wired.
local ServerScriptService = game:GetService("ServerScriptService")
local services = ServerScriptService:FindFirstChild("AfterlifeServices")
if services == nil then
	local afterlife = ServerScriptService:WaitForChild("Afterlife")
	services = afterlife:WaitForChild("Services")
end
local MovementValidator = require(services:WaitForChild("MovementValidator"))

local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end
local function policy(maxSpeed: number, burst: number, refill: number)
	return {
		MaxHorizontalSpeed = maxSpeed,
		BurstAllowanceStuds = burst,
		BurstRefillStudsPerSecond = refill,
	}
end

run("vertical movement is excluded from the horizontal budget", function()
	local result, reason = MovementValidator.EvaluateSample(
		Vector3.zero, Vector3.new(5, 40, 0), 1, 0, policy(5, 0, 0)
	)
	expect(reason, nil, "reason")
	expect(result.Accepted, true, "accepted")
	expect(result.HorizontalDistance, 5, "horizontal distance")
	expect(result.VerticalDelta, 40, "vertical delta")
end)

run("configured burst allowance absorbs a short horizontal burst", function()
	local result = MovementValidator.EvaluateSample(
		Vector3.zero, Vector3.new(7, 0, 0), 1, 3, policy(4, 3, 0)
	)
	expect(result.Accepted, true, "accepted")
	expect(result.RemainingBurstAllowance, 0, "remaining allowance")
end)

run("movement within the normal speed budget does not consume burst reserve", function()
	local result = MovementValidator.EvaluateSample(
		Vector3.zero, Vector3.new(4, 0, 0), 1, 3, policy(4, 3, 0)
	)
	expect(result.Accepted, true, "accepted")
	expect(result.RemainingBurstAllowance, 3, "remaining allowance")
end)

run("sustained movement beyond speed plus burst budget is rejected", function()
	local result = MovementValidator.EvaluateSample(
		Vector3.zero, Vector3.new(8, 0, 0), 1, 3, policy(4, 3, 0)
	)
	expect(result.Accepted, false, "accepted")
	expect(result.Reason, "HorizontalMovementBudgetExceeded", "reason")
end)

run("burst allowance replenishes at the configured rate", function()
	local result = MovementValidator.EvaluateSample(
		Vector3.zero, Vector3.new(6, 0, 0), 1, 0, policy(4, 3, 2)
	)
	expect(result.Accepted, true, "accepted")
	expect(result.RemainingBurstAllowance, 0, "remaining allowance")
end)

run("invalid positions fail closed", function()
	local result, reason = MovementValidator.EvaluateSample(
		Vector3.zero, Vector3.new(0 / 0, 0, 0), 1, 0, policy(4, 1, 1)
	)
	expect(result, nil, "result")
	expect(reason, "InvalidPosition", "reason")
end)

run("invalid or missing movement policy fails closed", function()
	local result, reason = MovementValidator.EvaluateSample(
		Vector3.zero, Vector3.new(1, 0, 0), 1, 0, nil
	)
	expect(result, nil, "result")
	expect(reason, "MovementPolicyUnavailable", "reason")
end)

run("non-positive sample intervals are rejected", function()
	local result, reason = MovementValidator.EvaluateSample(
		Vector3.zero, Vector3.new(1, 0, 0), 0, 0, policy(4, 1, 1)
	)
	expect(result, nil, "result")
	expect(reason, "InvalidElapsedTime", "reason")
end)

print(string.format("MovementValidator policy self-test: %d/8 passed", passed))
