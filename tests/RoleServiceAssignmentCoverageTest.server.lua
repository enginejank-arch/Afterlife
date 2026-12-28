--!strict
-- RoleService must assign every final roster member after Threat eligibility selection.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local RoleService = require(Services:WaitForChild("RoleService"))

local playersByUserId = {
	[1001] = { UserId = 1001 },
	[1002] = { UserId = 1002 },
	[1003] = { UserId = 1003 },
}
local assignments, reason = RoleService.BuildAssignments(playersByUserId, 1002, "TEMPEST")
assert(assignments ~= nil and reason == nil, "Assignment construction failed")
assert(assignments[1001] ~= nil and assignments[1002] ~= nil and assignments[1003] ~= nil, "Every roster member must receive an assignment")
assert(assignments[1001].Role == "Survivor" and assignments[1003].Role == "Survivor", "Non-selected members must be Survivors")
assert(assignments[1002].Role == "Threat" and assignments[1002].ThreatRole == "TEMPEST", "Selected member must receive Threat role")
local threatCount = 0
for _, assignment in pairs(assignments) do if assignment.Role == "Threat" then threatCount += 1 end end
assert(threatCount == 1, "Exactly one Threat assignment required")

local missingThreat, missingThreatReason = RoleService.BuildAssignments(playersByUserId, 9999, "WARDEN")
assert(missingThreat == nil and missingThreatReason == "InvalidAssignmentContext", "Threat outside final roster must fail")
local invalidMember, invalidMemberReason = RoleService.BuildAssignments({ [1001] = nil }, 1001, "WARDEN")
assert(invalidMember == nil and invalidMemberReason == "InvalidAssignmentContext", "Missing Threat player must fail")

print("RoleServiceAssignmentCoverage self-test: passed")
