--!strict
-- Deterministic service-double tests. These do not simulate live Roblox multiplayer.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local MatchResultsService = require(Services:WaitForChild("MatchResultsService"))
local RewardService = require(Services:WaitForChild("RewardService"))
local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual))) end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end
local function resultFixture()
	local aggregate = nil
	local intent = nil
	local repository = {}
	function repository:StoreFinalizationIntent(candidate, operationId)
		if aggregate ~= nil then
			if aggregate.Result.ResultFingerprint == candidate.ResultFingerprint then
				return "AlreadyFinalized", aggregate, nil
			end
			return "Conflict", nil, "ImmutableResultConflict"
		end
		if intent ~= nil then
			if intent.OperationId == operationId
				and intent.Candidate.ResultFingerprint == candidate.ResultFingerprint then
				return "AlreadyStored", intent, nil
			end
			return "Conflict", nil, "FinalizationIntentIdentityConflict"
		end
		intent = { Candidate = candidate, OperationId = operationId, StoredAt = 100 }
		return "IntentStored", intent, nil
	end
	function repository:GetFinalizationIntent(_)
		if aggregate ~= nil then return "AlreadyFinalized", aggregate, nil end
		if intent ~= nil then return "Found", intent, nil end
		return "NotFound", nil, nil
	end
	function repository:FinalizeResult(candidate, plan, operationId, expectedRevision)
		if aggregate ~= nil then
			if aggregate.Result.ResultFingerprint == candidate.ResultFingerprint
				and aggregate.RewardPlan.Fingerprint == plan.Fingerprint then
				return "AlreadyFinalized", aggregate, nil
			end
			return "Conflict", nil, "ImmutableResultConflict"
		end
		if expectedRevision ~= 0 then return "Conflict", nil, "RevisionMismatch" end
		if intent == nil or intent.OperationId ~= operationId
			or intent.Candidate.ResultFingerprint ~= candidate.ResultFingerprint then
			return "Conflict", nil, "FinalizationIntentIdentityConflict"
		end
		aggregate = {
			MatchId = candidate.MatchId,
			Result = candidate,
			RewardPlan = plan,
			RecordRevision = 1,
			GrantDeliveryLedger = {},
			ReturnLedger = {},
		}
		for _, grant in ipairs(plan.Grants) do
			aggregate.GrantDeliveryLedger[grant.GrantId] = {
				GrantId = grant.GrantId,
				UserId = grant.UserId,
				PayloadFingerprint = grant.PayloadFingerprint,
				State = "Pending",
				AttemptCount = 0,
			}
		end
		intent = nil
		return "Finalized", aggregate, nil
	end
	function repository:GetResult(_)
		if aggregate ~= nil then return "Found", aggregate, nil end
		if intent ~= nil then return "Pending", nil, "FinalizationIntentPending" end
		return "NotFound", nil, nil
	end
	local builderCalls, planCalls = 0, 0
	local service = MatchResultsService.new({
		Repository = repository,
		BuildCandidate = function(record, outcome, snapshot)
			builderCalls += 1
			return { MatchId = record.MatchId, ResultId = "R1", ResultFingerprint = outcome .. snapshot.Marker,
				ResultDefinitionVersion = "injected", ResultRevision = 1, RosterRevision = 1,
				MapId = "HollowForest", MapVersion = "TEST_MAP_V1",
				ThreatArchetypeId = "WARDEN", ControllerMode = "EmbodiedHunter",
				ReachedActive = true, Outcome = outcome,
				Participants = { { UserId = 10, Role = "Survivor" }, { UserId = 20, Role = "Threat" } } }
		end,
		ValidateCandidate = function(candidate) return candidate.MatchId == "M1", nil end,
		RewardPolicy = { BuildRewardPlan = function(_self, candidate)
			planCalls += 1
			return {
				RewardPlanId = "P1",
				RewardDefinitionVersion = "injected",
				MatchId = candidate.MatchId,
				ResultId = candidate.ResultId,
				ResultRevision = candidate.ResultRevision,
				ResultFingerprint = candidate.ResultFingerprint,
				Fingerprint = "FP1",
				Grants = { {
					GrantId = "G1",
					UserId = 10,
					RewardDefinitionVersion = "injected",
					ResultId = candidate.ResultId,
					ResultRevision = candidate.ResultRevision,
					PayloadFingerprint = "GF1",
					Payload = {
						MatchId = candidate.MatchId,
						ResultId = candidate.ResultId,
						ResultRevision = candidate.ResultRevision,
						ResultFingerprint = candidate.ResultFingerprint,
						UserId = 10,
						Role = "Survivor",
						Currency = 5,
					},
				} },
			}
		end },
		OperationIdFactory = function() return "M1:R1:finalize" end,
	})
	return service, repository, function() return builderCalls, planCalls, aggregate end
