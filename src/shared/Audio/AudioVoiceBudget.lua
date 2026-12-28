--!strict
-- Ruin Season | Pure client-side voice admission budget.
-- This policy never decides gameplay audibility or recipient privacy. It only
-- bounds already-authorized playback requests and allows higher-priority cues
-- to preempt lower-priority presentation voices.

export type Bus = "Critical" | "Threat" | "UI" | "Character" | "WorldSFX" | "Ambience" | "Music"
export type Request = {
	EventId: string,
	CueId: string,
	Bus: Bus,
	Priority: number,
	DurationSeconds: number,
}
type Voice = Request & { StartedAt: number }

local DEFAULT_TOTAL = 12
local DEFAULT_PER_BUS = table.freeze({
	Critical = 4,
	Threat = 3,
	UI = 3,
	Character = 4,
	WorldSFX = 5,
	Ambience = 4,
	Music = 2,
})
local VALID_BUS = table.freeze({
	Critical = true, Threat = true, UI = true, Character = true,
	WorldSFX = true, Ambience = true, Music = true,
})

local VoiceBudget = {}
VoiceBudget.__index = VoiceBudget

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end
local function validText(value: any, maximum: number): boolean
	return typeof(value) == "string" and #value > 0 and #value <= maximum
end
local function copyVoice(voice: Voice): Voice
	return {
		EventId = voice.EventId,
		CueId = voice.CueId,
		Bus = voice.Bus,
		Priority = voice.Priority,
		DurationSeconds = voice.DurationSeconds,
		StartedAt = voice.StartedAt,
	}
end

function VoiceBudget.new(config: any?)
	local total = DEFAULT_TOTAL
	local perBus = table.clone(DEFAULT_PER_BUS)
	if typeof(config) == "table" then
		if finite(config.MaxTotal) then total = math.clamp(math.floor(config.MaxTotal), 1, 64) end
		if typeof(config.MaxPerBus) == "table" then
			for bus, maximum in pairs(config.MaxPerBus) do
				if VALID_BUS[bus] and finite(maximum) then perBus[bus] = math.clamp(math.floor(maximum), 1, 32) end
			end
		end
	end
	return setmetatable({
		_maxTotal = total,
		_maxPerBus = perBus,
		_active = {},
		_destroyed = false,
	}, VoiceBudget)
end

function VoiceBudget:_prune(now: number)
	for eventId, voice in pairs(self._active) do
		if now - voice.StartedAt >= voice.DurationSeconds then self._active[eventId] = nil end
	end
end

function VoiceBudget:_count(bus: string?): number
	local count = 0
	for _, voice in pairs(self._active) do
		if bus == nil or voice.Bus == bus then count += 1 end
	end
	return count
end

function VoiceBudget:_lowest(bus: string?): Voice?
	local candidate = nil
	for _, voice in pairs(self._active) do
		if (bus == nil or voice.Bus == bus)
			and (candidate == nil or voice.Priority < candidate.Priority
				or (voice.Priority == candidate.Priority and voice.StartedAt < candidate.StartedAt)) then
			candidate = voice
		end
	end
	return candidate
end

function VoiceBudget:Evaluate(request: any, now: number): (boolean, string?, string?)
	if self._destroyed then return false, "Destroyed", nil end
	if typeof(request) ~= "table" or not validText(request.EventId, 128) or not validText(request.CueId, 128) then
		return false, "InvalidRequest", nil
	end
	if not VALID_BUS[request.Bus] then return false, "InvalidBus", nil end
	if not finite(request.Priority) or not finite(request.DurationSeconds)
		or request.DurationSeconds <= 0 or request.DurationSeconds > 30 or not finite(now) then
		return false, "InvalidTimingOrPriority", nil
	end
	self:_prune(now)
	if self._active[request.EventId] ~= nil then return false, "DuplicateEvent", nil end

	local busFull = self:_count(request.Bus) >= self._maxPerBus[request.Bus]
	local totalFull = self:_count(nil) >= self._maxTotal
	if not busFull and not totalFull then return true, "Accepted", nil end

	local candidate = if busFull then self:_lowest(request.Bus) else self:_lowest(nil)
	if candidate == nil or request.Priority <= candidate.Priority then
		local capacityReason = if busFull then "BusCapacity" else "TotalCapacity"
		return false, capacityReason, nil
	end
	return true, "PreemptLowerPriority", candidate.EventId
end

function VoiceBudget:Commit(request: Request, now: number): (boolean, string?, string?)
	local accepted, reason, evictEventId = self:Evaluate(request, now)
	if not accepted then return false, reason, nil end
	if evictEventId ~= nil then self._active[evictEventId] = nil end
	self._active[request.EventId] = {
		EventId = request.EventId,
		CueId = request.CueId,
		Bus = request.Bus,
		Priority = request.Priority,
		DurationSeconds = request.DurationSeconds,
		StartedAt = now,
	}
	return true, reason, evictEventId
end

function VoiceBudget:Release(eventId: string): boolean
	if self._active[eventId] == nil then return false end
	self._active[eventId] = nil
	return true
end

function VoiceBudget:GetSnapshot(now: number): {[string]: any}
	if finite(now) then self:_prune(now) end
	local voices = {}
	for eventId, voice in pairs(self._active) do voices[eventId] = copyVoice(voice) end
	return {
		ActiveCount = self:_count(nil),
		MaxTotal = self._maxTotal,
		ActiveByBus = {
			Critical = self:_count("Critical"), Threat = self:_count("Threat"), UI = self:_count("UI"),
			Character = self:_count("Character"), WorldSFX = self:_count("WorldSFX"),
			Ambience = self:_count("Ambience"), Music = self:_count("Music"),
		},
		Voices = voices,
		Destroyed = self._destroyed,
	}
end

function VoiceBudget:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	table.clear(self._active)
	return true
end

return VoiceBudget
