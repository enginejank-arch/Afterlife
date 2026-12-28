--!strict
-- RUIN SEASON | Safe MatchPlace snapshot/notification publisher.
-- The composition root owns RemoteEvent creation and service lifecycle. This module
-- publishes only projections explicitly registered by trusted server-side providers.

local MatchSnapshotPublisher = {}
MatchSnapshotPublisher.__index = MatchSnapshotPublisher

local function nonEmpty(value: any): boolean
	return typeof(value) == "string" and value ~= ""
end

local function finiteNumber(value: any): boolean
	return typeof(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

local function versionValue(value: any): boolean
	if typeof(value) == "string" then return value ~= "" end
	return typeof(value) == "number" and value == value and value > 0
		and value < math.huge and value > -math.huge
end

local function revision(value: any): boolean
	return typeof(value) == "number" and value == value and value > 0
		and value % 1 == 0 and value < math.huge
end

local function domainRevision(value: any): boolean
	return typeof(value) == "number" and value == value and value >= 0
		and value % 1 == 0 and value < math.huge
end

local SAFE_VALUE_TYPES = table.freeze({
	vector = true, -- Lune immutable Vector3 alias.
	vector3 = true,
	color3 = true,
	cframe = true,
	Vector2 = true,
	Vector3 = true,
	Vector2int16 = true,
	Vector3int16 = true,
	CFrame = true,
	Color3 = true,
	BrickColor = true,
	UDim = true,
	UDim2 = true,
	NumberRange = true,
	Rect = true,
	EnumItem = true,
})

local function safeCopy(value: any, ancestors: {[table]: boolean}?): any
	local valueType = typeof(value)
	if valueType == "nil" or valueType == "string" or valueType == "boolean"
		or SAFE_VALUE_TYPES[valueType] == true then return value end
	if valueType == "number" then
		if value ~= value or value == math.huge or value == -math.huge then return nil end
		return value
	end
	if valueType ~= "table" then return nil end
	local seen = ancestors or {}
	if seen[value] then return nil end
	seen[value] = true
	local output = {}
	for key, child in pairs(value) do
		local keyType = typeof(key)
		if keyType ~= "string" and not (keyType == "number" and key == key
			and key ~= math.huge and key ~= -math.huge) then
			seen[value] = nil
			return nil
		end
		local copied = safeCopy(child, seen)
		if child ~= nil and copied == nil then
			seen[value] = nil
			return nil
		end
		output[key] = copied
	end
	seen[value] = nil
	return output
end

local function freezeDeep(value: any): any
	if typeof(value) ~= "table" then return value end
	for _, child in pairs(value) do freezeDeep(child) end
	return table.freeze(value)
end

local function validPlayerId(value: any): boolean
	return typeof(value) == "number" and value == value
		and value > 0 and value < math.huge and value % 1 == 0
end

local function isDefaultPlayer(player: any): boolean
	local players = game:GetService("Players")
	return typeof(player) == "Instance" and player:IsA("Player") and player.Parent == players
end

local function validContext(context: any): boolean
	return typeof(context) == "table"
		and nonEmpty(context.MatchId)
		and nonEmpty(context.MapId)
		and versionValue(context.MapVersion)
		and nonEmpty(context.MatchConfigVersion)
		and nonEmpty(context.Phase)
		and revision(context.PhaseRevision)
		and validPlayerId(context.UserId)
		and context.InRoster == true
end

function MatchSnapshotPublisher.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(nonEmpty(dependencies.ProtocolVersion), "ProtocolVersionRequired")
	assert(dependencies.MatchSnapshotRemote ~= nil, "MatchSnapshotRemoteRequired")
	assert(dependencies.MatchNotificationRemote ~= nil, "MatchNotificationRemoteRequired")
	assert(typeof(dependencies.GetPlayerMatchContext) == "function", "GetPlayerMatchContextRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")

	local self = setmetatable({}, MatchSnapshotPublisher)
	self._protocolVersion = dependencies.ProtocolVersion
	self._snapshotRemote = dependencies.MatchSnapshotRemote
	self._notificationRemote = dependencies.MatchNotificationRemote
	self._getContext = dependencies.GetPlayerMatchContext
	self._isPlayer = dependencies.IsPlayer or isDefaultPlayer
	self._http = dependencies.HttpService
	self._clock = dependencies.Clock or os.time
	self._providers = {}
	self._destroyed = false
	return self
end

function MatchSnapshotPublisher:RegisterDomain(domainType: string, provider: any): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if not nonEmpty(domainType) or typeof(provider) ~= "table"
		or typeof(provider.GetSafeSnapshot) ~= "function" then
		return false, "InvalidSnapshotProvider"
	end
	if self._providers[domainType] ~= nil then return false, "DomainAlreadyRegistered" end
	self._providers[domainType] = provider
	return true, nil
end

function MatchSnapshotPublisher:UnregisterDomain(domainType: string, provider: any?): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if not nonEmpty(domainType) then return false, "InvalidDomainType" end
	local current = self._providers[domainType]
	if current == nil then return true, nil end
	if provider ~= nil and current ~= provider then return false, "DomainProviderMismatch" end
	self._providers[domainType] = nil
	return true, nil
end

function MatchSnapshotPublisher:_contextFor(player: Player)
	if self._destroyed then return nil, "ServiceUnavailable" end
	if not self._isPlayer(player) then return nil, "MatchContextUnavailable" end
	local ok, context = pcall(self._getContext, player)
	if not ok or not validContext(context) or context.UserId ~= player.UserId then
		return nil, "MatchContextUnavailable"
	end
	return context, nil
end

function MatchSnapshotPublisher:PublishDomain(player: Player, domainType: string): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	local provider = self._providers[domainType]
	if provider == nil then return false, "DomainUnavailable" end
	local context, contextReason = self:_contextFor(player)
	if context == nil then return false, contextReason end

	local ok, projection = pcall(provider.GetSafeSnapshot, provider, player, context)
	if not ok or typeof(projection) ~= "table"
		or not nonEmpty(projection.SnapshotType)
		or not domainRevision(projection.DomainRevision)
		or typeof(projection.Payload) ~= "table" then
		return false, "SafeSnapshotUnavailable"
	end

	local safePayload = safeCopy(projection.Payload)
	if safePayload == nil then return false, "UnsafeSnapshotPayload" end
	local serverTimestamp = self._clock()
	if not finiteNumber(serverTimestamp) then return false, "ClockUnavailable" end
	local envelope = {
		ProtocolVersion = self._protocolVersion,
		SnapshotType = projection.SnapshotType,
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		MatchConfigVersion = context.MatchConfigVersion,
		Phase = context.Phase,
		PhaseRevision = context.PhaseRevision,
		DomainType = domainType,
		DomainRevision = projection.DomainRevision,
		ServerTimestamp = serverTimestamp,
		Payload = freezeDeep(safePayload),
	}
	local sent, sendReason = pcall(function()
		self._snapshotRemote:FireClient(player, envelope)
	end)
	if not sent then return false, "SnapshotDeliveryFailed:" .. tostring(sendReason) end
	return true, nil
end

function MatchSnapshotPublisher:PublishAll(player: Player): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	local domains = {}
	for domainType in pairs(self._providers) do table.insert(domains, domainType) end
	if #domains == 0 then return false, "NoDomainsRegistered" end
	table.sort(domains)
	local failures = {}
	for _, domainType in ipairs(domains) do
		local published, reason = self:PublishDomain(player, domainType)
		if not published then
			table.insert(failures, domainType .. ":" .. tostring(reason))
		end
	end
	if #failures > 0 then return false, table.concat(failures, ";") end
	return true, nil
end

function MatchSnapshotPublisher:PublishNotification(player: Player, domainType: string, notification: any): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	local provider = self._providers[domainType]
	if provider == nil then return false, "DomainUnavailable" end
	if typeof(provider.ProjectSafeNotification) ~= "function" then
		return false, "NotificationProjectionUnavailable"
	end
	local context, contextReason = self:_contextFor(player)
	if context == nil then return false, contextReason end

	local projected, projection = pcall(provider.ProjectSafeNotification, provider, player, context, notification)
	if not projected or typeof(projection) ~= "table"
		or not nonEmpty(projection.EventType)
		or not revision(projection.DomainRevision)
		or typeof(projection.Payload) ~= "table"
		or (projection.OperationId ~= nil and not nonEmpty(projection.OperationId)) then
		return false, "InvalidNotificationProjection"
	end

	local safePayload = safeCopy(projection.Payload)
	if safePayload == nil then return false, "UnsafeNotificationPayload" end
	local generated, eventId = pcall(function() return self._http:GenerateGUID(false) end)
	if not generated or not nonEmpty(eventId) then return false, "EventIdUnavailable" end
	local envelope = {
		ProtocolVersion = self._protocolVersion,
		EventId = eventId,
		MatchId = context.MatchId,
		MapId = context.MapId,
		MapVersion = context.MapVersion,
		MatchConfigVersion = context.MatchConfigVersion,
		PhaseRevision = context.PhaseRevision,
		DomainType = domainType,
		DomainRevision = projection.DomainRevision,
		EventType = projection.EventType,
		OperationId = projection.OperationId,
		Payload = freezeDeep(safePayload),
	}
	local sent, sendReason = pcall(function()
		self._notificationRemote:FireClient(player, envelope)
	end)
	if not sent then return false, "NotificationDeliveryFailed:" .. tostring(sendReason) end
	return true, nil
end

function MatchSnapshotPublisher:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	table.clear(self._providers)
	return true
end

return MatchSnapshotPublisher
