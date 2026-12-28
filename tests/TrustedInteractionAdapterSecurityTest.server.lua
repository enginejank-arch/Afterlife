--!strict
-- Security regression tests for TrustedInteractionAdapter.
-- Run as a server Script in the repository's test place / Studio test project.

local ServerScriptService = game:GetService("ServerScriptService")
local services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local TrustedInteractionAdapter = require(services:WaitForChild("TrustedInteractionAdapter"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local function makeFixture()
	local players = {}
	local character = Instance.new("Model")
	character.Name = "TestCharacter"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Position = Vector3.zero
	root.Parent = character
	local humanoid = Instance.new("Humanoid")
	humanoid.Health = 100
	humanoid.Parent = character

	local player = {
		UserId = 9001001,
		Parent = players,
		Character = character,
	}
	local mapModel = Instance.new("Model")
	mapModel.Name = "TrustedInteractionTestMap"
	local target = Instance.new("Part")
	target.Name = "ObjectiveTarget"
	target.Anchored = true
	target.CanQuery = true
	target.Position = Vector3.new(3, 0, 0)
	target.Parent = mapModel

	local objective = { Calls = 0, Yield = true }
	function objective:UpdateProgress(_player, _objectiveId, _amount, _operationId, _matchId)
		self.Calls += 1
		if self.Yield then task.wait(0.1) end
		return true, { Revision = self.Calls }, nil
	end

	local context = {
		MatchId = "SECURITY-MATCH-1",
		MapId = "ForgottenValley",
		MapVersion = "FV-SECURITY-1",
		InRoster = true,
		Phase = "Active",
		Role = "Survivor",
	}
	local movement = {
		IsTrusted = function(_self, _player) return true, nil end,
	}
	local adapter = TrustedInteractionAdapter.new({
		Players = players,
		Workspace = { Raycast = function() return { Instance = target } end },
		IsPlayer = function(value) return value == player end,
		MovementValidator = movement,
		Clock = os.clock,
		AllowRequest = function() return true, nil end,
		GetMatchContext = function() return context end,
	})
	local initialized, readiness = adapter:Initialize(
		{
			MatchId = context.MatchId,
			MapId = context.MapId,
			MapVersion = context.MapVersion,
		},
		{ Model = mapModel, MapId = context.MapId, MapVersion = context.MapVersion },
		{
			MapId = context.MapId,
			MapVersion = context.MapVersion,
			Interactions = {
				RepairPoint = {
					TargetStableId = "objective-target-1",
					IntentType = "Objective",
					Instance = target,
					ObjectiveId = "GeneratorA",
					ProgressAmount = 1,
					MaxDistance = 8,
					CooldownSeconds = 0,
				},
			},
		},
		objective,
		nil,
		nil,
		nil
	)
	expect(initialized, true, "adapter initialization")
	expect(readiness.Ready, true, "adapter readiness")
	return adapter, player, character, mapModel, context, objective, movement
end

local adapter, player, character, mapModel, context, objective, movement = makeFixture()

-- Concurrent duplicate: the second invocation must observe the reserved request,
-- not enter the gameplay service while the first call is suspended.
local firstStatus
task.spawn(function()
	firstStatus = adapter:HandleInteraction(player, {
		RequestId = "race-001",
		TargetStableId = "objective-target-1",
		IntentType = "Objective",
	})
end)
task.wait(0.02)
local duplicateStatus = adapter:HandleInteraction(player, {
	RequestId = "race-001",
	TargetStableId = "objective-target-1",
	IntentType = "Objective",
})
expect(duplicateStatus, "Pending", "concurrent duplicate status")
expect(objective.Calls, 1, "side-effect call count while first request yields")
task.wait(0.15)
expect(firstStatus, "Succeeded", "first request status")
expect(objective.Calls, 1, "side-effect call count after first request")
local replayStatus = adapter:HandleInteraction(player, {
	RequestId = "race-001",
	TargetStableId = "objective-target-1",
	IntentType = "Objective",
})
expect(replayStatus, "AlreadyApplied", "completed duplicate replay")

-- A context for another map must not authorize a target from this map version.
context.MapId = "HollowForest"
local mapMismatchStatus, _, mapMismatchReason = adapter:HandleInteraction(player, {
	RequestId = "map-mismatch-001",
	TargetStableId = "objective-target-1",
	IntentType = "Objective",
})
expect(mapMismatchStatus, "Rejected", "map mismatch status")
expect(mapMismatchReason, "PlayerNotInActiveMatch", "map mismatch reason")
expect(objective.Calls, 1, "map mismatch must not execute objective")

-- Requests cannot smuggle unrecognized fields through the interaction envelope.
context.MapId = "ForgottenValley"
local extraFieldStatus = adapter:HandleInteraction(player, {
	RequestId = "extra-field-001",
	TargetStableId = "objective-target-1",
	IntentType = "Objective",
	Damage = 999999,
})
expect(extraFieldStatus, "Rejected", "unknown envelope field status")
expect(objective.Calls, 1, "unknown fields must not execute objective")

-- Movement trust is fail-closed, even when range and role checks otherwise pass.
movement.IsTrusted = function() return false, "MovementUntrusted" end
local untrustedStatus, _, untrustedReason = adapter:HandleInteraction(player, {
	RequestId = "untrusted-001",
	TargetStableId = "objective-target-1",
	IntentType = "Objective",
})
expect(untrustedStatus, "Rejected", "untrusted movement status")
expect(untrustedReason, "MovementUntrusted", "untrusted movement reason")
expect(objective.Calls, 1, "untrusted movement must not execute objective")

-- Match teardown clears the bounded operation and cooldown ledgers.
movement.IsTrusted = function() return true, nil end
local destroyed, destroyReason = adapter:DestroyMatch(context.MatchId, "TestComplete")
expect(destroyed, true, "DestroyMatch")
expect(destroyReason, nil, "DestroyMatch reason")
local statusAfterDestroy = adapter:GetInteractionStatus(context.MatchId, player.UserId, "unused")
expect(statusAfterDestroy, "Rejected", "status after match teardown")
expect(next(adapter._operations), nil, "operation ledger after teardown")
expect(next(adapter._lastAction), nil, "cooldown ledger after teardown")

adapter:Destroy()
character:Destroy()
mapModel:Destroy()
print("TrustedInteractionAdapter security regression tests: passed")
