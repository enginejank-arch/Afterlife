--!strict
-- RUIN SEASON | Safe per-player objective-board projection.
-- Only objectives already visible to Survivors are projected. Locked graph nodes,
-- dependencies, contributors, timestamps and escape roster identities never leave the server.

local Provider = {}
Provider.__index = Provider

local SURVIVOR_OBJECTIVE_TYPES = table.freeze({
	Primary = true,
	Secondary = true,
	Preparation = true,
	FinalEscape = true,
})
local VISIBLE_STATES = table.freeze({
	Available = true,
	InProgress = true,
	Completed = true,
	Failed = true,
})
local REVISION_STATES = table.freeze({
	Available = true,
	InProgress = true,
	Completed = true,
})

local function nonEmpty(value: any, maxLength: number): boolean
	return typeof(value) == "string" and value ~= "" and #value <= maxLength
end

local function finiteNumber(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function positiveInteger(value: any): boolean
	return finiteNumber(value) and value > 0 and value % 1 == 0
end

local function validMapVersion(value: any): boolean
	if typeof(value) == "number" then return finiteNumber(value) and value >= 0 end
	return nonEmpty(value, 64)
end

local function validDomainRevision(value: any): boolean
	return finiteNumber(value) and value >= 0 and value % 1 == 0
end

local function isPlayerInstance(player: any): boolean
	return typeof(player) == "Instance" and player:IsA("Player")
end

function Provider.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.ObjectiveService) == "table", "ObjectiveServiceRequired")
	assert(typeof(dependencies.ObjectiveService.GetAllObjectiveSnapshots) == "function",
		"GetAllObjectiveSnapshotsRequired")
	assert(typeof(dependencies.ObjectiveService.ObjectiveChanged) == "Instance"
		and dependencies.ObjectiveService.ObjectiveChanged:IsA("BindableEvent"),
		"ObjectiveChangedBindableEventRequired")
	assert(typeof(dependencies.RoleService) == "table"
		and typeof(dependencies.RoleService.IsSurvivor) == "function",
		"SurvivorRoleServiceRequired")
	assert(dependencies.IsPlayer == nil or typeof(dependencies.IsPlayer) == "function", "IsPlayerInvalid")
	assert(dependencies.MatchId == nil or nonEmpty(dependencies.MatchId, 128), "MatchIdInvalid")

	local self = setmetatable({}, Provider)
	self._objectives = dependencies.ObjectiveService
	self._roles = dependencies.RoleService
	self._isPlayer = dependencies.IsPlayer or isPlayerInstance
	self._matchId = dependencies.MatchId
	self._mapVersion = nil
	self._matchConfigVersion = nil
	self._revisions = {}
	self._visibleObjectiveIds = {}
	self._destroyed = false

	self._connection = self._objectives.ObjectiveChanged.Event:Connect(function(
		eventType: any,
		matchId: any,
		objective: any
	)
		if self._destroyed or self._matchId == nil or matchId ~= self._matchId
			or not nonEmpty(matchId, 128) or typeof(objective) ~= "table"
			or not SURVIVOR_OBJECTIVE_TYPES[objective.ObjectiveType]
			or not nonEmpty(objective.ObjectiveId, 64) then
			return
		end
		local visibleIds = self._visibleObjectiveIds[matchId] or {}
		if REVISION_STATES[objective.State] then
			visibleIds[objective.ObjectiveId] = true
		elseif objective.State ~= "Failed" or visibleIds[objective.ObjectiveId] ~= true then
			return
		end
		self._visibleObjectiveIds[matchId] = visibleIds
		self._revisions[matchId] = (self._revisions[matchId] or 0) + 1
	end)

	return self
end

