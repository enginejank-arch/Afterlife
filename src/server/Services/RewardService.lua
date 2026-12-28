--!strict
-- RUINED SEASON | RewardService
-- Delivers immutable grant envelopes from MatchResultsRepository into leased
-- player profiles. GrantId + payload fingerprint make cross-server replay safe.

local RewardService = {}
RewardService.__index = RewardService

function RewardService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.PlayerDataService ~= nil, "PlayerDataServiceRequired")
	assert(dependencies.Repository ~= nil, "MatchResultsRepositoryRequired")
	assert(dependencies.ProfileSessionService ~= nil, "ProfileSessionServiceRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	local self = setmetatable({}, RewardService)
	self._playerData = dependencies.PlayerDataService
	self._repository = dependencies.Repository
	self._profiles = dependencies.ProfileSessionService
	self._players = dependencies.Players
	self._http = dependencies.HttpService
	self._logger = dependencies.Logger
	self._connections = {}
	self._retryScheduled = {}
	self._destroyed = false
	return self
end

function RewardService:_log(eventName: string, details: any?)
	if typeof(self._logger) == "function" then
		task.defer(function() pcall(self._logger, "RewardService", eventName, details) end)
	end
end

function RewardService:_scheduleRetry(matchId: string, userId: number)
	local key = matchId .. ":" .. tostring(userId)
	if self._retryScheduled[key] or self._destroyed then return end
	self._retryScheduled[key] = true
	task.delay(65 * (0.8 + math.random() * 0.4), function()
		self._retryScheduled[key] = nil
		if not self._destroyed then self:DispatchPendingGrants(matchId) end
	end)
end

function RewardService:_scheduleUserRetry(userId: number)
	local key = "USER_" .. tostring(userId)
	if self._retryScheduled[key] or self._destroyed then return end
	self._retryScheduled[key] = true
	task.delay(15 * (0.8 + math.random() * 0.4), function()
		self._retryScheduled[key] = nil
		if not self._destroyed then self:DispatchPendingGrantsForUser(userId) end
	end)
end

function RewardService:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if #self._connections > 0 then return false, "AlreadyStarted" end
	table.insert(self._connections, self._profiles.ProfileLoaded.Event:Connect(function(player)
		task.spawn(function() self:DispatchPendingGrantsForUser(player.UserId) end)
	end))
	for _, player in ipairs(self._players:GetPlayers()) do
		if self._profiles:IsLoaded(player) then
			task.spawn(function() self:DispatchPendingGrantsForUser(player.UserId) end)
		end
	end
	return true, nil
end

function RewardService:DispatchPendingGrants(matchId: string)
	if self._destroyed then return false, "ServiceUnavailable" end
	local status, aggregate, reason = self._repository:GetResult(matchId)
	if status ~= "Found" or aggregate == nil then self:_scheduleRetry(matchId, 0); return false, reason or status end
	local grantIds = {}
	for grantId in pairs(aggregate.GrantDeliveryLedger or {}) do table.insert(grantIds, grantId) end
	table.sort(grantIds)
	local pending = 0
	for _, grantId in ipairs(grantIds) do
		local currentStatus, current = self._repository:GetResult(matchId)
		if currentStatus ~= "Found" or current == nil then pending += 1; continue end
		local entry = current.GrantDeliveryLedger[grantId]
		if entry == nil then
			pending += 1
			self:_scheduleRetry(matchId, 0)
			continue
		end
		if entry.State == "Applied" then
			self._repository:MarkGrantApplied(
				matchId, grantId, entry.ClaimIdentity or "ALREADY_APPLIED",
				entry.ProfileRevision or 0, current.RecordRevision
			)
			continue
		end
		if entry.State == "Conflict" then
			self._repository:MarkGrantConflict(
				matchId, grantId, entry.LastReason or "GrantConflict", current.RecordRevision
			)
			continue
		end
		local player = self._players:GetPlayerByUserId(entry.UserId)
		if player == nil or player.Parent ~= self._players or not self._profiles:IsLoaded(player) then
			pending += 1
			continue
		end
		local claimIdentity = self._http:GenerateGUID(false)
		local claimStatus, claim = self._repository:ClaimGrant(
			matchId, grantId, claimIdentity, current.RecordRevision
		)
		if claimStatus ~= "Claimed" or claim == nil then
			if claimStatus ~= "Applied" then
				pending += 1
				if claimStatus == "AlreadyClaimed" or claimStatus == "Pending" then
					self:_scheduleRetry(matchId, entry.UserId)
				end
			end
			continue
		end
		local grant = claim.Grant
		local applied, applyReason = self._playerData:GrantRewardTransaction(
			grant.UserId, grant.GrantId, grant.Payload
		)
		if not applied then
			if applyReason == "TransactionConflict" then
				self._repository:MarkGrantConflict(
					matchId, grantId, "ProfileGrantFingerprintConflict", claim.Aggregate.RecordRevision
				)
			else
				pending += 1
				self:_scheduleRetry(matchId, grant.UserId)
				self:_log("GrantApplyPending", { MatchId = matchId, GrantId = grantId, Reason = applyReason })
			end
			continue
		end
		local profile = self._playerData:GetProfile(grant.UserId)
		local profileRevision = if profile then profile.Revision else 0
		local marked, _, markReason = self._repository:MarkGrantApplied(
			matchId, grantId, claimIdentity, profileRevision, claim.Aggregate.RecordRevision
		)
		if marked ~= "Applied" and marked ~= "AlreadyApplied" then
			pending += 1
			self:_scheduleRetry(matchId, grant.UserId)
			self:_log("GrantLedgerAcknowledgementPending", { MatchId = matchId, GrantId = grantId, Reason = markReason })
		end
	end
	return true, { MatchId = matchId, Pending = pending }, nil
end

function RewardService:DispatchPendingGrantsForUser(userId: number)
	if self._destroyed then return false, "ServiceUnavailable" end
	local matches, reason = self._repository:GetPendingGrantMatchIds(userId)
	if typeof(matches) ~= "table" then self:_scheduleUserRetry(userId); return false, reason or "Pending" end
	for _, matchId in ipairs(matches) do self:DispatchPendingGrants(matchId) end
	return true, nil
end

-- Compatibility entry point. The result must already be finalized; reward
-- values are never recalculated here.
function RewardService:AwardMatchRewards(matchId: string, _outcome: string, _snapshot: any)
	local ok, _, reason = self:DispatchPendingGrants(matchId)
	return ok, reason
end

function RewardService:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	for _, connection in ipairs(self._connections) do connection:Disconnect() end
	table.clear(self._connections)
	return true
end

return RewardService
