--!strict
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Provider = require(Services:WaitForChild("CombatConfigProvider"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual)) end
end

local context = { MatchId = "COMBAT-CONFIG-TEST", MapId = "HollowForest", MapVersion = "HF_TEST_1" }
local stateConfig = { DownedEnabled = false }
local effectCatalog = { Get = function() return {} end }
local authorization = { ValidateEffect = function() return true end }
local base = {
	MapId = context.MapId,
	MapVersion = context.MapVersion,
	ApprovalStatus = "Approved",
	PolicyVersion = "RS_COMBAT_POLICY_TEST_1",
	MaxHealth = 100,
	InitialHealth = 100,
	MaxDamagePerEffect = 50,
	DownedEnabled = false,
	ReviveEnabled = false,
	EffectCatalog = effectCatalog,
	Authorization = authorization,
	OperationIdFactory = function() return "combat-op" end,
}

local unapprovedConfig = table.clone(base)
unapprovedConfig.ApprovalStatus = "Unapproved"
local unapproved = Provider.new({ unapprovedConfig })
expect(unapproved:GetConfig(context, {}, {}, stateConfig), "Unavailable", "unapproved combat config")

local candidateConfig = table.clone(base)
candidateConfig.PolicyVersion = "CANDIDATE_COMBAT_POLICY"
local candidate = Provider.new({ candidateConfig })
expect(candidate:GetConfig(context, {}, {}, stateConfig), "Unavailable", "candidate combat config")

local approved = Provider.new({ base })
local status, config = approved:GetConfig(context, {}, {}, stateConfig)
expect(status, "Found", "approved combat config")
expect(config.MaxHealth, 100, "approved health profile")

local inconsistentConfig = table.clone(base)
inconsistentConfig.DownedEnabled = true
inconsistentConfig.ReviveEnabled = false
local inconsistent = Provider.new({ inconsistentConfig })
expect(inconsistent:GetConfig(context, {}, {}, stateConfig), "Unavailable", "downed/revive consistency")

local reviveConfig = table.clone(base)
reviveConfig.DownedEnabled = true
reviveConfig.ReviveEnabled = true
reviveConfig.ReviveDurationSeconds = 10
reviveConfig.ReviveHealth = 150
reviveConfig.ReviveValidator = function() return true end
local invalidRevive = Provider.new({ reviveConfig })
expect(invalidRevive:GetConfig(context, {}, {}, { DownedEnabled = true }), "Unavailable", "revive health bound")

unapproved:Destroy()
candidate:Destroy()
approved:Destroy()
inconsistent:Destroy()
invalidRevive:Destroy()
print("CombatConfigProviderTest: fail-closed numeric and revive policy checks passed")
