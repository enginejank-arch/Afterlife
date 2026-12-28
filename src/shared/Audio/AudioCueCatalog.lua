--!strict
-- Ruin Season | Semantic audio cue catalog.
-- Sound IDs intentionally remain absent until original/licensed recordings are approved.
-- This catalog is safe to require from both server and client.

local function cue(bus: string, caption: string, priority: number, options: {[string]: any}?): {[string]: any}
	local result = {
		Bus = bus,
		Caption = caption,
		Priority = priority,
		AssetId = nil,
		AssetStatus = "Missing",
		PrototypeOnly = true,
	}
	if options then
		for key, value in pairs(options) do result[key] = value end
	end
	return table.freeze(result)
end

local CUES = {
	["Map.HollowForest.Ambience.CanopyWind"] = cue("Ambience", "Wind moves through the forest canopy.", 1),
	["Map.HollowForest.Ambience.ResearchHum"] = cue("Ambience", "A distant electrical system hums.", 1),
	["Map.RookeryFairgrounds.Ambience.RideCreak"] = cue("Ambience", "A fairground structure creaks in the wind.", 1),
	["Map.RookeryFairgrounds.Ambience.Canvas"] = cue("Ambience", "Loose canvas shifts nearby.", 1),
	["Map.AshglassFoundry.Ambience.FurnacePressure"] = cue("Ambience", "The foundry pressure system strains.", 1),
	["Map.AshglassFoundry.Ambience.MetalStrain"] = cue("Ambience", "Metal groans under industrial load.", 1),
	["Map.ForgottenValley.Ambience.Rain"] = cue("Ambience", "Rain intensifies across the valley.", 1),
	["Map.ForgottenValley.Ambience.Floodwater"] = cue("Ambience", "Floodwater moves through the low ground.", 1),
	["Map.CinderlineRidge.Ambience.Fireline"] = cue("Ambience", "A distant fireline crackles.", 1),
	["Map.CinderlineRidge.Ambience.RidgeWind"] = cue("Ambience", "Wind crosses the exposed ridge.", 1),

	["Threat.Warden.Presence"] = cue("Threat", "The Warden is nearby.", 3, { AllowsThreatBand = true }),
	["Threat.Warden.Attack.Windup"] = cue("Critical", "The Warden is preparing an attack.", 5),
	["Threat.Warden.Attack.Impact"] = cue("Critical", "The Warden's attack strikes.", 5),
	["Threat.Warden.Recovery"] = cue("Threat", "The Warden is recovering.", 3),
	["Threat.Bellman.Presence"] = cue("Threat", "The Bellman is nearby.", 3, { AllowsThreatBand = true }),
	["Threat.Bellman.Attack.Windup"] = cue("Critical", "The Bellman is preparing an attack.", 5),
	["Threat.Bellman.Attack.Impact"] = cue("Critical", "The Bellman's attack strikes.", 5),
	["Threat.Bellman.Recovery"] = cue("Threat", "The Bellman is recovering.", 3),
	["Threat.Breaker.Presence"] = cue("Threat", "The Breaker is nearby.", 3, { AllowsThreatBand = true }),
	["Threat.Breaker.Attack.Windup"] = cue("Critical", "The Breaker is preparing a heavy attack.", 5),
	["Threat.Breaker.Attack.Impact"] = cue("Critical", "A heavy impact shakes the area.", 5),
	["Threat.Breaker.Recovery"] = cue("Threat", "The Breaker is recovering.", 3),

	["Disaster.Tempest.Forecast.Warning"] = cue("Critical", "Storm hazard forecast. Move clear of the marked area.", 5),
	["Disaster.Tempest.Wind.Escalation"] = cue("Threat", "Storm winds are strengthening.", 4),
	["Disaster.Tempest.Flood.Activation"] = cue("Critical", "Floodwater is entering the marked route.", 5),
	["Disaster.Tempest.Lightning.Warning"] = cue("Critical", "Electrical hazard forecast near exposed infrastructure.", 5),
	["Disaster.Wildfire.Forecast.Warning"] = cue("Critical", "Wildfire hazard forecast. Check the marked fireline.", 5),
	["Disaster.Wildfire.Ignition"] = cue("Threat", "A fire has ignited in the marked zone.", 4),
	["Disaster.Wildfire.WindShift"] = cue("Critical", "Wind direction is changing. Reassess the fireline.", 5),
	["Disaster.Wildfire.SmokeWall"] = cue("Threat", "Smoke is moving across the marked route.", 4),
	["Disaster.Hazard.Expired"] = cue("UI", "Environmental hazard has expired.", 2),
	["Disaster.Infrastructure.Restored"] = cue("UI", "Infrastructure restored.", 2),

	["Gameplay.Objective.Activated"] = cue("UI", "Objective activated.", 2),
	["Gameplay.Objective.Progress"] = cue("UI", "Objective progress updated.", 2),
	["Gameplay.Objective.Completed"] = cue("Critical", "Objective completed.", 4),
	["Gameplay.Objective.Failed"] = cue("Critical", "Objective failed.", 4),
	["Gameplay.Resource.Collected"] = cue("UI", "Resource collected.", 1),
	["Gameplay.Resource.Depleted"] = cue("UI", "Resource depleted.", 2),
	["Gameplay.Interaction.Started"] = cue("UI", "Interaction started.", 1),
	["Gameplay.Interaction.Interrupted"] = cue("UI", "Interaction interrupted.", 2),
	["Gameplay.Extraction.Available"] = cue("Critical", "Extraction is available.", 5),
	["Gameplay.Extraction.Progress"] = cue("UI", "Extraction progress updated.", 2),
	["Gameplay.Extraction.Escaped"] = cue("Critical", "Survivor extraction confirmed.", 5),
	["Match.Phase.Escalation"] = cue("Critical", "Danger is escalating.", 5),
	["Match.Results.Victory"] = cue("UI", "Match victory.", 4),
	["Match.Results.Defeat"] = cue("UI", "Match defeat.", 4),
}

local Catalog = {
	Version = 1,
	Cues = table.freeze(CUES),
}

function Catalog.Get(cueId: any): {[string]: any}?
	if typeof(cueId) ~= "string" then return nil end
	return CUES[cueId]
end

function Catalog.IsKnown(cueId: any): boolean
	return Catalog.Get(cueId) ~= nil
end

function Catalog.GetIds(): {string}
	local ids = {}
	for cueId in pairs(CUES) do table.insert(ids, cueId) end
	table.sort(ids)
	return ids
end

return table.freeze(Catalog)
