--!strict
-- RUINED SEASON | Five-map Threat ability design catalog.
-- Stable IDs and thematic counterplay are authored; numeric balance and asset
-- profiles remain explicitly DesignOnly until approved and populated.

local MapCatalog = require(script.Parent:WaitForChild("MapCatalog"))

local Catalog = {}
local CATALOG_VERSION = "RS_THREAT_ABILITY_CATALOG_V1"

local function ability(
	mapId: string,
	threatArchetypeId: string,
	controllerMode: string,
	abilityId: string,
	displayName: string,
	description: string,
	functionText: string,
	telegraph: string,
	counterplay: string,
	effectRoute: string,
	targetingMode: string
)
	return {
		AbilityId = abilityId,
		MapId = mapId,
		ThreatArchetypeId = threatArchetypeId,
		ControllerMode = controllerMode,
		CatalogVersion = CATALOG_VERSION,
		DefinitionVersion = 1,
		CatalogStatus = "DesignOnly",
		NumericTuningApproved = false,
		DisplayName = displayName,
		Description = description,
		Function = functionText,
		Telegraph = telegraph,
		Counterplay = counterplay,
		DisplayNameKey = "threat." .. string.lower(threatArchetypeId) .. "." .. string.lower(abilityId) .. ".name",
		DescriptionKey = "threat." .. string.lower(threatArchetypeId) .. "." .. string.lower(abilityId) .. ".description",
		InputActionKey = "threat.ability." .. string.lower(abilityId),
		ActivationPhaseAllowlist = { "Active" },
		TargetingMode = targetingMode,
		EffectRoute = effectRoute,
		EffectDefinitionId = "EFFECT_" .. abilityId,
		EffectDefinitionVersion = 1,
		CooldownProfileId = "TBD_" .. abilityId .. "_COOLDOWN",
		RangeProfileId = "TBD_" .. abilityId .. "_RANGE",
		ResourceCostProfileId = "TBD_" .. abilityId .. "_RESOURCE",
		TelegraphProfileId = "TBD_" .. abilityId .. "_TELEGRAPH",
		AnimationProfileId = "TBD_" .. abilityId .. "_ANIMATION",
		AudioProfileId = "TBD_" .. abilityId .. "_AUDIO",
		VfxProfileId = "TBD_" .. abilityId .. "_VFX",
		AccessibilityProfileId = "TBD_" .. abilityId .. "_ACCESSIBILITY",
		ConcurrencyProfileId = "TBD_" .. abilityId .. "_CONCURRENCY",
		SpawnExclusionTags = { "SurvivorSpawn", "ThreatSpawn", "ProtectedObjective", "ExtractionGrace" },
	}
end

