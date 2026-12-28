--!strict
-- MatchSnapshotPublisherLifecycleAdapter contract tests.
local services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Adapter = require(services:WaitForChild("MatchSnapshotPublisherLifecycleAdapter"))

local calls = {}
local publisher = {
	RegisterDomain = function(_, domain, provider)
		table.insert(calls, "register:" .. domain)
		return true, nil
	end,
	UnregisterDomain = function(_, domain, provider)
		table.insert(calls, "unregister:" .. domain)
		return true, nil
	end,
	PublishDomain = function(_, player, domain)
		table.insert(calls, "domain:" .. domain)
		return true, nil
	end,
	PublishAll = function()
		table.insert(calls, "all")
		return true, nil
	end,
	PublishNotification = function()
		table.insert(calls, "notification")
		return true, nil
	end,
	Destroy = function()
		table.insert(calls, "destroy")
		return true, nil
	end,
}

local adapter = Adapter.new(publisher)
local beforeStart, beforeReason = adapter:PublishAll({})
assert(beforeStart == false and beforeReason == "ServiceUnavailable", "publication must be gated before Start")
assert(adapter:RegisterDomain("SurvivorState", {}) == true, "providers can register before admission")

assert(adapter:Start() == true, "Start should succeed")
local secondStart, secondReason = adapter:Start()
assert(secondStart == false and secondReason == "AlreadyStarted", "Start must be idempotently fenced")
assert(adapter:RegisterDomain("Combat", {}) == true, "per-match provider registration after Start must be supported")
assert(adapter:UnregisterDomain("Combat", {}) == true, "partial domain setup must be reversible")
assert(adapter:PublishDomain({}, "SurvivorState") == true, "domain publication should delegate")
assert(adapter:PublishAll({}) == true, "full publication should delegate")
assert(adapter:PublishNotification({}, "Combat", {}) == true, "notification publication should delegate")

assert(adapter:Destroy() == true, "Destroy should succeed")
assert(adapter:Destroy() == true, "Destroy should be idempotent")
local afterDestroy, destroyReason = adapter:PublishAll({})
assert(afterDestroy == false and destroyReason == "ServiceUnavailable", "publication must stop after Destroy")
assert(calls[#calls] == "destroy", "underlying publisher must be destroyed exactly at terminal cleanup")
print("MatchSnapshotPublisherLifecycleAdapterTest: passed")
