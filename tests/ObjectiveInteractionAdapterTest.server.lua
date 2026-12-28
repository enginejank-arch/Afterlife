--!strict
-- Deterministic tests for ObjectiveInteractionAdapter's authored marker contract.
-- These cover descriptor validation; full ProximityPrompt/Workspace behaviour
-- requires Roblox Studio server tests and is not represented by this suite.

local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Adapter = require(Services:WaitForChild("ObjectiveInteractionAdapter"))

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

local function validDescriptor()
	return {
		MarkerId = "HF_FACILITY_ACCESS",
		ObjectiveId = "HF_DISCOVER_ACCESS",
		ProgressAmount = 1,
		MaxDistance = 12,
		CooldownSeconds = 1.5,
		AllowedRoles = { "Survivor" },
		AllowedPhases = { "Active", "Escalation" },
	}
end

run("valid authored marker normalizes allowlists", function()
	local descriptor, reason = Adapter.ValidateMarkerDescriptor(validDescriptor())
	expect(reason, nil, "reason")
	expect(descriptor.MarkerId, "HF_FACILITY_ACCESS", "marker id")
	expect(descriptor.AllowedRoles.Survivor, true, "survivor role")
	expect(descriptor.AllowedPhases.Active, true, "active phase")
	expect(descriptor.AllowedPhases.Preparation, nil, "unlisted phase")
end)

run("empty marker identity is rejected", function()
	local value = validDescriptor()
	value.MarkerId = ""
	local descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "descriptor")
	expect(reason, "InvalidMarkerIdentity", "reason")
end)

run("non-finite progress is rejected", function()
	local value = validDescriptor()
	value.ProgressAmount = math.huge
	local descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "descriptor")
	expect(reason, "InvalidProgressAmount", "reason")
end)

run("zero and negative progress are rejected", function()
	local value = validDescriptor()
	value.ProgressAmount = 0
	local descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "descriptor")
	expect(reason, "InvalidProgressAmount", "reason")
	value.ProgressAmount = -1
	descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "negative descriptor")
	expect(reason, "InvalidProgressAmount", "negative reason")
end)

run("progress above the server cap is rejected", function()
	local value = validDescriptor()
	value.ProgressAmount = 101
	local descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "descriptor")
	expect(reason, "InvalidProgressAmount", "reason")
end)

run("interaction distance must be finite and bounded", function()
	local value = validDescriptor()
	value.MaxDistance = 20.01
	local descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "oversized descriptor")
	expect(reason, "InvalidInteractionDistance", "oversized reason")
	value.MaxDistance = 0
	descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "zero descriptor")
	expect(reason, "InvalidInteractionDistance", "zero reason")
	value.MaxDistance = 0/0
	descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "NaN descriptor")
	expect(reason, "InvalidInteractionDistance", "NaN reason")
end)

run("cooldown must be positive and bounded", function()
	local value = validDescriptor()
	value.CooldownSeconds = 0
	local descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "zero cooldown descriptor")
	expect(reason, "InvalidInteractionCooldown", "zero cooldown reason")
	value.CooldownSeconds = 31
	descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "long cooldown descriptor")
	expect(reason, "InvalidInteractionCooldown", "long cooldown reason")
end)

run("unknown roles are rejected", function()
	local value = validDescriptor()
	value.AllowedRoles = { "Administrator" }
	local descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "descriptor")
	expect(reason, "InvalidAllowedRoles", "reason")
end)

run("duplicate roles are rejected", function()
	local value = validDescriptor()
	value.AllowedRoles = { "Survivor", "Survivor" }
	local descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "descriptor")
	expect(reason, "InvalidAllowedRoles", "reason")
end)

run("unknown phases are rejected", function()
	local value = validDescriptor()
	value.AllowedPhases = { "Lobby" }
	local descriptor, reason = Adapter.ValidateMarkerDescriptor(value)
	expect(descriptor, nil, "descriptor")
	expect(reason, "InvalidAllowedPhases", "reason")
end)

run("empty descriptor is rejected", function()
	local descriptor, reason = Adapter.ValidateMarkerDescriptor(nil)
	expect(descriptor, nil, "descriptor")
	expect(reason, "InvalidMarkerDescriptor", "reason")
end)

print(string.format("ObjectiveInteractionAdapter self-test: %d/11 passed", passed))
