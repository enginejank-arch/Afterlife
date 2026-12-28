--!strict
-- RUIN SEASON | Local-only client accessibility and presentation preferences.
-- These settings never change server-owned gameplay state.

local MatchClientSettings = {}
MatchClientSettings.__index = MatchClientSettings

local sharedInstance: any = nil

local TEXT_SCALES = { 0.9, 1, 1.15, 1.3, 1.5 }
local DEFAULTS = table.freeze({
	TextScale = 1,
	HighContrast = false,
	Captions = true,
	ReducedMotion = false,
	LowEffects = false,
	MusicVolume = 0.7,
	SFXVolume = 0.8,
})

local function validBoolean(value: any): boolean
	return typeof(value) == "boolean"
end

local function validVolume(value: any): boolean
	return typeof(value) == "number" and value == value and value >= 0 and value <= 1
end

function MatchClientSettings.new()
	local self = setmetatable({}, MatchClientSettings)
	self._values = table.clone(DEFAULTS)
	self._changed = Instance.new("BindableEvent")
	self._destroyed = false
	return self
end

function MatchClientSettings.GetShared()
	if sharedInstance == nil or sharedInstance._destroyed then
		sharedInstance = MatchClientSettings.new()
	end
	return sharedInstance
end

function MatchClientSettings:Get(key: string): any
	if self._destroyed then return nil end
	return self._values[key]
end

function MatchClientSettings:GetSnapshot()
	return table.freeze(table.clone(self._values))
end

function MatchClientSettings:Set(key: string, value: any): (boolean, string?)
	if self._destroyed then return false, "ServiceUnavailable" end
	if key == "TextScale" then
		local valid = false
		for _, allowed in ipairs(TEXT_SCALES) do
			if value == allowed then valid = true break end
		end
		if not valid then return false, "InvalidTextScale" end
	elseif key == "HighContrast" or key == "Captions" or key == "ReducedMotion" or key == "LowEffects" then
		if not validBoolean(value) then return false, "BooleanSettingRequired" end
	elseif key == "MusicVolume" or key == "SFXVolume" then
		if not validVolume(value) then return false, "VolumeOutOfRange" end
	else
		return false, "UnknownSetting"
	end

	if self._values[key] == value then return true, nil end
	self._values[key] = value
	self._changed:Fire(key, value, self:GetSnapshot())
	return true, nil
end

function MatchClientSettings:CycleTextScale(): number?
	if self._destroyed then return nil end
	local current = self._values.TextScale
	local nextIndex = 1
	for index, value in ipairs(TEXT_SCALES) do
		if value == current then nextIndex = (index % #TEXT_SCALES) + 1 break end
	end
	self:Set("TextScale", TEXT_SCALES[nextIndex])
	return TEXT_SCALES[nextIndex]
end

function MatchClientSettings:CycleVolume(key: string): number?
	if self._destroyed or (key ~= "MusicVolume" and key ~= "SFXVolume") then return nil end
	local current = self._values[key]
	local rounded = math.floor(current * 10 + 0.5) / 10
	local nextValue = if rounded >= 1 then 0 else math.min(1, rounded + 0.1)
	self:Set(key, nextValue)
	return nextValue
end

function MatchClientSettings:GetChangedSignal(): RBXScriptSignal
	return self._changed.Event
end

function MatchClientSettings:Destroy()
	if self._destroyed then return end
	if sharedInstance == self then sharedInstance = nil end
	self._destroyed = true
	self._changed:Destroy()
	table.clear(self._values)
end

return MatchClientSettings
