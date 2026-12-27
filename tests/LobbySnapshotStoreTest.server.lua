--!strict
-- Client lobby snapshot-store contract tests.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Store = require(ReplicatedStorage:WaitForChild("RuinedSeasonLobbyClient"):WaitForChild("LobbySnapshotStore"))

local passed = 0
local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end
local function run(name: string, callback: () -> ())
	local ok, reason = pcall(callback)
	if not ok then error("FAIL " .. name .. ": " .. tostring(reason)) end
	passed += 1
	print("PASS " .. name)
end
local function snapshot(id: string, revision: number, ready: boolean?)
	return {
		Id = id,
		HostUserId = 101,
		Privacy = "Public",
		Capacity = 24,
		MapId = nil,
		State = "Open",
		Revision = revision,
		CreatedAt = 1000,
		UpdatedAt = 1000 + revision,
		Members = {
			{ UserId = 101, JoinOrder = 1, JoinedAt = 1000, Ready = ready == true },
		},
	}
end

run("first authoritative snapshot is accepted", function()
	local store = Store.new()
	local accepted = store:Apply(snapshot("A", 1), true)
	expect(accepted, true, "first snapshot")
	expect(store:GetState().Current.Revision, 1, "revision")
	store:Destroy()
end)

run("older revision cannot overwrite newer state", function()
	local store = Store.new()
	store:Apply(snapshot("A", 4), true)
	local accepted, reason = store:Apply(snapshot("A", 3), false)
	expect(accepted, false, "stale accepted")
	expect(reason, "StaleRevision", "stale reason")
	expect(store:GetState().Current.Revision, 4, "retained revision")
	store:Destroy()
end)

run("equal revision cannot overwrite current state", function()
	local store = Store.new()
	store:Apply(snapshot("A", 2, false), true)
	local accepted = store:Apply(snapshot("A", 2, true), false)
	expect(accepted, false, "equal revision accepted")
	expect(store:GetState().Current.Members[1].Ready, false, "retained readiness")
	store:Destroy()
end)

run("notification for another lobby identity is rejected", function()
	local store = Store.new()
	store:Apply(snapshot("A", 1), true)
	local accepted, reason = store:Apply(snapshot("B", 1), false)
	expect(accepted, false, "foreign identity accepted")
	expect(reason, "LobbyIdentityMismatch", "identity reason")
	expect(store:GetState().Current.Id, "A", "active identity")
	store:Destroy()
end)

run("explicit successful join may replace lobby identity", function()
	local store = Store.new()
	store:Apply(snapshot("A", 8), true)
	local accepted = store:Apply(snapshot("B", 1), true)
	expect(accepted, true, "identity switch")
	expect(store:GetState().Current.Id, "B", "new identity")
	expect(store:GetState().Current.Revision, 1, "new revision domain")
	store:Destroy()
end)

run("malformed member rows are rejected without mutating state", function()
	local store = Store.new()
	store:Apply(snapshot("A", 1), true)
	local malformed = snapshot("A", 2)
	malformed.Members[1].Ready = "yes"
	local accepted, reason = store:Apply(malformed, false)
	expect(accepted, false, "malformed accepted")
	expect(reason, "InvalidSnapshot", "malformed reason")
	expect(store:GetState().Current.Revision, 1, "state unchanged")
	store:Destroy()
end)

run("public lobby collection is copied and sorted", function()
	local store = Store.new()
	local accepted = store:SetPublicLobbies({ snapshot("Z", 1), snapshot("B", 1) })
	expect(accepted, true, "public list")
	local public = store:GetState().PublicLobbies
	expect(#public, 2, "public count")
	expect(public[1].Id, "B", "sorted first id")
	store:Destroy()
end)

run("clear-current is identity guarded", function()
	local store = Store.new()
	store:Apply(snapshot("A", 1), true)
	expect(store:ClearCurrent("B"), false, "wrong identity cleared")
	expect(store:GetState().Current.Id, "A", "retained identity")
	expect(store:ClearCurrent("A"), true, "expected identity clear")
	expect(store:GetState().Current, nil, "current after clear")
	store:Destroy()
end)


run("notification cannot establish an identity after the lobby was cleared", function()
	local store = Store.new()
	local accepted, reason = store:Apply(snapshot("STALE", 1), false)
	expect(accepted, false, "notification bootstrap accepted")
	expect(reason, "NoActiveLobbyIdentity", "no identity reason")
	expect(store:GetState().Current, nil, "current lobby remains empty")
	store:Destroy()
end)


run("newer notification received during restore wins over older restore response", function()
	local store = Store.new()
	local accepted, reason = store:Apply(snapshot("RACE", 3, true), false, true)
	expect(accepted, false, "notification established identity")
	expect(reason, "NoActiveLobbyIdentity", "notification buffered reason")
	local restored = store:Apply(snapshot("RACE", 2, false), true)
	expect(restored, true, "restore accepted")
	expect(store:GetState().Current.Revision, 3, "newer pending revision")
	expect(store:GetState().Current.Members[1].Ready, true, "newer readiness")
	store:Destroy()
end)


run("duplicate member identities are rejected", function()
	local store = Store.new()
	local malformed = snapshot("DUPLICATE", 1)
	table.insert(malformed.Members, {
		UserId = 101,
		JoinOrder = 2,
		JoinedAt = 1002,
		Ready = false,
	})
	local accepted, reason = store:Apply(malformed, true)
	expect(accepted, false, "duplicate accepted")
	expect(reason, "InvalidSnapshot", "duplicate reason")
	expect(store:GetState().Current, nil, "store unchanged")
	store:Destroy()
end)

print(string.format("LobbySnapshotStore self-test: %d/11 passed", passed))