local DEFINITIONS = {
	-- Hollow Forest / Warden: sensory pressure, committed movement, readable traps.
	ability("HollowForest", "WARDEN", "EmbodiedHunter", "HF_SCENT_TRACE",
		"Scent Trace", "Read a broad recent-trail sector without exposing exact survivor positions.",
		"Briefly reveal a coarse recent-activity sector.", "Warden inhale and directional sensory pulse.",
		"Break route predictability, use decoy/noise diversion or change elevation.", "ThreatIntel", "Sector"),
	ability("HollowForest", "WARDEN", "EmbodiedHunter", "HF_POUNCE",
		"Predator's Pounce", "Commit to a short gap-close attack with a bounded recovery window.",
		"Resolve a server-validated, directional close-range attack.", "Low stance, directional audio and visible launch tell.",
		"Side-step, use hard cover or bait the recovery.", "Combat", "Directional"),
	ability("HollowForest", "WARDEN", "EmbodiedHunter", "HF_ROOT_SNARE",
		"Root Snare", "Place a visible, limited trap in an eligible forest region.",
		"Create a discoverable trap outside protected interaction volumes.", "Ground disturbance and a persistent discoverable trap cue.",
		"Spot, disarm, route around or trigger from a safe distance.", "MapHazard", "GroundZone"),
	ability("HollowForest", "WARDEN", "EmbodiedHunter", "HF_ECHO_HOWL",
		"Echo Howl", "Read a rough activity sector from recent noise, never exact positions.",
		"Reveal a coarse noise-activity sector.", "Audible wind-up and survivor-facing directional cue.",
		"Pause noisy actions, create a decoy sound or reposition.", "ThreatIntel", "Sector"),
	ability("HollowForest", "WARDEN", "EmbodiedHunter", "HF_SHADOW_STEP",
		"Shadow Step", "Reposition or conceal briefly; attacks remain unavailable during concealment.",
		"Perform a bounded reposition with a visible recovery before attacking.", "Distinct audio signature and environmental distortion.",
		"Track cue direction, hold a defensive route and punish visible recovery.", "Movement", "Self"),

	-- Forgotten Valley / Tempest: bounded environmental pressure with recovery routes.
	ability("ForgottenValley", "TEMPEST", "EnvironmentController", "FV_PRESSURE_FRONT",
		"Pressure Front", "Shift a bounded storm-pressure region without deciding the match.",
		"Change approved weather intensity in one eligible region.", "Forecast band, wind-direction cue and rising environmental audio.",
		"Relocate, use cover or choose an alternate route.", "MapHazard", "Region"),
	ability("ForgottenValley", "TEMPEST", "EnvironmentController", "FV_FLASH_FLOOD",
		"Flash Flood", "Temporarily make one approved low-lying route hazardous.",
		"Activate a reversible flood hazard in an eligible low-lying region.", "Visible waterline, flow direction and clear warning interval.",
		"Move to marked high ground, use an approved barrier or take an alternate path.", "MapHazard", "Region"),
	ability("ForgottenValley", "TEMPEST", "EnvironmentController", "FV_GRID_BLACKOUT",
		"Grid Blackout", "Temporarily interrupt one bounded electrical region.",
		"Disable a bounded power/lighting zone while preserving recovery access.", "Transformer hum, light flicker and clear blackout warning.",
		"Use backup lighting, restore a secondary circuit or complete recovery interaction.", "MapHazard", "Region"),
	ability("ForgottenValley", "TEMPEST", "EnvironmentController", "FV_STRUCTURAL_SHOCK",
		"Structural Shock", "Create a localized debris or collapse threat in an eligible zone.",
		"Activate a reversible structural hazard with safe alternate routing.", "Structural creak, falling-dust cue and marked danger area.",
		"Evacuate, reinforce/avoid the structure or use an alternate route.", "Shelter", "GroundZone"),

	-- Rookery Fairgrounds / Bellman: sound, spectacle and mechanical misdirection.
	ability("RookeryFairgrounds", "BELLMAN", "EmbodiedHunter", "RF_TOLLING_BELL",
		"Tolling Bell", "Send a directional bell cue that pressures and misdirects without exact tracking.",
		"Create a bounded audio lure in an eligible fairground sector.", "Bell wind-up and clear directional sound cue.",
		"Verify the cue against objective signals, use cover or take another route.", "MapHazard", "Sector"),
	ability("RookeryFairgrounds", "BELLMAN", "EmbodiedHunter", "RF_MIRROR_LURE",
		"Mirror Lure", "Create a temporary decoy sound and visual in a bounded region.",
		"Spawn a non-damaging decoy presentation with a server-owned lifetime.", "Mirror shimmer and a distinct decoy audio signature.",
		"Observe the tell, avoid chasing the lure and use an alternate route.", "MapHazard", "GroundZone"),
	ability("RookeryFairgrounds", "BELLMAN", "EmbodiedHunter", "RF_RIDE_REVERSAL",
		"Ride Reversal", "Temporarily reverse one approved fairground ride or route mechanic.",
		"Change one reversible ride/route state while keeping a recovery path.", "Mechanical clank, warning lights and route-state cue.",
		"Use the manual stop/recovery interaction or alternate path.", "MapHazard", "Mechanic"),
	ability("RookeryFairgrounds", "BELLMAN", "EmbodiedHunter", "RF_SHOWTIME",
		"Showtime", "Create localized stage pressure that reveals activity sectors, not exact positions.",
		"Activate a bounded spotlight/announcer pressure event.", "Stage lights, announcer wind-up and marked affected area.",
		"Silence stage power, take cover or move beyond the marked area.", "MapHazard", "Region"),

	-- Ashglass Foundry / Breaker: force, industrial machinery and defensive commitment.
	ability("AshglassFoundry", "BREAKER", "EmbodiedHunter", "AF_GROUNDING_BLOW",
		"Grounding Blow", "Deliver a localized heavy strike with readable ground shock.",
		"Resolve a server-validated close-range impact or structure effect.", "Ground vibration, dust burst and committed wind-up.",
		"Sidestep, use hard cover or leave the marked impact zone.", "Combat", "GroundZone"),
	ability("AshglassFoundry", "BREAKER", "EmbodiedHunter", "AF_RIPPER_CHARGE",
		"Ripper Charge", "Commit to a straight-line industrial charge with recovery.",
		"Resolve a bounded forward charge after server target validation.", "Shoulder wind-up, directional audio and visible charge lane.",
		"Move laterally, use hard cover or bait the recovery.", "Combat", "Directional"),
	ability("AshglassFoundry", "BREAKER", "EmbodiedHunter", "AF_FORGE_LOCK",
		"Forge Lock", "Temporarily disrupt one eligible industrial route or machine.",
		"Apply a reversible machine/route lock with a manual recovery path.", "Warning siren, locking clank and marked machine state.",
		"Use the manual release, secondary control or alternate route.", "MapHazard", "Mechanic"),
	ability("AshglassFoundry", "BREAKER", "EmbodiedHunter", "AF_TEMPERED_HIDE",
		"Tempered Hide", "Enter a short defensive state with a clear movement/recovery trade-off.",
		"Apply a bounded defensive status to the Breaker only.", "Visible heat shimmer and distinctive metal-on-metal audio.",
		"Disengage during the defensive window and contest the recovery.", "Combat", "Self"),

	-- Cinderline Ridge / Wildfire: fire ecology, wind, smoke and falling timber.
	ability("CinderlineRidge", "WILDFIRE", "EnvironmentController", "CR_WIND_SHIFT",
		"Wind Shift", "Change wind direction to alter an existing bounded fire/smoke front.",
		"Adjust approved wind/fire propagation state in one eligible region.", "Forecast ribbon, moving foliage and directional wind audio.",
		"Relocate, close firebreaks or choose an alternate route.", "MapHazard", "Region"),
	ability("CinderlineRidge", "WILDFIRE", "EnvironmentController", "CR_SPOT_FIRE",
		"Spot Fire", "Ignite one bounded eligible fuel zone with containment counterplay.",
		"Activate a reversible fire hazard in an eligible fuel region.", "Ember fall, smoke column and clear ignition warning.",
		"Douse, contain or route around the marked fuel zone.", "MapHazard", "GroundZone"),
	ability("CinderlineRidge", "WILDFIRE", "EnvironmentController", "CR_SMOKE_SURGE",
		"Smoke Surge", "Push a smoke plume across one region with readable boundaries.",
		"Activate a bounded visibility hazard with shelter and route counterplay.", "Visible plume edge, wind cue and rising smoke alarm.",
		"Use shelter, move beyond the plume edge or take an alternate path.", "MapHazard", "Region"),
	ability("CinderlineRidge", "WILDFIRE", "EnvironmentController", "CR_FALLING_TIMBER",
		"Falling Timber", "Create a localized falling-tree or timber hazard.",
		"Activate a reversible falling-timber hazard in an eligible zone.", "Audible creak, falling-leaf cue and marked danger footprint.",
		"Evacuate the footprint or use a protected alternate route.", "Shelter", "GroundZone"),
}

