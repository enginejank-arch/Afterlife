--!strict
-- RUINED SEASON | MapHazardService
-- Server-owned, version-pinned environmental effect ledger.
-- Effects are delegated to trusted server-side definitions; clients never supply
-- damage, geometry, intensity, duration, or outcome values.

local MapHazardService = {}
MapHazardService.__index = MapHazardService

local VALID_STATES = table.freeze({
	Warning = true,
	Active = true,
	Recovering = true,
})

local function finiteNumber(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function copyPendingSnapshot(effect: any): any
	return {
		EffectId = effect.EffectId,
		MatchId = effect.MatchId,
		MapId = effect.MapId,
		MapVersion = effect.MapVersion,
		EffectDefinitionId = effect.EffectDefinitionId,
		RegionId = effect.RegionId,
		State = "Pending",
		PayloadFingerprint = effect.PayloadFingerprint,
		StartedAt = effect.StartedAt,
	}
end

local function copySnapshot(effect: any): any
	return {
		EffectId = effect.EffectId,
		MatchId = effect.MatchId,
		MapId = effect.MapId,
		MapVersion = effect.MapVersion,
		EffectDefinitionId = effect.EffectDefinitionId,
		HazardType = effect.HazardType,
		RegionId = effect.RegionId,
		State = effect.State,
		CreatedAt = effect.CreatedAt,
		ExpiresAt = effect.ExpiresAt,
		PayloadFingerprint = effect.PayloadFingerprint,
	}
end

function MapHazardService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Clock == nil or typeof(dependencies.Clock) == "function", "InvalidClock")
	local self = setmetatable({}, MapHazardService)
	self._clock = dependencies.Clock or os.time
	self._matches = {}
	self._destroyed = false
	self.HazardChanged = Instance.new("BindableEvent")
	return self
end

