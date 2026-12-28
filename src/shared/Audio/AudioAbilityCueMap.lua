--!strict
-- Ruin Season | Ability-to-audio semantic mapping.
-- This is a proposed mapping from map dossier AbilityIds to cue IDs.
-- It does not create gameplay events, authorize an ability, or define timing.
-- Bind only to the authoritative event phase actually emitted by gameplay services.

local MAPS = {
	HollowForest = {
		HF_SCENT_TRACE = { Activated = "Threat.Warden.Ability.ScentTrace" },
		HF_POUNCE = {
			Telegraph = "Threat.Warden.Ability.Pounce.Windup",
			ImpactConfirmed = "Threat.Warden.Attack.Impact",
			Recovery = "Threat.Warden.Recovery",
		},
		HF_ROOT_SNARE = { Warning = "Threat.Warden.Ability.RootSnare.Warning" },
		HF_ECHO_HOWL = { Activated = "Threat.Warden.Ability.EchoHowl" },
		HF_SHADOW_STEP = {
			Entry = "Threat.Warden.Ability.ShadowStep.Entry",
			ExitTelegraph = "Threat.Warden.Ability.ShadowStep.Exit",
		},
	},
	RookeryFairgrounds = {
		RF_TOLLING_BELL = { Activated = "Threat.Bellman.Ability.TollingBell" },
		RF_MIRROR_LURE = { Activated = "Threat.Bellman.Ability.MirrorLure" },
		RF_RIDE_REVERSAL = { Activated = "Threat.Bellman.Ability.RideReversal" },
		RF_SHOWTIME = {
			Telegraph = "Threat.Bellman.Ability.Showtime.Windup",
			ImpactConfirmed = "Threat.Bellman.Attack.Impact",
			Recovery = "Threat.Bellman.Recovery",
		},
	},
	AshglassFoundry = {
		AF_GROUNDING_BLOW = {
			Telegraph = "Threat.Breaker.Ability.GroundingBlow.Windup",
			ImpactConfirmed = "Threat.Breaker.Ability.GroundingBlow.Impact",
			Recovery = "Threat.Breaker.Recovery",
		},
		AF_RIPPER_CHARGE = {
			Telegraph = "Threat.Breaker.Ability.RipperCharge.Windup",
			ImpactConfirmed = "Threat.Breaker.Ability.RipperCharge.Impact",
			Recovery = "Threat.Breaker.Recovery",
		},
		AF_FORGE_LOCK = { Warning = "Threat.Breaker.Ability.ForgeLock.Warning" },
		AF_TEMPERED_HIDE = { Activated = "Threat.Breaker.Ability.TemperedHide.Activated" },
	},
	ForgottenValley = {
		FV_PRESSURE_FRONT = { Forecast = "Disaster.Tempest.PressureFront.Forecast" },
		FV_FLASH_FLOOD = { Forecast = "Disaster.Tempest.FlashFlood.Forecast" },
		FV_GRID_BLACKOUT = { Warning = "Disaster.Tempest.GridBlackout.Warning" },
		FV_STRUCTURAL_SHOCK = { Warning = "Disaster.Tempest.StructuralShock.Warning" },
	},
	CinderlineRidge = {
		CR_WIND_SHIFT = { Forecast = "Disaster.Wildfire.WindShift.Forecast" },
		CR_SPOT_FIRE = { Warning = "Disaster.Wildfire.SpotFire.Warning" },
		CR_SMOKE_SURGE = { Warning = "Disaster.Wildfire.SmokeSurge.Warning" },
		CR_FALLING_TIMBER = { Warning = "Disaster.Wildfire.FallingTimber.Warning" },
	},
}

for _, abilities in pairs(MAPS) do
	for _, phases in pairs(abilities) do table.freeze(phases) end
	table.freeze(abilities)
end

local AudioAbilityCueMap = {
	Version = 1,
	Status = "ProposedOnly",
	Maps = table.freeze(MAPS),
}

function AudioAbilityCueMap.Get(mapId: any, abilityId: any, phase: any): string?
	if typeof(mapId) ~= "string" or typeof(abilityId) ~= "string" or typeof(phase) ~= "string" then
		return nil
	end
	local map = MAPS[mapId]
	local ability = if map then map[abilityId] else nil
	return if ability then ability[phase] else nil
end

function AudioAbilityCueMap.GetMap(mapId: any): {[string]: any}?
	if typeof(mapId) ~= "string" then return nil end
	return MAPS[mapId]
end

return table.freeze(AudioAbilityCueMap)
