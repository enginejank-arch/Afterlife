--!strict
-- RUINED SEASON | WildfireSpreadService
-- Server-authoritative propagation over authored region links. Each target fire
-- uses one stable effect identity. Uncertain commits are retained, not replayed
-- under a new ID or silently discarded.

local WildfireSpreadService = {}
WildfireSpreadService.__index = WildfireSpreadService

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function parseIds(value: any): {string}
	if typeof(value) ~= "string" or value == "" then return {} end
	local result, seen = {}, {}
	for token in string.gmatch(value, "[^,]+") do
		local id = string.gsub(token, "^%s*(.-)%s*$", "%1")
		if id ~= "" and not seen[id] then
			seen[id] = true
			table.insert(result, id)
		end
	end
	return result
end

function WildfireSpreadService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.MapHazardService ~= nil, "MapHazardServiceRequired")
	assert(dependencies.HttpService ~= nil
		and typeof(dependencies.HttpService.GenerateGUID) == "function", "HttpServiceRequired")
	return setmetatable({
		_hazards = dependencies.MapHazardService,
		_http = dependencies.HttpService,
		_clock = dependencies.Clock or os.time,
		_scheduleDelay = dependencies.ScheduleDelay or task.delay,
		_matches = {},
		_destroyed = false,
	}, WildfireSpreadService)
end

