--!strict
-- RUIN SEASON | MatchPlace domain publication bridge.
-- Keeps transport publication at committed server call sites and service-owned events.

local Bridge = {}
Bridge.__index = Bridge

local PARTICIPANT_DOMAINS = table.freeze({
	SurvivorState = true,
	Combat = true,
})

local function nonEmpty(value: any, maxLength: number): boolean
	return typeof(value) == "string" and value ~= "" and #value <= maxLength
end

local function isPlayerInstance(player: any): boolean
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function isBindableEvent(value: any): boolean
	return typeof(value) == "Instance" and value:IsA("BindableEvent")
end

function Bridge.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(typeof(dependencies.Publisher) == "table"
		and typeof(dependencies.Publisher.PublishAll) == "function"
		and typeof(dependencies.Publisher.PublishDomain) == "function",
		"PublisherRequired")
	assert(isBindableEvent(dependencies.InventoryService and dependencies.InventoryService.InventoryChanged),
		"InventoryChangedBindableEventRequired")
	assert(isBindableEvent(dependencies.ObjectiveService and dependencies.ObjectiveService.ObjectiveChanged),
		"ObjectiveChangedBindableEventRequired")
	assert(typeof(dependencies.GetPlayerMatchContext) == "function", "GetPlayerMatchContextRequired")
	assert(typeof(dependencies.GetPlayersForMatch) == "function", "GetPlayersForMatchRequired")
	assert(dependencies.IsPlayer == nil or typeof(dependencies.IsPlayer) == "function", "IsPlayerInvalid")

	local self = setmetatable({}, Bridge)
	self._publisher = dependencies.Publisher
	self._inventoryChanged = dependencies.InventoryService.InventoryChanged
	self._objectiveChanged = dependencies.ObjectiveService.ObjectiveChanged
	self._getPlayerMatchContext = dependencies.GetPlayerMatchContext
	self._getPlayersForMatch = dependencies.GetPlayersForMatch
	self._isPlayer = dependencies.IsPlayer or isPlayerInstance
	self._connections = {}
	self._destroyed = false

	table.insert(self._connections, self._inventoryChanged.Event:Connect(function(player: any)
		self:_publishDomain(player, "Inventory", nil)
	end))
	table.insert(self._connections, self._objectiveChanged.Event:Connect(function(
		_eventType: any,
		matchId: any
	)
		if self._destroyed or not nonEmpty(matchId, 128) then return end
		local ok, players = pcall(self._getPlayersForMatch, matchId)
		if not ok or typeof(players) ~= "table" then return end
		for _, player in ipairs(players) do
			self:_publishDomain(player, "Objectives", matchId)
		end
	end))

	return self
end

function Bridge:_getContext(player: any, expectedMatchId: string?)
	if self._destroyed or not self._isPlayer(player) then return nil end
	local ok, context = pcall(self._getPlayerMatchContext, player)
	if not ok or typeof(context) ~= "table"
		or not nonEmpty(context.MatchId, 128)
		or (expectedMatchId ~= nil and context.MatchId ~= expectedMatchId) then
		return nil
	end
	return context
end

function Bridge:_publishDomain(player: any, domainType: string, expectedMatchId: string?)
	if self._destroyed then return false, nil, "BridgeDestroyed" end
	if self._getContext(player, expectedMatchId) == nil then
		return false, nil, "PlayerNotAdmittedToMatch"
	end
	local ok, status, snapshot, reason = pcall(
		self._publisher.PublishDomain,
		self._publisher,
		player,
		domainType
	)
	if not ok then return false, nil, "PublisherCallFailed" end
	return status, snapshot, reason
end

function Bridge:PublishParticipant(player: Player, domainType: string)
	if not PARTICIPANT_DOMAINS[domainType] then
		return false, nil, "UnsupportedParticipantDomain"
	end
	return self:_publishDomain(player, domainType, nil)
end

function Bridge:PublishAll(player: Player)
	if self._destroyed then return false, nil, "BridgeDestroyed" end
	if self._getContext(player, nil) == nil then
		return false, nil, "PlayerNotAdmittedToMatch"
	end
	local ok, status, snapshot, reason = pcall(
		self._publisher.PublishAll,
		self._publisher,
		player
	)
	if not ok then return false, nil, "PublisherCallFailed" end
	return status, snapshot, reason
end

function Bridge:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	for _, connection in ipairs(self._connections) do
		connection:Disconnect()
	end
	table.clear(self._connections)
	return true
end

return Bridge
