--!strict
-- RUIN SEASON | MatchSnapshotPublisher contract tests.

local MatchSnapshotPublisher = require(game:GetService("ServerScriptService")
	:WaitForChild("RuinedSeasonServices"):WaitForChild("MatchSnapshotPublisher"))

local function expect(condition: boolean, message: string)
	if not condition then error("MatchSnapshotPublisherTest:" .. message) end
end

local snapshotCalls = {}
local notificationCalls = {}
local snapshotRemote = {
	FireClient = function(_, player, envelope)
		table.insert(snapshotCalls, { Player = player, Envelope = envelope })
	end,
}
local notificationRemote = {
	FireClient = function(_, player, envelope)
		table.insert(notificationCalls, { Player = player, Envelope = envelope })
	end,
}
local http = { GenerateGUID = function() return "event-guid-1" end }
local player: any = { Name = "Survivor" }
local context = {
	MatchId = "match-1", MapId = "HollowForest", MapVersion = "map-v1",
	MatchConfigVersion = "config-v1", Phase = "Active", PhaseRevision = 4,
}
local publisher = MatchSnapshotPublisher.new({
	ProtocolVersion = "1",
	MatchSnapshotRemote = snapshotRemote,
	MatchNotificationRemote = notificationRemote,
	GetPlayerMatchContext = function(target)
		if target ~= player then return nil end
		return context
	end,
	HttpService = http,
	Clock = function() return 123 end,
})

local provider = {
	GetSafeSnapshot = function()
		return {
			SnapshotType = "ObjectiveSummary",
			DomainRevision = 7,
			Payload = { Completed = 2, Required = 4 },
		}
	end,
	ProjectSafeNotification = function(_, _, _, raw)
		if raw == "unsafe-objective-change" then
			return {
				EventType = "ObjectiveChanged",
				DomainRevision = 9,
				Payload = { Node = Instance.new("Part") },
			}
		end
		if raw ~= "safe-objective-change" then return nil end
		return {
			EventType = "ObjectiveChanged",
			DomainRevision = 8,
			Payload = { NodeId = "HF_GEN_01" },
			OperationId = "operation-1",
		}
	end,
}
local ok, reason = publisher:RegisterDomain("Objectives", provider)
expect(ok and reason == nil, "register safe domain provider")
ok, reason = publisher:RegisterDomain("Objectives", provider)
expect(not ok and reason == "DomainAlreadyRegistered", "reject duplicate provider")