local EFFECT_DEFINITION_IDS = {
	HF_SCENT_TRACE = "WARDEN_SCENT_TRACE",
	HF_POUNCE = "WARDEN_POUNCE",
	HF_ROOT_SNARE = "WARDEN_ROOT_SNARE",
	HF_ECHO_HOWL = "WARDEN_ECHO_HOWL",
	HF_SHADOW_STEP = "WARDEN_SHADOW_STEP",
	FV_PRESSURE_FRONT = "TEMPEST_PRESSURE_FRONT",
	FV_FLASH_FLOOD = "TEMPEST_FLASH_FLOOD",
	FV_GRID_BLACKOUT = "TEMPEST_GRID_BLACKOUT",
	FV_STRUCTURAL_SHOCK = "TEMPEST_STRUCTURAL_SHOCK",
	RF_TOLLING_BELL = "BELLMAN_RESONANCE_PULSE",
	RF_MIRROR_LURE = "BELLMAN_MIRROR_LURE",
	RF_RIDE_REVERSAL = "BELLMAN_RIDE_REVERSAL",
	RF_SHOWTIME = "BELLMAN_SHOWTIME",
	AF_GROUNDING_BLOW = "BREAKER_GROUNDING_BLOW",
	AF_RIPPER_CHARGE = "BREAKER_BREACH_CHARGE",
	AF_FORGE_LOCK = "BREAKER_FORGE_LOCK",
	AF_TEMPERED_HIDE = "BREAKER_TEMPERED_HIDE",
	CR_WIND_SHIFT = "WILDFIRE_WIND_SHIFT",
	CR_SPOT_FIRE = "WILDFIRE_SPOT_IGNITION",
	CR_SMOKE_SURGE = "WILDFIRE_SMOKE_WALL",
	CR_FALLING_TIMBER = "WILDFIRE_FALLING_TIMBER",
}