end
run("result and complete reward plan commit together", function()
	local service, _, counts = resultFixture()
	local status, aggregate, reason = service:FinalizeMatch({ MatchId = "M1" }, "SurvivorVictory", { Marker = "A" })
	expect(status, "Finalized", "status (reason=" .. tostring(reason) .. ")"); expect(aggregate.Result.ResultId, "R1", "result id")
	expect(aggregate.RewardPlan.Grants[1].GrantId, "G1", "grant id")
	local builderCalls, planCalls = counts(); expect(builderCalls, 1, "builder calls"); expect(planCalls, 1, "plan calls")
	service:Destroy()
end)
run("uncertain finalization verifies an identical durable aggregate", function()
	local service, repository = resultFixture()
	local original = repository.FinalizeResult
	function repository:FinalizeResult(...)
		original(self, ...)
		return "Pending", nil, "WriteOutcomeUnknown"
	end
	local status, aggregate = service:FinalizeMatch({ MatchId = "M1" }, "SurvivorVictory", { Marker = "A" })
	expect(status, "AlreadyFinalized", "verified status"); expect(aggregate.Result.ResultId, "R1", "stored result")
	service:Destroy()
end)
run("conflicting result identity is never overwritten", function()
	local service, repository = resultFixture()
	service:FinalizeMatch({ MatchId = "M1" }, "SurvivorVictory", { Marker = "A" })
	local second = MatchResultsService.new({
		Repository = repository,
		BuildCandidate = function(record, outcome, snapshot)
			return { MatchId = record.MatchId, ResultId = "R2", ResultFingerprint = outcome .. snapshot.Marker,
				ResultDefinitionVersion = "injected", ResultRevision = 1, RosterRevision = 1,
				Participants = { { UserId = 10, Role = "Survivor" } } }
		end,
		ValidateCandidate = function() return true end,
		RewardPolicy = { BuildRewardPlan = function(_self, candidate)
			return {
				RewardPlanId = "P2",
				RewardDefinitionVersion = "injected",
				MatchId = candidate.MatchId,
				ResultId = candidate.ResultId,
				ResultRevision = candidate.ResultRevision,
				ResultFingerprint = candidate.ResultFingerprint,
				Fingerprint = "FP2",
				Grants = {},
			}
		end },
		OperationIdFactory = function() return "M1:R2:finalize" end,
	})
	local status, _, reason = second:FinalizeMatch({ MatchId = "M1" }, "ThreatVictory", { Marker = "B" })
	expect(status, "Conflict", "status"); expect(reason, "ImmutableResultConflict", "reason")
	service:Destroy(); second:Destroy()
end)
local function rewardFixture()
	local result = {
		MatchId = "M1",
		ResultId = "R1",
		ResultRevision = 1,
		ResultFingerprint = "RESULT_FP_1",
		Participants = {
			{ UserId = 10, Role = "Survivor" },
			{ UserId = 20, Role = "Threat" },
		},
	}
	local grant = {
		GrantId = "M1:10:TEST_REWARD_V1",
		UserId = 10,
		RewardDefinitionVersion = "TEST_REWARD_V1",
		ResultId = result.ResultId,
		ResultRevision = result.ResultRevision,
		PayloadFingerprint = "FP1",
		Payload = {
			MatchId = result.MatchId,
			ResultId = result.ResultId,
			ResultRevision = result.ResultRevision,
			ResultFingerprint = result.ResultFingerprint,
			UserId = 10,
			Role = "Survivor",
			Currency = 5,
		},
	}
	local aggregate = {
		MatchId = "M1",
		RecordRevision = 1,
		Result = result,
		RewardPlan = {
			RewardPlanId = "M1:reward-plan:TEST_REWARD_V1",
			RewardDefinitionVersion = "TEST_REWARD_V1",
			MatchId = result.MatchId,
			ResultId = result.ResultId,
			ResultRevision = result.ResultRevision,
			ResultFingerprint = result.ResultFingerprint,
			Fingerprint = "PLAN_FP_1",
			Grants = { grant },
		},
		ReturnLedger = {},
		GrantDeliveryLedger = {
			[grant.GrantId] = {
				GrantId = grant.GrantId,
				UserId = grant.UserId,
				PayloadFingerprint = grant.PayloadFingerprint,
				State = "Pending",
				AttemptCount = 0,
			},
		},
	}
	local players = {}
	local player = { UserId = 10, Parent = players }
	function players:GetPlayerByUserId(userId: number)
		return if userId == 10 then player else nil
	end
	local repository = { Aggregate = aggregate }
	function repository:GetResult(_)
		return "Found", self.Aggregate, nil
	end
	function repository:ClaimGrant(_, grantId, claimIdentity, expectedRevision)
		local current = self.Aggregate
		if current.RecordRevision ~= expectedRevision then return "Conflict", current, "RevisionMismatch" end
		local entry = current.GrantDeliveryLedger[grantId]
		if entry.State == "Applied" then return "Applied", current, nil end
		if entry.State == "Claimed" and entry.ClaimUntil > 1000 then return "AlreadyClaimed", current, nil end
		entry.State = "Claimed"
		entry.ClaimIdentity = claimIdentity
		entry.ClaimUntil = 1030
		entry.AttemptCount += 1
		current.RecordRevision += 1
		return "Claimed", current, nil
	end
	function repository:MarkGrantApplied(_, grantId, claimIdentity, profileRevision, expectedRevision)
		local current = self.Aggregate
		local entry = current.GrantDeliveryLedger[grantId]
		if current.RecordRevision ~= expectedRevision or entry.ClaimIdentity ~= claimIdentity then
			return "Conflict", current, "GrantClaimMismatch"
		end
		entry.State = "Applied"
		entry.ProfileRevision = profileRevision
		entry.ClaimUntil = nil
		current.RecordRevision += 1
		return "Applied", current, nil
	end
	function repository:MarkGrantConflict(_, grantId, reasonCode, expectedRevision)
		local current = self.Aggregate
		if current.RecordRevision ~= expectedRevision then return "Conflict", current, "RevisionMismatch" end
		local entry = current.GrantDeliveryLedger[grantId]
		entry.State = "Conflict"
		entry.LastReason = reasonCode
		entry.ClaimUntil = nil
		current.RecordRevision += 1
		return "Conflict", current, nil
	end
	function repository:ReleaseGrantClaim(_, grantId, claimIdentity, reasonCode, expectedRevision)
		local current = self.Aggregate
		local entry = current.GrantDeliveryLedger[grantId]
		if current.RecordRevision ~= expectedRevision or entry.ClaimIdentity ~= claimIdentity then
			return "Conflict", current, "GrantClaimMismatch"
		end
		entry.State = "Pending"
		entry.ClaimIdentity = nil
		entry.ClaimUntil = nil
		entry.LastReason = reasonCode
		current.RecordRevision += 1
		return "Released", current, nil
	end

	local playerData = { Failure = nil, Calls = 0 }
	function playerData:ApplyDurableRewardGrant(_, envelope)
		self.Calls += 1
		if self.Failure ~= nil then return false, nil, self.Failure end
		return envelope.PayloadFingerprint == "FP1", 9, nil
	end

	local scheduled = {}
	local retry = { LastAttempt = {}, IntervalSeconds = 30, MaximumAttempts = 4 }
	function retry:GetIntervalSeconds() return self.IntervalSeconds end
	function retry:GetStatus(_, grantId) return { LastAttempt = self.LastAttempt[grantId] or 0 } end
	function retry:ScheduleRewardRetry(_, grantId, attempt, callback)
		if attempt > self.MaximumAttempts then return false, "RetryAttemptsExhausted" end
		if scheduled[grantId] ~= nil then return false, "RetryAlreadyScheduled" end
		self.LastAttempt[grantId] = attempt
		scheduled[grantId] = callback
		return true, nil
	end

	local nextClaim = 0
	local service = RewardService.new({
		Repository = repository,
		PlayerDataService = playerData,
		Players = players,
		HttpService = { GenerateGUID = function()
			nextClaim += 1
			return "CLAIM_" .. tostring(nextClaim)
		end },
		RewardRetryScheduler = retry,
		ClaimLeaseSeconds = 30,
		Clock = function() return 1000 end,
	})
	return service, aggregate, players, retry, playerData, scheduled
