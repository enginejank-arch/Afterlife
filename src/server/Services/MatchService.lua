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
	AbortedNoContest = true,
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

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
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

-- Normalize only the initial final-roster role selection contract.
-- Active public backfill has a separate Survivor-only admission path.
function MatchService.ResolveInitialRoleEligibility(groupKind: string, declaredEligibility: string): string?
	if groupKind == "Party" then
		if declaredEligibility == "SurvivorOnly" or declaredEligibility == "ControllerOrSurvivor" then
			return "ControllerOrSurvivor"
		end
		return nil
	end
	if groupKind == "Solo" and declaredEligibility == "ControllerOrSurvivor" then
		return "ControllerOrSurvivor"
	end
	return nil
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
	assert(dependencies.SurvivorStateService ~= nil, "SurvivorStateServiceRequired")
	assert(dependencies.CombatService ~= nil, "CombatServiceRequired")
	assert(dependencies.ThreatService ~= nil, "ThreatServiceRequired")
	assert(dependencies.MatchOutcomeCoordinator ~= nil, "MatchOutcomeCoordinatorRequired")
	assert(typeof(dependencies.SurvivorStateConfigProvider) == "table"
		and typeof(dependencies.SurvivorStateConfigProvider.GetConfig) == "function", "SurvivorStateConfigProviderRequired")
	assert(typeof(dependencies.CombatConfigProvider) == "table"
		and typeof(dependencies.CombatConfigProvider.GetConfig) == "function", "CombatConfigProviderRequired")
	assert(typeof(dependencies.ResultSnapshotBuilder) == "table"
		and typeof(dependencies.ResultSnapshotBuilder.Build) == "function", "ResultSnapshotBuilderRequired")
	assert(typeof(dependencies.OperationIdFactory) == "function", "OperationIdFactoryRequired")
	assert(typeof(dependencies.ScheduleDisconnectExpiry) == "function", "DisconnectExpirySchedulerRequired")
	assert(typeof(dependencies.ScheduleCleanupRetry) == "function", "CleanupRetrySchedulerRequired")
	assert(typeof(dependencies.ScheduleResultRetry) == "function", "ResultRetrySchedulerRequired")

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
	self._returns = dependencies.ReturnToHubCoordinator
	self._participants = dependencies.SurvivorStateService
	self._combat = dependencies.CombatService
	self._threats = dependencies.ThreatService
	self._outcomes = dependencies.MatchOutcomeCoordinator
	self._survivorStateConfigProvider = dependencies.SurvivorStateConfigProvider
	self._combatConfigProvider = dependencies.CombatConfigProvider
	self._resultSnapshotBuilder = dependencies.ResultSnapshotBuilder
	self._operationIdFactory = dependencies.OperationIdFactory
	self._disconnectExpiryScheduler = dependencies.ScheduleDisconnectExpiry
	self._cleanupRetryScheduler = dependencies.ScheduleCleanupRetry
	self._disconnectRecoveryScheduler = dependencies.ScheduleDisconnectRecoveryRetry or dependencies.ScheduleCleanupRetry
	self._scheduleResultRetryPolicy = dependencies.ScheduleResultRetry
	self._clock = dependencies.Clock or os.time
	self._spawn = dependencies.Spawn or task.spawn
	self._match = nil
	self._timerGeneration = 0
	self._destroyed = false
	self._resolving = false
	self._pendingOutcome = nil
	self._resultRetryScheduled = false
	self._cleaned = false
	self.PhaseChanged = if typeof(dependencies.CreateSignal) == "function"
		then dependencies.CreateSignal()
		else Instance.new("BindableEvent")
	self._returnReadyConnection = self._returns.ReturnReady.Event:Connect(function(matchId)
		if self._match ~= nil and self._match.MatchId == matchId and self._match.Phase == "Results" then
			self:_setPhase("Returning")
		end
	end)
	self._returnConnection = self._returns.ReturnCompleted.Event:Connect(function(matchId)
		if self._match ~= nil and self._match.MatchId == matchId and self._match.Phase == "Returning" then
			self:_setPhase("Closed")
		end
	end)
	self._objectiveConnection = self._objectives.ObjectiveChanged.Event:Connect(function(changeType, matchId)
		if (changeType == "Completed" or changeType == "EscapeUpdated") and self._match ~= nil and self._match.MatchId == matchId then
			self:EvaluateMatchOutcome()
		end
	end)
	self._escapeConnection = nil
	if self._escapeCoordinator ~= nil then self:_bindEscapeCoordinator(self._escapeCoordinator) end
	self._participantConnection = self._participants.StateChanged.Event:Connect(function(matchId)
		task.defer(function()
			if self._match ~= nil and self._match.MatchId == matchId then self:EvaluateMatchOutcome() end
		end)
	end)
	assert(typeof(self._clock) == "function", "InvalidClock")
	local validConfig, reason = self._config.Validate(self._config)
	assert(validConfig, reason or "InvalidConfig")
	return self
end

function MatchService:_bindEscapeCoordinator(coordinator: any)
	if self._escapeConnection ~= nil then
		self._escapeConnection:Disconnect()
		self._escapeConnection = nil
	end
	if coordinator ~= nil and coordinator.EscapeChanged ~= nil then
		self._escapeConnection = coordinator.EscapeChanged.Event:Connect(function(matchId, userId)
			if self._match ~= nil and self._match.MatchId == matchId then
				self:EvaluateMatchOutcome()
			end
		end)
	end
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
	self:_bindEscapeCoordinator(coordinator)
	return true, nil
end

