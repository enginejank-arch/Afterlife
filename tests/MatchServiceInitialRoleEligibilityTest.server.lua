--!strict
-- OD-070 initial role eligibility normalization contract tests.
local services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MatchService = require(services:WaitForChild("MatchService"))

local function expect(actual: any, expected: any, message: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", message, tostring(expected), tostring(actual)))
	end
end

expect(MatchService.ResolveInitialRoleEligibility("Party", "SurvivorOnly"),
	"ControllerOrSurvivor", "legacy party metadata remains compatible but cannot exclude an initial Threat candidate")
expect(MatchService.ResolveInitialRoleEligibility("Party", "ControllerOrSurvivor"),
	"ControllerOrSurvivor", "new party metadata permits initial Threat selection")
expect(MatchService.ResolveInitialRoleEligibility("Solo", "ControllerOrSurvivor"),
	"ControllerOrSurvivor", "solo candidate remains eligible")
expect(MatchService.ResolveInitialRoleEligibility("Solo", "SurvivorOnly"), nil,
	"solo cannot silently lose its explicit role-eligibility contract")
expect(MatchService.ResolveInitialRoleEligibility("Unknown", "ControllerOrSurvivor"), nil,
	"unknown group kind is rejected")
expect(MatchService.ResolveInitialRoleEligibility("Party", "ThreatPreference"), nil,
	"client role preference is never treated as eligibility")

-- This resolver is used only while constructing the initial final roster.
-- Active public backfill remains a separate, explicit Survivor-only gate.
print("MatchServiceInitialRoleEligibilityTest: passed")