function MapHazardService:Initialize(matchContext: any, mapContext: any, hazardDefinitions: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(matchContext) ~= "table" or typeof(mapContext) ~= "table"
		or typeof(hazardDefinitions) ~= "table" then
		return false, nil, "InvalidInitialization"
	end
	local matchId = matchContext.MatchId
	local mapId = matchContext.MapId
	local mapVersion = mapContext.MapVersion
	local zones = mapContext.HazardZones
	if typeof(matchId) ~= "string" or matchId == ""
		or typeof(mapId) ~= "string" or typeof(mapVersion) ~= "string" or mapVersion == ""
		or typeof(zones) ~= "Instance" or not zones:IsA("Folder") then
		return false, nil, "HazardMapContextMissing"
	end
	if self._matches[matchId] ~= nil then return false, nil, "HazardsAlreadyInitialized" end

	local definitions = {}
	for definitionId, definition in pairs(hazardDefinitions) do
		if typeof(definitionId) ~= "string" or definitionId == ""
			or typeof(definition) ~= "table"
			or typeof(definition.HazardType) ~= "string"
			or typeof(definition.Apply) ~= "function"
			or typeof(definition.Clear) ~= "function"
			or definition.UndoJournalVersion ~= 1 then
			return false, nil, "InvalidHazardDefinitionOrUndoJournalContract"
		end
		if definition.MapId ~= mapId then return false, nil, "HazardMapMismatch" end
		definitions[definitionId] = definition
	end

	local regionInstances = {}
	for _, region in ipairs(zones:GetChildren()) do
		if region:IsA("Folder") or region:IsA("Model") or region:IsA("BasePart") then
			local regionId = region:GetAttribute("RegionId") or region.Name
			if typeof(regionId) ~= "string" or regionId == "" or regionInstances[regionId] ~= nil then
				return false, nil, "InvalidHazardRegion"
			end
			regionInstances[regionId] = region
		end
	end
	if next(regionInstances) == nil then return false, nil, "NoHazardRegions" end

	self._matches[matchId] = {
		MatchId = matchId,
		MapId = mapId,
		MapVersion = mapVersion,
		Definitions = definitions,
		Regions = regionInstances,
		Effects = {},
		PendingEffects = {},
		ReconciledEffects = {},
		EffectsByRegion = {},
		IsPaused = false,
		PausedAt = nil,
	}
	return true, {
		MatchId = matchId,
		MapId = mapId,
		MapVersion = mapVersion,
		RegionCount = #zones:GetChildren(),
		DefinitionCount = (function()
			local count = 0
			for _ in pairs(definitions) do count += 1 end
			return count
		end)(),
	}, nil
end

function MapHazardService:_refreshRegion(match: any, regionId: string)
	local region = match.Regions[regionId]
	if region == nil then return end
	local active = {}
	for effectId in pairs(match.EffectsByRegion[regionId] or {}) do
		local effect = match.Effects[effectId]
		if effect ~= nil and effect.State ~= "Cleared" then
			table.insert(active, effect)
		end
	end
	table.sort(active, function(a, b) return a.EffectId < b.EffectId end)
	region:SetAttribute("RuinedSeasonHazardCount", #active)
	local latest = active[#active]
	local isActive = false
	for _, effect in ipairs(active) do
		if effect.State == "Active" then isActive = true break end
	end
	region:SetAttribute("RuinedSeasonHazardActive", isActive)
	region:SetAttribute("RuinedSeasonHazardState", latest and latest.State or nil)
	region:SetAttribute("RuinedSeasonHazardType", latest and latest.HazardType or nil)
	region:SetAttribute("RuinedSeasonHazardEffectId", latest and latest.EffectId or nil)
	region:SetAttribute("RuinedSeasonHazardExpiresAt", latest and latest.ExpiresAt or nil)
end

function MapHazardService:_scheduleExpiry(matchId: string, effect: any)
	local scheduledExpiry = effect.ExpiresAt
	task.delay(math.max(0, scheduledExpiry - self._clock()), function()
		local currentMatch = self._matches[matchId]
		local currentEffect = currentMatch and currentMatch.Effects[effect.EffectId]
		if currentMatch == nil or currentEffect == nil or currentEffect.State == "Cleared"
			or currentMatch.IsPaused == true then
			return
		end
		if currentEffect.ExpiresAt == scheduledExpiry then
			self:ClearHazard(matchId, effect.EffectId, "Expired")
		end
	end)
end

function MapHazardService:_setEffectPaused(match: any, effect: any, paused: boolean): (boolean, string?)
	local definition = match.Definitions[effect.EffectDefinitionId]
	local region = match.Regions[effect.RegionId]
	if definition == nil or region == nil then return false, "HazardPauseDefinitionMissing" end
	local callback = if paused then definition.Pause else definition.Resume
	if callback == nil then return true, nil end
	local ok, result, reason = pcall(callback, region, effect.UndoState)
	if not ok then return false, "HazardAdapterPauseFailed:" .. tostring(result) end
	if result == false then return false, reason or "HazardAdapterPauseRejected" end
	return true, nil
end

function MapHazardService:SetMatchPaused(matchId: string, paused: boolean)
	if self._destroyed then return false, "ServiceUnavailable" end
	if typeof(paused) ~= "boolean" then return false, "InvalidPauseState" end
	local match = self._matches[matchId]
	if match == nil then return false, "HazardsNotInitialized" end
	if match.IsPaused == paused and match.PausePropagationPending ~= true then return true, nil end
	local now = self._clock()
	if not finiteNumber(now) then return false, "HazardClockUnavailable" end

	local activeEffects = {}
	for _, effect in pairs(match.Effects) do
		if effect.State ~= "Cleared" then table.insert(activeEffects, effect) end
	end
	table.sort(activeEffects, function(a, b) return a.EffectId < b.EffectId end)

	if paused then
		if match.IsPaused ~= true then
			match.IsPaused = true
			match.PausedAt = now
			for _, effect in ipairs(activeEffects) do
				effect.PausedRemaining = math.max(0, effect.ExpiresAt - now)
			end
		end
		local failures = {}
		for _, effect in ipairs(activeEffects) do
			local ok, reason = self:_setEffectPaused(match, effect, true)
			if not ok then table.insert(failures, effect.EffectId .. ":" .. tostring(reason)) end
		end
		match.PausePropagationPending = #failures > 0
		if #failures > 0 then return false, table.concat(failures, "|") end
		return true, nil
	end

	if match.IsPaused ~= true then return true, nil end
	local pausedAt = match.PausedAt
	if not finiteNumber(pausedAt) or now < pausedAt then return false, "HazardPauseClockInvalid" end

	-- Resume every physical/environmental adapter before reopening hazard expiry.
	-- If one fails, re-pause all adapters already resumed and retain the original
	-- remaining-time ledger so retries cannot add the pause duration twice.
	local resumedEffects = {}
	for _, effect in ipairs(activeEffects) do
		local ok, reason = self:_setEffectPaused(match, effect, false)
		if not ok then
			for _, previous in ipairs(resumedEffects) do
				self:_setEffectPaused(match, previous, true)
			end
			match.PausePropagationPending = true
			return false, effect.EffectId .. ":" .. tostring(reason)
		end
		table.insert(resumedEffects, effect)
	end

	match.IsPaused = false
	match.PausePropagationPending = false
	match.PausedAt = nil
	for _, effect in ipairs(activeEffects) do
		local remaining = effect.PausedRemaining
		if not finiteNumber(remaining) then remaining = math.max(0, effect.ExpiresAt - pausedAt) end
		effect.ExpiresAt = now + remaining
		effect.PausedRemaining = nil
		self:_refreshRegion(match, effect.RegionId)
		self.HazardChanged:Fire("Refreshed", matchId, copySnapshot(effect))
		self:_scheduleExpiry(matchId, effect)
	end
	return true, nil
end

function MapHazardService.CreateEffectFingerprint(
	matchId: string,
	mapId: string,
	mapVersion: string,
	definitionId: string,
	regionId: string,
	state: string,
	expiresAt: number,
	payloadSignature: string?
): string
	return table.concat({
		matchId,
		mapId,
		mapVersion,
		definitionId,
		regionId,
		state,
		tostring(expiresAt),
		payloadSignature or "",
	}, "|")
end

function MapHazardService:ApplyHazard(matchId: string, effectEnvelope: any)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	local match = self._matches[matchId]
	if match == nil then return "Rejected", nil, "HazardsNotInitialized" end
	if match.IsPaused == true then return "Pending", nil, "MatchPaused" end
	if typeof(effectEnvelope) ~= "table" then return "Rejected", nil, "InvalidEffectEnvelope" end

	local effectId = effectEnvelope.EffectId
	local definitionId = effectEnvelope.EffectDefinitionId
	local regionId = effectEnvelope.TargetId
	local fingerprint = effectEnvelope.PayloadFingerprint
	if typeof(effectId) ~= "string" or effectId == "" or #effectId > 128
		or typeof(definitionId) ~= "string" or typeof(regionId) ~= "string"
		or typeof(fingerprint) ~= "string" or fingerprint == ""
		or effectEnvelope.MatchId ~= matchId
		or effectEnvelope.MapId ~= match.MapId
		or effectEnvelope.MapVersion ~= match.MapVersion
		or not VALID_STATES[effectEnvelope.State]
		or not finiteNumber(effectEnvelope.ExpiresAt)
		or effectEnvelope.ExpiresAt <= self._clock() then
		return "Rejected", nil, "InvalidEffectEnvelope"
	end

	local reconciled = match.ReconciledEffects[effectId]
	if reconciled ~= nil and reconciled.PayloadFingerprint ~= fingerprint then
		return "Conflict", nil, "EffectIdPayloadConflict"
	end
	local existing = match.Effects[effectId]
	if existing ~= nil then
		if existing.PayloadFingerprint ~= fingerprint then return "Conflict", nil, "EffectIdPayloadConflict" end
		return "AlreadyApplied", copySnapshot(existing), nil
	end
	local pending = match.PendingEffects[effectId]
	if pending ~= nil then
		if pending.PayloadFingerprint ~= fingerprint then return "Conflict", nil, "EffectIdPayloadConflict" end
		return "Pending", copyPendingSnapshot(pending), "HazardEffectOutcomeUncertain"
	end
	local definition = match.Definitions[definitionId]
	local region = match.Regions[regionId]
	if definition == nil or region == nil then return "Rejected", nil, "UnknownHazardTarget" end
	local expectedFingerprint = MapHazardService.CreateEffectFingerprint(
		matchId,
		match.MapId,
		match.MapVersion,
		definitionId,
		regionId,
		effectEnvelope.State,
		effectEnvelope.ExpiresAt,
		effectEnvelope.PayloadSignature
	)
	if fingerprint ~= expectedFingerprint then return "Rejected", nil, "EffectFingerprintMismatch" end
	for activeEffectId in pairs(match.EffectsByRegion[regionId] or {}) do
		local activeEffect = match.Effects[activeEffectId]
		if activeEffect ~= nil and activeEffect.State ~= "Cleared"
			and activeEffect.HazardType == definition.HazardType then
			return "Conflict", nil, "HazardTypeAlreadyActive"
		end
	end

	-- Keep the tombstone until every envelope, target and exclusivity check
	-- has passed. A rejected retry must remain retryable with the same identity.
	if reconciled ~= nil then match.ReconciledEffects[effectId] = nil end
	local pendingRecord = {
		EffectId = effectId,
		MatchId = matchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		EffectDefinitionId = definitionId,
		RegionId = regionId,
		State = effectEnvelope.State,
		PayloadFingerprint = fingerprint,
		StartedAt = self._clock(),
		UndoState = nil,
	}
	match.PendingEffects[effectId] = pendingRecord
	local adapterEnvelope = table.clone(effectEnvelope)
	adapterEnvelope.RecordUndoState = function(undoStateSnapshot: any)
		if match.PendingEffects[effectId] == pendingRecord and typeof(undoStateSnapshot) == "table" then
			pendingRecord.UndoState = undoStateSnapshot
		end
	end
	local applyOk, undoState = pcall(definition.Apply, region, adapterEnvelope)
	if not applyOk and pendingRecord.UndoState == nil and definition.UndoJournalVersion == 1 then
		-- Version 1 adapters are required to journal baseline state before the
		-- first world mutation. An exception before that callback is therefore
		-- a proven pre-mutation rejection, not an ambiguous physical side effect.
		match.PendingEffects[effectId] = nil
		local reconciledRecord = {
			EffectId = effectId,
			MatchId = matchId,
			MapId = match.MapId,
			MapVersion = match.MapVersion,
			EffectDefinitionId = definitionId,
			RegionId = regionId,
			PayloadFingerprint = fingerprint,
			State = "ReconciledNotApplied",
			ReconciledAt = self._clock(),
			Reason = "HazardApplyFailedBeforeUndoJournal",
		}
		match.ReconciledEffects[effectId] = reconciledRecord
		self.HazardChanged:Fire("ReconciledNotApplied", matchId, table.clone(reconciledRecord))
		return "Rejected", table.clone(reconciledRecord), "HazardApplyFailedBeforeMutation"
	end
	if not applyOk or (undoState == nil and pendingRecord.UndoState == nil) then
		return "Pending", copyPendingSnapshot(pendingRecord), if not applyOk
			then "HazardEffectOutcomeUncertain"
			else "HazardUndoJournalMissing"
	end
	undoState = undoState or pendingRecord.UndoState
	local effect = {
		EffectId = effectId,
		MatchId = matchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		EffectDefinitionId = definitionId,
		HazardType = definition.HazardType,
		RegionId = regionId,
		State = effectEnvelope.State,
		CreatedAt = self._clock(),
		ExpiresAt = effectEnvelope.ExpiresAt,
		PayloadFingerprint = fingerprint,
		UndoState = undoState,
	}
	match.Effects[effectId] = effect
	match.PendingEffects[effectId] = nil
	match.EffectsByRegion[regionId] = match.EffectsByRegion[regionId] or {}
	match.EffectsByRegion[regionId][effectId] = true
	self:_refreshRegion(match, regionId)
	self.HazardChanged:Fire("Applied", matchId, copySnapshot(effect))
	self:_scheduleExpiry(matchId, effect)
	return "Succeeded", copySnapshot(effect), nil
end

function MapHazardService:ReconcilePendingHazard(matchId: string, effectId: string, reasonCode: string?)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	local match = self._matches[matchId]
	if match == nil then return "Unavailable", nil, "HazardsNotInitialized" end
	local active = match.Effects[effectId]
	if active ~= nil then return "AlreadyApplied", copySnapshot(active), nil end
	local pending = match.PendingEffects[effectId]
	if pending == nil then
		local reconciled = match.ReconciledEffects[effectId]
		if reconciled ~= nil then return "AlreadyReconciled", table.clone(reconciled), nil end
		return "NotFound", nil, nil
	end
	if typeof(pending.UndoState) ~= "table" then
		return "Pending", copyPendingSnapshot(pending), "HazardUndoJournalMissing"
	end
	local definition = match.Definitions[pending.EffectDefinitionId]
	local region = match.Regions[pending.RegionId]
	if typeof(definition) ~= "table" or typeof(definition.Clear) ~= "function"
		or region == nil or typeof(region) ~= "Instance" or region.Parent == nil then
		return "Unavailable", nil, "HazardReconciliationAdapterOrRegionUnavailable"
	end
	local clearOk, clearResult, clearReason = pcall(
		definition.Clear,
		region,
		pending.UndoState,
		reasonCode or "ReconcileUncertainApply"
	)
	if not clearOk or clearResult == false then
		return "Pending", copyPendingSnapshot(pending), clearReason or "HazardPendingEffectRollbackFailed"
	end
	match.PendingEffects[effectId] = nil
	local reconciled = {
		EffectId = effectId,
		MatchId = matchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		EffectDefinitionId = pending.EffectDefinitionId,
		RegionId = pending.RegionId,
		PayloadFingerprint = pending.PayloadFingerprint,
		State = "ReconciledNotApplied",
		ReconciledAt = self._clock(),
	}
	match.ReconciledEffects[effectId] = reconciled
	self:_refreshRegion(match, pending.RegionId)
	self.HazardChanged:Fire("ReconciledNotApplied", matchId, table.clone(reconciled))
	return "Succeeded", table.clone(reconciled), nil
end

function MapHazardService:GetHazardStatus(matchId: string, effectId: string)
	local match = self._matches[matchId]
	if match == nil then return "Unavailable", nil, "HazardsNotInitialized" end
	local effect = match.Effects[effectId]
	if effect == nil then
		local pending = match.PendingEffects[effectId]
		if pending ~= nil then return "Pending", copyPendingSnapshot(pending), "HazardEffectOutcomeUncertain" end
		local reconciled = match.ReconciledEffects[effectId]
		if reconciled ~= nil then return "Rejected", table.clone(reconciled), "PendingEffectSafelyReverted" end
		return "Rejected", nil, "EffectNotFound"
	end
	return "Succeeded", copySnapshot(effect), nil
end

function MapHazardService:GetRegionHazardSnapshot(matchId: string, mapVersion: string, regionId: string)
	local match = self._matches[matchId]
	if match == nil then return "Unavailable", nil, "HazardsNotInitialized" end
	if mapVersion ~= match.MapVersion then return "Conflict", nil, "MapVersionMismatch" end
	if match.Regions[regionId] == nil then return "Rejected", nil, "RegionNotFound" end
	local effects = {}
	for effectId in pairs(match.EffectsByRegion[regionId] or {}) do
		local effect = match.Effects[effectId]
		if effect ~= nil and effect.State ~= "Cleared" then
			table.insert(effects, copySnapshot(effect))
		end
	end
	table.sort(effects, function(a, b) return a.EffectId < b.EffectId end)
	return "Succeeded", {
		MatchId = matchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		RegionId = regionId,
		Effects = effects,
	}, nil
end

function MapHazardService:ClearHazard(matchId: string, effectId: string, reasonCode: string)
	local match = self._matches[matchId]
	if match == nil then return "Unavailable", nil, "HazardsNotInitialized" end
	local effect = match.Effects[effectId]
	if effect == nil then
		local pending = match.PendingEffects[effectId]
		if pending ~= nil then return "Pending", copyPendingSnapshot(pending), "HazardEffectOutcomeUncertain" end
		return "Rejected", nil, "EffectNotFound"
	end
	if effect.State == "Cleared" then return "AlreadyApplied", copySnapshot(effect), nil end
	local definition = match.Definitions[effect.EffectDefinitionId]
	local region = match.Regions[effect.RegionId]
	if typeof(definition) ~= "table" or typeof(definition.Clear) ~= "function" then
		return "Unavailable", nil, "HazardCleanupDefinitionUnavailable:" .. tostring(effect.EffectDefinitionId)
	end
	if region == nil or typeof(region) ~= "Instance" or region.Parent == nil then
		return "Unavailable", nil, "HazardCleanupRegionUnavailable:" .. tostring(effect.RegionId)
	end
	local clearOk, clearResult, clearReason = pcall(definition.Clear, region, effect.UndoState, reasonCode)
	if not clearOk or clearResult == false then
		return "Unavailable", nil, clearReason or "HazardCleanupFailed"
	end
	effect.State = "Cleared"
	match.EffectsByRegion[effect.RegionId][effectId] = nil
	self:_refreshRegion(match, effect.RegionId)
	self.HazardChanged:Fire("Cleared", matchId, copySnapshot(effect))
	return "Succeeded", copySnapshot(effect), nil
end

function MapHazardService:ValidateEffectDefinition(matchId: string, effectDefinitionId: string, requireActive: boolean?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if typeof(effectDefinitionId) ~= "string" or effectDefinitionId == "" then
		return false, "InvalidEffectDefinitionId"
	end
	local match = self._matches[matchId]
	if match == nil then return false, "HazardMatchNotInitialized" end
	local definition = match.Definitions[effectDefinitionId]
	if typeof(definition) ~= "table" or typeof(definition.Apply) ~= "function"
		or typeof(definition.Clear) ~= "function" then
		return false, "HazardEffectDefinitionMissing:" .. effectDefinitionId
	end
	if requireActive == true and definition.SupportsActive ~= true then
		return false, "HazardEffectActiveRouteUnsupported:" .. effectDefinitionId
	end
	return true, nil
end

function MapHazardService:GetReadiness(matchId: string)
	local match = self._matches[matchId]
	if match == nil then return nil, "HazardsNotInitialized" end
	local regionCount = 0
	for _ in pairs(match.Regions) do regionCount += 1 end
	local definitionCount = 0
	for _ in pairs(match.Definitions) do definitionCount += 1 end
	local pendingEffectCount = 0
	for _ in pairs(match.PendingEffects) do pendingEffectCount += 1 end
	return {
		MatchId = matchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		RegionCount = regionCount,
		DefinitionCount = definitionCount,
		PendingEffectCount = pendingEffectCount,
	}, nil
end

function MapHazardService:DestroyMatch(matchId: string, reasonCode: string?)
	local match = self._matches[matchId]
	if match == nil then return true, nil end
	local pendingIds = {}
	for effectId in pairs(match.PendingEffects) do table.insert(pendingIds, effectId) end
	table.sort(pendingIds)
	for _, effectId in ipairs(pendingIds) do
		local status, _, reason = self:ReconcilePendingHazard(
			matchId,
			effectId,
			reasonCode or "MatchDestroyed"
		)
		if status ~= "Succeeded" and status ~= "AlreadyReconciled" then
			return false, reason or "HazardPendingEffectReconciliationRequired:" .. effectId
		end
	end
	for effectId, effect in pairs(match.Effects) do
		if effect.State ~= "Cleared" then
			local definition = match.Definitions[effect.EffectDefinitionId]
			local region = match.Regions[effect.RegionId]
			if typeof(definition) ~= "table" or typeof(definition.Clear) ~= "function" then
				return false, "HazardCleanupDefinitionUnavailable:" .. effectId
			end
			if region == nil or typeof(region) ~= "Instance" or region.Parent == nil then
				return false, "HazardCleanupRegionUnavailable:" .. effect.RegionId
			end
			local clearOk, clearResult = pcall(definition.Clear, region, effect.UndoState, reasonCode or "MatchDestroyed")
			if not clearOk or clearResult == false then
				return false, "HazardCleanupFailed:" .. effectId
			end
			effect.State = "Cleared"
		end
	end
	for regionId in pairs(match.Regions) do
		self:_refreshRegion(match, regionId)
	end
	self._matches[matchId] = nil
	return true, nil
end

function MapHazardService:Destroy()
	if self._destroyed then return true end
	local matchIds = {}
	for matchId in pairs(self._matches) do table.insert(matchIds, matchId) end
	table.sort(matchIds)
	for _, matchId in ipairs(matchIds) do
		local destroyed, reason = self:DestroyMatch(matchId, "ServiceDestroyed")
		if not destroyed then return false, reason end
	end
	self._destroyed = true
	self.HazardChanged:Destroy()
	return true, nil
end

return MapHazardService
