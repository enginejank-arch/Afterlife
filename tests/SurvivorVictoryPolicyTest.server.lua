--!strict
-- Candidate AtLeastOneEscaped algorithm tests only; OD-020 does not select this threshold.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Policy = require(Services:WaitForChild("SurvivorVictoryPolicy"))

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
local function fixture(states: {string}?)
	local participants = {
		{ UserId = 1001, Role = "Threat", ParticipationState = "Active" },
	}
	for index, state in ipairs(states or { "Active" }) do
		table.insert(participants, {
			UserId = 2000 + index, Role = "Survivor", ParticipationState = state,
		})
	end
	return {
		MatchId = "match-victory-01", RosterRevision = 4,
		Participants = participants, DeadlineReached = false,
	}
end
local function evaluate(snapshot: any)
	return Policy.Evaluate(snapshot, Policy.Version)
end

run("one individual escape wins without rewriting other states", function()
	local snapshot = fixture({ "Escaped", "Active", "Eliminated" })
	local decision, reason, version = evaluate(snapshot)
	expect(decision, "SurvivorVictory", "decision")
	expect(reason, "AtLeastOneIndividualEscape", "reason")
	expect(version, Policy.Version, "version")
	expect(snapshot.Participants[3].ParticipationState, "Active", "untouched participant")
end)
run("active survivors continue extraction", function()
	local decision, reason = evaluate(fixture({ "Active", "Revived" }))
	expect(decision, "Continue", "decision")
	expect(reason, "SurvivorsRemainEligible", "reason")
end)
run("deadline without escape awards threat victory", function()
	local snapshot = fixture({ "Active", "Eliminated" })
	snapshot.DeadlineReached = true
	expect(evaluate(snapshot), "ThreatVictory", "decision")
end)
run("terminal roster without escape awards threat victory", function()
	expect(evaluate(fixture({ "Eliminated", "DisconnectedTerminal" })), "ThreatVictory", "decision")
end)
run("pending disconnect blocks finalization", function()
	local decision, reason = evaluate(fixture({ "DisconnectedPending", "Eliminated" }))
	expect(decision, "Pending", "decision")
	expect(reason, "PendingDisconnectResolution", "reason")
end)
run("pending threat disconnect blocks outcome finalization", function()
	local snapshot = fixture({ "Active" })
	snapshot.Participants[1].ParticipationState = "DisconnectedPending"
	local decision, reason = evaluate(snapshot)
	expect(decision, "Pending", "decision")
	expect(reason, "ThreatDisconnectResolution", "reason")
end)
run("infrastructure recovery blocks finalization", function()
	local snapshot = fixture({ "Active" })
	snapshot.InfrastructureRecoveryPending = true
	local decision, reason = evaluate(snapshot)
	expect(decision, "Pending", "decision")
	expect(reason, "InfrastructureRecoveryPending", "reason")
end)
run("terminal infrastructure failure is no contest", function()
	local snapshot = fixture({ "Active" })
	snapshot.InfrastructureTerminalFailure = true
	expect(evaluate(snapshot), "AbortedNoContest", "decision")
end)
run("threat forfeit awards survivor victory", function()
	local snapshot = fixture({ "Active" })
	snapshot.ThreatForfeit = true
	local decision, reason = evaluate(snapshot)
	expect(decision, "SurvivorVictory", "decision")
	expect(reason, "ThreatForfeit", "reason")
end)
run("downed survivor remains pending until combat resolves", function()
	local decision, reason = evaluate(fixture({ "Downed" }))
	expect(decision, "Pending", "decision")
	expect(reason, "DownedStateRequiresCombatResolution", "reason")
end)
run("unsupported policy version fails closed", function()
	local decision, reason, version = Policy.Evaluate(fixture({ "Active" }), "RS_UNKNOWN")
	expect(decision, "Pending", "decision")
	expect(reason, "UnsupportedSurvivorVictoryPolicyVersion", "reason")
	expect(version, "RS_UNKNOWN", "version")
end)
run("invalid roster cannot produce a normal result", function()
	local snapshot = fixture({ "Active" })
	snapshot.Participants = {
		{ UserId = 1, Role = "Threat", ParticipationState = "Active" },
	}
	expect(evaluate(snapshot), "AbortedNoContest", "decision")
end)
print(string.format("SurvivorVictoryPolicy self-test: %d/11 passed", passed))
