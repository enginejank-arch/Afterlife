--!strict
-- MapManifestCompiler authoring/production and graph validation tests.
local ServerScriptService = game:GetService("ServerScriptService")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local Compiler = require(Services:WaitForChild("MapManifestCompiler"))
local MapCatalog = require(Services:WaitForChild("MapCatalog"))
local MapManifestCatalog = require(Services:WaitForChild("MapManifestCatalog"))

local function deepClone(value: any): any
	if typeof(value) ~= "table" then return value end
	local output = {}
	for key, child in pairs(value) do output[key] = deepClone(child) end
	return output
end

local ids = MapCatalog.GetIds()
assert(#ids == 5, "Exactly five maps must compile")
for _, mapId in ipairs(ids) do
	local compiled, reason = Compiler.Compile(mapId, { Purpose = "Authoring" })
	assert(compiled ~= nil and reason == nil, "Authoring compile failed for " .. mapId .. ": " .. tostring(reason))
	assert(compiled.PrototypeOnly == true and compiled.RuntimeReady == false, "Authoring compile must remain prototype-only")
	assert(#compiled.Regions > 0 and #compiled.Objectives > 0, "Compiled map graph is empty")
	assert(table.isfrozen(compiled) and table.isfrozen(compiled.Objectives), "Compiled output must be deeply frozen")
	local production, productionReason = Compiler.Compile(mapId, { Purpose = "Production" })
	assert(production == nil and productionReason == "ManifestNotProductionReady", "Design-only map must fail production compile")
end

local base = MapManifestCatalog.Get("HollowForest")
local definition = MapCatalog.Get("HollowForest")

local identityMismatch = deepClone(base)
identityMismatch.Pillar = "Disaster"
local identityResult, identityReason = Compiler.CompileManifest(identityMismatch, definition, { Purpose = "Authoring" })
assert(identityResult == nil and identityReason == "MapIdentityMismatch", "Manifest/runtime identity mismatch must fail")

local invalidStatus = deepClone(base)
invalidStatus.ManifestStatus = "Draft"
local statusResult, statusReason = Compiler.CompileManifest(invalidStatus, definition, { Purpose = "Authoring" })
assert(statusResult == nil and statusReason == "InvalidManifestStatusOrVersion", "Unknown manifest status must fail")

local sparseObjectives = deepClone(base)
sparseObjectives.RequiredObjectives = {
	[1] = sparseObjectives.RequiredObjectives[1],
	[3] = sparseObjectives.RequiredObjectives[3],
}
local sparseResult, sparseReason = Compiler.CompileManifest(sparseObjectives, definition, { Purpose = "Authoring" })
assert(sparseResult == nil and sparseReason == "ObjectiveCollectionsMissing", "Sparse objective collections must fail")

local invalidRegion = deepClone(base)
invalidRegion.HazardZones[1].RegionId = "UNKNOWN_REGION"
local regionResult, regionReason = Compiler.CompileManifest(invalidRegion, definition, { Purpose = "Authoring" })
assert(regionResult == nil and string.find(regionReason, "InvalidOrDuplicateRecord:HazardId", 1, true) ~= nil, "Unknown hazard region must fail")

local cyclic = deepClone(base)
local firstId = cyclic.RequiredObjectives[1].ObjectiveId
local secondId = cyclic.RequiredObjectives[2].ObjectiveId
cyclic.RequiredObjectives[1].Dependencies = { secondId }
cyclic.RequiredObjectives[2].Dependencies = { firstId }
local cycleResult, cycleReason = Compiler.CompileManifest(cyclic, definition, { Purpose = "Authoring" })
assert(cycleResult == nil and cycleReason == "ObjectiveGraphCycle", "Objective cycles must fail")

local requiredDependsOnOptional = deepClone(base)
requiredDependsOnOptional.RequiredObjectives[1].Dependencies = { requiredDependsOnOptional.OptionalObjectives[1].ObjectiveId }
local optionalResult, optionalReason = Compiler.CompileManifest(requiredDependsOnOptional, definition, { Purpose = "Authoring" })
assert(optionalResult == nil and string.find(optionalReason, "RequiredObjectiveDependsOnOptional", 1, true) ~= nil, "Optional objectives must not gate required progress")

local nonSoloObjective = deepClone(base)
nonSoloObjective.RequiredObjectives[1].RequiredPlayers = 2
local soloResult, soloReason = Compiler.CompileManifest(nonSoloObjective, definition, { Purpose = "Authoring" })
assert(soloResult == nil and string.find(soloReason, "InvalidObjectiveTuning", 1, true) ~= nil, "Every required objective must be solo-completable")

print("MapManifestCompiler self-test: passed")
