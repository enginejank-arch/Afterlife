--!strict
-- Ruin Season | MatchPlace audio presentation client.
-- Sound playback is optional until approved recordings are supplied; captions remain active.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("RuinSeasonShared")
local audio = shared:WaitForChild("Audio")
local AudioCueCatalog = require(audio:WaitForChild("AudioCueCatalog"))
local AudioMixPolicy = require(audio:WaitForChild("AudioMixPolicy"))
local AudioVoiceBudget = require(audio:WaitForChild("AudioVoiceBudget"))
local remoteFolder = ReplicatedStorage:WaitForChild("RuinSeasonAudioRemotes")
local cueRemote = remoteFolder:WaitForChild("SemanticCue") :: RemoteEvent

local screen = Instance.new("ScreenGui")
screen.Name = "RuinSeasonAudioCaptions"
screen.ResetOnSpawn = false
screen.DisplayOrder = 80
screen.IgnoreGuiInset = false
screen.Parent = player:WaitForChild("PlayerGui")

local captionStack = Instance.new("Frame")
captionStack.Name = "CaptionStack"
captionStack.AnchorPoint = Vector2.new(0.5, 1)
captionStack.Position = UDim2.new(0.5, 0, 1, -72)
captionStack.Size = UDim2.new(0.9, 0, 0, 150)
captionStack.BackgroundTransparency = 1
captionStack.Parent = screen

local layout = Instance.new("UIListLayout")
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
layout.Padding = UDim.new(0, 5)
layout.Parent = captionStack

local liveCaptions: {[string]: TextLabel} = {}
local activeSounds: {[string]: {Player: AudioPlayer, Wire: Wire}} = {}
local voiceBudget = AudioVoiceBudget.new()

-- Use Roblox AudioPlayer -> Wire -> AudioDeviceOutput for 2D playback.
-- This output is created locally and explicitly assigned to the local player.
local deviceOutput = Instance.new("AudioDeviceOutput")
deviceOutput.Player = player
deviceOutput.Parent = SoundService
local seenEvents: {[string]: number} = {}
local MAX_CAPTIONS = 3
local CAPTION_SECONDS = 4.5
local EVENT_RETENTION_SECONDS = 15
local captionSequence = 0

local function validString(value: any, maximum: number): boolean
	return typeof(value) == "string" and #value > 0 and #value <= maximum
end
local function finite(value: any): boolean
	return typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end
local function currentMix()
	local profile = player:GetAttribute("AudioDeviceProfile")
	if profile ~= "Headphones" and profile ~= "Speakers" and profile ~= "Mobile" and profile ~= "Mono" then
		profile = "Speakers"
	end
	local intensity = player:GetAttribute("AudioIntensity")
	if intensity ~= "Tension" and intensity ~= "Chase" and intensity ~= "Critical" then intensity = "Calm" end
	local master = player:GetAttribute("AudioMasterVolume")
	if not finite(master) then master = 1 end
	return AudioMixPolicy.Resolve(profile, {
		intensity = intensity,
		userScale = { Master = math.clamp(master, 0, 1) },
	})
end

local function showCaption(eventId: string, text: string, priority: number)
	captionSequence += 1
	local label = Instance.new("TextLabel")
	label.Name = "Cue_" .. string.gsub(eventId, "[^%w_]", "_")
	label.Size = UDim2.new(1, 0, 0, 38)
	label.BackgroundColor3 = Color3.fromRGB(22, 25, 27)
	label.BackgroundTransparency = 0.12
	label.BorderSizePixel = 0
	label.TextColor3 = Color3.fromRGB(239, 235, 224)
	label.TextSize = 15
	label.TextWrapped = true
	label.Font = Enum.Font.GothamMedium
	label.Text = "AUDIO CUE  •  " .. text
	label.LayoutOrder = captionSequence
	if priority >= 5 then label.Text = "ALERT  •  " .. text end
	label.Parent = captionStack
	liveCaptions[eventId] = label

	local count = 0
	for _ in pairs(liveCaptions) do count += 1 end
	if count > MAX_CAPTIONS then
		local oldestId, oldestLabel = nil, nil
		for id, candidate in pairs(liveCaptions) do
			if oldestLabel == nil or candidate.LayoutOrder < oldestLabel.LayoutOrder then
				oldestId, oldestLabel = id, candidate
			end
		end
		if oldestId ~= nil and oldestLabel ~= nil and oldestId ~= eventId then
			liveCaptions[oldestId] = nil
			oldestLabel:Destroy()
		end
	end
	task.delay(CAPTION_SECONDS, function()
		if liveCaptions[eventId] == label then liveCaptions[eventId] = nil end
		if label.Parent ~= nil then label:Destroy() end
	end)
