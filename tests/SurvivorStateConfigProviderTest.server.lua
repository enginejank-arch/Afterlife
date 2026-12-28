--!strict
local Services = game:GetService("ServerScriptService"):WaitForChild("RuinedSeasonServices")
local Provider = require(Services:WaitForChild("SurvivorStateConfigProvider"))

local function expect(actual: any, expected: any, label: string)
	if actual ~= expected then error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual)) end
end

local context = { MatchId = "STATE-CONFIG-TEST", MapId = "HollowForest", MapVersion = "HF_TEST_1" }
local provider = Provider.new({
	ApprovalStatus = "Unapproved",
	PolicyVersion = "RS_STATE_TEST_1",
	DownedEnabled = false,
	ReconnectEnabled = false,
	OperationIdFactory = function() return "state-op" end,
})
expect(provider:GetConfig(context), "Unavailable", "unapproved state config")

local candidate = Provider.new({
	ApprovalStatus = "Approved",
	PolicyVersion = "CANDIDATE_STATE_POLICY",
	DownedEnabled = false,
	ReconnectEnabled = false,
	OperationIdFactory = function() return "state-op" end,
})
expect(candidate:GetConfig(context), "Unavailable", "candidate state config")

local approved = Provider.new({
	ApprovalStatus = "Approved",
	PolicyVersion = "RS_STATE_POLICY_TEST_1",
	DownedEnabled = false,
	ReconnectEnabled = false,
	OperationIdFactory = function() return "state-op" end,
})
local status, config = approved:GetConfig(context)
expect(status, "Found", "approved state config")
expect(config.DownedEnabled, false, "downed disabled policy")

local invalidReconnect = Provider.new({
	ApprovalStatus = "Approved",
	PolicyVersion = "RS_STATE_POLICY_TEST_2",
	DownedEnabled = false,
	ReconnectEnabled = true,
	OperationIdFactory = function() return "state-op" end,
})
expect(invalidReconnect:GetConfig(context), "Unavailable", "reconnect validator requirement")

provider:Destroy()
candidate:Destroy()
approved:Destroy()
invalidReconnect:Destroy()
print("SurvivorStateConfigProviderTest: fail-closed approval checks passed")