end

run("reward delivery claims then applies durable profile grant", function()
	local service, aggregate = rewardFixture()
	service:SetActiveMatch("M1")
	local status, summary = service:DeliverPending("M1")
	expect(status, "Complete", "status"); expect(summary.Applied, 1, "applied count")
	expect(aggregate.GrantDeliveryLedger["M1:10:TEST_REWARD_V1"].State, "Applied", "ledger"); service:Destroy()
end)
run("offline participant remains pending without user-id-only mutation", function()
	local service, aggregate, players = rewardFixture()
	function players:GetPlayerByUserId(_) return nil end
	service:SetActiveMatch("M1")
	local status, summary = service:DeliverPending("M1")
	expect(status, "Pending", "status"); expect(summary.Pending, 1, "pending count")
	expect(aggregate.GrantDeliveryLedger["M1:10:TEST_REWARD_V1"].State, "Pending", "ledger"); service:Destroy()
end)
run("unavailable profile preserves the durable grant and releases its claim", function()
	local service, aggregate, _, _, playerData = rewardFixture()
	playerData.Failure = "ProfileNotLoaded"
	service:SetActiveMatch("M1")
	local status, summary = service:DeliverPending("M1")
	expect(status, "Pending", "status"); expect(summary.Pending, 1, "pending count")
	expect(aggregate.GrantDeliveryLedger["M1:10:TEST_REWARD_V1"].State, "Pending", "ledger")
	expect(aggregate.GrantDeliveryLedger["M1:10:TEST_REWARD_V1"].ClaimIdentity, nil, "claim released")
	service:Destroy()
end)
run("another worker's live claim is not applied twice", function()
	local service, aggregate = rewardFixture()
	local entry = aggregate.GrantDeliveryLedger["M1:10:TEST_REWARD_V1"]
	entry.State = "Claimed"
	entry.ClaimIdentity = "OTHER_WORKER"
	entry.ClaimUntil = 1020
	entry.AttemptCount = 1
	service:SetActiveMatch("M1")
	local status, summary = service:DeliverPending("M1")
	expect(status, "Pending", "status"); expect(summary.Pending, 1, "pending count")
	expect(entry.ClaimIdentity, "OTHER_WORKER", "claim identity preserved")
	service:Destroy()
end)
run("profile fingerprint conflict is surfaced for recovery", function()
	local service, _, _, _, playerData = rewardFixture()
	function playerData:ApplyDurableRewardGrant(_, _) return false, nil, "DurableGrantFingerprintConflict" end
	service:SetActiveMatch("M1")
	local status, summary = service:DeliverPending("M1")
	expect(status, "RecoveryRequired", "status"); expect(summary.Conflicts, 1, "conflict count"); service:Destroy()
end)

