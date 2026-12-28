--!strict
-- Deterministic adapter tests. TeleportService is a fake; no real teleport is performed.
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Backend = require(Services:WaitForChild("ReturnTransferBackend"))
local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual))) end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end
local function fixture()
	local player = { UserId = 10 }
	local players = {}; function players:GetPlayerByUserId(userId) return if userId == 10 then player else nil end
	local teleportFailed = Instance.new("BindableEvent")
	local teleport = { TeleportInitFailed = teleportFailed, Calls = 0, ShouldFail = false }
	function teleport:TeleportAsync(placeId, roster, options)
		self.Calls += 1; self.LastPlaceId = placeId; self.LastRoster = roster; self.LastOptions = options
		if self.ShouldFail then error("simulated teleport failure") end
	end
	local optionsList = {}
	local backend = Backend.new({
		TeleportService = teleport, Players = players,
		BuildTeleportOptions = function(destination, context)
			local options = { TeleportData = nil }
			function options:SetTeleportData(data) self.TeleportData = data end
			function options:GetTeleportData() return self.TeleportData end
			table.insert(optionsList, options)
			return options
		end,
		ClassifyFailure = function(teleportResult, errorMessage, context) return "TRANSIENT_TELEPORT_FAILURE" end,
	})
	local context = {
		MatchId = "M1", ResultId = "R1", ReturnId = "RET1", UserId = 10,
		ReturnAttemptId = "ATTEMPT1", ClaimIdentity = "CLAIM1",
		Destination = { Approved = true, PolicyVersion = "POLICY1", DestinationPlaceId = 2000 },
	}
	return backend, teleport, teleportFailed, player, optionsList, context
end
run("approved destination builds exact attempt data and invokes TeleportAsync", function()
	local backend, teleport, _, player, optionsList, context = fixture()
	local status = backend:LaunchReturn(player, context)
	expect(status, "Accepted", "launch")
	expect(teleport.Calls, 1, "teleport calls")
	expect(teleport.LastPlaceId, 2000, "destination")
	expect(optionsList[1].TeleportData.ReturnAttemptId, "ATTEMPT1", "attempt data")
	expect(optionsList[1].TeleportData.ReturnId, "RET1", "return id")
	local reconcile = backend:ReconcileReturnAttempt(context)
	expect(reconcile, "Launched", "reconciliation")
	backend:Destroy()
end)
run("unapproved destination fails closed before teleport", function()
	local backend, teleport, _, player, _, context = fixture()
	context.Destination.Approved = false
	local status, reason = backend:LaunchReturn(player, context)
	expect(status, "Failed", "status")
	expect(reason, "ReturnDestinationNotApproved", "reason")
	expect(teleport.Calls, 0, "teleport calls")
	backend:Destroy()
end)
run("immediate teleport exception is classified for repository failure policy", function()
	local backend, teleport, _, player, _, context = fixture()
	teleport.ShouldFail = true
	local status, failureClass = backend:LaunchReturn(player, context)
	expect(status, "Failed", "status")
	expect(failureClass, "TRANSIENT_TELEPORT_FAILURE", "failure class")
	local reconcile, reported = backend:ReconcileReturnAttempt(context)
	expect(reconcile, "NotLaunched", "reconciliation")
	expect(reported, failureClass, "reconciled failure")
	backend:Destroy()
end)
run("asynchronous TeleportInitFailed is correlated to exact active attempt", function()
	local backend, _, failedEvent, player, optionsList, context = fixture()
	local status = backend:LaunchReturn(player, context)
	expect(status, "Accepted", "launch")
	failedEvent:Fire(player, "Failure", "simulated init failure", 2000, optionsList[1])
	local reconcile, failureClass = backend:ReconcileReturnAttempt(context)
	expect(reconcile, "NotLaunched", "reconciliation")
	expect(failureClass, "TRANSIENT_TELEPORT_FAILURE", "failure class")
	backend:Destroy()
end)
run("missing attempt remains unknown and is never declared safe to relaunch", function()
	local backend, _, _, _, _, context = fixture()
	local reconcile = backend:ReconcileReturnAttempt(context)
	expect(reconcile, "Unknown", "reconciliation")
	backend:Destroy()
end)
run("unavailable teleport options do not fall back to public destination", function()
	local backend, teleport, _, player, _, context = fixture()
	backend._buildOptions = function() error("no approved options") end
	local status, reason = backend:LaunchReturn(player, context)
	expect(status, "Failed", "status")
	expect(reason, "ReturnTeleportOptionsUnavailable", "reason")
	expect(teleport.Calls, 0, "teleport calls")
	backend:Destroy()
end)

run("stale TeleportInitFailed event cannot poison a newer return attempt", function()
	local backend, _, failedEvent, player, optionsList, context = fixture()
	backend:LaunchReturn(player, context)
	local staleOptions = optionsList[1]
	local nextContext = table.clone(context)
	nextContext.ReturnAttemptId = "ATTEMPT2"
	nextContext.ClaimIdentity = "CLAIM2"
	backend:LaunchReturn(player, nextContext)
	failedEvent:Fire(player, "Failure", "old attempt failed", 2000, staleOptions)
	local status = backend:ReconcileReturnAttempt(nextContext)
	expect(status, "Launched", "new attempt remains launched")
	backend:Destroy()
end)

print(string.format("ReturnTransferBackend self-test: %d/7 passed", passed))