for _, definition in ipairs(DEFINITIONS) do
	definition.EffectDefinitionId = EFFECT_DEFINITION_IDS[definition.AbilityId]
	if definition.EffectDefinitionId == nil then
		error("ThreatEffectDefinitionMappingMissing:" .. definition.AbilityId)
	end
end

local BY_MAP = {}
local BY_ID = {}
for _, definition in ipairs(DEFINITIONS) do
	BY_MAP[definition.MapId] = BY_MAP[definition.MapId] or {}
	BY_MAP[definition.MapId][definition.AbilityId] = definition
	BY_ID[definition.AbilityId] = definition
end

local function deepCopy(value: any): any
	if typeof(value) ~= "table" then return value end
	local result = {}
	for key, child in pairs(value) do result[key] = deepCopy(child) end
	return table.freeze(result)
end

function Catalog.Get(mapId: string, abilityId: string)
	local map = BY_MAP[mapId]
	local definition = map and map[abilityId]
	if definition == nil then return nil end
	return deepCopy(definition)
end

function Catalog.GetById(abilityId: string)
	local definition = BY_ID[abilityId]
	if definition == nil then return nil end
	return deepCopy(definition)
end

function Catalog.GetMapAbilities(mapId: string)
	local map = BY_MAP[mapId]
	if map == nil then return nil end
	local output = {}
	for _, definition in pairs(map) do table.insert(output, deepCopy(definition)) end
	table.sort(output, function(a, b) return a.AbilityId < b.AbilityId end)
	return table.freeze(output)
end

function Catalog.ValidateManifest(mapId: string, abilityIds: any)
	local map = BY_MAP[mapId]
	if map == nil then return false, "UnknownThreatAbilityMap" end
	if typeof(abilityIds) ~= "table" then return false, "ManifestAbilityListMissing" end
	local seen, count, keys = {}, 0, {}
	for key, abilityId in pairs(abilityIds) do
		if typeof(key) ~= "number" or key < 1 or key % 1 ~= 0
			or typeof(abilityId) ~= "string" or map[abilityId] == nil or seen[abilityId] then
			return false, "ManifestAbilityIdentityMismatch"
		end
		seen[abilityId] = true
		table.insert(keys, key)
		count += 1
	end
	table.sort(keys)
	for index, key in ipairs(keys) do if index ~= key then return false, "ManifestAbilityIdentityMismatch" end end
	local expected = 0
	for _ in pairs(map) do expected += 1 end
	if count ~= expected then return false, "ManifestAbilitySetIncomplete" end
	for abilityId in pairs(map) do if not seen[abilityId] then return false, "ManifestAbilityMissing:" .. abilityId end end
	return true, nil
end

function Catalog.IsProductionReady(mapId: string)
	local map = BY_MAP[mapId]
	if map == nil then return false, "UnknownThreatAbilityMap" end
	for _, definition in pairs(map) do
		if definition.CatalogStatus ~= "Approved" or definition.NumericTuningApproved ~= true
			or string.sub(definition.CooldownProfileId, 1, 4) == "TBD_"
			or string.sub(definition.RangeProfileId, 1, 4) == "TBD_"
			or string.sub(definition.ResourceCostProfileId, 1, 4) == "TBD_"
			or string.sub(definition.TelegraphProfileId, 1, 4) == "TBD_"
			or string.sub(definition.AnimationProfileId, 1, 4) == "TBD_"
			or string.sub(definition.AudioProfileId, 1, 4) == "TBD_"
			or string.sub(definition.VfxProfileId, 1, 4) == "TBD_"
			or string.sub(definition.AccessibilityProfileId, 1, 4) == "TBD_"
			or string.sub(definition.ConcurrencyProfileId, 1, 4) == "TBD_" then
			return false, "ThreatAbilityCatalogNotProductionReady"
		end
	end
	return true, nil
end

function Catalog.GetMapProfile(mapId: string)
	local definition = MapCatalog.Get(mapId)
	if definition == nil then return nil end
	return table.freeze({
		MapId = definition.MapId,
		ThreatArchetypeId = definition.ThreatArchetypeId,
		ControllerMode = definition.ControllerMode,
		CatalogVersion = CATALOG_VERSION,
	})
end

function Catalog.GetCatalogVersion()
	return CATALOG_VERSION
end

return table.freeze(Catalog)
