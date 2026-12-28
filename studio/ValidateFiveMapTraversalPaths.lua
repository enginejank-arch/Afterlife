--!strict
-- AFTERLIFE | Five-map navigation mesh baseline
-- Run from Roblox Studio Command Bar after generating and validating the greyboxes.
-- Uses Roblox PathfindingService default agent parameters. This is a navigation
-- connectivity probe, not final avatar/Threat collision certification or readiness evidence.

local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")
assert(RunService:IsStudio(), "TraversalValidatorStudioOnly")

local root = workspace:FindFirstChild("AfterlifeGreyboxMaps")
assert(root and root:IsA("Folder"), "AfterlifeGreyboxMapsMissing")

local MAP_IDS = {
	"HollowForest",
	"ForgottenValley",
	"RookeryFairgrounds",
	"AshglassFoundry",
	"CinderlineRidge",
}

local function collectBaseParts(folder: Instance, label: string): {BasePart}
	assert(folder:IsA("Folder"), label .. "MustBeFolder")
	local parts = {}
	for _, child in ipairs(folder:GetChildren()) do
		assert(child:IsA("BasePart"), label .. "ContainsNonPart:" .. child.Name)
		table.insert(parts, child)
	end
	assert(#parts > 0, label .. "Empty")
	return parts
end

local function checkPath(mapId: string, startPart: BasePart, goalPart: BasePart, routeLabel: string)
	local path = PathfindingService:CreatePath()
	local ok, reason = pcall(function()
		path:ComputeAsync(startPart.Position, goalPart.Position)
	end)
	if not ok then
		path:Destroy()
		return false, "ComputeException:" .. tostring(reason)
	end
	if path.Status ~= Enum.PathStatus.Success then
		local status = tostring(path.Status)
		path:Destroy()
		return false, "NoPath:" .. status
	end
	local waypoints = path:GetWaypoints()
	path:Destroy()
	if #waypoints < 2 then return false, "InsufficientWaypoints" end
	return true, tostring(#waypoints)
end

task.wait(2)
local total = 0
local failures = {}

for _, mapId in ipairs(MAP_IDS) do
	local model = root:FindFirstChild(mapId)
	assert(model and model:IsA("Model"), "GreyboxMapMissing:" .. mapId)
	local survivors = collectBaseParts(model:FindFirstChild("SurvivorSpawns"), mapId .. ".SurvivorSpawns")
	local objectives = collectBaseParts(model:FindFirstChild("ObjectivePoints"), mapId .. ".ObjectivePoints")
	local extractions = collectBaseParts(model:FindFirstChild("ExtractionPoints"), mapId .. ".ExtractionPoints")
	assert(#survivors == 11, "SurvivorSpawnCountMismatch:" .. mapId)
	assert(#objectives == 6, "ObjectivePointCountMismatch:" .. mapId)
	assert(#extractions == 1, "ExtractionPointCountMismatch:" .. mapId)

	local mapFailures = 0
	for _, spawn in ipairs(survivors) do
		for _, objective in ipairs(objectives) do
			total += 1
			local ok, detail = checkPath(mapId, spawn, objective, "SurvivorToObjective")
			if not ok then
				mapFailures += 1
				table.insert(failures, mapId .. ":" .. spawn.Name .. "->" .. objective.Name .. ":" .. detail)
			end
		end
		for _, extraction in ipairs(extractions) do
			total += 1
			local ok, detail = checkPath(mapId, spawn, extraction, "SurvivorToExtraction")
			if not ok then
				mapFailures += 1
				table.insert(failures, mapId .. ":" .. spawn.Name .. "->" .. extraction.Name .. ":" .. detail)
			end
		end
	end

	local threatSpawn = model:FindFirstChild("ThreatSpawn")
	if threatSpawn and threatSpawn:IsA("BasePart") then
		for _, objective in ipairs(objectives) do
			total += 1
			local ok, detail = checkPath(mapId, threatSpawn, objective, "ThreatToObjective")
			if not ok then
				mapFailures += 1
				table.insert(failures, mapId .. ":ThreatSpawn->" .. objective.Name .. ":" .. detail)
			end
		end
	end

	print(("NAVMESH BASELINE %s: %d failures"):format(mapId, mapFailures))
end

print(("NAVMESH BASELINE SUMMARY: %d routes, %d failures"):format(total, #failures))
for _, failure in ipairs(failures) do warn("NAVMESH FAILURE", failure) end
assert(#failures == 0, "FiveMapNavigationConnectivityFailed:" .. tostring(#failures))
print("PASS: all tested spawn-to-objective and spawn-to-extraction routes are connected under default PathfindingService agent settings.")
print("This does not certify final avatar dimensions, Threat locomotion, collision fidelity, route quality, accessibility or production readiness.")
