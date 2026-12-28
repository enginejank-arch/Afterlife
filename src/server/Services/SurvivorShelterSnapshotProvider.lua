--!strict
-- RUIN SEASON | Self-owned shelter board projection.
-- Never exposes other owners, structure ids, transforms or server-only placement state.

local Provider = {}
Provider.__index = Provider

local ALLOWED_STRUCTURE_EVENTS = table.freeze({
	PlacementCommitted = true,
	StructureDamaged = true,
	StructureRepaired = true,
})
local ALLOWED_STATES = table.freeze({
	Active = true,
	Damaged = true,
	Destroyed = true,
})

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function nonEmpty(value: any, maxLength: number): boolean
	return typeof(value) == "string" and value ~= "" and #value <= maxLength
end

local function positiveInteger(value: any): boolean
	return finite(value) and value > 0 and value % 1 == 0
end

local function validMapVersion(value: any): boolean
	if typeof(value) == "number" then return finite(value) and value >= 0 end
	return nonEmpty(value, 64)
end

local function isDenseArray(value: any): boolean
	if typeof(value) ~= "table" then return false end
	local count = 0
	for key in pairs(value) do
		if typeof(key) ~= "number" or key < 1 or key % 1 ~= 0 then return false end
		count += 1
	end
	return count == #value
end

local function isPlayerInstance(player: any): boolean
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function isBindableEvent(value: any): boolean
	return typeof(value) == "Instance" and value:IsA("BindableEvent")
end

function Provider.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.ShelterService) == "table", "ShelterServiceRequired")
	assert(typeof(dependencies.ShelterService.GetStructuresInRegion) == "function", "GetStructuresInRegionRequired")
	assert(isBindableEvent(dependencies.ShelterService.StructureChanged), "StructureChangedBindableEventRequired")
	assert(typeof(dependencies.RoleService) == "table"
		and typeof(dependencies.RoleService.IsSurvivor) == "function", "RoleServiceRequired")
	assert(typeof(dependencies.GetShelterRegionIds) == "function", "GetShelterRegionIdsRequired")
	assert(dependencies.MatchId == nil or nonEmpty(dependencies.MatchId, 128), "MatchIdInvalid")
	assert(dependencies.IsPlayer == nil or typeof(dependencies.IsPlayer) == "function", "IsPlayerInvalid")

	local self = setmetatable({}, Provider)
	self._shelter = dependencies.ShelterService
	self._roles = dependencies.RoleService
	self._getShelterRegionIds = dependencies.GetShelterRegionIds
	self._isPlayer = dependencies.IsPlayer or isPlayerInstance
	self._matchId = dependencies.MatchId
	self._mapId = nil
	self._mapVersion = nil
	self._matchConfigVersion = nil
	self._revisions = {}
	self._connection = self._shelter.StructureChanged.Event:Connect(function(eventType: any, structure: any)
		if self._destroyed or not ALLOWED_STRUCTURE_EVENTS[eventType]
			or typeof(structure) ~= "table"
			or not positiveInteger(structure.OwnerUserId)
			or not nonEmpty(structure.MatchId, 128)
			or (self._matchId ~= nil and structure.MatchId ~= self._matchId) then
			return
		end
		local userId = structure.OwnerUserId
		self._revisions[userId] = (self._revisions[userId] or 0) + 1
	end)
	self._destroyed = false
	return self
end