run("pending grant schedules retry through the bounded retry adapter", function()
	local service, aggregate, _, _, playerData, scheduled = rewardFixture()
	playerData.Failure = "PersistencePending"
	local status = service:DeliverPending("M1")
	expect(status, "Pending", "pending status")
	expect(scheduled["M1:10:TEST_REWARD_V1"] ~= nil, true, "retry scheduled")
	expect(aggregate.GrantDeliveryLedger["M1:10:TEST_REWARD_V1"].State, "Pending", "released before retry")
	service:Destroy()
end)

run("pending reward-policy facts defer result commitment without writing an aggregate", function()
	local attemptedWrite = false
	local repository = {
		FinalizeResult = function()
			attemptedWrite = true
			return "Finalized", {}, nil
		end,
		GetResult = function()
			return "NotFound", nil, nil
		end,
	}
	local service = MatchResultsService.new({
		Repository = repository,
		BuildCandidate = function(record)
			return { MatchId = record.MatchId, ResultId = "R_PENDING",
				ResultFingerprint = "FP_PENDING", ResultRevision = 1,
				RosterRevision = 1, Participants = {} }
		end,
		ValidateCandidate = function() return true, nil end,
		RewardPolicy = {
			BuildRewardPlan = function()
				return nil, "RewardEligibilityNotFinalized", "Pending"
			end,
		},
		OperationIdFactory = function() return "OP_PENDING" end,
	})
	local status, aggregate, reason = service:FinalizeMatch(
		{ MatchId = "M_PENDING" }, "SurvivorVictory", { Marker = "pending" }
	)
	expect(status, "Pending", "status")
	expect(aggregate, nil, "aggregate")
	expect(reason, "RewardEligibilityNotFinalized", "reason")
	expect(attemptedWrite, false, "repository must not be written")
	service:Destroy()
end)

print(string.format("MatchResultsRewardIntegration self-test: %d/10 passed", passed))
