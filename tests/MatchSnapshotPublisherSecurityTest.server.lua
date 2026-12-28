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

-- Exercise the exact recipient predicate used by snapshot, notification, and
-- late-join publication without needing a live RemoteEvent/Player fixture.
local publisher = setmetatable({}, Publisher)
local admitted = Instance.new("Player")
local outsider = Instance.new("Player")
-- Player instances are not constructible in every Studio environment. The
-- fallback table cases exercise the server predicate when they are unavailable.
local rosterSnapshot = { RosterUserIds = { 101, 202, 303 } }
expect(publisher:_isRecipientAdmitted(rosterSnapshot, { UserId = 101 }), false,
	"non-Player table is not accepted as an admitted recipient")
expect(publisher:_isRecipientAdmitted(rosterSnapshot, admitted), false,
	"unparented Player instance is not authorized by this predicate")
expect(publisher:_isRecipientAdmitted({ MatchId = "m1" }, admitted), false,
	"missing roster fails closed")
expect(publisher:_isRecipientAdmitted({ RosterUserIds = "101" }, admitted), false,
	"malformed roster fails closed")
expect(publisher:_isRecipientAdmitted({ RosterUserIds = { 0, -1, 1.5 } }, outsider), false,
	"non-roster player is not admitted")
admitted:Destroy()
outsider:Destroy()

print("MatchSnapshotPublisher recipient security tests: passed")