function MatchService:_wildfireReadiness()
	local match = self._match
	if match == nil then return false, nil, "MatchNotInitialized" end
	if match.MapId ~= "CinderlineRidge" then
		return true, { Applicable = false, PendingSpreadCount = 0, RecoveryErrorCount = 0 }, nil
	end
	if typeof(self._wildfire) ~= "table" or typeof(self._wildfire.GetReadiness) ~= "function" then
		return false, nil, "WildfireReadinessApiMissing"
	end
	local ok, ready, snapshot, reason = pcall(
		self._wildfire.GetReadiness,
		self._wildfire,
		match.MatchId
	)
	if not ok then return false, nil, "WildfireReadinessCallFailed" end
	if ready ~= true then return false, snapshot, reason or "WildfireRecoveryRequired" end
	return true, snapshot, nil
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
	local participantStatus, participantSnapshot = self._participants:GetOutcomeSnapshot(match.MatchId)
	local objectiveSnapshot = self._objectives:GetOutcomeSnapshot(match.MatchId)
	local threatSnapshot = self._threats:GetThreatSnapshot(match.MatchId)
	local wildfireReady, wildfireReadiness, wildfireReason = self:_wildfireReadiness()
	local escapedUserIds = {}
	local activeSurvivorCount = 0
	if participantStatus == "Found" and participantSnapshot ~= nil then
		for _, participant in ipairs(participantSnapshot.Participants or {}) do
			if participant.Role == "Survivor" then
				if participant.ParticipationState == "Escaped" then
					table.insert(escapedUserIds, participant.UserId)
				elseif participant.ParticipationState == "Active" or participant.ParticipationState == "Revived"
					or participant.ParticipationState == "Downed" or participant.ParticipationState == "DisconnectedPending" then
					activeSurvivorCount += 1
				end
			end
		end
	end
	table.sort(escapedUserIds)
	local mapDefinition = MapCatalog.GetDefinition(match.MapId)
	return {
		MatchId = match.MatchId,
		MapId = match.MapId,
		MapVersion = match.MapData and match.MapData.MapVersion or nil,
		ThreatArchetypeId = MapCatalog.GetThreatRole(match.MapId),
		ControllerMode = mapDefinition and mapDefinition.ControllerMode or nil,
		Phase = match.Phase,
		PhaseRevision = match.PhaseRevision,
		RosterRevision = match.RosterRevision,
		PhaseStartedAt = match.PhaseStartedAt,
		PhaseDeadline = match.PhaseDeadline,
		PhaseHistory = table.clone(match.PhaseHistory or {}),
		Outcome = match.Outcome,
		OutcomeReason = match.OutcomeReason,
		StartedAt = match.StartedAt,
		CreatedAt = match.CreatedAt,
		EndedAt = match.EndedAt,
		IsPaused = match.IsPaused == true,
		PausePropagationPending = match.PausePropagationPending == true,
		DisconnectRecoveryPending = match.DisconnectRecoveryPending == true,
		DisconnectRecoveryRetryExhausted = match.DisconnectRecoveryRetryExhausted == true,
		ReachedActive = match.ReachedActive == true,
		PausedFromPhase = match.PausedFromPhase,
		PausedRemainingSeconds = match.PausedRemainingSeconds,
		RosterUserIds = table.clone(match.RosterUserIds),
		ThreatUserId = match.ThreatUserId,
		ActiveSurvivorCount = activeSurvivorCount,
		ExtractionReady = objectiveSnapshot and objectiveSnapshot.ExtractionReady == true or false,
		EscapedUserIds = escapedUserIds,
		EscapedCount = #escapedUserIds,
		Assignments = safeAssignments(match.Assignments),
		ParticipantSnapshot = participantSnapshot,
		ParticipantSnapshotStatus = participantStatus,
		ObjectiveSnapshot = objectiveSnapshot,
		ThreatSnapshot = threatSnapshot,
		WildfireReadiness = wildfireReadiness,
		WildfireRecoveryPending = wildfireReady ~= true,
		WildfireRecoveryReason = wildfireReason,
		ResultAggregate = match.ResultAggregate,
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
		or matchRecord.State ~= "Completed"
		or typeof(matchRecord.RosterUserIds) ~= "table"
		or typeof(matchRecord.Roster) ~= "table"
		or not isInteger(matchRecord.RosterRevision) or matchRecord.RosterRevision < 1
		or typeof(matchRecord.PartyGroups) ~= "table" then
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
		local candidateEligibility = MatchService.ResolveInitialRoleEligibility(
			entry.GroupKind, entry.RoleEligibility
		)
		if candidateEligibility == nil then return false, nil, "InvalidRoleEligibility" end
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
		-- This is the initial final-roster role assignment. Normalize every
		-- admitted participant to an eligible candidate; active backfill has a
		-- separate Survivor-only gate and does not call this initialization path.
		roleEligibilityByUserId[entry.UserId] = candidateEligibility
		controllerCandidateCount += 1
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
	if typeof(mapData) ~= "table" or typeof(mapData.MapVersion) ~= "string" or mapData.MapVersion == "" then
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, "ProductionMapVersionMissing"
	end
	matchRecord = table.clone(matchRecord)
	matchRecord.MapVersion = mapData.MapVersion
	matchRecord.ThreatArchetypeId = MapCatalog.GetThreatRole(matchRecord.MapId)
	local baseContext = {
		MatchId = matchRecord.MatchId,
		MapId = matchRecord.MapId,
		MapVersion = mapData.MapVersion,
		RosterRevision = matchRecord.RosterRevision,
		Phase = "Lobby",
		PhaseRevision = 1,
	}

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
	local hazardsReady, _, hazardReason = self._hazards:Initialize(baseContext, mapData, effectDefinitions)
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
		local wildfireReady, _, wildfireReason = self._wildfire:Initialize(baseContext, mapData)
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
		self._disasterController:DestroyMatch(matchRecord.MatchId)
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

	local threatUserId = nil
	local activeSurvivorCount = 0
	for userId, assignment in pairs(assignments) do
		if assignment.Role == "Threat" then
			if threatUserId ~= nil then
				self._roles:ClearAssignments(matchRecord.MatchId)
				self._objectives:ClearObjectives(matchRecord.MatchId)
				self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
				self._wildfire:DestroyMatch(matchRecord.MatchId)
				self._mapLoader:DestroyMap(matchRecord.MatchId)
				return false, nil, "MultipleThreats"
			end
			threatUserId = userId
		elseif assignment.Role == "Survivor" then
			activeSurvivorCount += 1
		end
	end
	if threatUserId == nil or activeSurvivorCount < 1 or activeSurvivorCount > 11
		or activeSurvivorCount ~= #players - 1 then
		self._roles:ClearAssignments(matchRecord.MatchId)
		self._objectives:ClearObjectives(matchRecord.MatchId)
		self._hazards:DestroyMatch(matchRecord.MatchId, "InitializationFailed")
		self._wildfire:DestroyMatch(matchRecord.MatchId)
		self._mapLoader:DestroyMap(matchRecord.MatchId)
		return false, nil, "InvalidRoleAssignments"
	end

	local function cleanupRuntime(reasonCode: string)
		pcall(function() self._outcomes:DestroyMatch(matchRecord.MatchId) end)
		pcall(function() self._threats:DestroyMatch(matchRecord.MatchId, reasonCode) end)
		pcall(function() self._combat:DestroyMatch(matchRecord.MatchId, reasonCode) end)
		pcall(function() self._participants:DestroyMatch(matchRecord.MatchId, reasonCode) end)
		pcall(function() self._escapeCoordinator:DestroyMatch(matchRecord.MatchId) end)
		pcall(function() self._objectiveInteractions:DestroyMatch(matchRecord.MatchId) end)
		pcall(function() self._roles:ClearAssignments(matchRecord.MatchId) end)
		pcall(function() self._objectives:ClearObjectives(matchRecord.MatchId) end)
		pcall(function() self._disasterController:DestroyMatch(matchRecord.MatchId) end)
		pcall(function() self._monsterController:DestroyMatch(matchRecord.MatchId) end)
		pcall(function() self._wildfire:DestroyMatch(matchRecord.MatchId) end)
		pcall(function() self._hazards:DestroyMatch(matchRecord.MatchId, reasonCode) end)
		pcall(function() self._mapLoader:DestroyMap(matchRecord.MatchId) end)
	end

	local stateConfigStatus, stateConfig, stateConfigReason =
		self._survivorStateConfigProvider:GetConfig(baseContext)
	if stateConfigStatus ~= "Found" or typeof(stateConfig) ~= "table" then
		cleanupRuntime("SurvivorStateConfigurationUnavailable")
		return false, nil, stateConfigReason or "SurvivorStateConfigurationUnavailable"
	end
	local stateInitialized, _, stateReason = self._participants:Initialize(
		baseContext, players, assignments, stateConfig
	)
	if not stateInitialized then
		cleanupRuntime("SurvivorStateInitializationFailed")
		return false, nil, stateReason or "SurvivorStateInitializationFailed"
	end

	local combatConfigStatus, combatConfig, combatConfigReason =
		self._combatConfigProvider:GetConfig(baseContext, players, assignments, stateConfig)
	if combatConfigStatus ~= "Found" or typeof(combatConfig) ~= "table" then
		cleanupRuntime("CombatConfigurationUnavailable")
		return false, nil, combatConfigReason or "CombatConfigurationUnavailable"
	end
	combatConfig = table.clone(combatConfig)
	combatConfig.SurvivorStateService = self._participants
	local combatInitialized, _, combatReason = self._combat:Initialize(
		baseContext, players, assignments, combatConfig
	)
	if not combatInitialized then
		cleanupRuntime("CombatInitializationFailed")
		return false, nil, combatReason or "CombatInitializationFailed"
	end

	local threatStatus, _, threatReason = self._threats:Initialize(
		baseContext, mapData, assignments, { Purpose = "Production" }
	)
	if threatStatus ~= "Succeeded" then
		cleanupRuntime("ThreatInitializationFailed")
		return false, nil, threatReason or "ThreatInitializationFailed"
	end
	local outcomeStatus, _, outcomeReason = self._outcomes:Initialize(baseContext)
	if outcomeStatus ~= "Succeeded" and outcomeStatus ~= "AlreadyApplied" then
		cleanupRuntime("OutcomeCoordinatorInitializationFailed")
		return false, nil, outcomeReason or "OutcomeCoordinatorInitializationFailed"
	end

	local activeController = if mapDefinition.Pillar == "Disaster"
		then self._disasterController else self._monsterController
	local injected, injectReason = activeController:SetThreatService(self._threats)
	if not injected then
		cleanupRuntime("ThreatControllerInjectionFailed")
		return false, nil, injectReason or "ThreatControllerInjectionFailed"
	end
	local controllerReady, _, controllerReason = activeController:Initialize(baseContext, mapData)
	if not controllerReady then
		cleanupRuntime("ThreatControllerInitializationFailed")
		return false, nil, controllerReason or "ThreatControllerInitializationFailed"
	end
	local controllerStarted, controllerStartReason = activeController:Start()
	if not controllerStarted then
		cleanupRuntime("ThreatControllerStartupFailed")
		return false, nil, controllerStartReason or "ThreatControllerStartupFailed"
	end

	local playersByUserId = {}
	for _, player in ipairs(players) do playersByUserId[player.UserId] = player end
	local spawned, spawnReason = self._mapLoader:SpawnPlayers(
		matchRecord.MatchId, assignments, playersByUserId
	)
	if not spawned then
		cleanupRuntime("RosterSpawnFailed")
		return false, nil, spawnReason or "RosterSpawnFailed"
	end

	local survivorUserIds = {}
	for userId, assignment in pairs(assignments) do
		if assignment.Role == "Survivor" then table.insert(survivorUserIds, userId) end
	end
	table.sort(survivorUserIds)
	local rosterSet, rosterReason = self._objectives:SetRoster(
		matchRecord.MatchId, matchRecord.RosterUserIds, survivorUserIds, baseContext
	)
	if not rosterSet then
		cleanupRuntime("ObjectiveRosterFailed")
		return false, nil, rosterReason or "ObjectiveRosterFailed"
	end

	local interactionsReady, _, interactionReason = self._objectiveInteractions:Initialize(baseContext, mapData)
	if not interactionsReady then
		cleanupRuntime("ObjectiveInteractionsInitializationFailed")
		return false, nil, interactionReason or "ObjectiveInteractionsInitializationFailed"
	end
	local escapeReady, _, escapeReason = self._escapeCoordinator:Initialize(baseContext, mapData)
	if not escapeReady then
		cleanupRuntime("EscapeCoordinatorInitializationFailed")
		return false, nil, escapeReason or "EscapeCoordinatorInitializationFailed"
	end

	local initializedAt = self:_now()
	self._match = {
		MatchId = matchRecord.MatchId,
		MapId = matchRecord.MapId,
		MapVersion = mapData.MapVersion,
		ThreatArchetypeId = MapCatalog.GetThreatRole(matchRecord.MapId),
		ControllerMode = mapDefinition.ControllerMode,
		RosterRevision = matchRecord.RosterRevision,
		Phase = "Lobby",
		PhaseRevision = 1,
		PhaseStartedAt = initializedAt,
		PhaseDeadline = nil,
		PhaseHistory = { { Phase = "Lobby", PhaseRevision = 1, At = initializedAt } },
		Outcome = nil,
		OutcomeReason = nil,
		ThreatForfeit = false,
		DeadlineReached = false,
		InfrastructureRecoveryPending = false,
		PausePropagationPending = false,
		InfrastructureTerminalFailure = false,
		IsPaused = false,
		PausedFromPhase = nil,
		PausedRemainingSeconds = nil,
		RosterUserIds = table.clone(matchRecord.RosterUserIds),
		Assignments = assignments,
		ThreatUserId = threatUserId,
		ActiveSurvivorCount = activeSurvivorCount,
		DisconnectedUserIds = {},
		DisconnectEvents = {},
		PendingDisconnectRequests = {},
		DisconnectRecoveryPending = false,
		DisconnectRecoveryRetryScheduled = false,
		DisconnectRecoveryRetryExhausted = false,
		DisconnectRecoveryAttempts = 0,
		DisconnectRecoveryPreviousInfrastructurePending = nil,
		MapData = mapData,
		MatchRecord = matchRecord,
		StartedAt = nil,
		ReachedActive = false,
		CreatedAt = initializedAt,
		EndedAt = nil,
		ResultAggregate = nil,
		FinalizationIntentPending = false,
		RuntimeContext = baseContext,
		DownedEnabled = stateConfig.DownedEnabled == true,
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
	local nextRevision = match.PhaseRevision + 1
	local phaseServices = {
		{ Service = self._participants, Name = "SurvivorStateService" },
		{ Service = self._combat, Name = "CombatService" },
		{ Service = self._threats, Name = "ThreatService" },
	}
	for _, entry in ipairs(phaseServices) do
		local ok, status, _, reason = pcall(
			entry.Service.ApplyMatchPhase, entry.Service, match.MatchId, nextPhase, nextRevision
		)
		if not ok or (status ~= "Succeeded" and status ~= "AlreadyApplied") then
			return false, reason or (entry.Name .. "PhaseSynchronizationPending")
		end
	end
	local now = self:_now()
	match.Phase = nextPhase
	match.PhaseRevision = nextRevision
	if nextPhase == "Active" then match.ReachedActive = true end
	match.RuntimeContext.Phase = nextPhase
	match.RuntimeContext.PhaseRevision = nextRevision
	match.PhaseStartedAt = now
	match.PhaseDeadline = nil
	table.insert(match.PhaseHistory, { Phase = nextPhase, PhaseRevision = nextRevision, At = now })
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
	if nextPhase == "Closed" then
		local cleaned, cleanupReason = self:_cleanupMatch()
		if not cleaned then return false, cleanupReason or "MatchCleanupPending" end
	end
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
	local matchId = self._match.MatchId
	local checks = {
		{ Name = "SurvivorStateService", Call = function() return self._participants:GetReadiness(matchId) end },
		{ Name = "CombatService", Call = function() return self._combat:GetReadiness(matchId) end },
		{ Name = "ThreatService", Call = function() return self._threats:GetReadiness(matchId) end },
		{ Name = "ThreatController", Call = function()
			local controller = if self._match.ControllerMode == "EnvironmentController"
				then self._disasterController else self._monsterController
			return controller:GetReadiness(matchId)
		end },
		{ Name = "MapHazardService", Call = function()
			local snapshot, reason = self._hazards:GetReadiness(matchId)
			return typeof(snapshot) == "table" and snapshot.PendingEffectCount == 0, reason
		end },
		{ Name = "WildfireSpreadService", Call = function()
			if self._match.MapId ~= "CinderlineRidge" then return true, nil end
			local ready, _, reason = self:_wildfireReadiness()
			return ready, reason
		end },
		{ Name = "MatchOutcomePolicies", Call = function() return self._outcomes:GetReadiness(self._match.RuntimeContext) end },
	}
	for _, check in ipairs(checks) do
		local ok, ready, reason = pcall(check.Call)
		if not ok or ready ~= true then
			return false, nil, reason or (check.Name .. "NotReady")
		end
	end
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
		self._match.DeadlineReached = true
		self:EvaluateMatchOutcome()
	elseif phase == "Results" then
		local began = self._returns:BeginReturn(self._match.MatchRecord, self._match.ResultAggregate)
		if began then self:_setPhase("Returning") end
		-- When result/return persistence is uncertain, the coordinator's injected
		-- retry policy fires ReturnReady only after obligations are durable.
	elseif phase == "Returning" then
		local returnStatus = self._returns:ReconcileReturn(self._match.MatchId, self._match.MatchRecord)
		if returnStatus == "Complete" then self:_setPhase("Closed") end
	end
end

function MatchService:EvaluateMatchOutcome()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._match == nil then return false, "MatchNotInitialized" end
	if self._match.Outcome ~= nil then return true, self._match.Outcome end
	if self._match.PendingOutcome ~= nil then return false, "ResolutionPending" end
	local context = table.clone(self._match.RuntimeContext)
	context.Phase = self._match.Phase
	context.PhaseRevision = self._match.PhaseRevision
	context.IsPaused = self._match.IsPaused == true
	local wildfireReady = self:_wildfireReadiness()
	local flags = {
		DeadlineReached = self._match.DeadlineReached == true,
		ThreatForfeit = self._match.ThreatForfeit == true,
		PreStartAborted = self._match.PreStartAborted == true,
		InfrastructureRecoveryPending = self._match.InfrastructureRecoveryPending == true
			or self._match.PausePropagationPending == true or self._match.DisconnectRecoveryPending == true
			or wildfireReady ~= true,
		InfrastructureTerminalFailure = self._match.InfrastructureTerminalFailure == true,
		DownedEnabled = self._match.DownedEnabled == true,
	}
	local ok, decision, snapshot, reason = pcall(
		self._outcomes.Evaluate, self._outcomes, context, flags
	)
	if not ok then return false, "OutcomeEvaluationUnavailable" end
	if decision == "Continue" then return true, nil end
	if decision == "SurvivorVictory" or decision == "ThreatVictory" or decision == "AbortedNoContest" then
		return self:ResolveMatch(decision, reason, snapshot)
	end
	return false, reason or "OutcomePending"
end

function MatchService:_scheduleResultRetry(outcome: string)
	if self._resultRetryScheduled or self._destroyed or self._match == nil then return end
	local matchId = self._match.MatchId
	local ok, scheduled = pcall(self._scheduleResultRetryPolicy, matchId, outcome, function()
		self._resultRetryScheduled = false
		if self._destroyed or self._match == nil or self._match.MatchId ~= matchId
			or (self._pendingOutcome ~= outcome and self._match.Outcome ~= outcome) then return end
		if self._match.FinalizationIntentPending == true then
			self:ResumePendingFinalization()
		else
			self:ResolveMatch(outcome)
		end
	end)
	self._resultRetryScheduled = ok and scheduled == true
	if not self._resultRetryScheduled then self.PhaseChanged:Fire("ResultFinalizationRetryUnavailable", self:_snapshot()) end
end

function MatchService:ResumePendingFinalization()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._match == nil then return false, "MatchNotInitialized" end
	local match = self._match
	if match.Outcome ~= nil then
		match.FinalizationIntentPending = false
		self._pendingOutcome = nil
		return self:ResolveMatch(match.Outcome)
	end
	if typeof(self._results.GetFinalizationIntent) ~= "function"
		or typeof(self._results.ResumeFinalization) ~= "function" then
		return false, "DurableFinalizationRecoveryApiMissing"
	end
	if self._resolving then return false, "ResolutionPending" end

	local intentReadOk, intentStatus, intent, intentReason = pcall(
		self._results.GetFinalizationIntent,
		self._results,
		match.MatchId
	)
	if not intentReadOk then
		match.FinalizationIntentPending = true
		return false, "FinalizationIntentReadFailed"
	end
	if intentStatus == "NotFound" then
		match.FinalizationIntentPending = false
		if match.TerminalSnapshot ~= nil and nonEmpty(match.PendingOutcome) then
			return self:ResolveMatch(match.PendingOutcome)
		end
		return true, "NotFound"
	end
	local candidate = nil
	local existingAggregate = nil
	if intentStatus == "Found" and typeof(intent) == "table" then
		candidate = intent.Candidate
	elseif intentStatus == "AlreadyFinalized" and typeof(intent) == "table" then
		existingAggregate = intent
		candidate = intent.Result
	elseif intentStatus == "Pending" or intentStatus == "Unavailable" then
		match.FinalizationIntentPending = true
		return false, intentReason or "FinalizationIntentReadPending"
	else
		match.FinalizationIntentPending = true
		return false, intentReason or intentStatus or "FinalizationIntentRecoveryRequired"
	end
	if typeof(candidate) ~= "table" or not nonEmpty(candidate.Outcome) then
		match.FinalizationIntentPending = true
		return false, "StoredFinalizationCandidateMissing"
	end

	local context = table.clone(match.RuntimeContext)
	context.Phase = match.Phase
	context.PhaseRevision = match.PhaseRevision
	context.IsPaused = match.IsPaused == true
	if typeof(self._outcomes.ValidateStoredCandidate) ~= "function" then
		return false, "StoredOutcomePolicyValidatorMissing"
	end
	if existingAggregate == nil then
		local policyCallOk, policyOk, policyReason = pcall(
			self._outcomes.ValidateStoredCandidate,
			self._outcomes,
			context,
			candidate
		)
		if not policyCallOk or policyOk ~= true then
			match.FinalizationIntentPending = true
			local reason = if policyCallOk then policyReason else "StoredOutcomePolicyValidationFailed"
			self.PhaseChanged:Fire("StoredFinalizationPolicyBlocked:" .. tostring(reason), self:_snapshot())
			return false, reason or "StoredFinalizationPolicyBlocked"
		end
	else
		-- A fully finalized aggregate is already immutable and was committed
		-- under its approved policy revision. Do not strand its result/rewards
		-- merely because the live policy register has since advanced.
		if candidate.MatchId ~= match.RuntimeContext.MatchId
			or candidate.MapId ~= match.RuntimeContext.MapId
			or candidate.MapVersion ~= match.RuntimeContext.MapVersion
			or candidate.RosterRevision ~= match.RuntimeContext.RosterRevision then
			match.FinalizationIntentPending = true
			return false, "FinalizedResultRuntimeIdentityMismatch"
		end
	end

	self._resolving = true
	self:_stopTimer()
	local paused, pauseReason = self:_setGameplayPaused(true)
	if not paused then
		match.InfrastructureRecoveryPending = true
		match.FinalizationIntentPending = true
		self._resolving = false
		self:_scheduleResultRetry(candidate.Outcome)
		return false, pauseReason or "GameplayPauseForFinalizationRecoveryPending"
	end
	match.IsPaused = true
	match.InfrastructureRecoveryPending = false
	match.EndedAt = candidate.EndedAt
	match.PendingOutcome = candidate.Outcome
	match.OutcomeReason = candidate.OutcomeReason
	self._pendingOutcome = candidate.Outcome

	local resultStatus, resultAggregate, resultReason
	if existingAggregate ~= nil then
		resultStatus, resultAggregate, resultReason = "AlreadyFinalized", existingAggregate, nil
	else
		local ok, status, aggregate, reason = pcall(
			self._results.ResumeFinalization,
			self._results,
			match.MatchRecord
		)
		if not ok then
			resultStatus, resultAggregate, resultReason = "Pending", nil, "FinalizationResumeCallFailed"
		else
			resultStatus, resultAggregate, resultReason = status, aggregate, reason
		end
	end
	if resultStatus == "Pending" or resultStatus == "Unavailable" then
		match.FinalizationIntentPending = true
		self._resolving = false
		self:_scheduleResultRetry(candidate.Outcome)
		self.PhaseChanged:Fire("StoredFinalizationPending", self:_snapshot())
		return false, resultReason or "FinalizationResumePending"
	end
	if resultStatus ~= "Finalized" and resultStatus ~= "AlreadyFinalized"
		or typeof(resultAggregate) ~= "table" or typeof(resultAggregate.Result) ~= "table" then
		match.FinalizationIntentPending = true
		self._resolving = false
		self.PhaseChanged:Fire("StoredFinalizationBlocked:" .. tostring(resultReason or resultStatus), self:_snapshot())
		return false, resultReason or resultStatus or "StoredFinalizationRejected"
	end

	if resultAggregate.Result.ResultFingerprint ~= candidate.ResultFingerprint
		or resultAggregate.Result.Outcome ~= candidate.Outcome then
		match.FinalizationIntentPending = true
		self._resolving = false
		return false, "RecoveredFinalResultIdentityMismatch"
	end
	match.Outcome = candidate.Outcome
	match.ResultAggregate = resultAggregate
	match.PendingOutcome = nil
	match.FinalizationIntentPending = false
	match.RewardHandoffPending = true
	match.ResultTransitionPending = true
	self._pendingOutcome = nil
	self._resolving = false
	return self:ResolveMatch(candidate.Outcome)
end

function MatchService:ResolveMatch(outcome: string, outcomeReason: string?, _evaluatedSnapshot: any?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._match == nil then return false, "MatchNotInitialized" end
	local match = self._match
	if match.Phase == "Returning" or match.Phase == "Closed" then return false, "MatchAlreadyClosed" end
	if not VALID_OUTCOMES[outcome] then return false, "InvalidOutcome" end
	if self._resolving then return false, "ResolutionPending" end
	if match.Outcome ~= nil then
		if match.Outcome ~= outcome then return false, "OutcomeAlreadyCommitted" end
		if self._resultRetryScheduled then return false, "ResolutionPending" end
		if match.RewardHandoffPending == true then
			local activationOk, activated, activationReason = pcall(
				self._rewards.SetActiveMatch, self._rewards, match.MatchId
			)
			if not activationOk or activated ~= true then
				self:_scheduleResultRetry(outcome)
				return false, activationReason or "RewardHandoffPending"
			end
			match.RewardHandoffPending = false
			self._spawn(function() pcall(function() self._rewards:DeliverPending(match.MatchId) end) end)
		end
		if match.Phase ~= "Results" then
			match.ResultTransitionPending = true
			local transitioned, transitionReason = self:_setPhase("Results")
			if not transitioned then
				self:_scheduleResultRetry(outcome)
				return false, transitionReason or "ResultsPhaseTransitionPending"
			end
			match.ResultTransitionPending = false
		end
		return true, nil
	end
	if self._pendingOutcome ~= nil and self._pendingOutcome ~= outcome then return false, "OutcomeAlreadyPending" end
	if match.PendingOutcome ~= nil and match.PendingOutcome ~= outcome then return false, "OutcomeAlreadyPending" end
	if self._resultRetryScheduled then return false, "ResolutionPending" end

	if match.PendingOutcome == nil then
		local context = table.clone(match.RuntimeContext)
		context.Phase = match.Phase
		context.PhaseRevision = match.PhaseRevision
		context.IsPaused = match.IsPaused == true
		local wildfireReady = self:_wildfireReadiness()
		local flags = {
			DeadlineReached = match.DeadlineReached == true,
			ThreatForfeit = match.ThreatForfeit == true,
			PreStartAborted = match.PreStartAborted == true,
			InfrastructureRecoveryPending = match.InfrastructureRecoveryPending == true
				or match.PausePropagationPending == true or match.DisconnectRecoveryPending == true
				or wildfireReady ~= true,
			InfrastructureTerminalFailure = match.InfrastructureTerminalFailure == true,
			DownedEnabled = match.DownedEnabled == true,
		}
		local decisionOk, authorizedOutcome, canonicalOutcomeSnapshot, policyReason = pcall(
			self._outcomes.Evaluate, self._outcomes, context, flags
		)
		if not decisionOk or authorizedOutcome ~= outcome or typeof(canonicalOutcomeSnapshot) ~= "table" then
			return false, policyReason or "OutcomeNotAuthorizedByCanonicalPolicy"
		end
		match.PendingOutcome = outcome
		match.OutcomePolicySnapshot = canonicalOutcomeSnapshot
		match.OutcomeReason = outcomeReason or policyReason
		self._pendingOutcome = outcome
	end

	self._resolving = true
	self:_stopTimer()
	if match.TerminalSnapshot == nil then
		local paused, pauseReason = self:_setGameplayPaused(true)
		if not paused then
			match.InfrastructureRecoveryPending = true
			self._resolving = false
			self:_scheduleResultRetry(outcome)
			return false, pauseReason or "GameplayPauseBeforeResultPending"
		end
		match.IsPaused = true
		match.InfrastructureRecoveryPending = false
		if match.EndedAt == nil then match.EndedAt = self:_now() end
		local participantStatus, participantSnapshot = self._participants:GetOutcomeSnapshot(match.MatchId)
		local objectiveOutcomeSnapshot = self._objectives:GetOutcomeSnapshot(match.MatchId)
		local objectiveRows, objectiveRowsReason = self._objectives:GetAllObjectiveSnapshots(match.MatchId)
		if participantStatus ~= "Found" or typeof(participantSnapshot) ~= "table"
			or typeof(objectiveOutcomeSnapshot) ~= "table" or typeof(objectiveRows) ~= "table" then
			self._resolving = false
			self:_scheduleResultRetry(outcome)
			return false, objectiveRowsReason or "TerminalFactsUnavailable"
		end
		local objectiveSnapshot = {
			Outcome = objectiveOutcomeSnapshot,
			Objectives = objectiveRows,
		}
		local matchSnapshot = self:_snapshot()
		if typeof(matchSnapshot.ThreatSnapshot) ~= "table"
			or typeof(matchSnapshot.ThreatSnapshot.Requests) ~= "table" then
			self._resolving = false
			self:_scheduleResultRetry(outcome)
			return false, "ThreatOperationFactsUnavailable"
		end
		local policySnapshot = match.OutcomePolicySnapshot
		matchSnapshot.ResultDefinitionVersion = policySnapshot.ResultDefinitionVersion
		matchSnapshot.PolicyRevision = policySnapshot.PolicyRevision
		matchSnapshot.SurvivorVictoryPolicyVersion = policySnapshot.SurvivorVictoryPolicyVersion
		matchSnapshot.DisconnectPolicyVersion = policySnapshot.DisconnectPolicyVersion
		local buildOk, terminalSnapshot = pcall(
			self._resultSnapshotBuilder.Build,
			match.MatchRecord,
			outcome,
			matchSnapshot,
			participantSnapshot,
			objectiveSnapshot,
			match.OutcomeReason
		)
		if not buildOk or typeof(terminalSnapshot) ~= "table" or typeof(terminalSnapshot.Result) ~= "table" then
			self._resolving = false
			self.PhaseChanged:Fire("ResultFactsBlocked", self:_snapshot())
			return false, "TerminalResultFactsInvalid"
		end
		match.TerminalSnapshot = terminalSnapshot
	end

	local ok, resultStatus, resultAggregate, resultReason = pcall(function()
		return self._results:FinalizeMatch(match.MatchRecord, outcome, match.TerminalSnapshot)
	end)
	if not ok or resultStatus == "Pending" or resultStatus == "Unavailable" then
		local intentStatus = "Unavailable"
		if typeof(self._results.GetFinalizationIntent) == "function" then
			local intentReadOk, status = pcall(self._results.GetFinalizationIntent, self._results, match.MatchId)
			if intentReadOk then intentStatus = status end
		end
		match.FinalizationIntentPending = intentStatus == "Found"
			or intentStatus == "Pending" or intentStatus == "Unavailable"
		self._resolving = false
		self:_scheduleResultRetry(outcome)
		return false, resultReason or resultStatus or "ResultPersistencePending"
	end
	if resultStatus ~= "Finalized" and resultStatus ~= "AlreadyFinalized" then
		self._resolving = false
		self.PhaseChanged:Fire("ResultFinalizationBlocked", self:_snapshot())
		return false, resultReason or resultStatus or "ResultFinalizationRejected"
	end

	-- The exact terminal candidate is reused on every persistence retry. Gameplay
	-- remains paused until the result is durable and the Results phase is committed.
	match.Outcome = outcome
	match.ResultAggregate = resultAggregate
	match.PendingOutcome = nil
	match.FinalizationIntentPending = false
	self._pendingOutcome = nil
	local activationOk, activated, activationReason = pcall(
		self._rewards.SetActiveMatch, self._rewards, match.MatchId
	)
	if not activationOk or activated ~= true then
		match.RewardHandoffPending = true
		match.ResultTransitionPending = true
		self._resolving = false
		self:_scheduleResultRetry(outcome)
		return false, activationReason or "RewardHandoffPending"
	end
	match.RewardHandoffPending = false
	self._spawn(function() pcall(function() self._rewards:DeliverPending(match.MatchId) end) end)
	match.ResultTransitionPending = true
	local transitioned, phaseReason = self:_setPhase("Results")
	if not transitioned then
		self._resolving = false
		self:_scheduleResultRetry(outcome)
		return false, phaseReason or "ResultsPhaseTransitionPending"
	end
	match.ResultTransitionPending = false
	self._resolving = false
	return true, nil
end

function MatchService:_setGameplayPaused(paused: boolean)
	local match = self._match
	if match == nil then return false, "MatchNotInitialized" end
	local pauseOrder = {
		{ "ThreatService", self._threats },
		{ "ObjectiveService", self._objectives },
		{ "EscapeCoordinator", self._escapeCoordinator },
		{ "CombatService", self._combat },
		{ "SurvivorStateService", self._participants },
		{ "MapHazardService", self._hazards },
		{ "WildfireSpreadService", self._wildfire },
	}
	local resumeOrder = {
		{ "MapHazardService", self._hazards },
		{ "WildfireSpreadService", self._wildfire },
		{ "CombatService", self._combat },
		{ "SurvivorStateService", self._participants },
		{ "ObjectiveService", self._objectives },
		{ "EscapeCoordinator", self._escapeCoordinator },
		{ "ThreatService", self._threats },
	}
	local ordered = if paused then pauseOrder else resumeOrder
	local failures = {}
	for _, entry in ipairs(ordered) do
		local serviceName, service = entry[1], entry[2]
		if typeof(service) ~= "table" or typeof(service.SetMatchPaused) ~= "function" then
			table.insert(failures, serviceName .. ":PauseApiMissing")
		else
			local ok, status, reason = pcall(service.SetMatchPaused, service, match.MatchId, paused)
			if not ok or status ~= true then
				table.insert(failures, serviceName .. ":" .. tostring(reason or status or "PauseRejected"))
			end
		end
	end
	if #failures > 0 then
		-- A partial resume is never allowed: reassert pause across every domain.
		if not paused then
			for _, entry in ipairs(pauseOrder) do
				local service = entry[2]
				if typeof(service) == "table" and typeof(service.SetMatchPaused) == "function" then
					pcall(service.SetMatchPaused, service, match.MatchId, true)
				end
			end
		end
		match.PausePropagationPending = true
		return false, table.concat(failures, "|")
	end
	match.PausePropagationPending = false
	return true, nil
end

function MatchService:_pauseForThreatDisconnect(disconnectId: string, graceDeadline: number)
	local match = self._match
	if match == nil then return false, "MatchNotInitialized" end
	if match.IsPaused then
		if match.ThreatDisconnectId == disconnectId then return self:_setGameplayPaused(true) end
		return false, "ConflictingThreatDisconnect"
	end
	local now = self:_now()
	match.IsPaused = true
	match.PausedFromPhase = match.Phase
	match.PausedRemainingSeconds = if finite(match.PhaseDeadline)
		then math.max(0, match.PhaseDeadline - now) else nil
	match.ThreatDisconnectId = disconnectId
	match.ThreatDisconnectGraceDeadline = graceDeadline
	match.PhaseDeadline = nil
	self:_stopTimer()
	local propagated, propagationReason = self:_setGameplayPaused(true)
	self.PhaseChanged:Fire("Paused", self:_snapshot())
	if not propagated then return false, "PausePropagationPending:" .. tostring(propagationReason) end
	return true, nil
end

function MatchService:_resumeAfterThreatRejoin()
	local match = self._match
	if match == nil then return false, "MatchNotInitialized" end
	if not match.IsPaused and not match.PausePropagationPending then return true, nil end
	local remaining = match.PausedRemainingSeconds
	local resumed, resumeReason = self:_setGameplayPaused(false)
	if not resumed then
		self.PhaseChanged:Fire("ResumePropagationPending", self:_snapshot())
		return false, "ResumePropagationPending:" .. tostring(resumeReason)
	end
	match.IsPaused = false
	match.PausedFromPhase = nil
	match.PausedRemainingSeconds = nil
	match.ThreatDisconnectId = nil
	match.ThreatDisconnectGraceDeadline = nil
	if finite(remaining) then self:_schedulePhaseTimer(match.Phase, remaining) end
	self.PhaseChanged:Fire("Resumed", self:_snapshot())
	return true, nil
end

function MatchService:_refreshDisconnectRecoveryFlags()
	local match = self._match
	if match == nil then return end
	local hasPending = next(match.PendingDisconnectRequests or {}) ~= nil
	for _, event in pairs(match.DisconnectEvents or {}) do
		if event.ExpiryCompleted ~= true and event.ExpiryScheduled ~= true and finite(event.GraceDeadline) then
			hasPending = true
			break
		end
	end
	match.DisconnectRecoveryPending = hasPending
	if hasPending then
		match.InfrastructureRecoveryPending = true
	else
		match.InfrastructureRecoveryRetryPending = false
		match.InfrastructureRecoveryPending = match.DisconnectRecoveryPreviousInfrastructurePending == true
			or match.PausePropagationPending == true
			or match.InfrastructureTerminalFailure == true
		match.DisconnectRecoveryRetryExhausted = false
		match.DisconnectRecoveryPreviousInfrastructurePending = nil
	end
end

function MatchService:_scheduleDisconnectRecoveryRetry()
	local match = self._match
	if match == nil or self._destroyed then return false, "MatchNotInitialized" end
	local hasOutstanding = next(match.PendingDisconnectRequests or {}) ~= nil
	if not hasOutstanding then
		for _, event in pairs(match.DisconnectEvents or {}) do
			if event.GraceExpiryPending == true
				or (event.Role == "Threat" and match.PausePropagationPending == true)
				or (event.ExpiryCompleted ~= true and event.ExpiryScheduled ~= true and finite(event.GraceDeadline)) then
				hasOutstanding = true
				break
			end
		end
	end
	if not hasOutstanding then
		self:_refreshDisconnectRecoveryFlags()
		return true, nil
	end
	if match.DisconnectRecoveryRetryScheduled == true then return true, nil end
	local attempt = (match.DisconnectRecoveryAttempts or 0) + 1
	local matchId = match.MatchId
	local key = "disconnect-recovery:" .. matchId
	local ok, scheduled, reason = pcall(
		self._disconnectRecoveryScheduler,
		key,
		attempt,
		function()
			if self._destroyed or self._match == nil or self._match.MatchId ~= matchId then return end
			self._match.DisconnectRecoveryRetryScheduled = false
			self:RetryPendingDisconnects()
		end
	)
	if not ok or scheduled ~= true then
		match.DisconnectRecoveryRetryExhausted = reason == "RetryAttemptsExhausted"
		match.InfrastructureRecoveryPending = true
		self.PhaseChanged:Fire("DisconnectRecoveryRetryUnavailable", self:_snapshot())
		return false, reason or "DisconnectRecoveryRetryUnavailable"
	end
	match.DisconnectRecoveryAttempts = attempt
	match.DisconnectRecoveryRetryScheduled = true
	match.DisconnectRecoveryRetryExhausted = false
	return true, nil
end

function MatchService:_attemptDisconnectRequest(userId: number, request: any)
	local match = self._match
	if match == nil or typeof(request) ~= "table" or request.UserId ~= userId
		or request.MatchId ~= match.MatchId then
		return false, "DisconnectRecoveryRequestInvalid"
	end
	local player = request.Player
	if player == nil then return false, "DisconnectRecoveryPlayerMissing" end
	local participantStatus, participant = self._participants:GetParticipantSnapshot(match.MatchId, userId)
	if participantStatus == "Found" and participant ~= nil then
		local state = participant.ParticipationState or participant.State
		if state == "DisconnectedTerminal" then
			match.PendingDisconnectRequests[userId] = nil
			match.DisconnectedUserIds[userId] = true
			request.Player = nil
			self:_refreshDisconnectRecoveryFlags()
			return true, nil
		elseif state == "Escaped" or state == "Eliminated" then
			match.PendingDisconnectRequests[userId] = nil
			request.Player = nil
			self:_refreshDisconnectRecoveryFlags()
			return true, nil
		end
	end
	local context = table.clone(match.RuntimeContext)
	context.Phase = match.Phase
	context.PhaseRevision = match.PhaseRevision
	context.IsPaused = match.IsPaused == true
	local callOk, action, detail, reason = pcall(
		self._outcomes.HandleDisconnect, self._outcomes, context, player, request
	)
	if not callOk or action == "Pending" or action == "RecoveryPending" or action == "Unavailable" then
		request.LastReason = if callOk then (reason or action) else "DisconnectPolicyUnavailable"
		request.LastAttemptAt = self:_now()
		match.InfrastructureRecoveryPending = true
		self:_scheduleDisconnectRecoveryRetry()
		self.PhaseChanged:Fire("DisconnectRecoveryPending", self:_snapshot())
		return false, request.LastReason
	end
	if action == "Rejected" then
		request.LastReason = reason or "DisconnectEventRejected"
		match.InfrastructureRecoveryPending = true
		self:_scheduleDisconnectRecoveryRetry()
		return false, request.LastReason
	end

	local resultIdentityMatches = typeof(detail) == "table"
		and detail.UserId == userId
		and detail.DisconnectId == request.DisconnectId
		and detail.OccurredAt == request.OccurredAt
		and detail.PolicyRevision == request.PolicyRevision
	if resultIdentityMatches then
		if action == "AbortPreStart" then
			resultIdentityMatches = detail.GraceDeadline == nil
		else
			resultIdentityMatches = detail.GraceDeadline == request.GraceDeadline
		end
	end
	if not resultIdentityMatches then
		request.LastReason = "DisconnectRecoveryResultIdentityMismatch"
		match.InfrastructureRecoveryPending = true
		self:_scheduleDisconnectRecoveryRetry()
		return false, request.LastReason
	end

	match.PendingDisconnectRequests[userId] = nil
	match.DisconnectedUserIds[userId] = true
	request.Player = nil

	if action == "AbortPreStart" then
		self:_refreshDisconnectRecoveryFlags()
		match.PreStartAborted = true
		match.EndedAt = self:_now()
		return self:ResolveMatch("AbortedNoContest", reason, detail)
	elseif action == "PauseMatch" or action == "MarkDisconnectedPending" then
		local event = {
			DisconnectId = detail.DisconnectId,
			OccurredAt = detail.OccurredAt,
			GraceDeadline = detail.GraceDeadline,
			Role = match.Assignments[userId].Role,
			ExpiryScheduled = false,
		}
		match.DisconnectEvents[userId] = event
		if action == "PauseMatch" then
			local paused, pauseReason = self:_pauseForThreatDisconnect(detail.DisconnectId, detail.GraceDeadline)
			if not paused then
				match.DisconnectRecoveryPending = true
				match.InfrastructureRecoveryPending = true
				self:_scheduleDisconnectRecoveryRetry()
				self.PhaseChanged:Fire("ThreatDisconnectPausePending", self:_snapshot())
				return false, pauseReason or "ThreatDisconnectPausePending"
			end
		end
		local scheduled, scheduleReason = self:_scheduleDisconnectExpiry(userId, detail.DisconnectId, detail.GraceDeadline)
		event.ExpiryScheduled = scheduled == true
		if not scheduled then
			match.DisconnectRecoveryPending = true
			self:_scheduleDisconnectRecoveryRetry()
			return false, scheduleReason or "DisconnectExpirySchedulingPending"
		end
		self:_refreshDisconnectRecoveryFlags()
		return true, nil
	end

	request.LastReason = "UnexpectedDisconnectAction:" .. tostring(action)
	match.InfrastructureRecoveryPending = true
	return false, request.LastReason
end

function MatchService:_startDisconnectRecovery(userId: number, player: any)
	local match = self._match
	if match == nil or match.Assignments[userId] == nil then return true, nil end
	local participantStatus, participant = self._participants:GetParticipantSnapshot(match.MatchId, userId)
	if participantStatus == "Found" and participant ~= nil then
		if participant.ParticipationState == "Escaped" or participant.ParticipationState == "Eliminated"
			or participant.ParticipationState == "DisconnectedTerminal" then
			return true, nil
		end
	end
	if match.DisconnectedUserIds[userId] == true then
		local existingEvent = match.DisconnectEvents[userId]
		if existingEvent ~= nil and existingEvent.ExpiryCompleted ~= true
			and existingEvent.ExpiryScheduled ~= true then
			local scheduled, reason = self:_scheduleDisconnectExpiry(
				userId, existingEvent.DisconnectId, existingEvent.GraceDeadline
			)
			existingEvent.ExpiryScheduled = scheduled == true
			if not scheduled then
				match.DisconnectRecoveryPending = true
				self:_scheduleDisconnectRecoveryRetry()
			else
				self:_refreshDisconnectRecoveryFlags()
			end
			return scheduled, reason
		end
		return true, nil
	end
	local request = match.PendingDisconnectRequests[userId]
	if request == nil then
		local occurredAt = self:_now()
		local idOk, disconnectId = pcall(
			self._operationIdFactory, match.MatchId, userId, "Disconnect"
		)
		if not idOk or not nonEmpty(disconnectId) or not finite(occurredAt) then
			match.InfrastructureRecoveryPending = true
			return false, "DisconnectOperationIdentityUnavailable"
		end
		if next(match.PendingDisconnectRequests) == nil then
			match.DisconnectRecoveryPreviousInfrastructurePending = match.InfrastructureRecoveryPending == true
		end
		request = {
			MatchId = match.MatchId,
			UserId = userId,
			Player = player,
			DisconnectId = disconnectId,
			OccurredAt = occurredAt,
			GraceDeadline = nil,
		}
		match.PendingDisconnectRequests[userId] = request
		match.DisconnectRecoveryPending = true
		match.InfrastructureRecoveryPending = true
	else
		request.Player = player or request.Player
	end
	return self:_attemptDisconnectRequest(userId, request)
end

function MatchService:RetryPendingDisconnects()
	if self._destroyed or self._match == nil then return false, "MatchNotInitialized" end
	local match = self._match
	if self._disconnectRecoveryProcessing == true then return false, "DisconnectRecoveryAlreadyRunning" end
	local hasWork = next(match.PendingDisconnectRequests or {}) ~= nil
	if not hasWork then
		for _, event in pairs(match.DisconnectEvents or {}) do
			if event.GraceExpiryPending == true
				or (event.Role == "Threat" and match.PausePropagationPending == true)
				or (event.ExpiryCompleted ~= true and event.ExpiryScheduled ~= true and finite(event.GraceDeadline)) then
				hasWork = true
				break
			end
		end
	end
	if not hasWork then
		self:_refreshDisconnectRecoveryFlags()
		return true, nil
	end
	self._disconnectRecoveryProcessing = true
	local userIds = {}
	for userId in pairs(match.PendingDisconnectRequests) do table.insert(userIds, userId) end
	table.sort(userIds)
	local failures = {}
	for _, userId in ipairs(userIds) do
		local request = match.PendingDisconnectRequests[userId]
		if request ~= nil then
			local ok, reason = self:_attemptDisconnectRequest(userId, request)
			if not ok then table.insert(failures, tostring(reason)) end
		end
	end
	for userId, event in pairs(match.DisconnectEvents or {}) do
		if event.Role == "Threat" and match.PausePropagationPending == true then
			local paused, pauseReason = self:_setGameplayPaused(true)
			if not paused then
				table.insert(failures, tostring(pauseReason or "ThreatDisconnectPauseRecoveryPending"))
			end
		end
		if event.GraceExpiryPending == true then
			local ok, reason = self:HandleDisconnectGraceExpired(userId, event.DisconnectId, event.GraceDeadline)
			if not ok then table.insert(failures, tostring(reason or "DisconnectGraceExpiryPending")) end
		elseif event.ExpiryScheduled ~= true and event.ExpiryCompleted ~= true and finite(event.GraceDeadline) then
			local ok, reason = self:_scheduleDisconnectExpiry(userId, event.DisconnectId, event.GraceDeadline)
			event.ExpiryScheduled = ok == true
			if not ok then
				event.GraceExpiryPending = false
				table.insert(failures, tostring(reason or "DisconnectExpirySchedulingPending"))
			end
		end
	end
	self._disconnectRecoveryProcessing = false
	self:_refreshDisconnectRecoveryFlags()
	if #failures > 0 then return false, table.concat(failures, "|") end
	return next(match.PendingDisconnectRequests) == nil, nil
end

function MatchService:_scheduleDisconnectExpiry(userId: number, disconnectId: string, graceDeadline: number)
	local matchId = self._match.MatchId
	local ok, scheduled = pcall(
		self._disconnectExpiryScheduler,
		matchId,
		userId,
		disconnectId,
		graceDeadline,
		function()
			self:HandleDisconnectGraceExpired(userId, disconnectId, graceDeadline)
		end
	)
	if not ok or scheduled ~= true then
		self._match.InfrastructureRecoveryPending = true
		self.PhaseChanged:Fire("DisconnectExpirySchedulingPending", self:_snapshot())
		return false, "DisconnectExpirySchedulingPending"
	end
	return true, nil
end

function MatchService:HandleDisconnectGraceExpired(userId: number, disconnectId: string, graceDeadline: number)
	if self._destroyed or self._match == nil then return false, "MatchNotInitialized" end
	local match = self._match
	if match.PendingOutcome ~= nil or match.Outcome ~= nil then return true, "ResolutionPending" end
	local event = match.DisconnectEvents[userId]
	if event == nil or event.DisconnectId ~= disconnectId or event.GraceDeadline ~= graceDeadline then
		return false, "StaleDisconnectExpiry"
	end
	-- The timer is consumed before canonical policy/state work begins. Any
	-- pending infrastructure response re-enters the same bounded recovery loop.
	event.ExpiryScheduled = false
	event.GraceExpiryPending = false
	local function keepPending(reasonCode: string)
		event.GraceExpiryPending = true
		match.DisconnectRecoveryPending = true
		match.InfrastructureRecoveryPending = true
		self:_scheduleDisconnectRecoveryRetry()
		self.PhaseChanged:Fire("DisconnectGraceExpiryPending", self:_snapshot())
		return false, reasonCode
	end
	if match.PausePropagationPending then
		local propagated, propagationReason = self:_setGameplayPaused(true)
		if not propagated then
			return keepPending("ThreatDisconnectPauseReconciliationPending:" .. tostring(propagationReason))
		end
	end
	local context = table.clone(match.RuntimeContext)
	context.Phase = match.Phase
	context.PhaseRevision = match.PhaseRevision
	context.IsPaused = match.IsPaused == true
	local flags = {
		DeadlineReached = match.DeadlineReached == true,
		ThreatForfeit = match.ThreatForfeit == true,
		InfrastructureRecoveryPending = match.InfrastructureRecoveryPending == true
			or match.PausePropagationPending == true or match.DisconnectRecoveryPending == true,
		DownedEnabled = match.DownedEnabled == true,
	}
	local ok, action, detail, reason = pcall(
		self._outcomes.HandleGraceExpired, self._outcomes,
		context, userId, disconnectId, graceDeadline, flags
	)
	if not ok then return keepPending("DisconnectPolicyRecoveryPending") end
	if action == "Pending" or action == "RecoveryPending" or action == "Unavailable" then
		return keepPending(reason or action)
	end
	if action == "ThreatForfeit" then
		event.ExpiryCompleted = true
		match.ThreatForfeit = true
		self:_refreshDisconnectRecoveryFlags()
		-- Keep every gameplay domain paused while the durable result is finalized.
		return self:ResolveMatch("SurvivorVictory", reason, detail)
	elseif action == "MarkDisconnectedTerminal" then
		event.ExpiryCompleted = true
		self:_refreshDisconnectRecoveryFlags()
		return self:EvaluateMatchOutcome()
	elseif action == "Rejected" then
		if reason == "StaleOrEarlyGraceExpiry" then
			-- Timers may fire before the authoritative clock boundary. Re-arm
			-- the same disconnect/deadline; an early callback is not completion.
			local rescheduled, scheduleReason = self:_scheduleDisconnectExpiry(
				userId, disconnectId, graceDeadline
			)
			if rescheduled then
				event.ExpiryScheduled = true
				event.GraceExpiryPending = false
				self:_refreshDisconnectRecoveryFlags()
				return false, reason
			end
			return keepPending(scheduleReason or "DisconnectExpiryReschedulePending")
		end
		event.ExpiryCompleted = true
		self:_refreshDisconnectRecoveryFlags()
		return false, reason or "DisconnectExpiryRejected"
	end
	return keepPending(reason or "DisconnectExpiryPending")
end

function MatchService:HandleVerifiedRejoin(player: any, transferIdentity: any)
	if self._destroyed or self._match == nil then return false, "MatchNotInitialized" end
	if typeof(player) ~= "Instance" or not player:IsA("Player") then return false, "InvalidPlayer" end
	local match = self._match
	if match.PendingOutcome ~= nil or match.Outcome ~= nil then return false, "MatchResolutionPending" end
	local context = table.clone(match.RuntimeContext)
	context.Phase = match.Phase
	context.PhaseRevision = match.PhaseRevision
	context.IsPaused = match.IsPaused == true
	local ok, action, detail, reason = pcall(
		self._outcomes.HandleVerifiedRejoin, self._outcomes, context, player, transferIdentity
	)
	if not ok then return false, "ReconnectPolicyUnavailable" end
	if action ~= "RejoinAccepted" then return false, reason or "ReconnectRejected" end
	match.DisconnectedUserIds[player.UserId] = nil
	match.DisconnectEvents[player.UserId] = nil
	match.PendingDisconnectRequests[player.UserId] = nil
	self:_refreshDisconnectRecoveryFlags()
	if detail ~= nil and detail.MatchState == "Resume" and player.UserId == match.ThreatUserId then
		return self:_resumeAfterThreatRejoin()
	end
	return true, nil
end

function MatchService:HandlePlayerRemoving(player: any)
	if self._match == nil or typeof(player) ~= "Instance" or not player:IsA("Player") then
		return true, nil
	end
	local match = self._match
	local userId = player.UserId
	if match.PendingOutcome ~= nil or match.Outcome ~= nil then return true, nil end
	if match.Assignments[userId] == nil then return true, nil end
	if match.Phase == "Results" or match.Phase == "Returning" or match.Phase == "Closed" then
		return true, nil
	end
	-- Do not commit the duplicate-disconnect marker until canonical participant
	-- state and the policy decision are accepted. Pending recovery keeps the
	-- exact request so a later attempt cannot mint a new ID/deadline.
	return self:_startDisconnectRecovery(userId, player)
end

function MatchService:GetPhase()
	return self._match and self._match.Phase or nil
end

function MatchService:GetThreatControllerSnapshot(player: Player)
	if self._destroyed or self._match == nil then return "NotFound", nil, "MatchNotInitialized" end
	local match = self._match
	if typeof(player) ~= "Instance" or not player:IsA("Player")
		or match.ThreatUserId ~= player.UserId or not self._roles:IsThreat(player) then
		return "Rejected", nil, "ThreatControllerUnauthorized"
	end
	local participantStatus, participantSnapshot = self._participants:GetOutcomeSnapshot(match.MatchId)
	local objectiveSnapshot = self._objectives:GetOutcomeSnapshot(match.MatchId)
	local objectiveProgress = self._objectives:GetAllObjectiveSnapshots(match.MatchId)
	if participantStatus ~= "Found" or typeof(participantSnapshot) ~= "table"
		or typeof(objectiveSnapshot) ~= "table" or typeof(objectiveProgress) ~= "table" then
		return "Unavailable", nil, "ThreatControllerSnapshotUnavailable"
	end
	local activeSurvivorCount, escapedCount = 0, 0
	for _, participant in ipairs(participantSnapshot.Participants or {}) do
		if participant.Role == "Survivor" then
			if participant.ParticipationState == "Escaped" then
				escapedCount += 1
			elseif participant.ParticipationState == "Active" or participant.ParticipationState == "Downed"
				or participant.ParticipationState == "DisconnectedPending" then
				activeSurvivorCount += 1
			end
		end
	end
	local objectives = {}
	for _, objective in ipairs(objectiveProgress) do
		table.insert(objectives, {
			ObjectiveId = objective.ObjectiveId,
			ObjectiveType = objective.ObjectiveType,
			State = objective.State,
			Progress = objective.Progress,
			RequiredProgress = objective.RequiredProgress,
		})
	end
	local now = self:_now()
	local hazards = {}
	local manifest = match.MapData and match.MapData.Manifest
	for _, regionId in ipairs(manifest and manifest.Regions or {}) do
		local hazardStatus, regionSnapshot = self._hazards:GetRegionHazardSnapshot(
			match.MatchId, match.MapVersion, regionId
		)
		if hazardStatus == "Succeeded" and typeof(regionSnapshot) == "table" then
			for _, effect in ipairs(regionSnapshot.Effects or {}) do
				table.insert(hazards, {
					RegionId = regionId,
					EffectDefinitionId = effect.EffectDefinitionId,
					HazardType = effect.HazardType,
					State = effect.State,
					RemainingSeconds = finite(effect.ExpiresAt) and math.max(0, effect.ExpiresAt - now) or nil,
				})
			end
		end
	end
	table.sort(hazards, function(a, b)
		if a.RegionId ~= b.RegionId then return a.RegionId < b.RegionId end
		return tostring(a.EffectDefinitionId) < tostring(b.EffectDefinitionId)
	end)
	return "Found", {
		MatchId = match.MatchId,
		MapId = match.MapId,
		MapVersion = match.MapVersion,
		ThreatArchetypeId = match.MatchRecord.ThreatArchetypeId,
		ControllerMode = match.ControllerMode,
		ControllerAnchorCFrame = if match.ControllerMode == "EnvironmentController"
			and match.MapData ~= nil and match.MapData.ControllerAnchor ~= nil
			then match.MapData.ControllerAnchor.CFrame else nil,
		Phase = match.Phase,
		PhaseRevision = match.PhaseRevision,
		IsPaused = match.IsPaused == true,
		PhaseDeadline = match.PhaseDeadline,
		RemainingSeconds = finite(match.PhaseDeadline) and math.max(0, match.PhaseDeadline - now) or nil,
		ActiveSurvivorCount = objectiveSnapshot.ActiveSurvivorCount or activeSurvivorCount,
		EscapedCount = objectiveSnapshot.EscapedCount or escapedCount,
		ExtractionReady = objectiveSnapshot.ExtractionReady == true,
		SurvivorEscapeComplete = objectiveSnapshot.SurvivorEscapeComplete == true,
		Objectives = objectives,
		Hazards = hazards,
		Outcome = match.Outcome,
		OutcomeReason = match.OutcomeReason,
	}, nil
end

function MatchService:BindMovementValidator(movementValidator: any?): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._objectiveInteractions == nil
		or typeof(self._objectiveInteractions.SetMovementValidator) ~= "function"
		or self._escapeCoordinator == nil
		or typeof(self._escapeCoordinator.SetMovementValidator) ~= "function" then
		return false, "ProximityInteractionMovementBindingUnavailable"
	end
	local objectiveOk, objectiveReason = self._objectiveInteractions:SetMovementValidator(movementValidator)
	if objectiveOk ~= true then
		return false, objectiveReason or "ObjectiveInteractionMovementBindingFailed"
	end
	local escapeOk, escapeReason = self._escapeCoordinator:SetMovementValidator(movementValidator)
	if escapeOk ~= true then
		self._objectiveInteractions:SetMovementValidator(nil)
		return false, escapeReason or "EscapeInteractionMovementBindingFailed"
	end
	return true, nil
end

function MatchService:GetMatchSnapshot()
	if self._match == nil then return nil, "MatchNotInitialized" end
	return self:_snapshot(), nil
end

function MatchService:_scheduleCleanupRetry(reasonCode: string)
	if self._cleanupRetryScheduled or self._match == nil then return false end
	self._cleanupAttempts = (self._cleanupAttempts or 0) + 1
	local ok, scheduled = pcall(
		self._cleanupRetryScheduler,
		self._match.MatchId,
		self._cleanupAttempts,
		function() self:RetryCleanup() end
	)
	if ok and scheduled == true then
		self._cleanupRetryScheduled = true
		self.PhaseChanged:Fire("CleanupRetryScheduled", self:_snapshot())
		return true
	end
	self.PhaseChanged:Fire("CleanupRetryUnavailable:" .. reasonCode, self:_snapshot())
	return false
end

function MatchService:_scheduleShutdownRetry(reasonCode: string)
	if self._shutdownRetryScheduled or self._match == nil then return false end
	self._shutdownCleanupAttempts = (self._shutdownCleanupAttempts or 0) + 1
	local ok, scheduled = pcall(
		self._cleanupRetryScheduler,
		self._match.MatchId,
		self._shutdownCleanupAttempts,
		function() self:Destroy() end
	)
	if ok and scheduled == true then
		self._shutdownRetryScheduled = true
		self.PhaseChanged:Fire("ShutdownCleanupRetryScheduled:" .. reasonCode, self:_snapshot())
		return true
	end
	return false
end

function MatchService:RetryCleanup()
	self._cleanupRetryScheduled = false
	return self:_cleanupMatch()
end

function MatchService:_cleanupMatch()
	if self._cleaned or self._match == nil then return true, nil end
	local matchId = self._match.MatchId
	local coreSteps = {
		{ Name = "ThreatService", Run = function() return self._threats:DestroyMatch(matchId, "MatchCleanup") end },
		{ Name = "CombatService", Run = function() return self._combat:DestroyMatch(matchId, "MatchCleanup") end },
		{ Name = "WildfireSpreadService", Run = function() return self._wildfire:DestroyMatch(matchId) end },
		{ Name = "MapHazardService", Run = function() return self._hazards:DestroyMatch(matchId, "MatchCleanup") end },
		{ Name = "SurvivorStateService", Run = function() return self._participants:DestroyMatch(matchId, "MatchCleanup") end },
	}
	for _, step in ipairs(coreSteps) do
		local ok, result, reason = pcall(step.Run)
		if not ok or result ~= true then
			self._cleanupPending = true
			self:_scheduleCleanupRetry(step.Name)
			return false, reason or (step.Name .. "CleanupPending")
		end
	end
	local bestEffortSteps = {
		function() self._outcomes:DestroyMatch(matchId) end,
		function() self._escapeCoordinator:DestroyMatch(matchId) end,
		function() self._objectiveInteractions:DestroyMatch(matchId) end,
		function() self._roles:ClearAssignments(matchId) end,
		function() self._roles:FinalizeMatch(matchId) end,
		function() self._disasterController:DestroyMatch(matchId) end,
		function() self._monsterController:DestroyMatch(matchId) end,
		function() self._objectives:ClearObjectives(matchId) end,
		function() self._mapLoader:DestroyMap(matchId) end,
		function() self._returns:DestroyMatch(matchId, "ReturnComplete") end,
	}
	for _, step in ipairs(bestEffortSteps) do pcall(step) end
	self._cleanupPending = false
	self._cleaned = true
	return true, nil
end

function MatchService:Destroy()
	if self._destroyed then return true end
	self._shutdownRetryScheduled = false
	self:_stopTimer()
	if self._match ~= nil and self._match.Phase == "Closed" and not self._cleaned then
		local cleaned = self:_cleanupMatch()
		if not cleaned then return false end
	end
	if self._match ~= nil and not self._cleaned then
		local matchId = self._match.MatchId
		local coreSteps = {
			function() return self._threats:DestroyMatch(matchId, "MatchServiceDestroyed") end,
			function() return self._combat:DestroyMatch(matchId, "MatchServiceDestroyed") end,
			function() return self._wildfire:DestroyMatch(matchId) end,
			function() return self._hazards:DestroyMatch(matchId, "MatchServiceDestroyed") end,
			function() return self._participants:DestroyMatch(matchId, "MatchServiceDestroyed") end,
		}
		for _, step in ipairs(coreSteps) do
			local ok, result = pcall(step)
			if not ok or result ~= true then
				self:_scheduleShutdownRetry("ServiceShutdown")
				return false
			end
		end
		pcall(function() self._outcomes:DestroyMatch(matchId) end)
		pcall(function() self._escapeCoordinator:DestroyMatch(matchId) end)
		pcall(function() self._objectiveInteractions:DestroyMatch(matchId) end)
		pcall(function() self._roles:ClearAssignments(matchId) end)
		pcall(function() self._disasterController:DestroyMatch(matchId) end)
		pcall(function() self._monsterController:DestroyMatch(matchId) end)
		pcall(function() self._objectives:ClearObjectives(matchId) end)
		pcall(function() self._mapLoader:DestroyMap(matchId) end)
	end
	self._destroyed = true
	self._match = nil
	if self._returnReadyConnection then
		self._returnReadyConnection:Disconnect()
		self._returnReadyConnection = nil
	end
	if self._returnConnection then
		self._returnConnection:Disconnect()
		self._returnConnection = nil
	end
	if self._objectiveConnection then
		self._objectiveConnection:Disconnect()
		self._objectiveConnection = nil
	end
	if self._escapeConnection then
		self._escapeConnection:Disconnect()
		self._escapeConnection = nil
	end
	if self._participantConnection then
		self._participantConnection:Disconnect()
		self._participantConnection = nil
	end
	self.PhaseChanged:Destroy()
	return true
end

return MatchService
