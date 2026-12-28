--!strict
-- AFTERLIFE | Map collision, touch and query flag audit
-- Run from Roblox Studio Command Bar after building/installing the five map prototypes.
-- Read-only: reports collision groups and fails on unsafe prototype flag combinations.

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
assert(RunService:IsStudio(), "MapCollisionAuditStudioOnly")

local roots = {}
local greyboxes = workspace:FindFirstChild("AfterlifeGreyboxMaps")
if greyboxes and greyboxes:IsA("Folder") then
	for _, child in ipairs(greyboxes:GetChildren()) do
		if child:IsA("Model") then table.insert(roots, child) end
	end
end
for _, child in ipairs(workspace:GetChildren()) do
	if child:IsA("Model") and string.match(child.Name, "^AFTERLIFE_ACTIVE_MAP_") then
		table.insert(roots, child)
	end
end
local templates = ServerStorage:FindFirstChild("RuinedSeasonMaps")
if templates and templates:IsA("Folder") then
	for _, child in ipairs(templates:GetChildren()) do
		if child:IsA("Model") then table.insert(roots, child) end
	end
end
assert(#roots > 0, "NoAfterlifeMapModelsFound")

local function within(instance: Instance, folderName: string): boolean
	local current = instance.Parent
	while current ~= nil do
		if current.Name == folderName then return true end
		current = current.Parent
	end
	return false
end

local failures = {}
local totalParts = 0
local touchEnabled = 0
local unanchored = 0
local collisionGroups = {}

local function fail(model: Model, part: BasePart, reason: string)
	table.insert(failures, model.Name .. ":" .. part:GetFullName() .. ":" .. reason)
end

for _, model in ipairs(roots) do
	local activeClone = string.match(model.Name, "^AFTERLIFE_ACTIVE_MAP_") ~= nil
	local modelParts = 0
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			local part = descendant
			totalParts += 1
			modelParts += 1
			collisionGroups[part.CollisionGroup] = (collisionGroups[part.CollisionGroup] or 0) + 1
			if part.CanTouch then
				touchEnabled += 1
				fail(model, part, "StaticMapPartCanTouch")
			end
			if not part.Anchored then
				unanchored += 1
				fail(model, part, "PrototypeWorldPartUnanchored")
			end
			if within(part, "ObjectivePoints") or within(part, "ExtractionPoints") then
				if not part.CanQuery then fail(model, part, "InteractionTargetNotQueryable") end
				if part.CanCollide then fail(model, part, "InteractionTargetCollidable") end
			end
			if activeClone and within(part, "ShelterZones") then
				if part.Transparency ~= 1 or part.CanCollide or part.CanTouch or not part.CanQuery then
					fail(model, part, "ActiveShelterAnchorFlagsInvalid")
				end
			end
			if within(part, "VisualPass_PrototypeOnly") and (part.CanCollide or part.CanTouch or part.CanQuery) then
				fail(model, part, "VisualDecorationMustBeNonCollidingNonTouchingNonQueryable")
			end
			if (within(part, "HazardZones") or within(part, "ProtectedVolumes") or within(part, "ResourceSpawns"))
				and (part.CanCollide or part.CanTouch or part.CanQuery) then
				fail(model, part, "ServerDefinitionVolumeOrResourceMarkerMustBeNonCollidingNonTouchingNonQueryable")
			end
		end
	end
	print(("MAP PHYSICS FLAGS %s: %d BaseParts"):format(model.Name, modelParts))
end

print(("MAP PHYSICS SUMMARY: %d BaseParts, %d CanTouch-enabled, %d unanchored"):format(totalParts, touchEnabled, unanchored))
for groupName, count in pairs(collisionGroups) do
	print("COLLISION_GROUP", groupName, count)
end
for _, failure in ipairs(failures) do warn("MAP PHYSICS FAILURE", failure) end
assert(#failures == 0, "MapCollisionAndQueryAuditFailed:" .. tostring(#failures))
print("PASS: collision, touch and query flag audit completed.")
