--!strict
-- OwnedServiceCleanup dependency ordering, retention and retry tests.
local Cleanup = require(game:GetService("ServerScriptService")
	:WaitForChild("RuinedSeasonServices"):WaitForChild("OwnedServiceCleanup"))

local trace = {}
local owners = {
	Admission = { Attempts = 0, Destroy = function(self)
		self.Attempts += 1
		table.insert(trace, "admission")
		return true, nil
	end },
	Runtime = { Attempts = 0, Destroy = function(self)
		self.Attempts += 1
		table.insert(trace, "runtime")
		if self.Attempts == 1 then return false, "PublicationCleanupPending" end
		return true, nil
	end },
	Publisher = { Attempts = 0, Destroy = function(self)
		self.Attempts += 1
		table.insert(trace, "publisher")
		return true, nil
	end },
	Profile = { Attempts = 0, Destroy = function(self)
		self.Attempts += 1
		table.insert(trace, "profile")
		return true, nil
	end },
}
local cleared = {}
local completionAttempts = 0
local remainingObserved = -1
local cleanup = Cleanup.new({
	Steps = {
		{ Name = "Admission", GetService = function() return owners.Admission end,
			ClearService = function() owners.Admission = nil; cleared.Admission = true end },
		{ Name = "Runtime", GetService = function() return owners.Runtime end,
			ClearService = function() owners.Runtime = nil; cleared.Runtime = true end },
		{ Name = "Publisher", GetService = function() return owners.Publisher end,
			ClearService = function() owners.Publisher = nil; cleared.Publisher = true end },
		{ Name = "Profile", GetService = function() return owners.Profile end,
			ClearService = function() owners.Profile = nil; cleared.Profile = true end,
			Destroy = function(service, getRemainingSeconds)
				remainingObserved = getRemainingSeconds()
				return service:Destroy()
			end },
	},
	OnComplete = function()
		completionAttempts += 1
		table.insert(trace, "complete")
		if completionAttempts == 1 then return false, "LockReleasePending" end
		return true, nil
	end,
})
local first, firstReason = cleanup:Destroy(function() return 13 end)
assert(first == false and firstReason == "Runtime:PublicationCleanupPending",
	"failed runtime cleanup must be reported")
assert(table.concat(trace, ",") == "admission,runtime",
	"later dependencies must not be destroyed after runtime cleanup failure")
assert(cleared.Admission == true and owners.Admission == nil,
	"successfully destroyed service references must be released")
assert(cleared.Runtime ~= true and owners.Runtime ~= nil
	and owners.Publisher ~= nil and owners.Profile ~= nil,
	"failed owner and all dependencies must remain available for retry")

local second, secondReason = cleanup:Destroy(function() return 9 end)
assert(second == false and secondReason == "CleanupCompletion:LockReleasePending",
	"completion callback failure must remain pending after service teardown")
assert(table.concat(trace, ",") == "admission,runtime,runtime,publisher,profile,complete",
	"retry must resume from first failed service without repeating successful teardown")
assert(remainingObserved == 9, "remaining shutdown budget must be forwarded to PlayerDataService")
assert(owners.Runtime == nil and owners.Publisher == nil and owners.Profile == nil,
	"successful retry should clear destroyed references")

local third, thirdReason = cleanup:Destroy(function() return 2 end)
assert(third == true and thirdReason == nil, "completion callback should be retried")
assert(completionAttempts == 2 and cleanup:GetStatus().Complete == true,
	"cleanup should become terminal only after OnComplete succeeds")
local fourth = cleanup:Destroy()
assert(fourth == true and completionAttempts == 2, "terminal cleanup must be idempotent")

-- Exceptions have the same fail-closed semantics as explicit failed cleanup.
local downstreamCalls = 0
local exceptionOwner = { Destroy = function() error("injected cleanup exception") end }
local exceptionCleanup = Cleanup.new({
	Steps = {
		{ Name = "ExceptionOwner", GetService = function() return exceptionOwner end,
			ClearService = function() exceptionOwner = nil end },
		{ Name = "Dependent", GetService = function() return {} end,
			ClearService = function() downstreamCalls += 1 end },
	},
	OnComplete = function() return true end,
})
local exceptionOk = exceptionCleanup:Destroy()
assert(exceptionOk == false and downstreamCalls == 0 and exceptionOwner ~= nil,
	"thrown cleanup must retain owner and prevent dependent teardown")

print("OwnedServiceCleanupTest: passed")
