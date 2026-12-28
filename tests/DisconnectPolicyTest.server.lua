--!strict
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Policy = require(Services:WaitForChild("DisconnectPolicy"))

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
local function fixture(role: string, phase: string?)
	return {
		MatchId = "match-disconnect-01",
		RosterRevision = 4,
		MapVersion = "HOLLOW-FOREST-V1",
		Phase = phase or "Active",
		Participants = {
			[1001] = {
				UserId = 1001, Role = role, ParticipationState = "Active",
				StateBeforeDisconnect = "Active", DisconnectId = "disc-1",
				DisconnectGraceDeadline = 130,
			},
		},
	}
end
local function event(eventType: string)
	return {
		Type = eventType, MatchId = "match-disconnect-01", RosterRevision = 4,
		UserId = 1001, DisconnectId = "disc-1", OccurredAt = 100,
		GraceDeadline = 130, MapVersion = "HOLLOW-FOREST-V1",
	}
end

run("survivor disconnect remains pending", function()
	local a, s, m, d, r = Policy.Evaluate(fixture("Survivor"), event("Disconnect"), Policy.Version)
	expect(a, "MarkDisconnectedPending", "action")
	expect(s, "DisconnectedPending", "state")
	expect(m, "Unchanged", "match")
	expect(d, 130, "deadline")
	expect(r, nil, "reason")
end)
run("threat disconnect pauses the whole match", function()
	local a, s, m = Policy.Evaluate(fixture("Threat"), event("Disconnect"), Policy.Version)
	expect(a, "PauseMatch", "action")
	expect(s, "DisconnectedPending", "state")
	expect(m, "Paused", "match")
end)
run("verified threat rejoin restores state and resumes", function()
	local snapshot = fixture("Threat")
	snapshot.Participants[1001].ParticipationState = "DisconnectedPending"
	local input = event("VerifiedRejoin")
	input.AdmissionVerified = true
	input.ProfileLeaseVerified = true
	local a, s, m = Policy.Evaluate(snapshot, input, Policy.Version)
	expect(a, "RejoinAccepted", "action")
	expect(s, "Active", "restore")
	expect(m, "Resume", "match")
end)
run("survivor grace expiry is participant-terminal only", function()
	local snapshot = fixture("Survivor")
	snapshot.Participants[1001].ParticipationState = "DisconnectedPending"
	local input = event("GraceExpired")
	input.Now = 130
	local a, s, m = Policy.Evaluate(snapshot, input, Policy.Version)
	expect(a, "MarkDisconnectedTerminal", "action")
	expect(s, "DisconnectedTerminal", "state")
	expect(m, "Unchanged", "match")
end)
run("threat grace expiry produces forfeit", function()
	local snapshot = fixture("Threat")
	snapshot.Participants[1001].ParticipationState = "DisconnectedPending"
	local input = event("GraceExpired")
	input.Now = 130
	local a, s, m = Policy.Evaluate(snapshot, input, Policy.Version)
	expect(a, "ThreatForfeit", "action")
	expect(s, "DisconnectedTerminal", "state")
	expect(m, "SurvivorVictory", "match")
end)
run("stale deadline cannot terminate a newer disconnect", function()
	local snapshot = fixture("Threat")
	snapshot.Participants[1001].ParticipationState = "DisconnectedPending"
	snapshot.Participants[1001].DisconnectId = "newer-disc"
	snapshot.Participants[1001].DisconnectGraceDeadline = 160
	local input = event("GraceExpired")
	input.Now = 200
	local a, _, _, _, reason = Policy.Evaluate(snapshot, input, Policy.Version)
	expect(a, "RejectStaleEvent", "action")
	expect(reason, "StaleOrEarlyGraceExpiry", "reason")
end)
run("infrastructure failure enters recovery without a participant ID", function()
	local input = {
		Type = "InfrastructureFailure",
		MatchId = "match-disconnect-01",
		RosterRevision = 4,
	}
	local a, state, m, _, reason = Policy.Evaluate(fixture("Threat"), input, Policy.Version)
	expect(a, "RecoveryPending", "action")
	expect(state, nil, "participant")
	expect(m, "RecoveryPending", "match")
	expect(reason, "InfrastructureFailure", "reason")
end)
run("pre-start disconnect aborts without normal result", function()
	local a, _, m = Policy.Evaluate(fixture("Threat", "Preparation"), event("Disconnect"), Policy.Version)
	expect(a, "AbortPreStart", "action")
	expect(m, "AbortedNoContest", "match")
end)
run("unverified reconnect is rejected", function()
	local snapshot = fixture("Survivor")
	snapshot.Participants[1001].ParticipationState = "DisconnectedPending"
	local a, _, _, _, reason = Policy.Evaluate(snapshot, event("VerifiedRejoin"), Policy.Version)
	expect(a, "RejectStaleEvent", "action")
	expect(reason, "ReconnectAdmissionOrIdentityUnverified", "reason")
end)
run("unsupported production policy version remains pending", function()
	local a, state, matchState, _, reason = Policy.Evaluate(
		fixture("Threat"), event("Disconnect"), "RS_DISCONNECT_OWNER_APPROVED_V1"
	)
	expect(a, "RecoveryPending", "action")
	expect(state, nil, "participant")
	expect(matchState, "RecoveryPending", "match")
	expect(reason, "UnsupportedDisconnectPolicyVersion", "reason")
end)
print(string.format("DisconnectPolicy self-test: %d/10 passed", passed))
