--!strict
-- Unit tests for MatchSnapshotPublisher recipient confidentiality.
local ServerScriptService = game:GetService("ServerScriptService")
local services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Publisher = require(services:WaitForChild("MatchSnapshotPublisher"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

-- Inject a test-only player predicate. Production defaults still require a
-- real Player Instance parented to the server's Players service.
local publisher = setmetatable({
	_isPlayer = function(value)
		return typeof(value) == "table" and typeof(value.UserId) == "number"
	end,
}, Publisher)
local rosterSnapshot = { RosterUserIds = { 101, 202, 303 } }
expect(publisher:_isRecipientAdmitted(rosterSnapshot, { UserId = 101 }), true,
	"roster member receives match projection")
expect(publisher:_isRecipientAdmitted(rosterSnapshot, { UserId = 404 }), false,
	"unadmitted player receives no match projection")
expect(publisher:_isRecipientAdmitted({ MatchId = "m1" }, { UserId = 101 }), false,
	"missing roster fails closed")
expect(publisher:_isRecipientAdmitted({ RosterUserIds = "101" }, { UserId = 101 }), false,
	"malformed roster fails closed")
expect(publisher:_isRecipientAdmitted({ RosterUserIds = { 101 } }, { UserId = 0 }), false,
	"invalid user identity fails closed")
expect(publisher:_isRecipientAdmitted(rosterSnapshot, {}), false,
	"invalid Player fixture fails closed")

print("MatchSnapshotPublisher recipient security tests: passed")