function Provider:GetSafeSnapshot(player: Player, matchContext: any)
	if self._destroyed or not self._isPlayer(player) or not positiveInteger(player.UserId)
		or typeof(matchContext) ~= "table"
		or not nonEmpty(matchContext.MatchId, 128)
		or not nonEmpty(matchContext.MapId, 64)
		or not validMapVersion(matchContext.MapVersion)
		or not nonEmpty(matchContext.MatchConfigVersion, 64)
		or not positiveInteger(matchContext.PhaseRevision) then
		return nil
	end
	local matchId = matchContext.MatchId
	if self._matchId == nil then self._matchId = matchId end
	if self._matchId ~= matchId then return nil end
	if self._mapId == nil then
		self._mapId = matchContext.MapId
		self._mapVersion = matchContext.MapVersion
		self._matchConfigVersion = matchContext.MatchConfigVersion
	elseif self._mapId ~= matchContext.MapId
		or self._mapVersion ~= matchContext.MapVersion
		or self._matchConfigVersion ~= matchContext.MatchConfigVersion then
		return nil
	end

	local roleOk, isSurvivor = pcall(self._roles.IsSurvivor, self._roles, player)
	if not roleOk or typeof(isSurvivor) ~= "boolean" then return nil end
	local revision = self._revisions[player.UserId] or 0
	if not isSurvivor then
		return {
			SnapshotType = "SurvivorShelterBoard",
			DomainRevision = 0,
			Payload = {
				Eligible = false,
				Structures = {},
				ActiveCount = 0,
				DamagedCount = 0,
				DestroyedCount = 0,
			},
		}
	end

	local regionsOk, regionIds = pcall(self._getShelterRegionIds, player, matchContext)
	if not regionsOk or not isDenseArray(regionIds) then return nil end
	local seenRegions = {}
	local projected = {}
	local seenStructures = {}
	local activeCount = 0
	local damagedCount = 0
	local destroyedCount = 0

	for _, regionId in ipairs(regionIds) do
		if not nonEmpty(regionId, 64) or seenRegions[regionId] then return nil end
		seenRegions[regionId] = true
		local structuresOk, structures = pcall(
			self._shelter.GetStructuresInRegion,
			self._shelter,
			regionId
		)
		if not structuresOk or not isDenseArray(structures) then return nil end
		for _, structure in ipairs(structures) do
			if typeof(structure) ~= "table" then return nil end
			if structure.MatchId == matchId and structure.OwnerUserId == player.UserId then
				if not nonEmpty(structure.StructureId, 128)
					or seenStructures[structure.StructureId]
					or structure.RegionId ~= regionId
					or not nonEmpty(structure.BuildableId, 64)
					or not ALLOWED_STATES[structure.State]
					or not finite(structure.Health)
					or not finite(structure.MaximumHealth)
					or structure.MaximumHealth <= 0
					or structure.Health < 0 or structure.Health > structure.MaximumHealth
					or not positiveInteger(structure.Revision) then
					return nil
				end
				seenStructures[structure.StructureId] = true
				if structure.State == "Active" then activeCount += 1
				elseif structure.State == "Damaged" then damagedCount += 1
				else destroyedCount += 1 end
				table.insert(projected, {
					BuildableId = structure.BuildableId,
					RegionId = structure.RegionId,
					Health = structure.Health,
					MaximumHealth = structure.MaximumHealth,
					State = structure.State,
					Revision = structure.Revision,
				})
			end
		end
	end

	table.sort(projected, function(left, right)
		if left.RegionId ~= right.RegionId then return left.RegionId < right.RegionId end
		if left.BuildableId ~= right.BuildableId then return left.BuildableId < right.BuildableId end
		if left.State ~= right.State then return left.State < right.State end
		return left.Revision < right.Revision
	end)

	return {
		SnapshotType = "SurvivorShelterBoard",
		DomainRevision = revision,
		Payload = {
			Eligible = true,
			Structures = projected,
			ActiveCount = activeCount,
			DamagedCount = damagedCount,
			DestroyedCount = destroyedCount,
		},
	}
end

function Provider:DestroyMatch(matchId: string)
	if matchId ~= self._matchId then return false end
	self._matchId = nil
	self._mapId = nil
	self._mapVersion = nil
	self._matchConfigVersion = nil
	table.clear(self._revisions)
	return true
end

function Provider:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	if self._connection ~= nil then self._connection:Disconnect() end
	table.clear(self._revisions)
	self._matchId = nil
	self._mapId = nil
	self._mapVersion = nil
	self._matchConfigVersion = nil
	return true
end

return Provider
