--!strict
-- AFTERLIFE | ObjectiveService
-- Server-owned objective graph and progress state. World interaction validation
-- belongs to trusted map/gameplay adapters before they call UpdateProgress.

local ObjectiveService = {}
ObjectiveService.__index = ObjectiveService

local MapCatalog = require(script.Parent:WaitForChild("MapCatalog"))

local OBJECTIVE_TYPES = table.freeze({
	Primary = true,
	Secondary = true,
	Preparation = true,
	FinalEscape = true,
	Threat = true,
})

local MAX_INTERACTIONS_PER_PLAYER = 256
local MAX_INTERACTIONS_PER_OBJECTIVE = 1024

local OBJECTIVE_STATES = table.freeze({
	Locked = true,
	Available = true,
	InProgress = true,
	Completed = true,
	Failed = true,
})

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function isPositiveInteger(value: any): boolean
	return isFiniteNumber(value) and value > 0 and value % 1 == 0
end

local function parseDependencies(value: any): {string}?
	if value == nil or value == "" then return {} end
	if typeof(value) ~= "string" or #value > 512 then return nil end
	local result = {}
	local seen = {}
	for part in string.gmatch(value, "[^,]+") do
		local id = string.gsub(part, "^%s*(.-)%s*$", "%1")
		if id == "" or #id > 64 or seen[id] then return nil end
		seen[id] = true
		table.insert(result, id)
	end
	return result
end

local function safeCopy(objective: any): any
	local contributors = {}
	for userId in pairs(objective.Contributors) do table.insert(contributors, userId) end
	table.sort(contributors)
	return {
		ObjectiveId = objective.ObjectiveId,
		MapId = objective.MapId,
		Name = objective.Name,
		Description = objective.Description,
		ObjectiveType = objective.ObjectiveType,
		State = objective.State,
		RequiredProgress = objective.RequiredProgress,
		CurrentProgress = objective.CurrentProgress,
		RequiredPlayers = objective.RequiredPlayers,
		ContributorUserIds = contributors,
		Dependencies = table.clone(objective.Dependencies),
		CreatedAt = objective.CreatedAt,
		CompletedAt = objective.CompletedAt,
		FailedAt = objective.FailedAt,
	}
end

