--!strict
-- AFTERLIFE | MatchService
-- Authoritative match phases, timers, outcome resolution, and disconnect routing.

local MatchService = {}
MatchService.__index = MatchService

local MapCatalog = require(script.Parent:WaitForChild("MapCatalog"))

local VALID_OUTCOMES = table.freeze({
	SurvivorVictory = true,
	ThreatVictory = true,
	Draw = true,
	InvalidMatch = true,
})

local ALLOWED_TRANSITIONS = table.freeze({
	Lobby = { Preparation = true, Results = true },
	Preparation = { Active = true, Results = true },
	Active = { Escalation = true, Results = true },
	Escalation = { FinalObjective = true, Results = true },
	FinalObjective = { Results = true },
	Results = { Returning = true },
	Returning = { Closed = true },
	Closed = {},
})

local function isInteger(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and value % 1 == 0
end

local function sortedUserIds(source: any): {number}
	local result = {}
	for userId, value in pairs(source or {}) do
		if value == true and typeof(userId) == "number" then table.insert(result, userId) end
	end
	table.sort(result)
	return result
end

local function safeAssignments(assignments: any): any
	local result = {}
	for userId, assignment in pairs(assignments) do
		result[userId] = {
			UserId = userId,
			Role = assignment.Role,
			ThreatRole = assignment.ThreatRole,
		}
	end
	return result
end

function MatchService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.Players ~= nil, "PlayersRequired")
	assert(typeof(dependencies.Config) == "table", "ConfigRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(dependencies.MapLoader ~= nil, "MapLoaderRequired")
	assert(dependencies.MapHazardService ~= nil, "MapHazardServiceRequired")
	assert(dependencies.WildfireSpreadService ~= nil, "WildfireSpreadServiceRequired")
	assert(typeof(dependencies.DisasterEffectCatalog) == "table", "DisasterEffectCatalogRequired")
	assert(typeof(dependencies.MonsterEffectCatalog) == "table", "MonsterEffectCatalogRequired")
	assert(dependencies.ObjectiveService ~= nil, "ObjectiveServiceRequired")
	assert(dependencies.RewardService ~= nil, "RewardServiceRequired")
	assert(dependencies.MatchResultsService ~= nil, "MatchResultsServiceRequired")
	assert(dependencies.ReturnToHubCoordinator ~= nil, "ReturnToHubCoordinatorRequired")
	assert(typeof(dependencies.DisconnectPolicy) == "function", "DisconnectPolicyRequired")

	local self = setmetatable({}, MatchService)
	self._players = dependencies.Players
	self._config = dependencies.Config
	self._roles = dependencies.RoleService
	self._mapLoader = dependencies.MapLoader
	self._hazards = dependencies.MapHazardService
	self._wildfire = dependencies.WildfireSpreadService
	self._disasterController = dependencies.DisasterControllerService
	self._disasterEffectCatalog = dependencies.DisasterEffectCatalog
	self._monsterEffectCatalog = dependencies.MonsterEffectCatalog
	self._monsterController = dependencies.MonsterControllerService
	self._objectives = dependencies.ObjectiveService
	self._objectiveInteractions = dependencies.ObjectiveInteractionAdapter
	self._escapeCoordinator = dependencies.EscapeCoordinator
	self._rewards = dependencies.RewardService
	self._results = dependencies.MatchResultsService
	self._returnCoordinator = dependencies.ReturnToHubCoordinator
	self._matchRecord = nil
	self._disconnectPolicy = dependencies.DisconnectPolicy
	self._clock = dependencies.Clock or os.time
	self._match = nil
	self._timerGeneration = 0
	self._destroyed = false
	self._resolving = false
	self._pendingOutcome = nil
	self._rewardAttempts = 0
	self._rewardRetryScheduled = false
	self._cleaned = false
	self.PhaseChanged = Instance.new("BindableEvent")
 	self._returnConnection = self._returnCoordinator.ReturnCompleted.Event:Connect(function(matchId)
		if self._match == nil or self._match.MatchId ~= matchId then return end
		if self._match.Phase == "Results" then self:_setPhase("Returning") end
		if self._match.Phase == "Returning" then self:_setPhase("Closed") end
	end)
	self._objectiveConnection = self._objectives.ObjectiveChanged.Event:Connect(function(changeType, matchId)
		if (changeType == "Completed" or changeType == "EscapeUpdated") and self._match ~= nil and self._match.MatchId == matchId then
			self:EvaluateMatchOutcome()
		end
	end)
	assert(typeof(self._clock) == "function", "InvalidClock")
	local validConfig, reason = self._config.Validate(self._config)
	assert(validConfig, reason or "InvalidConfig")
	return self
end

function MatchService:SetDisasterControllerService(service: any)
	if service == nil then return false, "DisasterControllerServiceRequired" end
	if self._match ~= nil then return false, "MatchAlreadyInitialized" end
	self._disasterController = service
	return true, nil
end

function MatchService:SetMonsterControllerService(service: any)
	if service == nil then return false, "MonsterControllerServiceRequired" end
	if self._match ~= nil then return false, "MatchAlreadyInitialized" end
	self._monsterController = service
	return true, nil
end

function MatchService:SetObjectiveInteractionAdapter(adapter: any)
	if adapter == nil then return false, "ObjectiveInteractionAdapterRequired" end
	if self._match ~= nil then return false, "MatchAlreadyInitialized" end
	self._objectiveInteractions = adapter
	return true, nil
end

function MatchService:SetEscapeCoordinator(coordinator: any)
	if coordinator == nil then return false, "EscapeCoordinatorRequired" end
	if self._match ~= nil then return false, "MatchAlreadyInitialized" end
	self._escapeCoordinator = coordinator
	return true, nil
end

function MatchService:_now(): number
	return self._clock()
end

function MatchService:_stopTimer()
	self._timerGeneration += 1
end

function MatchService:_snapshot()
	local match = self._match
	if match == nil then return nil end
	local survivorOutcome = self._objectives:GetOutcomeSnapshot(match.MatchId)
	return {
		MatchId = match.MatchId,
		TransferId = match.TransferId,
		MapId = match.MapId,
		MapVersion = match.MapVersion or (match.MapData and match.MapData.MapVersion) or nil,
		MatchConfigVersion = match.MatchConfigVersion,
		StartedAt = match.StartedAt,
		EndedAt = match.EndedAt,
		ResolutionPending = match.ResolutionPending == true,
		Phase = match.Phase,
		PhaseStartedAt = match.PhaseStartedAt,
		PhaseDeadline = match.PhaseDeadline,
		Outcome = match.Outcome,
		RosterUserIds = table.clone(match.RosterUserIds),
		ThreatUserId = match.ThreatUserId,
		ActiveSurvivorCount = match.ActiveSurvivorCount,
		ExtractionReady = survivorOutcome and survivorOutcome.ExtractionReady or false,
		EscapedUserIds = survivorOutcome and survivorOutcome.EscapedUserIds or {},
		EscapedCount = survivorOutcome and survivorOutcome.EscapedCount or 0,
		DisconnectedUserIds = sortedUserIds(match.DisconnectedUserIds),
		PendingDisconnectUserIds = sortedUserIds(match.PendingDisconnectUserIds),
		Assignments = safeAssignments(match.Assignments),
	}
end

function MatchService:InitializeMatch(matchRecord: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if self._match ~= nil then return false, nil, "MatchAlreadyInitialized" end
	if typeof(matchRecord) ~= "table"
		or typeof(matchRecord.MatchId) ~= "string"
		or typeof(matchRecord.MapId) ~= "string"
		or not MapCatalog.IsSupportedMap(matchRecord.MapId)
		or not MapCatalog.IsRuntimeReady(matchRecord.MapId)
		or matchRecord.MapVersion ~= MapCatalog.GetDefinition(matchRecord.MapId).MapVersion
		or matchRecord.MatchConfigVersion ~= self._config.MatchConfigVersion
		or matchRecord.State ~= "Completed"
		or typeof(matchRecord.RosterUserIds) ~= "table"
		or typeof(matchRecord.Roster) ~= "table" then
		return false, nil, "InvalidMatchRecord"
	end
	if #matchRecord.RosterUserIds < self._config.MinimumPlayers
		or #matchRecord.RosterUserIds > self._config.MaximumPlayers
		or #matchRecord.Roster ~= #matchRecord.RosterUserIds then
		return false, nil, "InvalidMatchSize"
	end

	local players = {}
	local waitingSince = {}
	local roleEligibilityByUserId = {}
	local seen = {}
	local groups = {}
	local controllerCandidateCount = 0
	for _, entry in ipairs(matchRecord.Roster) do
		if typeof(entry) ~= "table" or not isInteger(entry.UserId) or seen[entry.UserId]
			or not isInteger(entry.JoinedAt) or entry.JoinedAt <= 0
			or typeof(entry.GroupId) ~= "string" or entry.GroupId == ""
			or not isInteger(entry.GroupGeneration) or entry.GroupGeneration < 1
			or not isInteger(entry.GroupRevision) or entry.GroupRevision < 1
			or (entry.GroupKind ~= "Party" and entry.GroupKind ~= "Solo")
			or (entry.RoleEligibility ~= "SurvivorOnly" and entry.RoleEligibility ~= "ControllerOrSurvivor") then
			return false, nil, "InvalidRoster"
		end
		if (entry.GroupKind == "Party" and entry.RoleEligibility ~= "SurvivorOnly")
			or (entry.GroupKind == "Solo" and entry.RoleEligibility ~= "ControllerOrSurvivor") then
			return false, nil, "InvalidRoleEligibility"
		end
		local group = groups[entry.GroupId]
		if group == nil then
			group = {
				GroupKind = entry.GroupKind,
				GroupGeneration = entry.GroupGeneration,
				GroupRevision = entry.GroupRevision,
				RoleEligibility = entry.RoleEligibility,
				MemberCount = 0,
			}
			groups[entry.GroupId] = group
		elseif group.GroupKind ~= entry.GroupKind
			or group.GroupGeneration ~= entry.GroupGeneration
			or group.GroupRevision ~= entry.GroupRevision
			or group.RoleEligibility ~= entry.RoleEligibility then
			return false, nil, "InconsistentPartySnapshot"
		end
		group.MemberCount += 1
		seen[entry.UserId] = true
		roleEligibilityByUserId[entry.UserId] = entry.RoleEligibility
		if entry.RoleEligibility == "ControllerOrSurvivor" then controllerCandidateCount += 1 end
		local player = self._players:GetPlayerByUserId(entry.UserId)
		if player == nil or player.Parent ~= self._players then
			return false, nil, "RosterIncomplete"
		end
		table.insert(players, player)
		waitingSince[entry.UserId] = entry.JoinedAt
	end
	for _, group in pairs(groups) do
		if (group.GroupKind == "Party" and (group.MemberCount < 2 or group.MemberCount > 3))
			or (group.GroupKind == "Solo" and group.MemberCount ~= 1) then
			return false, nil, "InvalidGroupSize"
		end
	end
	if controllerCandidateCount < 1 then return false, nil, "NoEligibleController" end
	if #players ~= #matchRecord.RosterUserIds then return false, nil, "InvalidRoster" end
	local seenRosterIds = {}
	for _, userId in ipairs(matchRecord.RosterUserIds) do
		if not isInteger(userId) or seenRosterIds[userId] or not seen[userId] then
			return false, nil, "InvalidRoster"
		end
		seenRosterIds[userId] = true
	end

	local mapLoaded, mapData, mapReason = self._mapLoader:LoadMap(matchRecord.MapId, matchRecord.MatchId)
	if not mapLoaded then return false, nil, mapReason end

	local mapDefinition = MapCatalog.GetDefinition(matchRecord.MapId)
	local effectDefinitions = if mapDefinition.Pillar == "Disaster"
		then self._disasterEffectCatalog.GetForMap(matchRecord.MapId)
		else self._monsterEffectCatalog.GetForMap(matchRecord.MapId)
	if typeof(effectDefinitions) ~= "table" then
		self._disasterController:DestroyMatch(matchRecord.MatchId)
		self._monsterController:DestroyMatch(matchRecord.MatchId)
		self._wildfire:DestroyMatch(matchRecord.MatchId)
		self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
		self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, "MapEffectDefinitionsMissing"
	end
	local hazardsReady, _, hazardReason = self._hazards:Initialize({
		MatchId = matchRecord.MatchId,
		MapId = matchRecord.MapId,
	}, mapData, effectDefinitions)
	if not hazardsReady then
		self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
		self._disasterController:DestroyMatch(matchRecord.MatchId)
		self._monsterController:DestroyMatch(matchRecord.MatchId)
		self._wildfire:DestroyMatch(matchRecord.MatchId)
		self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
		self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, hazardReason or "MapEffectInitializationFailed"
	end
	if matchRecord.MapId == "CinderlineRidge" then
		local wildfireReady, _, wildfireReason = self._wildfire:Initialize({
			MatchId = matchRecord.MatchId,
			MapId = matchRecord.MapId,
		}, mapData)
		if not wildfireReady then
			self._wildfire:DestroyMatch(matchRecord.MatchId)
			self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
			self._disasterController:DestroyMatch(matchRecord.MatchId)
			self._monsterController:DestroyMatch(matchRecord.MatchId)
			self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
			self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
			self._mapLoader:DestroyMap(matchRecord.MatchId)
			return false, nil, wildfireReason or "WildfireSimulationInitializationFailed"
		end
	end

	local objectivesInitialized, objectiveReason = self._objectives:InitializeObjectives(
		matchRecord.MapId,
		matchRecord.MatchId
	)
	if not objectivesInitialized then
		if typeof(self._objectives.ClearObjectives) == "function" then
			self._objectives:ClearObjectives(matchRecord.MatchId)
		end
		self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
		self._disasterController:DestroyMatch(matchRecord.MatchId)
		self._monsterController:DestroyMatch(matchRecord.MatchId)
		self._wildfire:DestroyMatch(matchRecord.MatchId)
		self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
		self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, objectiveReason or "ObjectiveInitializationFailed"
	end

	local rolesAssigned, assignments, roleReason = self._roles:AssignRoles(
		players,
		matchRecord.MapId,
		matchRecord.MatchId,
		waitingSince,
		roleEligibilityByUserId
	)
	if not rolesAssigned then
		if typeof(self._objectives.ClearObjectives) == "function" then
			self._objectives:ClearObjectives(matchRecord.MatchId)
		end
		self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
		self._disasterController:DestroyMatch(matchRecord.MatchId)
		self._wildfire:DestroyMatch(matchRecord.MatchId)
		self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
		self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, roleReason or "RoleAssignmentFailed"
	end

	local controllerReady, _, controllerReason = if mapDefinition.Pillar == "Disaster"
		then self._disasterController:Initialize({ MatchId = matchRecord.MatchId, MapId = matchRecord.MapId }, mapData)
		else self._monsterController:Initialize({ MatchId = matchRecord.MatchId, MapId = matchRecord.MapId }, mapData)
	if not controllerReady then
		self._roles:ClearAssignments(matchRecord.MatchId)
		self._objectives:ClearObjectives(matchRecord.MatchId)
		self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
		self._disasterController:DestroyMatch(matchRecord.MatchId)
		self._monsterController:DestroyMatch(matchRecord.MatchId)
		self._wildfire:DestroyMatch(matchRecord.MatchId)
		self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
		self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, controllerReason or "ThreatControllerInitializationFailed"
	end

	local playersByUserId = {}
	for _, player in ipairs(players) do
		playersByUserId[player.UserId] = player
	end
	local spawned, spawnReason = self._mapLoader:SpawnPlayers(
		matchRecord.MatchId,
		assignments,
		playersByUserId
	)
	if not spawned then
		self._roles:ClearAssignments(matchRecord.MatchId)
		if typeof(self._objectives.ClearObjectives) == "function" then
			self._objectives:ClearObjectives(matchRecord.MatchId)
		end
		self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
		self._disasterController:DestroyMatch(matchRecord.MatchId)
		self._monsterController:DestroyMatch(matchRecord.MatchId)
		self._wildfire:DestroyMatch(matchRecord.MatchId)
		self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
		self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, spawnReason or "RosterSpawnFailed"
	end

	local survivorUserIds = {}
	for userId, assignment in pairs(assignments) do
		if assignment.Role == "Survivor" then table.insert(survivorUserIds, userId) end
	end
	table.sort(survivorUserIds)
	local rosterSet, rosterReason = self._objectives:SetRoster(
		matchRecord.MatchId,
		matchRecord.RosterUserIds,
		survivorUserIds
	)
	if not rosterSet then
		self._roles:ClearAssignments(matchRecord.MatchId)
		self._objectives:ClearObjectives(matchRecord.MatchId)
		self._disasterController:DestroyMatch(matchRecord.MatchId)
		self._monsterController:DestroyMatch(matchRecord.MatchId)
		self._wildfire:DestroyMatch(matchRecord.MatchId)
		self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
		self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
		self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, rosterReason or "ObjectiveRosterFailed"
	end
	local interactionsReady, _, interactionReason = self._objectiveInteractions:Initialize({
		MatchId = matchRecord.MatchId,
		MapId = matchRecord.MapId,
	}, mapData)
	if not interactionsReady then
		self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
		self._roles:ClearAssignments(matchRecord.MatchId)
		self._objectives:ClearObjectives(matchRecord.MatchId)
		self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
		self._disasterController:DestroyMatch(matchRecord.MatchId)
		self._monsterController:DestroyMatch(matchRecord.MatchId)
		self._wildfire:DestroyMatch(matchRecord.MatchId)
		self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, interactionReason or "ObjectiveInteractionsInitializationFailed"
	end
	local escapeReady, _, escapeReason = self._escapeCoordinator:Initialize({
		MatchId = matchRecord.MatchId,
		MapId = matchRecord.MapId,
	}, mapData)
	if not escapeReady then
		self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
		self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
		self._roles:ClearAssignments(matchRecord.MatchId)
		self._objectives:ClearObjectives(matchRecord.MatchId)
		self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
		self._disasterController:DestroyMatch(matchRecord.MatchId)
		self._monsterController:DestroyMatch(matchRecord.MatchId)
		self._wildfire:DestroyMatch(matchRecord.MatchId)
		self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, escapeReason or "EscapeCoordinatorInitializationFailed"
	end

	local threatUserId = nil
	local activeSurvivorCount = 0
	for userId, assignment in pairs(assignments) do
		if assignment.Role == "Threat" then
			if threatUserId ~= nil then
				self._roles:ClearAssignments(matchRecord.MatchId)
				if typeof(self._objectives.ClearObjectives) == "function" then
					self._objectives:ClearObjectives(matchRecord.MatchId)
				end
				self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
				self._disasterController:DestroyMatch(matchRecord.MatchId)
				self._monsterController:DestroyMatch(matchRecord.MatchId)
				self._wildfire:DestroyMatch(matchRecord.MatchId)
				self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
				self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
				self._mapLoader:DestroyMap(matchRecord.MatchId)
				return false, nil, "MultipleThreats"
			end
			threatUserId = userId
		elseif assignment.Role == "Survivor" then
			activeSurvivorCount += 1
		end
	end
	if threatUserId == nil or activeSurvivorCount ~= #players - 1 then
		self._roles:ClearAssignments(matchRecord.MatchId)
		if typeof(self._objectives.ClearObjectives) == "function" then
			self._objectives:ClearObjectives(matchRecord.MatchId)
		end
		self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
		self._disasterController:DestroyMatch(matchRecord.MatchId)
		self._monsterController:DestroyMatch(matchRecord.MatchId)
		self._wildfire:DestroyMatch(matchRecord.MatchId)
		self._objectiveInteractions:DestroyMatch(matchRecord.MatchId)
		self._escapeCoordinator:DestroyMatch(matchRecord.MatchId)
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, "InvalidRoleAssignments"
	end

	self._matchRecord = matchRecord
	self._match = {
		MatchId = matchRecord.MatchId,
		TransferId = matchRecord.TransferId,
		MapId = matchRecord.MapId,
		MapVersion = matchRecord.MapVersion or mapData.MapVersion,
		MatchConfigVersion = matchRecord.MatchConfigVersion,
		StartedAt = nil,
		EndedAt = nil,
		Phase = "Lobby",
		PhaseStartedAt = self:_now(),
		PhaseDeadline = nil,
		Outcome = nil,
		RosterUserIds = table.clone(matchRecord.RosterUserIds),
		Assignments = assignments,
		ThreatUserId = threatUserId,
		ActiveSurvivorCount = activeSurvivorCount,
		DisconnectedUserIds = {},
		PendingDisconnectUserIds = {},
		MapData = mapData,
	}
	return true, self:_snapshot(), nil
end

function MatchService:_schedulePhaseTimer(phase: string, duration: number)
	self:_stopTimer()
	local generation = self._timerGeneration
	local matchId = self._match.MatchId
	self._match.PhaseDeadline = self:_now() + duration
	task.delay(duration, function()
		if self._destroyed or self._match == nil
			or self._match.MatchId ~= matchId
			or self._timerGeneration ~= generation
			or self._match.Phase ~= phase then
			return
		end
		self:_onPhaseTimerExpired(phase)
	end)
end

function MatchService:_setPhase(nextPhase: string)
	local match = self._match
	if match == nil then return false, "MatchNotInitialized" end
	if not ALLOWED_TRANSITIONS[match.Phase] or ALLOWED_TRANSITIONS[match.Phase][nextPhase] ~= true then
		return false, "InvalidPhaseTransition"
	end
	match.Phase = nextPhase
	match.PhaseStartedAt = self:_now()
	match.PhaseDeadline = nil
	self:_stopTimer()
	self.PhaseChanged:Fire(nextPhase, self:_snapshot())

	local timings = self._config.MatchTimings
	if nextPhase == "Preparation" then
		self:_schedulePhaseTimer(nextPhase, timings.PreparationSeconds)
	elseif nextPhase == "Active" then
		self:_schedulePhaseTimer(nextPhase, timings.ActiveSeconds)
	elseif nextPhase == "Escalation" then
		self:_schedulePhaseTimer(nextPhase, timings.EscalationSeconds)
	elseif nextPhase == "FinalObjective" then
		self:_schedulePhaseTimer(nextPhase, timings.FinalObjectiveSeconds)
	elseif nextPhase == "Results" then
		self:_schedulePhaseTimer(nextPhase, timings.ResultsSeconds)
	elseif nextPhase == "Returning" then
		self:_schedulePhaseTimer(nextPhase, timings.ReturningSeconds)
	end
	if nextPhase == "Closed" then self:_cleanupMatch() end
	return true, nil
end

function MatchService:SetPhase(nextPhase: string)
	if self._destroyed then return false, "ServiceUnavailable" end
	return self:_setPhase(nextPhase)
end

function MatchService:StartMatch()
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if self._match == nil then return false, nil, "MatchNotInitialized" end
	if self._match.Phase ~= "Lobby" then return false, nil, "MatchAlreadyStarted" end
	self._match.StartedAt = self:_now()
	local transitioned, reason = self:_setPhase("Preparation")
	if not transitioned then return false, nil, reason end
	return true, self:_snapshot(), nil
end

function MatchService:_onPhaseTimerExpired(phase: string)
	if self._match == nil then return end
	if phase == "Preparation" then
		self:_setPhase("Active")
	elseif phase == "Active" then
		self:_setPhase("Escalation")
	elseif phase == "Escalation" then
		self:_setPhase("FinalObjective")
	elseif phase == "FinalObjective" then
		self:ResolveMatch("ThreatVictory")
	elseif phase == "Results" then
		if self._matchRecord ~= nil then
			local ok, status, reason = pcall(function()
				return self._returnCoordinator:BeginReturn(self._matchRecord)
			end)
			if not ok or not status then self._lastReturnFailure = reason or "ReturnBeginPending" end
		end
		self:_setPhase("Returning")
	elseif phase == "Returning" then
		self:_setPhase("Closed")
		self:_cleanupMatch()
	end
end

function MatchService:EvaluateMatchOutcome()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._match == nil then return false, "MatchNotInitialized" end
	if self._match.Outcome ~= nil then return true, self._match.Outcome end
	local ok, outcomeSnapshot = pcall(function()
		return self._objectives:GetOutcomeSnapshot(self._match.MatchId)
	end)
	if not ok or typeof(outcomeSnapshot) ~= "table" then
		return false, "OutcomeUnavailable"
	end
	if outcomeSnapshot.SurvivorEscapeComplete == true then
		return self:ResolveMatch("SurvivorVictory")
	end
	if self._match.ActiveSurvivorCount <= 0 then
		return self:ResolveMatch("ThreatVictory")
	end
	if typeof(outcomeSnapshot.ActiveSurvivorCount) == "number" then
		self._match.ActiveSurvivorCount = math.min(
			self._match.ActiveSurvivorCount,
			math.max(0, outcomeSnapshot.ActiveSurvivorCount)
		)
		if self._match.ActiveSurvivorCount <= 0 then
			return self:ResolveMatch("ThreatVictory")
		end
	end
	return true, nil
end

function MatchService:_scheduleRewardRetry(outcome: string)
	if self._rewardRetryScheduled or self._destroyed or self._match == nil then return end
	self._rewardRetryScheduled = true
	local matchId = self._match.MatchId
	local baseDelay = self._config.RewardRecovery.IntervalSeconds
	local delaySeconds = math.min(30, baseDelay * (2 ^ math.min(math.max(0, self._rewardAttempts - 1), 5))) * (0.8 + math.random() * 0.4)
	task.delay(delaySeconds, function()
		self._rewardRetryScheduled = false
		if self._destroyed or self._match == nil or self._match.MatchId ~= matchId
			or self._pendingOutcome ~= outcome then
			return
		end
		self:ResolveMatch(outcome)
	end)
end

function MatchService:ResolveMatch(outcome: string)
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._match == nil or self._matchRecord == nil then return false, "MatchNotInitialized" end
	if self._match.Phase == "Returning" or self._match.Phase == "Closed" then
		return false, "MatchAlreadyClosed"
	end
	if not VALID_OUTCOMES[outcome] then return false, "InvalidOutcome" end
	if self._match.Outcome ~= nil then
		return self._match.Outcome == outcome, if self._match.Outcome == outcome then nil else "OutcomeAlreadyCommitted"
	end
	if self._pendingOutcome ~= nil and self._pendingOutcome ~= outcome then
		return false, "OutcomeAlreadyPending"
	end
	if self._resolving or self._rewardRetryScheduled then return false, "ResolutionPending" end
	self._pendingOutcome = outcome
	self._match.ResolutionPending = true
	self._resolving = true
	self:_stopTimer()
	self._match.EndedAt = self._match.EndedAt or self:_now()

	local ok, resultStatus, aggregate, resultReason = pcall(function()
		return self._results:FinalizeMatch(self:_snapshot(), outcome, self._matchRecord)
	end)
	if not ok or (resultStatus ~= "Finalized" and resultStatus ~= "AlreadyFinalized") or aggregate == nil then
		self._resolving = false
		self._rewardAttempts += 1
		self:_scheduleRewardRetry(outcome)
		return false, resultReason or resultStatus or "ResultPersistencePending"
	end

	self._match.Outcome = outcome
	self._match.ResolutionPending = false
	self._pendingOutcome = nil
	self._rewardAttempts = 0
	local transitioned, phaseReason = self:_setPhase("Results")
	self._resolving = false
	if not transitioned then return false, phaseReason end

	local rewardOk, rewardStatus, rewardReason = pcall(function()
		return self._rewards:DispatchPendingGrants(self._match.MatchId)
	end)
	if not rewardOk or not rewardStatus then
		self:_log("RewardDeliveryDeferred", tostring(rewardReason or rewardStatus))
	end
	local returnOk, returnStarted, returnReason = pcall(function()
		return self._returnCoordinator:BeginReturn(self._matchRecord, aggregate)
	end)
	if not returnOk or not returnStarted then
		self:_log("ReturnDispatchDeferred", tostring(returnReason or returnStarted))
	end
	return true, nil
end

function MatchService:HandlePlayerRemoving(player: any)
	if self._match == nil or typeof(player) ~= "Instance" or not player:IsA("Player") then
		return true, nil
	end
	if self._match.ResolutionPending or self._match.Outcome ~= nil or self._match.Phase == "Results"
		or self._match.Phase == "Returning" or self._match.Phase == "Closed" then
		return true, nil
	end
	local userId = player.UserId
	if self._match.Assignments[userId] == nil then return true, nil end
	local outcomeSnapshot = self._objectives:GetOutcomeSnapshot(self._match.MatchId)
	for _, escapedUserId in ipairs(outcomeSnapshot and outcomeSnapshot.EscapedUserIds or {}) do
		if escapedUserId == userId then return true, nil end
	end
	if self._match.DisconnectedUserIds[userId] or self._match.PendingDisconnectUserIds[userId] then return true, nil end

	local assignment = self._match.Assignments[userId]
	if assignment.Role == "Threat" then
		self._match.DisconnectedUserIds[userId] = true
		local ok, policyOutcome = pcall(
			self._disconnectPolicy,
			self._match.MatchId,
			userId,
			self._match.Phase
		)
		if not ok or not VALID_OUTCOMES[policyOutcome] then
			return false, "ThreatDisconnectPolicyFailed"
		end
		return self:ResolveMatch(policyOutcome)
	end

	self._match.PendingDisconnectUserIds[userId] = true
	local matchId = self._match.MatchId
	local grace = self._config.DisconnectGraceSeconds or 45
	task.delay(grace, function()
		if self._destroyed or self._match == nil or self._match.MatchId ~= matchId
			or self._match.Outcome ~= nil or self._match.ResolutionPending
			or not self._match.PendingDisconnectUserIds[userId] then
			return
		end
		self._match.PendingDisconnectUserIds[userId] = nil
		self._match.DisconnectedUserIds[userId] = true
		self._match.ActiveSurvivorCount = math.max(0, self._match.ActiveSurvivorCount - 1)
		self:EvaluateMatchOutcome()
	end)
	return true, "DisconnectGraceStarted"
end

function MatchService:HandlePlayerRejoined(player: any)
	if self._match == nil or typeof(player) ~= "Instance" or not player:IsA("Player") then
		return false, "MatchNotInitialized"
	end
	local userId = player.UserId
	if self._match.ResolutionPending or self._match.Outcome ~= nil then
		if self._match.DisconnectedUserIds[userId] then
			player:Kick("Your match disconnect grace period expired.")
			return false, "DisconnectGraceExpired"
		end
		return true, "MatchResolutionInProgress"
	end
	if self._match.DisconnectedUserIds[userId] then
		player:Kick("Your match disconnect grace period expired.")
		return false, "DisconnectGraceExpired"
	end
	if self._match.PendingDisconnectUserIds[userId] then
		self._match.PendingDisconnectUserIds[userId] = nil
		return true, "ReconnectedWithinGrace"
	end
	return true, nil
end

function MatchService:GetPhase()
	return self._match and self._match.Phase or nil
end

function MatchService:GetMatchSnapshot()
	if self._match == nil then return nil, "MatchNotInitialized" end
	return self:_snapshot(), nil
end

function MatchService:_cleanupMatch()
	if self._cleaned or self._match == nil then return true end
	self._cleaned = true
	if typeof(self._objectives.ClearObjectives) == "function" then
		pcall(function() self._objectives:ClearObjectives(self._match.MatchId) end)
	end
	pcall(function() self._escapeCoordinator:DestroyMatch(self._match.MatchId) end)
	pcall(function() self._objectiveInteractions:DestroyMatch(self._match.MatchId) end)
	pcall(function() self._roles:ClearAssignments(self._match.MatchId) end)
	pcall(function() self._roles:FinalizeMatch(self._match.MatchId) end)
	pcall(function() self._disasterController:DestroyMatch(self._match.MatchId) end)
	pcall(function() self._monsterController:DestroyMatch(self._match.MatchId) end)
	pcall(function() self._wildfire:DestroyMatch(self._match.MatchId) end)
	pcall(function() self._hazards:DestroyMatch(self._match.MatchId, "MatchCleanup") end)
	pcall(function() self._mapLoader:DestroyMap(self._match.MatchId) end)
	return true
end

function MatchService:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	self:_stopTimer()
	if self._match ~= nil and not self._cleaned then
		if typeof(self._objectives.ClearObjectives) == "function" then
			pcall(function() self._objectives:ClearObjectives(self._match.MatchId) end)
		end
		pcall(function() self._escapeCoordinator:DestroyMatch(self._match.MatchId) end)
		pcall(function() self._objectiveInteractions:DestroyMatch(self._match.MatchId) end)
		pcall(function() self._roles:ClearAssignments(self._match.MatchId) end)
		-- Preserve the durable match selection if shutdown interrupts an active
		-- match. Only the Closed phase calls FinalizeMatch and removes it.
		pcall(function() self._disasterController:DestroyMatch(self._match.MatchId) end)
		pcall(function() self._monsterController:DestroyMatch(self._match.MatchId) end)
		pcall(function() self._wildfire:DestroyMatch(self._match.MatchId) end)
		pcall(function() self._hazards:DestroyMatch(self._match.MatchId, "MatchDestroyed") end)
		pcall(function() self._mapLoader:DestroyMap(self._match.MatchId) end)
	end
	self._match = nil
	if self._objectiveConnection then
		self._objectiveConnection:Disconnect()
		self._objectiveConnection = nil
	end
	if self._returnConnection then
		self._returnConnection:Disconnect()
		self._returnConnection = nil
	end
	self.PhaseChanged:Destroy()
	return true
end

return MatchService