function Provider:GetSafeSnapshot(player: Player, matchContext: any)
	if self._destroyed or not self._isPlayer(player)
		or not positiveInteger(player.UserId)
		or typeof(matchContext) ~= "table"
		or not nonEmpty(matchContext.MatchId, 128)
		or not nonEmpty(matchContext.MapId, 64)
		or not validMapVersion(matchContext.MapVersion)
		or not nonEmpty(matchContext.MatchConfigVersion, 64)
		or not positiveInteger(matchContext.PhaseRevision) then
		return nil
	end

	local roleOk, isSurvivor = pcall(self._roles.IsSurvivor, self._roles, player)
	if not roleOk or typeof(isSurvivor) ~= "boolean" then return nil end
	local matchId = matchContext.MatchId
	if self._matchId == nil then self._matchId = matchId end
	if self._matchId ~= matchId then return nil end
	if self._mapVersion == nil then
		self._mapVersion = matchContext.MapVersion
		self._matchConfigVersion = matchContext.MatchConfigVersion
	elseif self._mapVersion ~= matchContext.MapVersion
		or self._matchConfigVersion ~= matchContext.MatchConfigVersion then
		return nil
	end
	local domainRevision = self._revisions[matchId] or 0
	if not validDomainRevision(domainRevision) then return nil end

	if not isSurvivor then
		return {
			SnapshotType = "SurvivorObjectiveBoard",
			DomainRevision = 0,
			Payload = {
				Eligible = false,
				Objectives = {},
				ActiveCount = 0,
				CompletedCount = 0,
				FailedCount = 0,
			},
		}
	end

	local ok, rawObjectives = pcall(
		self._objectives.GetAllObjectiveSnapshots,
		self._objectives,
		matchId
	)
	if not ok or typeof(rawObjectives) ~= "table" then return nil end

	local previouslyVisible = self._visibleObjectiveIds[matchId] or {}
	local nextVisible = table.clone(previouslyVisible)
	local projected = {}
	local activeCount = 0
	local completedCount = 0
	local failedCount = 0

	for _, objective in ipairs(rawObjectives) do
		if typeof(objective) ~= "table" then return nil end
		local objectiveType = objective.ObjectiveType
		if SURVIVOR_OBJECTIVE_TYPES[objectiveType] then
			if objective.MapId ~= matchContext.MapId then return nil end
			local state = objective.State
			local visible = REVISION_STATES[state]
				or (state == "Failed" and previouslyVisible[objective.ObjectiveId] == true)
			if visible then
				if not nonEmpty(objective.ObjectiveId, 64)
					or not nonEmpty(objective.Name, 96)
					or typeof(objective.Description) ~= "string"
					or #objective.Description > 512
					or not VISIBLE_STATES[state]
					or not finiteNumber(objective.CurrentProgress)
					or not finiteNumber(objective.RequiredProgress)
					or objective.RequiredProgress <= 0
					or objective.CurrentProgress < 0
					or objective.CurrentProgress > objective.RequiredProgress
					or not positiveInteger(objective.RequiredPlayers) then
					return nil
				end
				nextVisible[objective.ObjectiveId] = true
				table.insert(projected, {
					ObjectiveId = objective.ObjectiveId,
					Name = objective.Name,
					Description = objective.Description,
					ObjectiveType = objectiveType,
					State = state,
					CurrentProgress = objective.CurrentProgress,
					RequiredProgress = objective.RequiredProgress,
					RequiredPlayers = objective.RequiredPlayers,
				})
				if state == "Completed" then
					completedCount += 1
				elseif state == "Failed" then
					failedCount += 1
				elseif state == "Available" or state == "InProgress" then
					activeCount += 1
				end
			end
		end
	end

	table.sort(projected, function(left, right)
		return left.ObjectiveId < right.ObjectiveId
	end)
	self._visibleObjectiveIds[matchId] = nextVisible
	return {
		SnapshotType = "SurvivorObjectiveBoard",
		DomainRevision = domainRevision,
		Payload = {
			Eligible = true,
			Objectives = projected,
			ActiveCount = activeCount,
			CompletedCount = completedCount,
			FailedCount = failedCount,
		},
	}
end

function Provider:DestroyMatch(matchId: string)
	if not nonEmpty(matchId, 128) or self._matchId ~= matchId then return false end
	self._revisions[matchId] = nil
	self._visibleObjectiveIds[matchId] = nil
	self._matchId = nil
	self._mapVersion = nil
	self._matchConfigVersion = nil
	return true
end

function Provider:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	if self._connection ~= nil then
		self._connection:Disconnect()
		self._connection = nil
	end
	table.clear(self._revisions)
	table.clear(self._visibleObjectiveIds)
	self._matchId = nil
	self._mapVersion = nil
	self._matchConfigVersion = nil
	return true
end

return Provider
