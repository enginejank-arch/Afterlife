--!strict
-- RUINED SEASON | ReturnTransferBackend
-- TeleportService adapter for already-approved return destinations.
-- It never chooses a destination or builds private/reserved-server options by default.

local Backend = {}
Backend.__index = Backend

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end
local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

function Backend.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.TeleportService ~= nil, "TeleportServiceRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(typeof(dependencies.BuildTeleportOptions) == "function", "ReturnTeleportOptionsFactoryRequired")
	assert(typeof(dependencies.ClassifyFailure) == "function", "ReturnTeleportFailureClassifierRequired")
	local self = setmetatable({
		_teleport = dependencies.TeleportService,
		_players = dependencies.Players,
		_buildOptions = dependencies.BuildTeleportOptions,
		_classifyFailure = dependencies.ClassifyFailure,
		_attemptsByUserId = {},
		_destroyed = false,
	}, Backend)
	self._failureConnection = self._teleport.TeleportInitFailed:Connect(function(
		player, teleportResult, errorMessage, placeId, teleportOptions
	)
		if player == nil or not positiveInteger(player.UserId) then return end
		local attempt = self._attemptsByUserId[player.UserId]
		if attempt == nil or attempt.PlaceId ~= placeId or teleportOptions ~= attempt.TeleportOptions then return end
		local dataOk, eventData = pcall(function() return teleportOptions:GetTeleportData() end)
		if not dataOk or typeof(eventData) ~= "table"
			or eventData.MatchId ~= attempt.MatchId
			or eventData.ReturnId ~= attempt.ReturnId
			or eventData.ReturnAttemptId ~= attempt.ReturnAttemptId then return end
		local ok, failureClass = pcall(self._classifyFailure, teleportResult, errorMessage, attempt.Context)
		if ok and nonEmpty(failureClass) then
			attempt.State = "Failed"
			attempt.FailureClass = failureClass
		else
			attempt.State = "Unknown"
		end
	end)
	return self
end

function Backend:LaunchReturn(player: any, context: any)
	if self._destroyed then return "Unavailable", "ServiceUnavailable" end
	if player == nil or typeof(context) ~= "table" or not positiveInteger(context.UserId)
		or player.UserId ~= context.UserId or self._players:GetPlayerByUserId(context.UserId) ~= player then
		return "Failed", "InvalidReturnPlayer"
	end
	if not nonEmpty(context.MatchId) or not nonEmpty(context.ResultId)
		or not nonEmpty(context.ReturnId) or not nonEmpty(context.ReturnAttemptId)
		or not nonEmpty(context.ClaimIdentity) then return "Failed", "InvalidReturnAttempt" end
	local destination = context.Destination
	if typeof(destination) ~= "table" or destination.Approved ~= true
		or not nonEmpty(destination.PolicyVersion) or not positiveInteger(destination.DestinationPlaceId) then
		return "Failed", "ReturnDestinationNotApproved"
	end

	local optionsOk, options = pcall(self._buildOptions, destination, context)
	if not optionsOk or options == nil or typeof(options.SetTeleportData) ~= "function" then
		return "Failed", "ReturnTeleportOptionsUnavailable"
	end
	local teleportData = {
		MatchId = context.MatchId,
		ResultId = context.ResultId,
		ReturnId = context.ReturnId,
		UserId = context.UserId,
		ReturnAttemptId = context.ReturnAttemptId,
		DestinationPolicyVersion = destination.PolicyVersion,
	}
	local dataOk = pcall(function() options:SetTeleportData(teleportData) end)
	if not dataOk then return "Failed", "ReturnTeleportDataRejected" end

	local active = {
		MatchId = context.MatchId,
		ResultId = context.ResultId,
		ReturnId = context.ReturnId,
		ReturnAttemptId = context.ReturnAttemptId,
		ClaimIdentity = context.ClaimIdentity,
		PlaceId = destination.DestinationPlaceId,
		TeleportOptions = options,
		State = "Starting",
		Context = context,
	}
	self._attemptsByUserId[context.UserId] = active
	local launched, launchError = pcall(function()
		self._teleport:TeleportAsync(destination.DestinationPlaceId, { player }, options)
	end)
	if launched then
		active.State = "Accepted"
		return "Accepted", nil
	end

	local classifyOk, failureClass = pcall(self._classifyFailure, "ImmediateFailure", launchError, context)
	if classifyOk and nonEmpty(failureClass) then
		active.State = "Failed"
		active.FailureClass = failureClass
		return "Failed", failureClass
	end
	active.State = "Unknown"
	return "Pending", "ReturnLaunchOutcomeUnknown"
end

function Backend:ReconcileReturnAttempt(context: any)
	if self._destroyed then return "Unknown", nil end
	if typeof(context) ~= "table" or not positiveInteger(context.UserId)
		or not nonEmpty(context.ReturnAttemptId) then return "Unknown", nil end
	local active = self._attemptsByUserId[context.UserId]
	if active == nil or active.MatchId ~= context.MatchId
		or active.ReturnId ~= context.ReturnId or active.ReturnAttemptId ~= context.ReturnAttemptId
		or active.ClaimIdentity ~= context.ClaimIdentity then
		return "Unknown", nil
	end
	if active.State == "Accepted" then return "Launched", nil end
	if active.State == "Failed" and nonEmpty(active.FailureClass) then return "NotLaunched", active.FailureClass end
	return "Unknown", nil
end

function Backend:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	if self._failureConnection then self._failureConnection:Disconnect() end
	table.clear(self._attemptsByUserId)
	return true
end

return Backend
