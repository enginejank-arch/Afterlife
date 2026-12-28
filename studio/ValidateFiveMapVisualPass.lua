--!strict
-- RUINED SEASON | Agent 06 visual-pass safety validator
-- Run manually from Roblox Studio Command Bar after the five-map visual pass.
-- Read-only validation: this script does not edit, repair, delete, or promote instances.
-- It validates prototype isolation and reports counts; it does not certify art quality,
-- performance, traversal, map readiness, or production approval.

local RunService = game:GetService("RunService")
assert(RunService:IsStudio(), "VisualPassValidatorStudioOnly")

local ROOT_NAME = "AfterlifeGreyboxMaps"
local EXPECTED_MAP_IDS = {
    HollowForest = true,
    RookeryFairgrounds = true,
    AshglassFoundry = true,
    ForgottenValley = true,
    CinderlineRidge = true,
}

local root = workspace:FindFirstChild(ROOT_NAME)
assert(root ~= nil and root:IsA("Folder"), "FiveMapGreyboxRootMissing")

local function fail(message: string)
    error("[RuinedSeasonVisualPassValidator] " .. message, 2)
end

local function containsForbiddenName(name: string): boolean
    local upper = string.upper(name)
    local forbidden = {
        "SPAWN",
        "OBJECTIVE",
        "EXTRACTION",
        "RESOURCE",
        "SHELTER",
        "HAZARD",
        "THREAT",
        "CONTROLLER",
        "INTERACTION",
    }
    for _, token in ipairs(forbidden) do
        if string.find(upper, token, 1, true) then
            return true
        end
    end
    return false
end

local seenMaps: {[string]: boolean} = {}
local totalParts = 0
local totalLights = 0
local totalGui = 0
local totalTransparentParts = 0
local totalDescendants = 0

for _, mapModel in ipairs(root:GetChildren()) do
    if mapModel:IsA("Model") then
        local mapId = mapModel:GetAttribute("MapId")
        if typeof(mapId) ~= "string" or not EXPECTED_MAP_IDS[mapId] then
            fail("UnexpectedMapModel:" .. mapModel.Name)
        end
        if seenMaps[mapId] then
            fail("DuplicateMapId:" .. mapId)
        end
        seenMaps[mapId] = true

        local visualFolder = mapModel:FindFirstChild("VisualPass_PrototypeOnly")
        if visualFolder == nil or not visualFolder:IsA("Folder") then
            fail("VisualPassFolderMissing:" .. mapId)
        end
        if visualFolder:GetAttribute("PrototypeOnly") ~= true then
            fail("VisualPassPrototypeFlagMissing:" .. mapId)
        end
        if visualFolder:GetAttribute("RuntimeReady") ~= false then
            fail("VisualPassRuntimeReadyMustRemainFalse:" .. mapId)
        end
        if mapModel:GetAttribute("RuntimeReady") ~= false then
            fail("MapRuntimeReadyMustRemainFalse:" .. mapId)
        end
        if mapModel:GetAttribute("VisualPassStatus") ~= "PrototypeOnly" then
            fail("VisualPassStatusMismatch:" .. mapId)
        end

        local mapParts = 0
        for _, instance in ipairs(visualFolder:GetDescendants()) do
            totalDescendants += 1

            if instance:IsA("BasePart") and containsForbiddenName(instance.Name) then
                fail("GameplayLikeNameInsideVisualPass:" .. mapId .. "/" .. instance:GetFullName())
            end

            if instance:IsA("Script") or instance:IsA("LocalScript") or instance:IsA("ModuleScript") then
                fail("ExecutableCodeInsideVisualPass:" .. mapId .. "/" .. instance:GetFullName())
            elseif instance:IsA("ProximityPrompt") or instance:IsA("ClickDetector") then
                fail("InteractiveInstanceInsideVisualPass:" .. mapId .. "/" .. instance:GetFullName())
            elseif instance:IsA("Sound") then
                fail("AudioInstanceInsideVisualPass:" .. mapId .. "/" .. instance:GetFullName())
            elseif instance:IsA("BasePart") then
                mapParts += 1
                totalParts += 1
                if instance:GetAttribute("PrototypeOnly") ~= true then
                    fail("PartMissingPrototypeFlag:" .. mapId .. "/" .. instance:GetFullName())
                end
                if instance.CanCollide or instance.CanTouch or instance.CanQuery then
                    fail("DecorativePartHasGameplayPhysicsOrQuery:" .. mapId .. "/" .. instance:GetFullName())
                end
                if instance.Transparency > 0 then
                    totalTransparentParts += 1
                end
            elseif instance:IsA("PointLight") or instance:IsA("SpotLight") or instance:IsA("SurfaceLight") then
                totalLights += 1
                if instance.Shadows then
                    fail("PrototypeLightShadowsMustBeDisabled:" .. mapId .. "/" .. instance:GetFullName())
                end
            elseif instance:IsA("SurfaceGui") or instance:IsA("BillboardGui") then
                totalGui += 1
            end
        end

        if mapParts == 0 then
            fail("VisualPassContainsNoParts:" .. mapId)
        end

        print(string.format(
            "[RuinedSeasonVisualPassValidator] %s: %d decorative parts; prototype-only; no gameplay physics/query.",
            mapId,
            mapParts
        ))
    end
end

local mapCount = 0
for mapId in pairs(EXPECTED_MAP_IDS) do
    if not seenMaps[mapId] then
        fail("RequiredMapMissing:" .. mapId)
    end
    mapCount += 1
end

local modelCount = 0
for _, child in ipairs(root:GetChildren()) do
    if child:IsA("Model") then
        modelCount += 1
    end
end
if modelCount ~= mapCount or #root:GetChildren() ~= mapCount then
    fail("UnexpectedNonModelOrExtraRootChildCount")
end

print(string.format(
    "[RuinedSeasonVisualPassValidator] PASS: %d maps, %d parts, %d lights, %d GUIs, %d transparent parts, %d descendants.",
    mapCount,
    totalParts,
    totalLights,
    totalGui,
    totalTransparentParts,
    totalDescendants
))
print("[RuinedSeasonVisualPassValidator] This is prototype-isolation evidence only. It does not mark any map RuntimeReady.")
