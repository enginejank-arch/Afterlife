--!strict
-- RUINED_SEASON | TransferAttemptCorrelation
-- Builds and validates durable, attempt-scoped teleport failure correlation.
-- TeleportData is only a correlation hint; the repository record remains authoritative.

local TransferAttemptCorrelation = {}

local function isInteger(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and value % 1 == 0
end

local function userKey(userId: number): string
	return tostring(userId)
end

function TransferAttemptCorrelation.BuildTeleportData(record: any, transferKind: string): any?
	if typeof(record) ~= "table"
		or typeof(record.MatchId) ~= "string" or record.MatchId == ""
		or typeof(record.LobbyId) ~= "string" or record.LobbyId == ""
		or typeof(record.StartToken) ~= "string" or record.StartToken == ""
		or not isInteger(record.PlaceId) or record.PlaceId <= 0
		or not isInteger(record.LaunchAttempts) or record.LaunchAttempts <= 0
		or typeof(record.RosterUserIds) ~= "table"
		or (transferKind ~= "Launch" and transferKind ~= "Retry") then
		return nil
	end

	local attemptNumbers = {}
	local retries = if typeof(record.RetryAttempts) == "table" then record.RetryAttempts else {}
	local seen = {}
	for _, userId in ipairs(record.RosterUserIds) do
		if not isInteger(userId) or userId <= 0 or seen[userId] then
			return nil
		end
		seen[userId] = true
		local attemptNumber = retries[userKey(userId)] or 0
		if not isInteger(attemptNumber) or attemptNumber < 0 then
			return nil
		end
		attemptNumbers[userKey(userId)] = attemptNumber
	end

	return {
		MatchId = record.MatchId,
		LobbyId = record.LobbyId,
		StartToken = record.StartToken,
		PlaceId = record.PlaceId,
		TransferKind = transferKind,
		LaunchAttemptNumber = record.LaunchAttempts,
		PlayerAttemptNumbers = attemptNumbers,
	}
end

function TransferAttemptCorrelation.MatchesArrival(record: any, teleportData: any, userId: number): boolean
	if typeof(record) ~= "table" or typeof(teleportData) ~= "table"
		or not isInteger(userId) or userId <= 0
		or teleportData.MatchId ~= record.MatchId
		or teleportData.LobbyId ~= record.LobbyId
		or teleportData.StartToken ~= record.StartToken
		or teleportData.PlaceId ~= record.PlaceId
		or teleportData.LaunchAttemptNumber ~= record.LaunchAttempts
		or typeof(teleportData.PlayerAttemptNumbers) ~= "table"
		or (record.State ~= "LaunchRequested" and record.State ~= "Launched"
			and record.State ~= "Pending" and record.State ~= "NotLaunched" and record.State ~= "Completed") then
		return false
	end

	local isRosterMember = false
	for _, rosterUserId in ipairs(record.RosterUserIds or {}) do
		if rosterUserId == userId then
			isRosterMember = true
			break
		end
	end
	if not isRosterMember then return false end

	local key = userKey(userId)
	local expectedAttempt = teleportData.PlayerAttemptNumbers[key]
	local currentAttempts = if typeof(record.RetryAttempts) == "table" then record.RetryAttempts[key] or 0 else 0
	if not isInteger(expectedAttempt) or expectedAttempt < 0
		or not isInteger(currentAttempts) or currentAttempts < 0
		or expectedAttempt ~= currentAttempts then
		return false
	end

	-- A verified arrival remains valid on duplicate delivery even though its
	-- successful acknowledgement cleared the retry lease from the record.
	local alreadyArrived = typeof(record.Arrivals) == "table" and record.Arrivals[key] == true
	if not alreadyArrived then
		if teleportData.TransferKind == "Retry" then
			local retryLease = if typeof(record.RetryingUserIds) == "table"
				then record.RetryingUserIds[key]
				else nil
			if typeof(retryLease) ~= "table" or retryLease.Attempt ~= expectedAttempt then
				return false
			end
		elseif teleportData.TransferKind ~= "Launch" then
			return false
		end
	elseif teleportData.TransferKind ~= "Launch" and teleportData.TransferKind ~= "Retry" then
		return false
	end

	return true
end

function TransferAttemptCorrelation.MatchesFailure(record: any, teleportData: any, userId: number): boolean
	if typeof(record) ~= "table" or typeof(teleportData) ~= "table"
		or not isInteger(userId) or userId <= 0
		or teleportData.MatchId ~= record.MatchId
		or teleportData.LobbyId ~= record.LobbyId
		or teleportData.StartToken ~= record.StartToken
		or teleportData.PlaceId ~= record.PlaceId
		or teleportData.LaunchAttemptNumber ~= record.LaunchAttempts
		or typeof(teleportData.PlayerAttemptNumbers) ~= "table"
		or (record.State ~= "LaunchRequested" and record.State ~= "Launched"
			and record.State ~= "Pending" and record.State ~= "NotLaunched") then
		return false
	end

	local isRosterMember = false
	for _, rosterUserId in ipairs(record.RosterUserIds or {}) do
		if rosterUserId == userId then
			isRosterMember = true
			break
		end
	end
	if not isRosterMember then
		return false
	end

	local key = userKey(userId)
	local expectedAttempt = teleportData.PlayerAttemptNumbers[key]
	local currentAttempts = if typeof(record.RetryAttempts) == "table" then record.RetryAttempts[key] or 0 else 0
	if not isInteger(expectedAttempt) or expectedAttempt < 0
		or not isInteger(currentAttempts) or currentAttempts < 0
		or expectedAttempt ~= currentAttempts then
		return false
	end

	-- Arrival is monotonic and dominates any delayed failure callback.
	if typeof(record.Arrivals) == "table" and record.Arrivals[key] == true then
		return false
	end

	if teleportData.TransferKind == "Retry" then
		local retryLease = if typeof(record.RetryingUserIds) == "table"
			then record.RetryingUserIds[key]
			else nil
		if typeof(retryLease) ~= "table" or retryLease.Attempt ~= expectedAttempt then
			return false
		end
	elseif teleportData.TransferKind ~= "Launch" then
		return false
	end

	return true
end

return TransferAttemptCorrelation
