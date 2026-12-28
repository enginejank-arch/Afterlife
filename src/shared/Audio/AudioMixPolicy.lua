--!strict
-- Ruin Season | Pure adaptive mix policy. No Roblox instances or playback.

export type BusName = "Master" | "Music" | "Ambience" | "WorldSFX" | "Character" | "Threat" | "Critical" | "UI"
export type DeviceProfile = "Headphones" | "Speakers" | "Mobile" | "Mono"
export type Intensity = "Calm" | "Tension" | "Chase" | "Critical"

export type MixState = {
	intensity: Intensity?,
	indoors: boolean?,
	objectiveActive: boolean?,
	safeRoom: boolean?,
	voiceActive: boolean?,
	userScale: {[string]: number}?,
}

type Gains = {[string]: number}

local BASE: Gains = {
	Master = 1.0, Music = 0.42, Ambience = 0.52, WorldSFX = 0.82,
	Character = 0.88, Threat = 0.72, Critical = 1.0, UI = 0.82,
}
local DEVICE: {[string]: Gains} = {
	Headphones = { Music = 0.92, Ambience = 1.0, WorldSFX = 1.0, Character = 1.0, Threat = 0.96, Critical = 1.0, UI = 0.96 },
	Speakers = { Music = 0.78, Ambience = 0.72, WorldSFX = 1.0, Character = 1.0, Threat = 0.86, Critical = 1.0, UI = 1.0 },
	Mobile = { Music = 0.68, Ambience = 0.56, WorldSFX = 1.0, Character = 1.0, Threat = 0.88, Critical = 1.0, UI = 1.0 },
	Mono = { Music = 0.58, Ambience = 0.46, WorldSFX = 1.0, Character = 1.0, Threat = 0.82, Critical = 1.0, UI = 1.0 },
}
local INTENSITY: {[string]: Gains} = {
	Calm = {},
	Tension = { Music = 0.84, Ambience = 0.86, Threat = 1.05 },
	Chase = { Music = 0.58, Ambience = 0.56, WorldSFX = 0.96, Character = 1.05, Threat = 1.12 },
	Critical = { Music = 0.38, Ambience = 0.40, WorldSFX = 0.92, Character = 1.04, Threat = 0.96 },
}
local POLICY = table.freeze({
	MinimumGain = 0,
	MaximumGain = 1,
	CriticalProtectedFromStateDucking = true,
	UIProtectedFromWorldDucking = true,
	CaptionsIndependentOfVolume = true,
})

local MixPolicy = {}

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end
local function clamp(value: number, low: number, high: number): number
	return math.max(low, math.min(high, value))
end
local function multiplyInto(target: Gains, source: Gains?)
	if source == nil then return end
	for bus, multiplier in pairs(source) do
		if target[bus] ~= nil then target[bus] *= multiplier end
	end
end

function MixPolicy.Resolve(profile: DeviceProfile?, state: MixState?): Gains
	local selectedProfile = if DEVICE[profile or "Speakers"] then (profile or "Speakers") else "Speakers"
	local current = state or {}
	local gains: Gains = table.clone(BASE)
	multiplyInto(gains, DEVICE[selectedProfile])
	multiplyInto(gains, INTENSITY[current.intensity or "Calm"])
	if current.indoors then gains.Ambience *= 0.78; gains.WorldSFX *= 0.94 end
	if current.objectiveActive then gains.Music *= 0.82; gains.Ambience *= 0.88 end
	if current.safeRoom then gains.Threat *= 0.35; gains.Music *= 0.92 end
	if current.voiceActive then gains.Music *= 0.68; gains.Ambience *= 0.72; gains.WorldSFX *= 0.88 end
	if typeof(current.userScale) == "table" then
		for bus, scale in pairs(current.userScale) do
			if gains[bus] ~= nil and finite(scale) then gains[bus] *= clamp(scale, 0, 1) end
		end
	end
	for bus, value in pairs(gains) do gains[bus] = clamp(value, 0, 1) end
	return gains
end

function MixPolicy.GetBase(): Gains
	return table.clone(BASE)
end
function MixPolicy.GetDeviceProfiles(): {string}
	return { "Headphones", "Speakers", "Mobile", "Mono" }
end
function MixPolicy.Validate(): {string}
	local issues = {}
	for bus, value in pairs(BASE) do
		if not finite(value) or value < 0 or value > 1 then table.insert(issues, "Base/" .. bus .. ": invalid gain") end
	end
	for profileName, profile in pairs(DEVICE) do
		for bus, multiplier in pairs(profile) do
			if BASE[bus] == nil then table.insert(issues, profileName .. ": unknown bus " .. bus) end
			if not finite(multiplier) or multiplier < 0 or multiplier > 1.5 then table.insert(issues, profileName .. "/" .. bus .. ": invalid multiplier") end
		end
	end
	for intensityName, modifiers in pairs(INTENSITY) do
		for bus, multiplier in pairs(modifiers) do
			if BASE[bus] == nil then table.insert(issues, intensityName .. ": unknown bus " .. bus) end
			if not finite(multiplier) or multiplier < 0 or multiplier > 1.5 then table.insert(issues, intensityName .. "/" .. bus .. ": invalid multiplier") end
		end
	end
	table.sort(issues)
	return issues
end
function MixPolicy.GetPolicy()
	return table.clone(POLICY)
end

return table.freeze(MixPolicy)
