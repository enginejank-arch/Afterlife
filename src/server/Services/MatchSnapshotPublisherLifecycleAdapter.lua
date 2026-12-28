--!strict
-- AFTERLIFE | MatchSnapshotPublisher lifecycle adapter.
-- The owner publisher is a pure projection/transport component; this adapter
-- gives MatchPlaceStartupCoordinator an explicit Start/Destroy lifecycle.
-- Domain registration may occur after Start when per-match services become ready.

local Adapter = {}
Adapter.__index = Adapter

function Adapter.new(publisher: any)
	assert(typeof(publisher) == "table", "SnapshotPublisherRequired")
	assert(typeof(publisher.RegisterDomain) == "function", "SnapshotPublisherRegisterDomainRequired")
	assert(typeof(publisher.PublishDomain) == "function", "SnapshotPublisherPublishDomainRequired")
	assert(typeof(publisher.PublishAll) == "function", "SnapshotPublisherPublishAllRequired")
	assert(typeof(publisher.Destroy) == "function", "SnapshotPublisherDestroyRequired")
	return setmetatable({
		_publisher = publisher,
		_started = false,
		_destroyed = false,
	}, Adapter)
end

function Adapter:Start()
	if self._destroyed then return false, "ServiceUnavailable" end
	if self._started then return false, "AlreadyStarted" end
	self._started = true
	return true, nil
end

function Adapter:RegisterDomain(domainType: string, provider: any)
	if self._destroyed then return false, "ServiceUnavailable" end
	return self._publisher:RegisterDomain(domainType, provider)
end

function Adapter:UnregisterDomain(domainType: string, provider: any?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if typeof(self._publisher.UnregisterDomain) ~= "function" then
		return false, "DomainUnregisterUnavailable"
	end
	return self._publisher:UnregisterDomain(domainType, provider)
end

function Adapter:PublishDomain(player: Player, domainType: string)
	if self._destroyed or not self._started then return false, "ServiceUnavailable" end
	return self._publisher:PublishDomain(player, domainType)
end

function Adapter:PublishAll(player: Player)
	if self._destroyed or not self._started then return false, "ServiceUnavailable" end
	return self._publisher:PublishAll(player)
end

function Adapter:PublishNotification(player: Player, domainType: string, notification: any)
	if self._destroyed or not self._started then return false, "ServiceUnavailable" end
	if typeof(self._publisher.PublishNotification) ~= "function" then
		return false, "NotificationPublisherUnavailable"
	end
	return self._publisher:PublishNotification(player, domainType, notification)
end

function Adapter:Destroy()
	if self._destroyed then return true, nil end
	local ok, destroyed, reason = pcall(function()
		return self._publisher:Destroy()
	end)
	if not ok or destroyed == false then
		return false, reason or destroyed or "SnapshotPublisherDestroyUnconfirmed"
	end
	self._destroyed = true
	self._started = false
	return true, nil
end

return Adapter
