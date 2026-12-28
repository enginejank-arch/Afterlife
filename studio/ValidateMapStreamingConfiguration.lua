--!strict
-- AFTERLIFE | Read-only Workspace streaming configuration audit
-- Run from Roblox Studio Command Bar in the actual MatchPlace.
-- Does not modify Workspace settings or model streaming modes.

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
assert(RunService:IsStudio(), "StreamingAuditStudioOnly")

local workspace = game:GetService("Workspace")
local enabled = workspace.StreamingEnabled
local behavior = tostring(workspace.ModelStreamingBehavior)
local minRadius = workspace.StreamingMinRadius
local targetRadius = workspace.StreamingTargetRadius

print("STREAMING CONFIGURATION")
print("StreamingEnabled", enabled)
print("ModelStreamingBehavior", behavior)
print("StreamingMinRadius", minRadius)
print("StreamingTargetRadius", targetRadius)

if not enabled then warn("STREAMING_DISABLED: inspect whether the MatchPlace should enable instance streaming") end
if not string.find(behavior, "Improved", 1, true) then
	warn("MODEL_STREAMING_BEHAVIOR_NOT_IMPROVED: review against the approved client compatibility profile")
end

local models = {}
local workspaceMaps = workspace:FindFirstChild("AfterlifeGreyboxMaps")
if workspaceMaps and workspaceMaps:IsA("Folder") then
	for _, child in ipairs(workspaceMaps:GetChildren()) do
		if child:IsA("Model") then table.insert(models, child) end
	end
end
for _, child in ipairs(workspace:GetChildren()) do
	if child:IsA("Model") and string.match(child.Name, "^AFTERLIFE_ACTIVE_MAP_") then
		table.insert(models, child)
	end
end
local templates = ServerStorage:FindFirstChild("RuinedSeasonMaps")
if templates and templates:IsA("Folder") then
	for _, child in ipairs(templates:GetChildren()) do
		if child:IsA("Model") then table.insert(models, child) end
	end
end

local persistent = 0
local total = 0
for _, model in ipairs(models) do
	local mode = tostring(model.ModelStreamingMode)
	total += 1
	if string.find(mode, "Persistent", 1, true) then persistent += 1 end
	print("MODEL_STREAMING_MODE", model:GetFullName(), mode)
end
print(("STREAMING MODEL SUMMARY: %d models inspected, %d Persistent"):format(total, persistent))
if persistent > 0 then
	warn("PERSISTENT_MODEL_REVIEW_REQUIRED: avoid making whole-map containers Persistent")
end
print("PASS: read-only streaming configuration audit completed. Review warnings; no settings were changed.")