ok, reason = publisher:PublishDomain(player, "Objectives")
expect(ok and #snapshotCalls == 1, "publish safe snapshot")
local snapshot = snapshotCalls[1].Envelope
expect(snapshot.MatchId == "match-1" and snapshot.MapId == "HollowForest", "derive match identity from server context")
expect(snapshot.DomainRevision == 7 and snapshot.Payload.Required == 4, "publish provider projection")
expect(snapshot.ServerTimestamp == 123, "stamp server time")

ok, reason = publisher:PublishDomain({ Name = "Intruder" }, "Objectives")
expect(not ok and reason == "MatchContextUnavailable", "deny player without match context")
ok, reason = publisher:PublishDomain(player, "ThreatPositions")
expect(not ok and reason == "DomainUnavailable", "deny unregistered domain")

local emptyPublisher = MatchSnapshotPublisher.new({
	ProtocolVersion = "1",
	MatchSnapshotRemote = snapshotRemote,
	MatchNotificationRemote = notificationRemote,
	GetPlayerMatchContext = function() return context end,
	HttpService = http,
	Clock = function() return 123 end,
})
ok, reason = emptyPublisher:PublishAll(player)
expect(not ok and reason == "NoDomainsRegistered", "reject empty snapshot provider registry")
emptyPublisher:Destroy()

local partialSnapshotCalls = {}
local partialPublisher = MatchSnapshotPublisher.new({
	ProtocolVersion = "1",
	MatchSnapshotRemote = {
		FireClient = function(_, target, envelope)
			table.insert(partialSnapshotCalls, { Player = target, Envelope = envelope })
		end,
	},
	MatchNotificationRemote = notificationRemote,
	GetPlayerMatchContext = function() return context end,
	HttpService = http,
	Clock = function() return 123 end,
})
partialPublisher:RegisterDomain("AUnavailable", {
	GetSafeSnapshot = function() return nil end,
})
partialPublisher:RegisterDomain("ZAvailable", {
	GetSafeSnapshot = function()
		return { SnapshotType = "Available", DomainRevision = 1, Payload = { Ready = true } }
	end,
})
partialPublisher:RegisterDomain("MInitialState", {
	GetSafeSnapshot = function()
		return { SnapshotType = "Initial", DomainRevision = 0, Payload = { Empty = true } }
	end,
})
ok, reason = partialPublisher:PublishAll(player)
expect(not ok and string.find(reason, "AUnavailable:SafeSnapshotUnavailable", 1, true) ~= nil,
	"report unavailable optional provider without claiming full success")
expect(#partialSnapshotCalls == 2
	and partialSnapshotCalls[1].Envelope.DomainType == "MInitialState"
	and partialSnapshotCalls[1].Envelope.DomainRevision == 0
	and partialSnapshotCalls[2].Envelope.DomainType == "ZAvailable",
	"accept zero-based initial snapshots and continue independent domains after a provider gap")
partialPublisher:Destroy()

local spatialProvider = {
	GetSafeSnapshot = function()
		return {
			SnapshotType = "PublicMapMarker",
			DomainRevision = 1,
			Payload = { Position = Vector3.new(10, 20, 30), Color = Color3.fromRGB(20, 30, 40) },
		}
	end,
}
ok, reason = publisher:RegisterDomain("PublicMap", spatialProvider)
expect(ok, "register public map provider")
ok, reason = publisher:PublishDomain(player, "PublicMap")
expect(ok and snapshotCalls[#snapshotCalls].Envelope.Payload.Position == Vector3.new(10, 20, 30),
	"allow safe immutable spatial value types")

local badProvider = {
	GetSafeSnapshot = function()
		return { SnapshotType = "Unsafe", DomainRevision = 1, Payload = { Object = Instance.new("Part") } }
	end,
}
ok, reason = publisher:RegisterDomain("BadDomain", badProvider)
expect(ok, "register bad provider for payload validation")
ok, reason = publisher:PublishDomain(player, "BadDomain")
expect(not ok and reason == "UnsafeSnapshotPayload", "reject Instances in snapshot payload")

local cyclic = {}
cyclic.Self = cyclic
local cyclicProvider = {
	GetSafeSnapshot = function()
		return { SnapshotType = "Cyclic", DomainRevision = 1, Payload = cyclic }
	end,
}
publisher:RegisterDomain("CyclicDomain", cyclicProvider)
ok, reason = publisher:PublishDomain(player, "CyclicDomain")
expect(not ok and reason == "UnsafeSnapshotPayload", "reject cyclic snapshot payloads")
local beforeBatch = #snapshotCalls
ok, reason = publisher:PublishAll(player)
expect(not ok and string.find(reason, "BadDomain:UnsafeSnapshotPayload", 1, true) ~= nil,
	"report unavailable provider in batch publication")
expect(#snapshotCalls > beforeBatch, "continue publishing safe domains after one provider fails")

local clockPublisher = MatchSnapshotPublisher.new({
	ProtocolVersion = "1",
	MatchSnapshotRemote = snapshotRemote,
	MatchNotificationRemote = notificationRemote,
	GetPlayerMatchContext = function() return context end,
	HttpService = http,
	Clock = function() return math.huge end,
})
clockPublisher:RegisterDomain("Objectives", provider)
ok, reason = clockPublisher:PublishDomain(player, "Objectives")
expect(not ok and reason == "ClockUnavailable", "reject non-finite server timestamp")
ok, reason = clockPublisher:PublishNotification(player, "Objectives", "safe-objective-change")
expect(not ok and reason == "ClockUnavailable", "reject notification without authoritative server timestamp")
clockPublisher:Destroy()

ok, reason = publisher:PublishNotification(player, "Objectives", "safe-objective-change")
expect(ok and #notificationCalls == 1, "publish safe notification")
local notification = notificationCalls[1].Envelope
expect(notification.EventId == "event-guid-1", "server generates event id")
expect(notification.MapId == "HollowForest" and notification.MapVersion == "map-v1"
	and notification.MatchConfigVersion == "config-v1",
	"notification must carry complete pinned match/map identity")
expect(notification.Phase == "Active" and notification.PhaseRevision == 4
	and notification.ServerTimestamp == 123,
	"notification must carry phase fence and authoritative server timestamp")
expect(notification.OperationId == "operation-1" and notification.DomainRevision == 8, "preserve operation and revision")

ok, reason = publisher:PublishNotification(player, "ThreatPositions", "raw-threat-state")
expect(not ok and reason == "DomainUnavailable", "deny unregistered notification domain")
ok, reason = publisher:PublishNotification(player, "Objectives", "unapproved-raw-state")
expect(not ok and reason == "InvalidNotificationProjection", "reject unsafe notification projection")
ok, reason = publisher:PublishNotification(player, "Objectives", "unsafe-objective-change")
expect(not ok and reason == "UnsafeNotificationPayload", "reject Instances in notification payload")

expect(publisher:Destroy(), "destroy publisher")
ok, reason = publisher:PublishDomain(player, "Objectives")
expect(not ok and reason == "ServiceUnavailable", "reject publish after destroy")

print("MatchSnapshotPublisherTest: passed")
