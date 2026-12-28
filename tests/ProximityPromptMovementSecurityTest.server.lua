--!strict
-- Security regression tests for live ProximityPrompt boundaries.
-- The fake Player predicate keeps the test deterministic while retaining real
-- Model, Humanoid, BasePart and Prompt objects in the server world.

local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local Services = ServerScriptService:WaitForChild("RuinedSeasonServices")
local ObjectiveInteractionAdapter = require(Services:WaitForChild("ObjectiveInteractionAdapter"))
local EscapeCoordinator = require(Services:WaitForChild("EscapeCoordinator"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
	end
end

local character = Instance.new("Model")
character.Name = "SecurityPromptTestCharacter"
local root = Instance.new("Part")
root.Name = "HumanoidRootPart"
root.Anchored = true
root.Position = Vector3.new(0, 5, 0)
root.Parent = character
local humanoid = Instance.new("Humanoid")
humanoid.Health = 100
humanoid.Parent = character
character.Parent = workspace

local player: any = {
	UserId = 990011,
	Parent = Players,
	Character = character,
	SetAttribute = function() end,
}

local movement = {
	Trusted = false,
	IsTrusted = function(self)
		return self.Trusted, if self.Trusted then nil else "MovementUntrusted"
	end,
}

-- Objective ProximityPrompt boundary.
local objectiveMap = Instance.new("Model")
objectiveMap.Name = "ObjectivePromptSecurityTestMap"
objectiveMap.Parent = workspace
local objectiveMarker = Instance.new("Part")
objectiveMarker.Name = "ObjectiveMarker"
objectiveMarker.Anchored = true
objectiveMarker.CanQuery = true
objectiveMarker.Position = root.Position
objectiveMarker.Parent = objectiveMap
local objectivePrompt = Instance.new("ProximityPrompt")
objectivePrompt.Enabled = true
objectivePrompt.Parent = objectiveMarker

local objectiveCalls = 0
local objectiveService = {
	GetObjectiveSnapshot = function()
		return { IsFinalEscape = false, ObjectiveType = "Generator", State = "InProgress" }, nil
	end,
	UpdateProgress = function()
		objectiveCalls += 1
		return true, { State = "Completed", CurrentProgress = 1, RequiredProgress = 1 }, nil
	end,
}
local roleService = {
	GetPlayerRole = function() return "Survivor" end,
	GetPlayerMatchId = function() return "PROMPT-MATCH" end,
	IsSurvivor = function() return true end,
}
local liveSnapshot = {
	MatchId = "PROMPT-MATCH",
	MapId = "ForgottenValley",
	MapVersion = "FV-SECURITY-1",
	Phase = "Active",
	RosterUserIds = { player.UserId },
}
local matchService = { GetMatchSnapshot = function() return liveSnapshot end }
local http = { GenerateGUID = function() return "server-generated-operation-id" end }

local objectiveAdapter = ObjectiveInteractionAdapter.new({
	Players = Players,
	Workspace = workspace,
	ObjectiveService = objectiveService,
	RoleService = roleService,
	MatchService = matchService,
	HttpService = http,
	MovementValidator = movement,
	IsPlayer = function(value) return value == player end,
})
objectiveAdapter._matchesById["PROMPT-MATCH"] = {
	MapId = "ForgottenValley",
	MapVersion = "FV-SECURITY-1",
	Model = objectiveMap,
	Markers = {
		GeneratorMarker = {
			MarkerId = "GeneratorMarker",
			ObjectiveId = "GeneratorA",
			ProgressAmount = 1,
			MaxDistance = 12,
			CooldownSeconds = 0,
			AllowedRoles = { Survivor = true },
			AllowedPhases = { Active = true },
			Part = objectiveMarker,
			Prompt = objectivePrompt,
		},
	},
	Cooldowns = {},
}
local objectiveStatus, _, objectiveReason = objectiveAdapter:_onTriggered(
	"PROMPT-MATCH", "GeneratorMarker", player
)
expect(objectiveStatus, false, "untrusted objective prompt status")
expect(objectiveReason, "MovementUntrusted", "untrusted objective prompt reason")
expect(objectiveCalls, 0, "untrusted objective prompt must not mutate progress")

movement.Trusted = true
objectiveStatus = objectiveAdapter:_onTriggered("PROMPT-MATCH", "GeneratorMarker", player)
expect(objectiveStatus, true, "trusted objective prompt status")
expect(objectiveCalls, 1, "trusted objective prompt commits exactly once")

-- Extraction ProximityPrompt boundary.
local extractionFolder = Instance.new("Folder")
extractionFolder.Name = "ExtractionPoints"
extractionFolder.Parent = workspace
local extractionMarker = Instance.new("Part")
extractionMarker.Name = "ExtractionMarker"
extractionMarker.Anchored = true
extractionMarker.CanQuery = true
extractionMarker.Position = root.Position + Vector3.new(0, 0, -2)
extractionMarker:SetAttribute("ExtractionMarkerId", "ExitA")
extractionMarker:SetAttribute("InteractionCooldownSeconds", 0)
extractionMarker.Parent = extractionFolder
local extractionPrompt = Instance.new("ProximityPrompt")
extractionPrompt.Enabled = true
extractionPrompt.MaxActivationDistance = 12
extractionPrompt.Parent = extractionMarker

local escapeCommits = 0
local participants = {
	GetParticipantSnapshot = function()
		return "Found", { Role = "Survivor", ParticipationState = "Active" }, nil
	end,
	MarkEscaped = function()
		escapeCommits += 1
		return "Succeeded", { ParticipationState = "Escaped" }, nil
	end,
}
local escapeObjectives = {
	GetOutcomeSnapshot = function()
		return { ExtractionReady = true }, nil
	end,
}
local escapeCoordinator = EscapeCoordinator.new({
	Players = Players,
	ObjectiveService = escapeObjectives,
	SurvivorStateService = participants,
	RoleService = roleService,
	MatchService = matchService,
	HttpService = http,
	MovementValidator = movement,
	IsPlayer = function(value) return value == player end,
})
local escapeReady, _, escapeInitReason = escapeCoordinator:Initialize(
	{ MatchId = "PROMPT-MATCH", MapVersion = "FV-SECURITY-1" },
	{ ExtractionPoints = extractionFolder, MapVersion = "FV-SECURITY-1" }
)
expect(escapeReady, true, "extraction initialization")
expect(escapeInitReason, nil, "extraction initialization reason")

movement.Trusted = false
local escapeStatus, _, escapeReason = escapeCoordinator:AttemptEscape(
	player, "PROMPT-MATCH", "ExitA"
)
expect(escapeStatus, "Rejected", "untrusted extraction prompt status")
expect(escapeReason, "MovementUntrusted", "untrusted extraction prompt reason")
expect(escapeCommits, 0, "untrusted extraction must not commit escaped state")

movement.Trusted = true
escapeStatus = escapeCoordinator:AttemptEscape(player, "PROMPT-MATCH", "ExitA")
expect(escapeStatus, "Succeeded", "trusted extraction prompt status")
expect(escapeCommits, 1, "trusted extraction commits exactly once")

-- Extraction requests are server-rate-limited even when validation rejects them.
local rateContext = { RateLimit = {} }
for index = 1, 6 do
	expect(escapeCoordinator:_consumeRateLimit(rateContext, 12345, 100), true,
		"extraction request within token bucket capacity " .. tostring(index))
end
expect(escapeCoordinator:_consumeRateLimit(rateContext, 12345, 100), false,
	"seventh extraction request is rate-limited")
local liveEscapeContext = escapeCoordinator._matchContexts["PROMPT-MATCH"]
liveEscapeContext.RateLimit[777] = { Tokens = 1, UpdatedAt = 100 }
local destroyedMatch, destroyMatchReason = escapeCoordinator:DestroyMatch("PROMPT-MATCH")
expect(destroyedMatch, true, "extraction DestroyMatch")
expect(destroyMatchReason, nil, "extraction DestroyMatch reason")
expect(next(liveEscapeContext.RateLimit), nil, "match teardown clears extraction rate-limit state")

escapeCoordinator:Destroy()
objectiveAdapter:Destroy()
extractionFolder:Destroy()
objectiveMap:Destroy()
character:Destroy()
print("ProximityPrompt movement security regression tests: passed")
