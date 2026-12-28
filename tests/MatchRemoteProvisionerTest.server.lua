--!strict
-- RUIN SEASON | MatchRemoteProvisioner contract tests.

local MatchRemoteProvisioner = require(game:GetService("ServerScriptService")
	:WaitForChild("RuinedSeasonServices"):WaitForChild("MatchRemoteProvisioner"))

local function expect(condition: boolean, message: string)
	if not condition then error("MatchRemoteProvisionerTest:" .. message) end
end

local root = Instance.new("Folder")
root.Name = "TestReplicatedStorage"
local folder, remotes, reason = MatchRemoteProvisioner.GetOrCreate(root)
expect(folder ~= nil and reason == nil, "create remote folder")
expect(folder.Name == "RuinedSeasonRemotes", "use approved remote folder name")
for _, name in ipairs({ "MatchIntent", "MatchSnapshot", "MatchNotification", "MatchStatusRequest", "MatchStatusResponse" }) do
	expect(remotes[name] ~= nil and remotes[name]:IsA("RemoteEvent"), "create " .. name)
end

local sameFolder, sameRemotes, secondReason = MatchRemoteProvisioner.GetOrCreate(root)
expect(sameFolder == folder and sameRemotes.MatchIntent == remotes.MatchIntent, "reuse existing remotes")
expect(secondReason == nil, "idempotent provision")

local conflictRoot = Instance.new("Folder")
local badFolder = Instance.new("StringValue")
badFolder.Name = "RuinedSeasonRemotes"
badFolder.Parent = conflictRoot
local rejectedFolder, rejectedRemotes, conflictReason = MatchRemoteProvisioner.GetOrCreate(conflictRoot)
expect(rejectedFolder == nil and rejectedRemotes == nil and conflictReason == "RemoteFolderClassConflict",
	"fail on remote folder class conflict")

local remoteConflictRoot = Instance.new("Folder")
local existingFolder = Instance.new("Folder")
existingFolder.Name = "RuinedSeasonRemotes"
existingFolder.Parent = remoteConflictRoot
local wrongRemote = Instance.new("RemoteFunction")
wrongRemote.Name = "MatchIntent"
wrongRemote.Parent = existingFolder
local invalidFolder, invalidRemotes, invalidReason = MatchRemoteProvisioner.GetOrCreate(remoteConflictRoot)
expect(invalidFolder == nil and invalidRemotes == nil and invalidReason == "RemoteClassConflict:MatchIntent",
	"fail on remote class conflict")
expect(existingFolder:FindFirstChild("MatchSnapshot") == nil, "avoid partial provisioning after collision")

root:Destroy()
conflictRoot:Destroy()
remoteConflictRoot:Destroy()
print("MatchRemoteProvisionerTest: passed")