function ObjectiveService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(dependencies.MapLoader ~= nil, "MapLoaderRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	local self = setmetatable({}, ObjectiveService)
	self._players = dependencies.Players
	self._mapLoader = dependencies.MapLoader
	self._roles = dependencies.RoleService
	self._clock = dependencies.Clock or os.time
	self._matches = {}
	self._destroyed = false
	self.ObjectiveChanged = Instance.new("BindableEvent")
	assert(typeof(self._clock) == "function", "InvalidClock")
	return self
end

function ObjectiveService:_now(): number
	return self._clock()
end

function ObjectiveService:_getMatch(matchId: string)
	local match = self._matches[matchId]
	if match == nil then return nil, "ObjectivesNotInitialized" end
	return match, nil
end

function ObjectiveService:_unlockDependents(match: any)
	for _, objective in pairs(match.Objectives) do
		if objective.State == "Locked" then
			local ready = true
			for _, dependencyId in ipairs(objective.Dependencies) do
				local dependency = match.Objectives[dependencyId]
				if dependency == nil or dependency.State ~= "Completed" then
					ready = false
					break
				end
			end
			if ready then
				objective.State = "Available"
				if objective.IsFinalEscape then
					match.ExtractionReady = true
					self.ObjectiveChanged:Fire("ExtractionReady", match.MatchId, safeCopy(objective))
				end
				self.ObjectiveChanged:Fire("Unlocked", match.MatchId, safeCopy(objective))
			end
		end
	end
end

function ObjectiveService:_failDependents(match: any, failedObjectiveId: string, visited: any?)
	local seen = visited or {}
	if seen[failedObjectiveId] then return end
	seen[failedObjectiveId] = true
	for _, objective in pairs(match.Objectives) do
		if objective.State == "Locked" then
			for _, dependencyId in ipairs(objective.Dependencies) do
				if dependencyId == failedObjectiveId then
					objective.State = "Failed"
					objective.FailedAt = self:_now()
					objective.FailureReason = "DependencyFailed"
					self.ObjectiveChanged:Fire("Failed", match.MatchId, safeCopy(objective))
					self:_failDependents(match, objective.ObjectiveId, seen)
					break
				end
			end
		end
	end
end

function ObjectiveService:InitializeObjectives(mapId: string, matchId: string)
	if self._destroyed then return false, "ServiceUnavailable" end
	if not MapCatalog.IsSupportedMap(mapId)
		or typeof(matchId) ~= "string" or matchId == "" then
		return false, "InvalidMatchIdentity"
	end
	if self._matches[matchId] ~= nil then return false, "ObjectivesAlreadyInitialized" end
	local loadedMap, loadedReason = self._mapLoader:GetLoadedMap(matchId)
	if loadedMap == nil then return false, loadedReason end
	local template, mapReason = self._mapLoader:GetTemplate(mapId)
	if template == nil then return false, mapReason end
	local definitionFolder = template:FindFirstChild("ObjectiveDefinitions")
	if definitionFolder == nil or not definitionFolder:IsA("Folder") then
		return false, "ObjectiveDefinitionsMissing"
	end

	local objectives = {}
	local finalEscapeCount = 0
	for _, definition in ipairs(definitionFolder:GetChildren()) do
		if not definition:IsA("Folder") and not definition:IsA("Configuration") then
			return false, "InvalidObjectiveDefinition"
		end
		local objectiveId = definition:GetAttribute("ObjectiveId")
		local name = definition:GetAttribute("Name")
		local description = definition:GetAttribute("Description") or ""
		local objectiveType = definition:GetAttribute("ObjectiveType")
		local requiredProgress = definition:GetAttribute("RequiredProgress")
		local requiredPlayers = definition:GetAttribute("RequiredPlayers") or 1
		local dependencies = parseDependencies(definition:GetAttribute("Dependencies"))
		local isFinalEscape = definition:GetAttribute("IsFinalEscape") == true

		if typeof(objectiveId) ~= "string" or objectiveId == "" or #objectiveId > 64
			or typeof(name) ~= "string" or name == "" or #name > 96
			or typeof(description) ~= "string" or #description > 512
			or not OBJECTIVE_TYPES[objectiveType]
			or not isFiniteNumber(requiredProgress) or requiredProgress <= 0
			or not isFiniteNumber(requiredPlayers) or requiredPlayers < 1 or requiredPlayers % 1 ~= 0
			or dependencies == nil or objectives[objectiveId] ~= nil then
			return false, "InvalidObjectiveDefinition"
		end
		if isFinalEscape or objectiveType == "FinalEscape" then
			if #dependencies == 0 then return false, "FinalEscapeMustHavePrerequisites" end
			finalEscapeCount += 1
		end
		objectives[objectiveId] = {
			ObjectiveId = objectiveId,
			MapId = mapId,
			Name = name,
			Description = description,
			ObjectiveType = objectiveType,
			State = if #dependencies == 0 then "Available" else "Locked",
			RequiredProgress = requiredProgress,
			CurrentProgress = 0,
			RequiredPlayers = requiredPlayers,
			Dependencies = dependencies,
			Contributors = {},
			ProcessedInteractionIds = {},
			ProcessedInteractionCount = 0,
			IsFinalEscape = isFinalEscape or objectiveType == "FinalEscape",
			CreatedAt = self:_now(),
			CompletedAt = nil,
			FailedAt = nil,
		}
	end
	if next(objectives) == nil then return false, "NoObjectivesDefined" end
	if finalEscapeCount ~= 1 then return false, "ExactlyOneFinalEscapeRequired" end

	for objectiveId, objective in pairs(objectives) do
		for _, dependencyId in ipairs(objective.Dependencies) do
			if dependencyId == objectiveId or objectives[dependencyId] == nil then
				return false, "InvalidObjectiveDependency"
			end
		end
	end

	local visiting = {}
	local visited = {}
	local function visit(objectiveId: string): boolean
		if visiting[objectiveId] then return false end
		if visited[objectiveId] then return true end
		visiting[objectiveId] = true
		for _, dependencyId in ipairs(objectives[objectiveId].Dependencies) do
			if not visit(dependencyId) then return false end
		end
		visiting[objectiveId] = nil
		visited[objectiveId] = true
		return true
	end
	for objectiveId in pairs(objectives) do
		if not visit(objectiveId) then return false, "ObjectiveDependencyCycle" end
	end

	self._matches[matchId] = {
		MatchId = matchId,
		MapId = mapId,
		Objectives = objectives,
		RosterUserIds = {},
		FinalEscapeComplete = false,
		ExtractionReady = false,
		SurvivorUserIds = {},
		EscapedUserIds = {},
		EscapeOperationIds = {},
		ActiveSurvivorCount = 0,
		SurvivorCount = 0,
	}
	return true, nil
end

function ObjectiveService:SetRoster(
	matchId: string,
	userIds: {number},
	survivorUserIds: {number},
	matchContext: any
)
	local match, reason = self:_getMatch(matchId)
	if match == nil then return false, reason end
	if typeof(matchContext) ~= "table"
		or matchContext.MatchId ~= matchId
		or matchContext.MapId ~= match.MapId
		or not nonEmpty(matchContext.MapVersion)
		or not isPositiveInteger(matchContext.RosterRevision)
		or not nonEmpty(matchContext.Phase)
		or not isPositiveInteger(matchContext.PhaseRevision) then
		return false, "ObjectiveRosterContextRequired"
	end
	if match.MapVersion ~= nil and (match.MapVersion ~= matchContext.MapVersion
		or match.RosterRevision ~= matchContext.RosterRevision) then
		return false, "ObjectiveRosterIdentityConflict"
	end
	if match.Phase ~= nil and (match.Phase ~= matchContext.Phase
		or match.PhaseRevision ~= matchContext.PhaseRevision) then
		return false, "ObjectiveRosterPhaseConflict"
	end
	if typeof(survivorUserIds) ~= "table" then return false, "InvalidSurvivorRoster" end
	local roster = {}
	local seen = {}
	for _, userId in ipairs(userIds) do
		if typeof(userId) ~= "number" or userId <= 0 or userId % 1 ~= 0 or seen[userId] then
			return false, "InvalidRoster"
		end
		seen[userId] = true
		roster[userId] = true
	end
	local survivors = {}
	local survivorSeen = {}
	for _, userId in ipairs(survivorUserIds) do
		if typeof(userId) ~= "number" or not roster[userId] or survivorSeen[userId] then
			return false, "InvalidSurvivorRoster"
		end
		survivorSeen[userId] = true
		survivors[userId] = true
	end
	if next(survivors) == nil then return false, "EmptySurvivorRoster" end
	match.RosterUserIds = roster
	match.SurvivorUserIds = survivors
	match.MapVersion = matchContext.MapVersion
	match.RosterRevision = matchContext.RosterRevision
	match.Phase = matchContext.Phase
	match.PhaseRevision = matchContext.PhaseRevision
	match.IsPaused = matchContext.IsPaused == true
	match.ActiveSurvivorCount = #survivorUserIds
	match.SurvivorCount = #survivorUserIds
	return true, nil
end

function ObjectiveService:SetMatchPaused(matchId: string, paused: boolean)
	if self._destroyed then return false, "ServiceUnavailable" end
	if typeof(paused) ~= "boolean" then return false, "InvalidPauseState" end
	local match, reason = self:_getMatch(matchId)
	if match == nil then return false, reason end
	match.IsPaused = paused
	return true, nil
end

function ObjectiveService:UpdateProgress(player: any, objectiveId: string, amount: number, interactionId: string, matchId: string)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= self._players then
		return false, nil, "InvalidPlayer"
	end
	if typeof(objectiveId) ~= "string" or typeof(interactionId) ~= "string"
		or interactionId == "" or #interactionId > 128
		or not isFiniteNumber(amount) or amount <= 0 then
		return false, nil, "InvalidProgress"
	end
	local match, reason = self:_getMatch(matchId)
	if match == nil then return false, nil, reason end
	if match.IsPaused == true then return false, nil, "MatchPaused" end
	if match.RosterUserIds[player.UserId] ~= true then return false, nil, "PlayerNotEligible" end
	local objective = match.Objectives[objectiveId]
	if objective == nil then return false, nil, "ObjectiveNotFound" end
	if objective.IsFinalEscape then return false, safeCopy(objective), "DedicatedEscapePathRequired" end
	if objective.State ~= "Available" and objective.State ~= "InProgress" then
		return false, nil, "ObjectiveNotActive"
	end
	local authorizedRole = if objective.ObjectiveType == "Threat" then self._roles:IsThreat(player) else self._roles:IsSurvivor(player)
	if not authorizedRole then return false, nil, "RoleNotAuthorized" end
	local playerInteractions = objective.ProcessedInteractionIds[player.UserId]
	if playerInteractions ~= nil and playerInteractions[interactionId] then
		return false, safeCopy(objective), "DuplicateInteraction"
	end
	local playerInteractionCount = 0
	if playerInteractions ~= nil then
		for _ in pairs(playerInteractions) do playerInteractionCount += 1 end
	end
	if playerInteractionCount >= MAX_INTERACTIONS_PER_PLAYER
		or objective.ProcessedInteractionCount >= MAX_INTERACTIONS_PER_OBJECTIVE then
		return false, safeCopy(objective), "InteractionLedgerFull"
	end

	if playerInteractions == nil then
		playerInteractions = {}
		objective.ProcessedInteractionIds[player.UserId] = playerInteractions
	end
	playerInteractions[interactionId] = true
	objective.ProcessedInteractionCount += 1
	objective.Contributors[player.UserId] = true
	if objective.State == "Available" then objective.State = "InProgress" end
	objective.CurrentProgress = math.min(
		objective.RequiredProgress,
		objective.CurrentProgress + amount
	)

	local contributorCount = 0
	for _ in pairs(objective.Contributors) do contributorCount += 1 end
	if objective.CurrentProgress >= objective.RequiredProgress
		and contributorCount >= objective.RequiredPlayers then
		objective.State = "Completed"
		objective.CompletedAt = self:_now()
		self.ObjectiveChanged:Fire("Completed", matchId, safeCopy(objective))
		self:_unlockDependents(match)
	else
		self.ObjectiveChanged:Fire("ProgressUpdated", matchId, safeCopy(objective))
	end
	return true, safeCopy(objective), nil
end

function ObjectiveService:CompleteObjective(matchId: string, objectiveId: string)
	local match, reason = self:_getMatch(matchId)
	if match == nil then return false, nil, reason end
	if match.IsPaused == true then return false, nil, "MatchPaused" end
	local objective = match.Objectives[objectiveId]
	if objective == nil then return false, nil, "ObjectiveNotFound" end
	if objective.IsFinalEscape then return false, safeCopy(objective), "DedicatedEscapePathRequired" end
	if objective.State == "Completed" then return true, safeCopy(objective), nil end
	if objective.State ~= "InProgress" or objective.CurrentProgress < objective.RequiredProgress then
		return false, nil, "ObjectiveRequirementsNotMet"
	end
	local contributorCount = 0
	for _ in pairs(objective.Contributors) do contributorCount += 1 end
	if contributorCount < objective.RequiredPlayers then return false, nil, "RequiredPlayersMissing" end
	objective.State = "Completed"
	objective.CompletedAt = self:_now()
	if objective.IsFinalEscape then match.FinalEscapeComplete = true end
	self.ObjectiveChanged:Fire("Completed", matchId, safeCopy(objective))
	self:_unlockDependents(match)
	return true, safeCopy(objective), nil
end

function ObjectiveService:FailObjective(matchId: string, objectiveId: string, reasonCode: string)
	local match, reason = self:_getMatch(matchId)
	if match == nil then return false, nil, reason end
	if match.IsPaused == true then return false, nil, "MatchPaused" end
	local objective = match.Objectives[objectiveId]
	if objective == nil then return false, nil, "ObjectiveNotFound" end
	if objective.State == "Completed" or objective.State == "Failed" then
		return false, nil, "ObjectiveAlreadyTerminal"
	end
	local allowedReasons = {
		ThreatInterference = true,
		PhaseExpired = true,
		MatchCancelled = true,
		DependencyFailed = true,
	}
	if allowedReasons[reasonCode] ~= true then return false, nil, "InvalidFailureReason" end
	objective.State = "Failed"
	objective.FailedAt = self:_now()
	objective.FailureReason = reasonCode
	self.ObjectiveChanged:Fire("Failed", matchId, safeCopy(objective))
	self:_failDependents(match, objectiveId)
	return true, safeCopy(objective), nil
end

function ObjectiveService:GetObjectiveSnapshot(matchId: string, objectiveId: string)
	local match, reason = self:_getMatch(matchId)
	if match == nil then return nil, reason end
	local objective = match.Objectives[objectiveId]
	if objective == nil then return nil, "ObjectiveNotFound" end
	return safeCopy(objective), nil
end

function ObjectiveService:GetAllObjectiveSnapshots(matchId: string)
	local match, reason = self:_getMatch(matchId)
	if match == nil then return nil, reason end
	local result = {}
	for _, objective in pairs(match.Objectives) do
		table.insert(result, safeCopy(objective))
	end
	table.sort(result, function(a, b) return a.ObjectiveId < b.ObjectiveId end)
	return result, nil
end

function ObjectiveService:MarkEscaped(matchId: string, userId: number, escapeOperationId: string)
	local match, reason = self:_getMatch(matchId)
	if match == nil then return "Unavailable", nil, reason end
	if match.IsPaused == true then return "Rejected", nil, "MatchPaused" end
	if not match.ExtractionReady then return "Rejected", nil, "ExtractionNotReady" end
	if typeof(userId) ~= "number" or match.SurvivorUserIds[userId] ~= true
		or typeof(escapeOperationId) ~= "string" or escapeOperationId == "" or #escapeOperationId > 128 then
		return "Rejected", nil, "InvalidEscapeRequest"
	end
	local previousUser = match.EscapeOperationIds[escapeOperationId]
	if previousUser ~= nil then
		if previousUser ~= userId then return "Conflict", nil, "EscapeOperationConflict" end
		return "AlreadyApplied", {
			UserId = userId,
			EscapedCount = (function() local n = 0 for _ in pairs(match.EscapedUserIds) do n += 1 end return n end)(),
			ActiveSurvivorCount = match.ActiveSurvivorCount,
		}, nil
	end
	if match.EscapedUserIds[userId] then
		return "AlreadyApplied", { UserId = userId, ActiveSurvivorCount = match.ActiveSurvivorCount }, nil
	end
	match.EscapeOperationIds[escapeOperationId] = userId
	match.EscapedUserIds[userId] = true
	match.ActiveSurvivorCount = math.max(0, match.ActiveSurvivorCount - 1)
	local escapedCount = 0
	for _ in pairs(match.EscapedUserIds) do escapedCount += 1 end
	if escapedCount >= match.SurvivorCount then
		match.FinalEscapeComplete = true
		self.ObjectiveChanged:Fire("Completed", matchId, {
			ObjectiveId = "FinalEscape",
			State = "Completed",
			EscapedCount = escapedCount,
			ActiveSurvivorCount = match.ActiveSurvivorCount,
		})
	else
		self.ObjectiveChanged:Fire("EscapeUpdated", matchId, {
			UserId = userId,
			EscapedCount = escapedCount,
			ActiveSurvivorCount = match.ActiveSurvivorCount,
		})
	end
	return "Succeeded", {
		UserId = userId,
		EscapedCount = escapedCount,
		ActiveSurvivorCount = match.ActiveSurvivorCount,
	}, nil
end

function ObjectiveService:GetOutcomeSnapshot(matchId: string)
	local match, reason = self:_getMatch(matchId)
	if match == nil then return nil, reason end
	local escapedUserIds = {}
	for userId in pairs(match.EscapedUserIds) do table.insert(escapedUserIds, userId) end
	table.sort(escapedUserIds)
	return {
		MatchId = match.MatchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		RosterRevision = match.RosterRevision,
		IsPaused = match.IsPaused == true,
		ExtractionReady = match.ExtractionReady,
		SurvivorEscapeComplete = match.FinalEscapeComplete,
		ActiveSurvivorCount = match.ActiveSurvivorCount,
		EscapedUserIds = escapedUserIds,
		EscapedCount = #escapedUserIds,
	}, nil
end

function ObjectiveService:ClearObjectives(matchId: string)
	self._matches[matchId] = nil
	return true, nil
end

function ObjectiveService:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	table.clear(self._matches)
	self.ObjectiveChanged:Destroy()
	return true
end

return ObjectiveService