function WildfireSpreadService:Initialize(matchContext: any, mapContext: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(matchContext) ~= "table" or matchContext.MapId ~= "CinderlineRidge"
		or not nonEmpty(matchContext.MatchId) or not nonEmpty(matchContext.MapVersion)
		or typeof(mapContext) ~= "table" or mapContext.MapId ~= matchContext.MapId
		or mapContext.MapVersion ~= matchContext.MapVersion
		or typeof(mapContext.HazardZones) ~= "Instance" then
		return false, nil, "InvalidWildfireContext"
	end
	if self._matches[matchContext.MatchId] ~= nil then return false, nil, "AlreadyInitialized" end

	local regions = {}
	for _, instance in ipairs(mapContext.HazardZones:GetChildren()) do
		if instance:IsA("Folder") or instance:IsA("Model") or instance:IsA("BasePart") then
			local regionId = instance:GetAttribute("RegionId") or instance.Name
			local fuelLoad = instance:GetAttribute("FuelLoad")
			local spreadDelay = instance:GetAttribute("SpreadDelaySeconds")
			local neighbors = parseIds(instance:GetAttribute("ConnectedRegions"))
			if not nonEmpty(regionId) or not finite(fuelLoad) or fuelLoad < 0
				or not finite(spreadDelay) or spreadDelay <= 0
				or #neighbors == 0 or regions[regionId] ~= nil then
				return false, nil, "InvalidWildfireRegion:" .. tostring(regionId)
			end
			regions[regionId] = {
				Instance = instance,
				FuelLoad = fuelLoad,
				SpreadDelaySeconds = spreadDelay,
				Neighbors = neighbors,
			}
		end
	end
	if next(regions) == nil then return false, nil, "NoWildfireRegions" end
	for _, region in pairs(regions) do
		for _, neighborId in ipairs(region.Neighbors) do
			if regions[neighborId] == nil then return false, nil, "UnknownWildfireNeighbor:" .. neighborId end
		end
	end

	local match = {
		MatchId = matchContext.MatchId,
		MapVersion = mapContext.MapVersion,
		Regions = regions,
		SpreadLedger = {},
		PendingSpreads = {},
		RecoveryErrors = {},
		ScheduleGeneration = 1,
		IsPaused = false,
		PausedAt = nil,
		Connection = nil,
	}
	self._matches[matchContext.MatchId] = match
	match.Connection = self._hazards.HazardChanged.Event:Connect(function(changeType, matchId, effect)
		if changeType == "Applied" and matchId == matchContext.MatchId
			and typeof(effect) == "table" and effect.MapId == "CinderlineRidge"
			and effect.HazardType == "SpotIgnition" and effect.State == "Active" then
			local current = self._matches[matchId]
			local region = current and current.Regions[effect.RegionId]
			if region ~= nil and region.Instance.Parent ~= nil then
				region.Instance:SetAttribute("RuinedSeasonFuelConsumed", true)
				current.SpreadLedger[effect.RegionId] = true
				current.PendingSpreads[effect.RegionId] = nil
				current.RecoveryErrors[effect.RegionId] = nil
			end
			self:_scheduleNeighbors(matchId, effect)
		end
	end)
	local regionCount = 0
	for _ in pairs(regions) do regionCount += 1 end
	return true, { MatchId = matchContext.MatchId, RegionCount = regionCount }, nil
end

function WildfireSpreadService:_recordRecoveryError(matchId: string, targetId: string, reason: string)
	local match = self._matches[matchId]
	if match ~= nil then match.RecoveryErrors[targetId] = reason end
end

function WildfireSpreadService:_completeSpread(matchId: string, targetId: string, entry: any)
	local match = self._matches[matchId]
	if match == nil or match.PendingSpreads[targetId] ~= entry then return end
	local target = match.Regions[targetId]
	if target ~= nil and target.Instance.Parent ~= nil then
		target.Instance:SetAttribute("RuinedSeasonFuelConsumed", true)
	end
	match.PendingSpreads[targetId] = nil
	match.SpreadLedger[targetId] = true
	match.RecoveryErrors[targetId] = nil
end

function WildfireSpreadService:_retrySpread(matchId: string, targetId: string, entry: any, reason: string)
	local match = self._matches[matchId]
	if match == nil or match.PendingSpreads[targetId] ~= entry then return false end
	entry.LastFailure = reason
	local target = match.Regions[targetId]
	if target == nil then
		self:_recordRecoveryError(matchId, targetId, "WildfireTargetRegionMissing")
		return false
	end
	if reason == "MatchPaused" then
		-- ApplyHazard rejects a paused match before recording a PendingEffect;
		-- no side effect occurred, so expiry identity may be set after resume.
		entry.PayloadFingerprint = nil
		entry.ExpiresAt = nil
	end
	return self:_scheduleTarget(matchId, targetId, target.SpreadDelaySeconds)
end

function WildfireSpreadService:_scheduleTarget(matchId: string, targetId: string, remainingSeconds: number)
	local match = self._matches[matchId]
	if match == nil or match.IsPaused == true or self._destroyed then return false end
	local entry = match.PendingSpreads[targetId]
	if entry == nil then return false end
	local now = self._clock()
	if not finite(now) or not finite(remainingSeconds) or remainingSeconds < 0 then
		self:_recordRecoveryError(matchId, targetId, "WildfireScheduleClockOrDelayInvalid")
		return false
	end
	entry.DueAt = now + remainingSeconds
	local generation = match.ScheduleGeneration
	local scheduleOk, scheduleError = pcall(self._scheduleDelay, remainingSeconds, function()
		local current = self._matches[matchId]
		if self._destroyed or current == nil or current.IsPaused == true
			or current.ScheduleGeneration ~= generation
			or current.PendingSpreads[targetId] ~= entry then
			return
		end

		local target = current.Regions[targetId]
		if target == nil or target.Instance.Parent == nil then
			self:_recordRecoveryError(matchId, targetId, "WildfireTargetRegionUnavailable")
			return
		end
		if target.Instance:GetAttribute("FirebreakActive") == true
			or target.Instance:GetAttribute("RuinedSeasonFuelConsumed") == true then
			current.PendingSpreads[targetId] = nil
			current.SpreadLedger[targetId] = nil
			current.RecoveryErrors[targetId] = nil
			return
		end

		local sourceOk, sourceStatus, latestSource, sourceReason = pcall(
			self._hazards.GetHazardStatus, self._hazards, matchId, entry.SourceEffectId
		)
		if not sourceOk or sourceStatus ~= "Succeeded" or typeof(latestSource) ~= "table" then
			if not sourceOk or sourceStatus == "Pending" or sourceStatus == "Unavailable" then
				self:_retrySpread(matchId, targetId, entry, sourceReason or "WildfireSourceStatusUnavailable")
			else
				current.PendingSpreads[targetId] = nil
				current.SpreadLedger[targetId] = nil
				current.RecoveryErrors[targetId] = nil
			end
			return
		end

		if latestSource.State ~= "Active" or not finite(latestSource.ExpiresAt)
			or latestSource.ExpiresAt <= self._clock() then
			if entry.EffectId ~= nil and entry.PayloadFingerprint ~= nil then
				local ownOk, ownStatus, _, ownReason = pcall(
					self._hazards.GetHazardStatus, self._hazards, matchId, entry.EffectId
				)
				if ownOk and ownStatus == "Succeeded" then
					self:_completeSpread(matchId, targetId, entry)
					return
				elseif ownOk and ownStatus == "Pending" then
					if typeof(self._hazards.ReconcilePendingHazard) == "function" then
						local reconcileOk, reconcileStatus, _, reconcileReason = pcall(
							self._hazards.ReconcilePendingHazard, self._hazards, matchId, entry.EffectId,
							"WildfireSourceExpired"
						)
						if not reconcileOk or (reconcileStatus ~= "Succeeded" and reconcileStatus ~= "AlreadyReconciled") then
							self:_recordRecoveryError(matchId, targetId,
								reconcileReason or ownReason or "WildfireSpreadOutcomeUncertainAfterSourceExpiry")
							return
						end
					else
						self:_recordRecoveryError(matchId, targetId, ownReason or "WildfireSpreadOutcomeUncertainAfterSourceExpiry")
						return
					end
				elseif not ownOk or ownStatus == "Unavailable" then
					self:_recordRecoveryError(matchId, targetId, "WildfireSpreadStatusUnavailableAfterSourceExpiry")
					return
				end
			end
			current.PendingSpreads[targetId] = nil
			current.SpreadLedger[targetId] = nil
			current.RecoveryErrors[targetId] = nil
			return
		end

		local regionOk, regionStatus, regionSnapshot, regionReason = pcall(
			self._hazards.GetRegionHazardSnapshot, self._hazards, matchId, current.MapVersion, targetId
		)
		if not regionOk or regionStatus ~= "Succeeded" or typeof(regionSnapshot) ~= "table" then
			if not regionOk or regionStatus == "Pending" or regionStatus == "Unavailable" then
				self:_retrySpread(matchId, targetId, entry, regionReason or "WildfireRegionSnapshotUnavailable")
			else
				self:_recordRecoveryError(matchId, targetId, regionReason or "WildfireRegionIdentityConflict")
			end
			return
		end
		for _, active in ipairs(regionSnapshot.Effects or {}) do
			if typeof(active) == "table" and active.HazardType == "SpotIgnition"
				and active.State == "Active" then
				self:_completeSpread(matchId, targetId, entry)
				return
			end
		end

		if entry.EffectId ~= nil and entry.PayloadFingerprint ~= nil then
			local ownOk, ownStatus, _, ownReason = pcall(
				self._hazards.GetHazardStatus, self._hazards, matchId, entry.EffectId
			)
			if not ownOk then
				self:_retrySpread(matchId, targetId, entry, "WildfireOwnEffectStatusCallFailed")
				return
			elseif ownStatus == "Succeeded" then
				self:_completeSpread(matchId, targetId, entry)
				return
			elseif ownStatus == "Pending" then
				if typeof(self._hazards.ReconcilePendingHazard) == "function" then
					local reconcileOk, reconcileStatus, _, reconcileReason = pcall(
						self._hazards.ReconcilePendingHazard, self._hazards, matchId, entry.EffectId,
						"WildfireSpreadRetry"
					)
					if not reconcileOk or (reconcileStatus ~= "Succeeded" and reconcileStatus ~= "AlreadyReconciled") then
						self:_recordRecoveryError(matchId, targetId,
							reconcileReason or ownReason or "WildfireOwnEffectOutcomeUncertain")
						return
					end
					local rereadOk, rereadStatus, _, rereadReason = pcall(
						self._hazards.GetHazardStatus, self._hazards, matchId, entry.EffectId
					)
					if not rereadOk or rereadStatus ~= "Rejected" then
						self:_recordRecoveryError(matchId, targetId, rereadReason or "WildfireReconcileStatusInvalid")
						return
					end
				else
					self:_recordRecoveryError(matchId, targetId, ownReason or "WildfireOwnEffectOutcomeUncertain")
					return
				end
			elseif ownStatus == "Unavailable" then
				self:_retrySpread(matchId, targetId, entry, ownReason or "WildfireOwnEffectStatusUnavailable")
				return
			elseif ownStatus == "Conflict" then
				self:_recordRecoveryError(matchId, targetId, ownReason or "WildfireOwnEffectIdentityConflict")
				return
			end
			-- Rejected/EffectNotFound proves this stable ID has no committed row.
		end

		if entry.PayloadFingerprint == nil then
			if not nonEmpty(entry.EffectId) then
				self:_recordRecoveryError(matchId, targetId, "WildfireSpreadOperationIdentityMissing")
				return
			end
			entry.ExpiresAt = latestSource.ExpiresAt
			entry.PayloadFingerprint = self._hazards.CreateEffectFingerprint(
				matchId, "CinderlineRidge", current.MapVersion,
				"WILDFIRE_SPOT_IGNITION", targetId, "Active", entry.ExpiresAt
			)
		elseif entry.ExpiresAt ~= latestSource.ExpiresAt then
			self:_recordRecoveryError(matchId, targetId, "WildfireSourceExpiryChangedAfterIntent")
			return
		end

		entry.AttemptCount = (entry.AttemptCount or 0) + 1
		local applyOk, applied, _, applyReason = pcall(
			self._hazards.ApplyHazard,
			self._hazards,
			matchId,
			{
				EffectId = entry.EffectId,
				MatchId = matchId,
				MapId = "CinderlineRidge",
				MapVersion = current.MapVersion,
				EffectDefinitionId = "WILDFIRE_SPOT_IGNITION",
				TargetId = targetId,
				State = "Active",
				ExpiresAt = entry.ExpiresAt,
				PayloadFingerprint = entry.PayloadFingerprint,
			}
		)
		if not applyOk then
			self:_retrySpread(matchId, targetId, entry, "WildfireApplyCallFailed")
		elseif applied == "Succeeded" or applied == "AlreadyApplied" then
			self:_completeSpread(matchId, targetId, entry)
		elseif applied == "Pending" and applyReason == "MatchPaused" then
			self:_retrySpread(matchId, targetId, entry, "MatchPaused")
		elseif applied == "Unavailable" then
			self:_retrySpread(matchId, targetId, entry, applyReason or "WildfireHazardServiceUnavailable")
		elseif applied == "Pending" then
			if typeof(self._hazards.ReconcilePendingHazard) == "function" then
				local reconcileOk, reconcileStatus, _, reconcileReason = pcall(
					self._hazards.ReconcilePendingHazard, self._hazards, matchId, entry.EffectId,
					"WildfireUncertainApply"
				)
				if reconcileOk and (reconcileStatus == "Succeeded" or reconcileStatus == "AlreadyReconciled") then
					self:_retrySpread(matchId, targetId, entry, "WildfireApplySafelyReverted")
				else
					self:_recordRecoveryError(matchId, targetId,
						reconcileReason or applyReason or "WildfireApplyOutcomeUncertain")
				end
			else
				self:_recordRecoveryError(matchId, targetId, applyReason or "WildfireApplyOutcomeUncertain")
			end
		elseif applied == "Conflict" then
			local checkOk, checkStatus, checkSnapshot = pcall(
				self._hazards.GetRegionHazardSnapshot, self._hazards, matchId, current.MapVersion, targetId
			)
			local foundMatching = false
			if checkOk and checkStatus == "Succeeded" and typeof(checkSnapshot) == "table" then
				for _, active in ipairs(checkSnapshot.Effects or {}) do
					if typeof(active) == "table" and active.HazardType == "SpotIgnition"
						and active.State == "Active" then
						foundMatching = true
						break
					end
				end
			end
			if foundMatching then
				self:_completeSpread(matchId, targetId, entry)
			else
				self:_recordRecoveryError(matchId, targetId, applyReason or "WildfireEffectIdentityConflict")
			end
		else
			self:_recordRecoveryError(matchId, targetId, applyReason or applied or "WildfireSpreadRejected")
		end
	end)
	if not scheduleOk then
		self:_recordRecoveryError(matchId, targetId, "WildfireSpreadScheduleFailed:" .. tostring(scheduleError))
		return false
	end
	match.RecoveryErrors[targetId] = nil
	return true
end

function WildfireSpreadService:SetMatchPaused(matchId: string, paused: boolean)
	if self._destroyed then return false, "ServiceUnavailable" end
	if typeof(paused) ~= "boolean" then return false, "InvalidPauseState" end
	local match = self._matches[matchId]
	if match == nil then return false, "WildfireNotInitialized" end
	if match.IsPaused == paused then return true, nil end
	local now = self._clock()
	if not finite(now) then return false, "WildfireClockUnavailable" end
	if paused then
		match.IsPaused = true
		match.PausedAt = now
		match.ScheduleGeneration += 1
		for _, entry in pairs(match.PendingSpreads) do
			entry.RemainingSeconds = math.max(0, entry.DueAt - now)
		end
		return true, nil
	end
	local pausedAt = match.PausedAt
	if not finite(pausedAt) or now < pausedAt then return false, "WildfirePauseClockInvalid" end
	match.IsPaused = false
	match.PausedAt = nil
	match.ScheduleGeneration += 1
	for targetId, entry in pairs(match.PendingSpreads) do
		local remaining = entry.RemainingSeconds
		if not finite(remaining) then remaining = math.max(0, entry.DueAt - pausedAt) end
		entry.RemainingSeconds = nil
		self:_scheduleTarget(matchId, targetId, remaining)
	end
	return true, nil
end

function WildfireSpreadService:_scheduleNeighbors(matchId: string, sourceEffect: any)
	local match = self._matches[matchId]
	if match == nil or match.IsPaused == true or self._destroyed then return end
	local sourceRegion = match.Regions[sourceEffect.RegionId]
	if sourceRegion == nil then return end
	for _, targetId in ipairs(sourceRegion.Neighbors) do
		local target = match.Regions[targetId]
		if target ~= nil and target.FuelLoad > 0
			and target.Instance:GetAttribute("FirebreakActive") ~= true
			and target.Instance:GetAttribute("RuinedSeasonFuelConsumed") ~= true
			and match.SpreadLedger[targetId] ~= true and match.PendingSpreads[targetId] == nil then
			local idOk, operationId = pcall(function() return self._http:GenerateGUID(false) end)
			if not idOk or not nonEmpty(operationId) or #operationId > 128 then
				self:_recordRecoveryError(matchId, targetId, "WildfireSpreadOperationIdentityUnavailable")
				continue
			end
			match.SpreadLedger[targetId] = true
			match.PendingSpreads[targetId] = {
				SourceEffectId = sourceEffect.EffectId,
				OperationId = operationId,
				EffectId = operationId,
				PayloadFingerprint = nil,
				RemainingSeconds = target.SpreadDelaySeconds,
				DueAt = self._clock() + target.SpreadDelaySeconds,
				AttemptCount = 0,
			}
			self:_scheduleTarget(matchId, targetId, target.SpreadDelaySeconds)
		end
	end
end

function WildfireSpreadService:GetReadiness(matchId: string)
	local match = self._matches[matchId]
	if self._destroyed or match == nil then return false, "WildfireNotInitialized" end
	local errorCount, pendingCount = 0, 0
	for _ in pairs(match.RecoveryErrors) do errorCount += 1 end
	for _ in pairs(match.PendingSpreads) do pendingCount += 1 end
	local snapshot = {
		MatchId = matchId,
		MapVersion = match.MapVersion,
		PendingSpreadCount = pendingCount,
		RecoveryErrorCount = errorCount,
		RecoveryErrors = table.clone(match.RecoveryErrors),
	}
	if errorCount > 0 then return false, snapshot, "WildfireRecoveryRequired" end
	return true, snapshot, nil
end

function WildfireSpreadService:DestroyMatch(matchId: string)
	local match = self._matches[matchId]
	if match == nil then return true, nil end
	for targetId, entry in pairs(match.PendingSpreads) do
		if entry.EffectId ~= nil and entry.PayloadFingerprint ~= nil then
			local callOk, status, _, reason = pcall(
				self._hazards.GetHazardStatus, self._hazards, matchId, entry.EffectId
			)
			if (not callOk or status == "Pending" or status == "Unavailable")
				and typeof(self._hazards.ReconcilePendingHazard) == "function" then
				local reconcileOk, reconcileStatus, _, reconcileReason = pcall(
					self._hazards.ReconcilePendingHazard,
					self._hazards,
					matchId,
					entry.EffectId,
					"WildfireMatchTeardown"
				)
				if not reconcileOk or (reconcileStatus ~= "Succeeded" and reconcileStatus ~= "AlreadyReconciled") then
					return false, reconcileReason or reason or "WildfireSpreadOutcomeUncertain:" .. targetId
				end
				status = "Rejected"
			elseif not callOk or status == "Pending" or status == "Unavailable" then
				return false, reason or "WildfireSpreadOutcomeUncertain:" .. targetId
			elseif status == "Conflict" then
				return false, reason or "WildfireSpreadIdentityConflict:" .. targetId
			elseif status ~= "Succeeded" and status ~= "Rejected" then
				return false, reason or "WildfireSpreadReconciliationRequired:" .. targetId
			end
		end
	end
	match.ScheduleGeneration += 1
	if match.Connection ~= nil then match.Connection:Disconnect() end
	for _, region in pairs(match.Regions) do
		if region.Instance.Parent ~= nil then region.Instance:SetAttribute("RuinedSeasonFuelConsumed", nil) end
	end
	self._matches[matchId] = nil
	return true, nil
end

function WildfireSpreadService:Destroy()
	if self._destroyed then return true end
	local matchIds = {}
	for matchId in pairs(self._matches) do table.insert(matchIds, matchId) end
	table.sort(matchIds)
	for _, matchId in ipairs(matchIds) do
		local destroyed, reason = self:DestroyMatch(matchId)
		if not destroyed then return false, reason end
	end
	self._destroyed = true
	return true, nil
end

return WildfireSpreadService
