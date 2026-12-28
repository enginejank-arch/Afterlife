--!strict
-- RUINED SEASON | ObjectiveInteractionAdapter
-- Converts server-owned ProximityPrompt interactions into validated objective progress.
-- FinalEscape objectives are deliberately excluded and require EscapeCoordinator.

local ObjectiveInteractionAdapter = {}
ObjectiveInteractionAdapter.__index = ObjectiveInteractionAdapter

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

function ObjectiveInteractionAdapter.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.ObjectiveService ~= nil, "ObjectiveServiceRequired")
	assert(dependencies.RoleService ~= nil, "RoleServiceRequired")
	assert(dependencies.MatchService ~= nil, "MatchServiceRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	local self = setmetatable({}, ObjectiveInteractionAdapter)
	self._objectives = dependencies.ObjectiveService
	self._roles = dependencies.RoleService
	self._matches = dependencies.MatchService
	self._http = dependencies.HttpService
	self._clock = dependencies.MonotonicClock or os.clock
	self._matchesById = {}
	self._destroyed = false
	return self
end

function ObjectiveInteractionAdapter:Initialize(matchContext: any, mapData: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(matchContext) ~= "table" or typeof(mapData) ~= "table"
		or typeof(matchContext.MatchId) ~= "string" or typeof(mapData.Model) ~= "Instance" then
		return false, nil, "InvalidObjectiveInteractionContext"
	end
	if self._matchesById[matchContext.MatchId] ~= nil then return false, nil, "AlreadyInitialized" end
	local points = mapData.Model:FindFirstChild("ObjectivePoints")
	local definitions = mapData.ObjectiveDefinitions
	if points == nil or not points:IsA("Folder")
		or typeof(definitions) ~= "Instance" or not definitions:IsA("Folder") then
		return false, nil, "ObjectivePointsMissing"
	end

	local objectiveTypes = {}
	for _, definition in ipairs(definitions:GetChildren()) do
		local objectiveId = definition:GetAttribute("ObjectiveId")
		local objectiveType = if definition:GetAttribute("IsFinalEscape") == true
			then "FinalEscape"
			else definition:GetAttribute("ObjectiveType")
		if typeof(objectiveId) == "string" and typeof(objectiveType) == "string" then
			objectiveTypes[objectiveId] = objectiveType
		end
	end

	local connections = {}
	local cooldowns = {}
	local boundObjectiveIds = {}
	local boundCount = 0
	local function reject(reason: string)
		for _, connection in ipairs(connections) do connection:Disconnect() end
		table.clear(connections)
		return false, nil, reason
	end
	for _, marker in ipairs(points:GetChildren()) do
		if not marker:IsA("BasePart") then return reject("InvalidObjectivePoint") end
		local objectiveId = marker:GetAttribute("ObjectiveId")
		local amount = marker:GetAttribute("ProgressAmount")
		local cooldownSeconds = marker:GetAttribute("InteractionCooldownSeconds")
		local objectiveType = objectiveTypes[objectiveId]
		local prompt = marker:FindFirstChildWhichIsA("ProximityPrompt", true)
		if typeof(objectiveId) ~= "string" or objectiveId == ""
			or objectiveType == nil or prompt == nil
			or not finite(amount) or amount <= 0
			or not finite(cooldownSeconds) or cooldownSeconds < 0 then
			return reject("InvalidObjectivePointDefinition")
		end
		if objectiveType == "FinalEscape" then
			return reject("FinalEscapeMustUseExtractionPoints")
		end
		boundObjectiveIds[objectiveId] = true
		if objectiveType ~= "FinalEscape" then
			prompt.RequiresLineOfSight = true
			local connection = prompt.Triggered:Connect(function(player)
				if self._destroyed or self._matchesById[matchContext.MatchId] == nil then return end
				if typeof(player) ~= "Instance" or not player:IsA("Player") then return end
				local match = self._matches:GetMatchSnapshot()
				if match == nil or match.MatchId ~= matchContext.MatchId
					or (match.Phase ~= "Active" and match.Phase ~= "Escalation" and match.Phase ~= "FinalObjective") then
					return
				end
				if not self._roles:IsSurvivor(player) then return end
				local character = player.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then return end
				if (root.Position - marker.Position).Magnitude > prompt.MaxActivationDistance then return end
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = { character }
				local direction = marker.Position - root.Position
				local hit = workspace:Raycast(root.Position, direction, params)
				if hit ~= nil and hit.Instance ~= marker and not hit.Instance:IsDescendantOf(marker) then return end

				local cooldownKey = tostring(player.UserId) .. ":" .. objectiveId
				local now = self._clock()
				if now < (cooldowns[cooldownKey] or 0) then return end
				local interactionId = self._http:GenerateGUID(false)
				local succeeded = self._objectives:UpdateProgress(
					player,
					objectiveId,
					amount,
					interactionId,
					matchContext.MatchId
				)
				if succeeded then cooldowns[cooldownKey] = now + cooldownSeconds end
			end)
			table.insert(connections, connection)
			boundCount += 1
		end
	end
	for objectiveId, objectiveType in pairs(objectiveTypes) do
		if objectiveType ~= "FinalEscape" and not boundObjectiveIds[objectiveId] then
			return reject("ObjectivePointMissing:" .. objectiveId)
		end
	end
	self._matchesById[matchContext.MatchId] = {
		Connections = connections,
		Cooldowns = cooldowns,
		BoundPointCount = boundCount,
	}
	return true, { MatchId = matchContext.MatchId, BoundPointCount = boundCount }, nil
end

function ObjectiveInteractionAdapter:DestroyMatch(matchId: string)
	local match = self._matchesById[matchId]
	if match == nil then return true, nil end
	for _, connection in ipairs(match.Connections) do connection:Disconnect() end
	table.clear(match.Cooldowns)
	self._matchesById[matchId] = nil
	return true, nil
end

function ObjectiveInteractionAdapter:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	for matchId in pairs(self._matchesById) do self:DestroyMatch(matchId) end
	return true
end

return ObjectiveInteractionAdapter
