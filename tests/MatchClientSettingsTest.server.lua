--!strict
-- RUIN SEASON | MatchClientSettings contract tests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MatchClientSettings = require(ReplicatedStorage:WaitForChild("MatchClientSettings"))

local function expect(condition: boolean, message: string)
	if not condition then error("MatchClientSettingsTest:" .. message) end
end

local settings = MatchClientSettings.new()
expect(settings:Get("Captions") == true, "captions enabled by default")
expect(settings:Get("TextScale") == 1, "default text scale")

local changes = {}
local connection = settings:GetChangedSignal():Connect(function(key, value)
	table.insert(changes, { Key = key, Value = value })
end)

local ok, reason = settings:Set("HighContrast", true)
expect(ok and reason == nil and settings:Get("HighContrast") == true, "enable high contrast")
ok, reason = settings:Set("ReducedMotion", true)
expect(ok and settings:Get("ReducedMotion") == true, "enable reduced motion")
ok, reason = settings:Set("Captions", false)
expect(ok and settings:Get("Captions") == false, "toggle captions")
ok, reason = settings:Set("TextScale", 1.3)
expect(ok and settings:Get("TextScale") == 1.3, "set supported text scale")
expect(settings:CycleTextScale() == 1.5, "cycle text scale")
expect(settings:CycleVolume("MusicVolume") == 0.8, "cycle music volume")
expect(settings:CycleVolume("SFXVolume") == 0.9, "cycle effects volume")
ok, reason = settings:Set("MusicVolume", 1.2)
expect(not ok and reason == "VolumeOutOfRange", "reject invalid volume")
ok, reason = settings:Set("TextScale", 1.01)
expect(not ok and reason == "InvalidTextScale", "reject unsupported text scale")
ok, reason = settings:Set("Role", "Threat")
expect(not ok and reason == "UnknownSetting", "reject unknown setting")
expect(#changes == 7, "emit changes only for accepted changes")

connection:Disconnect()
settings:Destroy()
ok, reason = settings:Set("Captions", true)
expect(not ok and reason == "ServiceUnavailable", "reject mutation after destroy")
local sharedA = MatchClientSettings.GetShared()
local sharedB = MatchClientSettings.GetShared()
expect(sharedA == sharedB, "share one session settings instance across client surfaces")
expect(sharedA:Set("HighContrast", true), "set shared preference")
expect(sharedB:Get("HighContrast") == true, "observe shared preference from second client surface")
sharedA:Destroy()

print("MatchClientSettingsTest: passed")
