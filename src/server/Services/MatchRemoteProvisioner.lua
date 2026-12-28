--!strict
-- RUIN SEASON | Match remote provisioning.
-- Called only by the MatchPlace server composition root. Clients never create remotes.

local MatchRemoteProvisioner = {}

local REMOTE_NAMES = table.freeze({
	"MatchIntent",
	"MatchSnapshot",
	"MatchNotification",
	"MatchStatusRequest",
	"MatchStatusResponse",
})

function MatchRemoteProvisioner.GetOrCreate(replicatedStorage: Instance)
	assert(replicatedStorage ~= nil, "ReplicatedStorageRequired")

	local folder = replicatedStorage:FindFirstChild("RuinedSeasonRemotes")
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "RuinedSeasonRemotes"
		folder.Parent = replicatedStorage
	elseif not folder:IsA("Folder") then
		return nil, nil, "RemoteFolderClassConflict"
	end

	local existing = {}
	for _, name in ipairs(REMOTE_NAMES) do
		local remote = folder:FindFirstChild(name)
		if remote ~= nil and not remote:IsA("RemoteEvent") then
			return nil, nil, "RemoteClassConflict:" .. name
		end
		existing[name] = remote
	end

	local remotes = {}
	for _, name in ipairs(REMOTE_NAMES) do
		local remote = existing[name]
		if remote == nil then
			remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
		remotes[name] = remote
	end

	return folder, table.freeze(remotes), nil
end

return MatchRemoteProvisioner
