--!strict
-- RUINED SEASON | RewardService
-- Delivers only immutable grants already committed to MatchResultsRepository.
local RewardService = {}
RewardService.__index = RewardService

function RewardService:_readResult(matchId: string)
	if typeof(self._repository.GetResultFresh) == "function" then
		return self._repository:GetResultFresh(matchId)
	end
	return self._repository:GetResult(matchId)
end
function RewardService.new(d: any)
	assert(typeof(d) == "table", "DependenciesRequired")
	assert(d.Repository ~= nil, "MatchResultsRepositoryRequired")
	assert(d.PlayerDataService ~= nil, "PlayerDataServiceRequired")
	assert(d.Players ~= nil, "PlayersRequired")
	assert(d.ProfileSessionService ~= nil, "ProfileSessionServiceRequired")
	assert(d.HttpService ~= nil, "HttpServiceRequired")
	assert(typeof(d.ScheduleRetry) == "function", "RewardRetrySchedulerRequired")
	local self = setmetatable({
		_repository = d.Repository, _playerData = d.PlayerDataService, _players = d.Players,
		_profiles = d.ProfileSessionService, _http = d.HttpService,
		_activeMatchId = nil, _destroyed = false,
		_scheduleRetry = d.ScheduleRetry, _retryAttempts = {}, _retryScheduled = {},
	}, RewardService)
	self._profileConnection = self._profiles.ProfileLoaded.Event:Connect(function()
		local matchId = self._activeMatchId
		if matchId ~= nil then task.spawn(function() self:DeliverPending(matchId) end) end
	end)
	return self
end
function RewardService:SetActiveMatch(matchId: string)
	if self._destroyed then return false, "ServiceUnavailable" end
	if typeof(matchId) ~= "string" or matchId == "" then return false, "InvalidMatchId" end
	self._activeMatchId = matchId
	return true, nil
end
function RewardService:DeliverPending(matchId: string)
	if self._destroyed then return "Unavailable", nil, "ServiceUnavailable" end
	if typeof(matchId) ~= "string" or matchId == "" then return "Invalid", nil, "InvalidMatchId" end
	local readStatus, aggregate, readReason = self:_readResult(matchId)
	if readStatus ~= "Found" or aggregate == nil then return readStatus, nil, readReason end

	-- Validate the immutable plan against every durable delivery/return ledger
	-- before dispatch. Never deliver from a malformed or partially mismatched
	-- aggregate merely because the individual grant entry happens to exist.
	if typeof(self._repository.ReconcileAggregate) == "function" then
		local reconcileOk, reconcileStatus, _, reconcileReason = pcall(function()
			return self._repository:ReconcileAggregate(matchId)
		end)
		if not reconcileOk then return "Pending", nil, "AggregateReconciliationUnavailable" end
		if reconcileStatus == "Pending" or reconcileStatus == "Unavailable" then
			return "Pending", nil, reconcileReason or reconcileStatus
		end
		if reconcileStatus ~= "Reconciled" then
			return "RecoveryRequired", nil, reconcileReason or reconcileStatus
		end
	end

	local summary = { MatchId = matchId, Applied = 0, Pending = 0, Conflict = 0, SkippedOffline = 0 }
	for _, grant in ipairs(aggregate.RewardPlan.Grants or {}) do
		local latestStatus, latest = self:_readResult(matchId)
		if latestStatus ~= "Found" or latest == nil then summary.Pending += 1; continue end
		local entry = latest.GrantDeliveryLedger and latest.GrantDeliveryLedger[grant.GrantId]
		if entry == nil then summary.Conflict += 1; continue end
		if entry.State == "Applied" then summary.Applied += 1; continue end
		if entry.State == "Conflict" or entry.State == "RecoveryRequired" then summary.Conflict += 1; continue end
		local player = self._players:GetPlayerByUserId(grant.UserId)
		if player == nil then summary.SkippedOffline += 1; summary.Pending += 1; continue end
		if not self._profiles:IsLoaded(player) then summary.Pending += 1; continue end
		local claimIdentity = self._http:GenerateGUID(false)
		if typeof(claimIdentity) ~= "string" or claimIdentity == "" then summary.Pending += 1; continue end
		local claimStatus, claimed = self._repository:ClaimGrant(matchId, grant.GrantId, claimIdentity, latest.RecordRevision)
		if claimStatus == "Applied" then summary.Applied += 1; continue end
		if claimStatus ~= "Claimed" or claimed == nil then summary.Pending += 1; continue end
		local claimedEntry = claimed.GrantDeliveryLedger and claimed.GrantDeliveryLedger[grant.GrantId]
		if claimedEntry == nil or claimedEntry.ClaimIdentity ~= claimIdentity then summary.Pending += 1; continue end
		local applied, profileRevision, applyReason = self._playerData:ApplyDurableRewardGrant(player, grant)
		if not applied then
			if applyReason == "DurableGrantFingerprintConflict" then
				local status, current = self:_readResult(matchId)
				if status == "Found" and current ~= nil then self._repository:MarkGrantConflict(matchId, grant.GrantId, applyReason, current.RecordRevision) end
				summary.Conflict += 1
			else summary.Pending += 1 end
			continue
		end
		local markStatus = self._repository:MarkGrantApplied(matchId, grant.GrantId, claimIdentity, profileRevision, claimed.RecordRevision)
		if markStatus == "Applied" or markStatus == "AlreadyApplied" then summary.Applied += 1 else summary.Pending += 1 end
	end
	if summary.Conflict > 0 then return "RecoveryRequired", summary, nil end
	if summary.Pending > 0 then
		if not self._retryScheduled[matchId] then
			local attempt = (self._retryAttempts[matchId] or 0) + 1
			self._retryAttempts[matchId] = attempt
			local scheduledOk, scheduled = pcall(self._scheduleRetry, matchId, attempt, function()
				self._retryScheduled[matchId] = nil
				if not self._destroyed then self:DeliverPending(matchId) end
			end)
			self._retryScheduled[matchId] = scheduledOk and scheduled == true
		end
		return "Pending", summary, nil
	end
	self._retryAttempts[matchId] = nil
	self._retryScheduled[matchId] = nil
	return "Complete", summary, nil
end
function RewardService:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	self._activeMatchId = nil
	table.clear(self._retryAttempts)
	table.clear(self._retryScheduled)
	if self._profileConnection then self._profileConnection:Disconnect() end
	return true
end
return RewardService
