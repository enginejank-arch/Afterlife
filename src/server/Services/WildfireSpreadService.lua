--!strict
-- RUINED SEASON | WildfireSpreadService
-- Deterministic, server-authoritative fire propagation over authored region links.
-- Spread timing, fuel presence and firebreaks are authored on map regions.

local WildfireSpreadService = {}
WildfireSpreadService.__index = WildfireSpreadService

local function parseIds(value: any): {string}
	if typeof(value) ~= "string" or value == "" then return {} end
	local result, seen = {}, {}
	for token in string.gmatch(value, "[^,]+") do
		local id = string.gsub(token, "^%s*(.-)%s*$", "%1")
		if id ~= "" and not seen[id] then
			seen[id] = true
			table.insert(result, id)
		end
	end
	return result
end

function WildfireSpreadService.new(dependencies: any)
	assert(typeof(dependencies) == "table", "DependenciesRequired")
	assert(dependencies.MapHazardService ~= nil, "MapHazardServiceRequired")
	assert(dependencies.HttpService ~= nil, "HttpServiceRequired")
	local self = setmetatable({}, WildfireSpreadService)
	self._hazards = dependencies.MapHazardService
	self._http = dependencies.HttpService
	self._clock = dependencies.Clock or os.time
	self._matches = {}
	self._destroyed = false
	return self
end

function WildfireSpreadService:Initialize(matchContext: any, mapContext: any)
	if self._destroyed then return false, nil, "ServiceUnavailable" end
	if typeof(matchContext) ~= "table" or matchContext.MapId ~= "CinderlineRidge"
		or typeof(matchContext.MatchId) ~= "string" or typeof(mapContext) ~= "table"
		or typeof(mapContext.HazardZones) ~= "Instance" then
		return false, nil, "InvalidWildfireContext"
	end
	if self._matches[matchContext.MatchId] ~= nil then return false, nil, "AlreadyInitialized" end

	local regions = {}
	for _, instance in ipairs(mapContext.HazardZones:GetChildren()) do
		if instance:IsA("Folder") or instance:IsA("Model") or instance:IsA("BasePart") then
			local regionId = instance:GetAttribute("RegionId") or instance.Name
			local fuelLoad = instance:GetAttribute("FuelLoad")
			local spreadDelay = instance:GetAttribute("SpreadDelaySeconds")
			local neighbors = parseIds(instance:GetAttribute("ConnectedRegions"))
			if typeof(regionId) ~= "string" or regionId == ""
				or typeof(fuelLoad) ~= "number" or fuelLoad < 0
				or typeof(spreadDelay) ~= "number" or spreadDelay <= 0
				or #neighbors == 0 or regions[regionId] ~= nil then
				return false, nil, "InvalidWildfireRegion:" .. tostring(regionId)
			end
			regions[regionId] = {
				Instance = instance,
				FuelLoad = fuelLoad,
				SpreadDelaySeconds = spreadDelay,
				Neighbors = neighbors,
			}
		end
	end
	if next(regions) == nil then return false, nil, "NoWildfireRegions" end
	for regionId, region in pairs(regions) do
		for _, neighborId in ipairs(region.Neighbors) do
			if regions[neighborId] == nil then return false, nil, "UnknownWildfireNeighbor:" .. neighborId end
		end
	end

	local connection = self._hazards.HazardChanged.Event:Connect(function(changeType, matchId, effect)
		if changeType == "Applied" and matchId == matchContext.MatchId
			and effect.MapId == "CinderlineRidge"
			and effect.HazardType == "SpotIgnition"
			and effect.State == "Active" then
			local match = self._matches[matchId]
			local region = match and match.Regions[effect.RegionId]
			if region ~= nil then
				region.Instance:SetAttribute("RuinedSeasonFuelConsumed", true)
				match.SpreadLedger[effect.RegionId] = true
			end
			self:_scheduleNeighbors(matchId, effect)
		end
	end)
	self._matches[matchContext.MatchId] = {
		MapVersion = mapContext.MapVersion,
		Regions = regions,
		SpreadLedger = {},
		Connection = connection,
	}
	return true, { MatchId = matchContext.MatchId, RegionCount = (function()
		local count = 0
		for _ in pairs(regions) do count += 1 end
		return count
	end)() }, nil
end

function WildfireSpreadService:_scheduleNeighbors(matchId: string, sourceEffect: any)
	local match = self._matches[matchId]
	if match == nil then return end
	local sourceRegion = match.Regions[sourceEffect.RegionId]
	if sourceRegion == nil then return end
	for _, targetId in ipairs(sourceRegion.Neighbors) do
		local target = match.Regions[targetId]
		if target ~= nil and target.FuelLoad > 0
			and target.Instance:GetAttribute("FirebreakActive") ~= true
			and target.Instance:GetAttribute("RuinedSeasonFuelConsumed") ~= true
			and match.SpreadLedger[targetId] ~= true then
			match.SpreadLedger[targetId] = true
			local delaySeconds = target.SpreadDelaySeconds
			task.delay(delaySeconds, function()
				local current = self._matches[matchId]
				if self._destroyed or current == nil then return end
				if target.Instance.Parent == nil or target.Instance:GetAttribute("FirebreakActive") == true then
					current.SpreadLedger[targetId] = nil
					return
				end
				if sourceEffect.ExpiresAt <= self._clock() then return end
				local sourceStatus, latestSource = self._hazards:GetHazardStatus(matchId, sourceEffect.EffectId)
				if sourceStatus ~= "Succeeded" or latestSource == nil or latestSource.State ~= "Active" then return end
				local regionStatus = self._hazards:GetRegionHazardSnapshot(matchId, current.MapVersion, targetId)
				if regionStatus ~= "Succeeded" then return end
				local effectId = self._http:GenerateGUID(false)
				local expiresAt = sourceEffect.ExpiresAt
				local definitionId = "WILDFIRE_SPOT_IGNITION"
				local fingerprint = self._hazards.CreateEffectFingerprint(
					matchId,
					"CinderlineRidge",
					current.MapVersion,
					definitionId,
					targetId,
					"Active",
					expiresAt
				)
				local applied = self._hazards:ApplyHazard(matchId, {
					EffectId = effectId,
					MatchId = matchId,
					MapId = "CinderlineRidge",
					MapVersion = current.MapVersion,
					EffectDefinitionId = definitionId,
					TargetId = targetId,
					State = "Active",
					ExpiresAt = expiresAt,
					PayloadFingerprint = fingerprint,
				})
				if applied ~= "Succeeded" then current.SpreadLedger[targetId] = nil end
			end)
		end
	end
end

function WildfireSpreadService:DestroyMatch(matchId: string)
	local match = self._matches[matchId]
	if match == nil then return true, nil end
	if match.Connection ~= nil then match.Connection:Disconnect() end
	for _, region in pairs(match.Regions) do
		if region.Instance.Parent ~= nil then region.Instance:SetAttribute("RuinedSeasonFuelConsumed", nil) end
	end
	self._matches[matchId] = nil
	return true, nil
end

function WildfireSpreadService:Destroy()
	if self._destroyed then return true end
	self._destroyed = true
	for matchId in pairs(self._matches) do self:DestroyMatch(matchId) end
	return true
end

return WildfireSpreadService
