--!strict
-- AFTERLIFE | Self-only Match role projection for the MatchPlace client.

local Provider = {}
Provider.__index = Provider

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function positiveInteger(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value % 1 == 0 and value < math.huge
end

local function defaultIsPlayer(value: any): boolean
	return typeof(value) == "Instance" and value:IsA("Player")
end

local function validMatchContext(context: any): boolean
	return typeof(context) == "table"
		and nonEmpty(context.MatchId)
		and nonEmpty(context.MapId)
		and nonEmpty(context.MapVersion)
		and nonEmpty(context.MatchConfigVersion)
		and nonEmpty(context.Phase)
		and positiveInteger(context.PhaseRevision)
		and positiveInteger(context.RosterRevision)
end

function Provider.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.RoleService) == "table", "RoleServiceRequired")
	assert(typeof(dependencies.RoleService.GetAssignments) == "function", "RoleAssignmentsRequired")
	assert(typeof(dependencies.RoleService.GetPlayerRole) == "function", "PlayerRoleRequired")

	return setmetatable({
		_roleService = dependencies.RoleService,
		_isPlayer = dependencies.IsPlayer or defaultIsPlayer,
	}, Provider)
end

function Provider:GetSafeSnapshot(player: Player, matchContext: any)
	if not self._isPlayer(player) or not positiveInteger(player.UserId)
		or not validMatchContext(matchContext) then
		return nil
	end

	local assignmentsOk, assignments = pcall(
		self._roleService.GetAssignments,
		self._roleService,
		matchContext.MatchId
	)
	if not assignmentsOk or typeof(assignments) ~= "table" then return nil end

	local ownAssignment = assignments[player.UserId]
	if typeof(ownAssignment) ~= "table" then return nil end
	local ownRole = ownAssignment.Role
	if ownRole ~= "Survivor" and ownRole ~= "Threat" then return nil end

	local roleOk, currentRole = pcall(
		self._roleService.GetPlayerRole,
		self._roleService,
		player
	)
	if not roleOk or currentRole ~= ownRole then return nil end

	return {
		SnapshotType = "OwnRole",
		DomainRevision = matchContext.RosterRevision,
		Payload = {
			OwnRole = ownRole,
		},
	}
end

return Provider