end

local function playCue(eventId: string, cueId: string, definition: {[string]: any}, mix: {[string]: number})
	local assetId = definition.AssetId
	if not validString(assetId, 64) or not string.match(assetId, "^rbxassetid://[1-9]%d*$") then return end
	local accepted, _, evictedEventId = voiceBudget:Commit({
		EventId = eventId,
		CueId = cueId,
		Bus = definition.Bus,
		Priority = definition.Priority or 1,
		DurationSeconds = definition.MaxDurationSeconds or 30,
	}, os.clock())
	if not accepted then return end
	if evictedEventId ~= nil then
		local evicted = activeSounds[evictedEventId]
		if evicted ~= nil then
			activeSounds[evictedEventId] = nil
			evicted.Player:Stop()
			evicted.Wire:Destroy()
			evicted.Player:Destroy()
		end
	end
	local busGain = mix[definition.Bus] or 0
	local audioPlayer = Instance.new("AudioPlayer")
	audioPlayer.Name = "RuinSeasonCue_" .. string.gsub(cueId, "[^%w_]", "_")
	audioPlayer.AutoLoad = true
	audioPlayer.AutoPlay = false
	audioPlayer.Asset = assetId
	audioPlayer.Volume = math.clamp((definition.BaseVolume or 1) * busGain * (mix.Master or 1), 0, 1)
	audioPlayer.Looping = false
	audioPlayer.Parent = SoundService
	local wire = Instance.new("Wire")
	wire.SourceInstance = audioPlayer
	wire.TargetInstance = deviceOutput
	wire.Parent = SoundService
	activeSounds[eventId] = { Player = audioPlayer, Wire = wire }
	local connection
	connection = audioPlayer.Ended:Connect(function()
		if connection then connection:Disconnect() end
		if activeSounds[eventId] ~= nil and activeSounds[eventId].Player == audioPlayer then
			activeSounds[eventId] = nil
		end
		voiceBudget:Release(eventId)
		wire:Destroy()
		audioPlayer:Destroy()
	end)
	audioPlayer:Play()
end

local function pruneSeen(now: number)
	for eventId, timestamp in pairs(seenEvents) do
		if now - timestamp > EVENT_RETENTION_SECONDS then seenEvents[eventId] = nil end
	end
end

cueRemote.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" or payload.Version ~= 1
		or not validString(payload.MatchId, 128)
		or not validString(payload.EventId, 128)
		or not validString(payload.CueId, 128)
		or not finite(payload.ServerTime) then return end
	local definition = AudioCueCatalog.Get(payload.CueId)
	if definition == nil then return end
	if payload.ThreatBand ~= nil then
		if definition.AllowsThreatBand ~= true or (payload.ThreatBand ~= "Distant" and payload.ThreatBand ~= "Nearby" and payload.ThreatBand ~= "Immediate") then
			return
		end
	end
	local now = os.clock()
	pruneSeen(now)
	if seenEvents[payload.EventId] ~= nil then return end
	seenEvents[payload.EventId] = now
	if definition.CaptionEnabled == true then
		local caption = definition.Caption
		if payload.ThreatBand ~= nil then
			caption ..= " Threat range: " .. string.lower(payload.ThreatBand) .. "."
		end
		showCaption(payload.EventId, caption, definition.Priority or 1)
	end
	playCue(payload.EventId, payload.CueId, definition, currentMix())
end)

script.Destroying:Connect(function()
	for eventId, voice in pairs(activeSounds) do
		voiceBudget:Release(eventId)
		voice.Player:Stop()
		voice.Wire:Destroy()
		voice.Player:Destroy()
	end
	table.clear(activeSounds)
	voiceBudget:Destroy()
	deviceOutput:Destroy()
	for _, label in pairs(liveCaptions) do if label.Parent ~= nil then label:Destroy() end end
	table.clear(liveCaptions)
end)
