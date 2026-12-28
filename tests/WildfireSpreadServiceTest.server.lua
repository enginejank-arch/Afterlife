--!strict
-- Deterministic WildfireSpreadService tests. No live Roblox physics is simulated.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local WildfireSpreadService = require(Services:WaitForChild("WildfireSpreadService"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local now = 100
local scheduled = {}
local nextGuid = 0
local function newRegion(parent: Instance, regionId: string, connected: string)
	local region = Instance.new("Folder")
	region.Name = regionId
	region:SetAttribute("RegionId", regionId)
	region:SetAttribute("FuelLoad", 1)
	region:SetAttribute("SpreadDelaySeconds", 2)
	region:SetAttribute("ConnectedRegions", connected)
	region.Parent = parent
	return region
end

local function fixture(matchId: string, applyResponses: {any})
	local zones = Instance.new("Folder")
	zones.Name = "HazardZones"
	local source = newRegion(zones, "SOURCE", "TARGET")
	local target = newRegion(zones, "TARGET", "SOURCE")
	local hazardChanged = Instance.new("BindableEvent")
	local effects = {}
	local pending = {}
	local applyCalls = {}
	local hazards = {
		HazardChanged = hazardChanged,
	}
	function hazards.CreateEffectFingerprint(
		requestMatchId: string,
		mapId: string,
		mapVersion: string,
		definitionId: string,
		regionId: string,
		state: string,
		expiresAt: number
	)
		return table.concat({
			requestMatchId, mapId, mapVersion, definitionId, regionId, state, tostring(expiresAt),
		}, "|")
	end
	function hazards:GetHazardStatus(requestMatchId: string, effectId: string)
		if requestMatchId ~= matchId then return "Rejected", nil, "WrongMatch" end
		if effectId == "SOURCE_FIRE" then
			return "Succeeded", {
				MatchId = matchId,
				MapId = "CinderlineRidge",
				MapVersion = "CR_TEST_V1",
				EffectId = effectId,
				RegionId = "SOURCE",
				HazardType = "SpotIgnition",
				State = "Active",
				ExpiresAt = 1000,
			}, nil
		end
		if effects[effectId] ~= nil then return "Succeeded", effects[effectId], nil end
		if pending[effectId] ~= nil then return "Pending", pending[effectId], "HazardEffectOutcomeUncertain" end
		return "Rejected", nil, "EffectNotFound"
	end
	function hazards:GetRegionHazardSnapshot(requestMatchId: string, mapVersion: string, regionId: string)
		if requestMatchId ~= matchId or mapVersion ~= "CR_TEST_V1" then
			return "Conflict", nil, "MapVersionMismatch"
		end
		if regionId ~= "TARGET" and regionId ~= "SOURCE" then return "Rejected", nil, "RegionNotFound" end
		local rows = {}
		for _, effect in pairs(effects) do
			if effect.RegionId == regionId and effect.State == "Active" then table.insert(rows, effect) end
		end
		return "Succeeded", {
			MatchId = matchId,
			MapId = "CinderlineRidge",
			MapVersion = mapVersion,
			RegionId = regionId,
			Effects = rows,
		}, nil
	end
	function hazards:ApplyHazard(requestMatchId: string, envelope: any)
		table.insert(applyCalls, {
			EffectId = envelope.EffectId,
			PayloadFingerprint = envelope.PayloadFingerprint,
			ExpiresAt = envelope.ExpiresAt,
		})
		local response = table.remove(applyResponses, 1) or { "Succeeded", nil, nil }
		if response[1] == "Pending" then
			pending[envelope.EffectId] = {
				EffectId = envelope.EffectId,
				RegionId = envelope.TargetId,
				HazardType = "SpotIgnition",
				State = "Pending",
			}
			return response[1], nil, response[2]
		end
		if response[1] == "Succeeded" or response[1] == "AlreadyApplied" then
			local effect = {
				EffectId = envelope.EffectId,
				MatchId = requestMatchId,
				MapId = envelope.MapId,
				MapVersion = envelope.MapVersion,
				RegionId = envelope.TargetId,
				HazardType = "SpotIgnition",
				State = "Active",
				ExpiresAt = envelope.ExpiresAt,
				PayloadFingerprint = envelope.PayloadFingerprint,
			}
			effects[envelope.EffectId] = effect
			return "Succeeded", effect, nil
		end
		return response[1], nil, response[2]
	end

	local service = WildfireSpreadService.new({
		MapHazardService = hazards,
		HttpService = {
			GenerateGUID = function()
				nextGuid += 1
				return "WILDFIRE_OPERATION_" .. tostring(nextGuid)
			end,
		},
		Clock = function() return now end,
		ScheduleDelay = function(delaySeconds: number, callback: () -> ())
			table.insert(scheduled, { Delay = delaySeconds, Callback = callback })
			return #scheduled
		end,
	})
	local initialized, _, initializeReason = service:Initialize(
		{
			MatchId = matchId,
			MapId = "CinderlineRidge",
			MapVersion = "CR_TEST_V1",
			RosterRevision = 1,
		},
		{
			MapId = "CinderlineRidge",
			MapVersion = "CR_TEST_V1",
			HazardZones = zones,
		}
	)
	expect(initialized, true, "wildfire initialization")
	expect(initializeReason, nil, "wildfire initialization reason")
	return {
		Service = service,
		Hazards = hazards,
		HazardChanged = hazardChanged,
		Zones = zones,
		Source = source,
		Target = target,
		ApplyCalls = applyCalls,
		Pending = pending,
		Effects = effects,
		MatchId = matchId,
	}
end

local function fireSource(f: any)
	f.HazardChanged:Fire("Applied", f.MatchId, {
		MatchId = f.MatchId,
		MapId = "CinderlineRidge",
		MapVersion = "CR_TEST_V1",
		EffectId = "SOURCE_FIRE",
		RegionId = "SOURCE",
		HazardType = "SpotIgnition",
		State = "Active",
		ExpiresAt = 1000,
	})
end

local retry = fixture("WILDFIRE_RETRY_TEST", {
	{ "Unavailable", "InjectedTemporaryHazardServiceFailure" },
	{ "Succeeded", nil },
})
fireSource(retry)
local match = retry.Service._matches[retry.MatchId]
local entry = match.PendingSpreads.TARGET
assert(entry ~= nil, "Initial source ignition should create one pending target spread")
expect(entry.EffectId, entry.OperationId, "effect identity pinned before first application")
expect(#scheduled, 1, "initial target timer")

now = 102
local firstTimer = table.remove(scheduled, 1)
firstTimer.Callback()
expect(#retry.ApplyCalls, 1, "first apply attempt")
local firstCall = retry.ApplyCalls[1]
expect(firstCall.EffectId, entry.OperationId, "first attempt uses stable operation ID")
assert(firstCall.PayloadFingerprint ~= nil, "first attempt must pin payload fingerprint")
expect(#scheduled, 1, "temporary failure schedules one retry")
expect(match.PendingSpreads.TARGET, entry, "temporary failure retains same spread record")
expect(match.SpreadLedger.TARGET, true, "spread ledger remains reserved during retry")

now = 104
local secondTimer = table.remove(scheduled, 1)
secondTimer.Callback()
expect(#retry.ApplyCalls, 2, "second apply attempt")
expect(retry.ApplyCalls[2].EffectId, firstCall.EffectId, "retry reuses exact EffectId")
expect(retry.ApplyCalls[2].PayloadFingerprint, firstCall.PayloadFingerprint, "retry reuses exact payload fingerprint")
expect(match.PendingSpreads.TARGET, nil, "successful retry clears pending spread")
expect(match.SpreadLedger.TARGET, true, "successful retry commits spread ledger")
expect(retry.Target:GetAttribute("RuinedSeasonFuelConsumed"), true, "successful spread consumes target fuel")
local retryReady, retryReadiness = retry.Service:GetReadiness(retry.MatchId)
expect(retryReady, true, "successful retry readiness")
expect(retryReadiness.PendingSpreadCount, 0, "no pending spreads after success")
expect(retry.Service:DestroyMatch(retry.MatchId), true, "successful retry match cleanup")
retry.HazardChanged:Destroy()
retry.Zones:Destroy()

local uncertain = fixture("WILDFIRE_UNCERTAIN_TEST", {
	{ "Pending", "HazardEffectOutcomeUncertain" },
})
fireSource(uncertain)
local uncertainMatch = uncertain.Service._matches[uncertain.MatchId]
local uncertainEntry = uncertainMatch.PendingSpreads.TARGET
now = 106
local uncertainTimer = table.remove(scheduled, 1)
uncertainTimer.Callback()
expect(uncertainMatch.PendingSpreads.TARGET, uncertainEntry, "uncertain apply remains pending")
expect(uncertainEntry.EffectId, uncertainEntry.OperationId, "uncertain apply retains stable effect ID")
local uncertainReady, uncertainSnapshot, uncertainReason = uncertain.Service:GetReadiness(uncertain.MatchId)
expect(uncertainReady, false, "uncertain apply blocks readiness")
expect(uncertainReason, "WildfireRecoveryRequired", "uncertain apply readiness reason")
expect(uncertainSnapshot.RecoveryErrorCount, 1, "uncertain apply recovery error count")
local teardown, teardownReason = uncertain.Service:DestroyMatch(uncertain.MatchId)
expect(teardown, false, "uncertain wildfire operation blocks teardown")
expect(teardownReason, "HazardEffectOutcomeUncertain", "uncertain wildfire teardown reason")

-- Simulate an authoritative hazard-owner reconciliation proving the operation
-- did not create an effect. Only then can the wildfire ledger be released.
uncertain.Pending[uncertainEntry.EffectId] = nil
local reconciled, reconcileReason = uncertain.Service:DestroyMatch(uncertain.MatchId)
expect(reconciled, true, "reconciled wildfire teardown")
expect(reconcileReason, nil, "reconciled wildfire teardown reason")
uncertain.HazardChanged:Destroy()
uncertain.Zones:Destroy()

print("WildfireSpreadServiceTest: stable effect identity, transient retry and uncertain-outcome fencing passed")
