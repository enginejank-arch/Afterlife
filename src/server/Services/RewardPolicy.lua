--!strict
-- RUINED SEASON | RewardPolicy
-- Creative V1 baseline. Values are deliberately versioned and remain subject
-- to live-economy telemetry; this policy never grants premium currency or power.

local Policy = {
	Version = "RS_EARNABLE_REWARD_V1",
	Status = "Provisional",
	Deterministic = true,
}

local function contains(values: any, userId: number): boolean
	for _, value in ipairs(values or {}) do if value == userId then return true end end
	return false
end

function Policy.CalculateMatchReward(userId: number, role: string, outcome: string, result: any)
	if typeof(userId) ~= "number" or userId <= 0
		or (role ~= "Threat" and role ~= "Survivor")
		or (outcome ~= "SurvivorVictory" and outcome ~= "ThreatVictory" and outcome ~= "Draw" and outcome ~= "InvalidMatch")
		or typeof(result) ~= "table" then
		return nil, "InvalidRewardInput"
	end
	if outcome == "InvalidMatch" then return { Currency = 0, Experience = 0 }, nil end
	local currency, experience = 20, 100
	local won = (role == "Survivor" and outcome == "SurvivorVictory")
		or (role == "Threat" and outcome == "ThreatVictory")
	if won then currency += 15; experience += 75 end
	if role == "Survivor" and contains(result.EscapedUserIds, userId) then
		currency += 5
		experience += 25
	end
	return {
		Currency = currency,
		Experience = experience,
		PolicyVersion = Policy.Version,
	}, nil
end

return table.freeze(Policy)
