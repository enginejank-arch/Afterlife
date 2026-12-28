--!strict
-- RUINED_SEASON | MapManifestCatalog
-- Code projection of the five design-only YAML manifests. This is a greybox
-- authoring input, not a production manifest compiler or RuntimeReady grant.
-- RequiredProgress and interaction numeric tuning remain unset until owner approval.
-- Every map remains RuntimeReady=false until all TBD values, assets and runtime tests are closed.

local function node(id: string, dependencies: {string}, objectiveType: string?)
	return {
		ObjectiveId = id,
		Name = id,
		Description = "Server-authored greybox objective placeholder.",
		ObjectiveType = objectiveType or "RequiredObjective",
		-- RequiredProgress remains unset until the map owner approves the value.
		RequiredPlayers = 1,
		Dependencies = dependencies,
	}
end

local manifests = {
	HollowForest = {
		MapId = "HollowForest",
		MapVersion = "TBD",
		ManifestStatus = "DesignOnly",
		RuntimeReady = false,
		Pillar = "Monster",
		SurvivalPillar = "MonsterSurvival",
		ThreatArchetypeId = "WARDEN",
		ControllerMode = "EmbodiedHunter",
		ThreatStartMarkerId = "HF_WARDEN_START_DEN",
		SurvivorSpawnCandidates = { "HF_SURVIVOR_SPAWN_01", "HF_SURVIVOR_SPAWN_02", "HF_SURVIVOR_SPAWN_03", "HF_SURVIVOR_SPAWN_04", "HF_SURVIVOR_SPAWN_05", "HF_SURVIVOR_SPAWN_06", "HF_SURVIVOR_SPAWN_07", "HF_SURVIVOR_SPAWN_08", "HF_SURVIVOR_SPAWN_09", "HF_SURVIVOR_SPAWN_10", "HF_SURVIVOR_SPAWN_11" },
		ProtectedVolumes = { "HF_SPAWN_PROTECTION_VOLUME", "HF_FIRST_OBJECTIVE_PROTECTION_VOLUME" },
		Regions = { "HF_FOREST_EDGE", "HF_DEEP_WOODLAND", "HF_FACILITY_EXTERIOR", "HF_FACILITY_INTERIOR", "HF_UNDERGROUND_FACILITY", "HF_SHELTER_CLEARINGS", "HF_EXTRACTION_CORRIDOR" },
		ExtractionMarkerId = "HF_EXTRACTION_MARKER_01",
		ExtractionReadinessObjectiveId = "HF_FINAL_ESCAPE",
		HazardRegionFolder = "HazardZones",
		RequiredObjectives = {
			node("HF_DISCOVER_ACCESS", {}),
			node("HF_RESTORE_FACILITY", { "HF_DISCOVER_ACCESS" }),
			node("HF_PREPARE_EXTRACTION", { "HF_RESTORE_FACILITY" }),
			node("HF_ACTIVATE_EXTRACTION", { "HF_PREPARE_EXTRACTION" }),
			node("HF_FINAL_ESCAPE", { "HF_ACTIVATE_EXTRACTION" }, "FinalEscape"),
		},
		OptionalObjectives = {
			node("HF_RECOVER_RESEARCH", {}),
			node("HF_ESTABLISH_SAFE_ROUTE", { "HF_DISCOVER_ACCESS" }),
		},
		Interactions = {
			{ InteractionId = "INT_HF_FACILITY_ACCESS", TargetStableId = "INT_HF_FACILITY_ACCESS", IntentType = "Objective", ObjectiveId = "HF_DISCOVER_ACCESS", RegionId = "HF_FOREST_EDGE", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_HF_FACILITY_SYSTEM", TargetStableId = "INT_HF_FACILITY_SYSTEM", IntentType = "Objective", ObjectiveId = "HF_RESTORE_FACILITY", RegionId = "HF_FACILITY_INTERIOR", ActionType = "Repair", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_HF_EXTRACTION_PREP", TargetStableId = "INT_HF_EXTRACTION_PREP", IntentType = "Objective", ObjectiveId = "HF_PREPARE_EXTRACTION", RegionId = "HF_FACILITY_EXTERIOR", ActionType = "Deliver", AllowedRoles = { "Survivor" }, AllowedPhases = { "FinalObjective" } },
			{ InteractionId = "INT_HF_EXTRACTION_ACTIVATE", TargetStableId = "INT_HF_EXTRACTION_ACTIVATE", IntentType = "Objective", ObjectiveId = "HF_ACTIVATE_EXTRACTION", RegionId = "HF_EXTRACTION_CORRIDOR", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "FinalObjective" } },
			{ InteractionId = "INT_HF_RESEARCH_CACHE", TargetStableId = "INT_HF_RESEARCH_CACHE", IntentType = "Objective", ObjectiveId = "HF_RECOVER_RESEARCH", RegionId = "HF_UNDERGROUND_FACILITY", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_HF_SAFE_ROUTE", TargetStableId = "INT_HF_SAFE_ROUTE", IntentType = "Objective", ObjectiveId = "HF_ESTABLISH_SAFE_ROUTE", RegionId = "HF_SHELTER_CLEARINGS", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
		},
		ThreatAbilities = { "HF_SCENT_TRACE", "HF_POUNCE", "HF_ROOT_SNARE", "HF_ECHO_HOWL", "HF_SHADOW_STEP" },
		HazardZones = {
			{ HazardId = "HF_WARDEN_TERRITORY", RegionId = "HF_DEEP_WOODLAND", HazardType = "MonsterTerritory" },
			{ HazardId = "HF_ROOT_SNARE_FIELD", RegionId = "HF_FOREST_EDGE", HazardType = "TrapField" },
		},
		ResourceNodeIds = { "HF_NODE_WOOD_01", "HF_NODE_SCRAP_01", "HF_NODE_METAL_01", "HF_NODE_CLOTH_01", "HF_NODE_MEDICAL_01", "HF_NODE_ELECTRICAL_01", "HF_NODE_RESEARCH_01" },
		Resources = {
			{ ResourceId = "HF_WOOD_CACHE", RegionId = "HF_FOREST_EDGE", ItemIds = { "ITEM_WOOD" } },
			{ ResourceId = "HF_DECOY_MATERIAL_CACHE", RegionId = "HF_DEEP_WOODLAND", ItemIds = { "ITEM_SCRAP" } },
			{ ResourceId = "HF_FACILITY_COMPONENT_CACHE", RegionId = "HF_FACILITY_EXTERIOR", ItemIds = { "ITEM_FACILITY_COMPONENT" } },
			{ ResourceId = "HF_ELECTRICAL_CACHE", RegionId = "HF_FACILITY_INTERIOR", ItemIds = { "ITEM_ELECTRICAL_COMPONENT" } },
		},
		ShelterZones = {
			{ ZoneId = "HF_SHELTER_FOREST_EDGE", RegionId = "HF_FOREST_EDGE", CandidateAllowedBuildables = { "KIT_NOISE_DECOY", "KIT_NOISE_DAMPENER", "KIT_CONCEALED_SHELTER" } },
			{ ZoneId = "HF_SHELTER_CLEARING", RegionId = "HF_SHELTER_CLEARINGS", CandidateAllowedBuildables = { "KIT_NOISE_DECOY", "KIT_NOISE_DAMPENER", "KIT_CONCEALED_SHELTER" } },
		},
	},
	RookeryFairgrounds = {
		MapId = "RookeryFairgrounds",
		MapVersion = "TBD",
		ManifestStatus = "DesignOnly",
		RuntimeReady = false,
		Pillar = "Monster",
		SurvivalPillar = "MonsterSurvival",
		ThreatArchetypeId = "BELLMAN",
		ControllerMode = "EmbodiedHunter",
		ThreatStartMarkerId = "RF_BELLMAN_START_SERVICE",
		SurvivorSpawnCandidates = { "RF_SURVIVOR_SPAWN_01", "RF_SURVIVOR_SPAWN_02", "RF_SURVIVOR_SPAWN_03", "RF_SURVIVOR_SPAWN_04", "RF_SURVIVOR_SPAWN_05", "RF_SURVIVOR_SPAWN_06", "RF_SURVIVOR_SPAWN_07", "RF_SURVIVOR_SPAWN_08", "RF_SURVIVOR_SPAWN_09", "RF_SURVIVOR_SPAWN_10", "RF_SURVIVOR_SPAWN_11" },
		ProtectedVolumes = { "RF_SPAWN_PROTECTION_VOLUME", "RF_FIRST_OBJECTIVE_PROTECTION_VOLUME" },
		Regions = { "RF_MAIN_GATE", "RF_MIDWAY", "RF_MIRROR_PAVILION", "RF_CAROUSEL_GRANDSTAND", "RF_SERVICE_YARD", "RF_MAINTENANCE_TUNNEL", "RF_FIRST_AID_PAVILION", "RF_PERIMETER_GATE" },
		ExtractionMarkerId = "RF_EXTRACTION_MARKER_01",
		ExtractionReadinessObjectiveId = "RF_EXTRACTION_READY",
		HazardRegionFolder = "HazardZones",
		RequiredObjectives = {
			node("RF_FIND_MAINTENANCE_ACCESS", {}),
			node("RF_RESTORE_FAIR_POWER", { "RF_FIND_MAINTENANCE_ACCESS" }),
			node("RF_RELEASE_PERIMETER_GATE", { "RF_RESTORE_FAIR_POWER" }),
			node("RF_ACTIVATE_RESCUE_SIGNAL", { "RF_RELEASE_PERIMETER_GATE" }),
			node("RF_EXTRACTION_READY", { "RF_ACTIVATE_RESCUE_SIGNAL" }, "FinalEscape"),
		},
		OptionalObjectives = {
			node("RF_RECOVER_INCIDENT_LEDGER", {}),
			node("RF_RESTORE_PUBLIC_LIGHTS", { "RF_RESTORE_FAIR_POWER" }),
		},
		Interactions = {
			{ InteractionId = "INT_RF_MAINTENANCE_ACCESS", TargetStableId = "INT_RF_MAINTENANCE_ACCESS", IntentType = "Objective", ObjectiveId = "RF_FIND_MAINTENANCE_ACCESS", RegionId = "RF_MAINTENANCE_TUNNEL", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_RF_POWER_CONTROL", TargetStableId = "INT_RF_POWER_CONTROL", IntentType = "Objective", ObjectiveId = "RF_RESTORE_FAIR_POWER", RegionId = "RF_SERVICE_YARD", ActionType = "Repair", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_RF_PERIMETER_RELEASE", TargetStableId = "INT_RF_PERIMETER_RELEASE", IntentType = "Objective", ObjectiveId = "RF_RELEASE_PERIMETER_GATE", RegionId = "RF_PERIMETER_GATE", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_RF_RESCUE_SIGNAL", TargetStableId = "INT_RF_RESCUE_SIGNAL", IntentType = "Objective", ObjectiveId = "RF_ACTIVATE_RESCUE_SIGNAL", RegionId = "RF_PERIMETER_GATE", ActionType = "Deliver", AllowedRoles = { "Survivor" }, AllowedPhases = { "FinalObjective" } },
			{ InteractionId = "INT_RF_INCIDENT_LEDGER", TargetStableId = "INT_RF_INCIDENT_LEDGER", IntentType = "Objective", ObjectiveId = "RF_RECOVER_INCIDENT_LEDGER", RegionId = "RF_FIRST_AID_PAVILION", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_RF_PUBLIC_LIGHTS", TargetStableId = "INT_RF_PUBLIC_LIGHTS", IntentType = "Objective", ObjectiveId = "RF_RESTORE_PUBLIC_LIGHTS", RegionId = "RF_MIDWAY", ActionType = "Repair", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
		},
		ThreatAbilities = { "RF_TOLLING_BELL", "RF_MIRROR_LURE", "RF_RIDE_REVERSAL", "RF_SHOWTIME" },
		HazardZones = {
			{ HazardId = "RF_RESONANCE_MIDWAY", RegionId = "RF_MIDWAY", HazardType = "SoundField" },
			{ HazardId = "RF_MIRROR_LURE_FIELD", RegionId = "RF_MIRROR_PAVILION", HazardType = "DecoyField" },
		},
		ResourceNodeIds = { "RF_NODE_WOOD_01", "RF_NODE_SCRAP_01", "RF_NODE_METAL_01", "RF_NODE_CLOTH_01", "RF_NODE_MEDICAL_01", "RF_NODE_ELECTRICAL_01", "RF_NODE_LEDGER_01" },
		Resources = {
			{ ResourceId = "RF_MIDWAY_SALVAGE", RegionId = "RF_MIDWAY", ItemIds = { "ITEM_SCRAP", "ITEM_CLOTH" } },
			{ ResourceId = "RF_MEDICAL_CACHE", RegionId = "RF_FIRST_AID_PAVILION", ItemIds = { "ITEM_MEDICAL_SUPPLY" } },
			{ ResourceId = "RF_SERVICE_ELECTRICAL_CACHE", RegionId = "RF_SERVICE_YARD", ItemIds = { "ITEM_ELECTRICAL_COMPONENT", "ITEM_METAL" } },
		},
		ShelterZones = {
			{ ZoneId = "RF_SHELTER_MAIN", RegionId = "RF_FIRST_AID_PAVILION", CandidateAllowedBuildables = { "KIT_CROWD_BARRIER", "KIT_EMERGENCY_LIGHT", "KIT_REINFORCED_SHELTER" } },
			{ ZoneId = "RF_SHELTER_SERVICE", RegionId = "RF_SERVICE_YARD", CandidateAllowedBuildables = { "KIT_CROWD_BARRIER", "KIT_EMERGENCY_LIGHT" } },
		},
	},
	AshglassFoundry = {
		MapId = "AshglassFoundry",
		MapVersion = "TBD",
		ManifestStatus = "DesignOnly",
		RuntimeReady = false,
		Pillar = "Monster",
		SurvivalPillar = "MonsterSurvival",
		ThreatArchetypeId = "BREAKER",
		ControllerMode = "EmbodiedHunter",
		ThreatStartMarkerId = "AF_BREAKER_START_FURNACE",
		SurvivorSpawnCandidates = { "AF_SURVIVOR_SPAWN_01", "AF_SURVIVOR_SPAWN_02", "AF_SURVIVOR_SPAWN_03", "AF_SURVIVOR_SPAWN_04", "AF_SURVIVOR_SPAWN_05", "AF_SURVIVOR_SPAWN_06", "AF_SURVIVOR_SPAWN_07", "AF_SURVIVOR_SPAWN_08", "AF_SURVIVOR_SPAWN_09", "AF_SURVIVOR_SPAWN_10", "AF_SURVIVOR_SPAWN_11" },
		ProtectedVolumes = { "AF_SPAWN_PROTECTION_VOLUME", "AF_FIRST_OBJECTIVE_PROTECTION_VOLUME" },
		Regions = { "AF_RECEIVING_YARD", "AF_FURNACE_HALL", "AF_CASTING_FLOOR", "AF_PUMP_COOLING_PLANT", "AF_MAINTENANCE_TUNNEL", "AF_CONTROL_LOFT", "AF_SHIPPING_BAY", "AF_BREAK_ROOM_SHELTER" },
		ExtractionMarkerId = "AF_EXTRACTION_MARKER_01",
		ExtractionReadinessObjectiveId = "AF_EXTRACTION_READY",
		HazardRegionFolder = "HazardZones",
		RequiredObjectives = {
			node("AF_LOCATE_CONTROL_STATION", {}),
			node("AF_STABILIZE_FURNACE", { "AF_LOCATE_CONTROL_STATION" }),
			node("AF_CLEAR_SHIPPING_ROUTE", { "AF_LOCATE_CONTROL_STATION" }),
			node("AF_RELEASE_SHIPPING_GATE", { "AF_STABILIZE_FURNACE", "AF_CLEAR_SHIPPING_ROUTE" }),
			node("AF_EXTRACTION_READY", { "AF_RELEASE_SHIPPING_GATE" }, "FinalEscape"),
		},
		OptionalObjectives = {
			node("AF_RESTORE_SAFETY_LIGHTS", { "AF_LOCATE_CONTROL_STATION" }),
			node("AF_RECOVER_SHIFT_RECORDS", {}),
		},
		Interactions = {
			{ InteractionId = "INT_AF_CONTROL_STATION", TargetStableId = "INT_AF_CONTROL_STATION", IntentType = "Objective", ObjectiveId = "AF_LOCATE_CONTROL_STATION", RegionId = "AF_CONTROL_LOFT", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_AF_FURNACE_STABILIZE", TargetStableId = "INT_AF_FURNACE_STABILIZE", IntentType = "Objective", ObjectiveId = "AF_STABILIZE_FURNACE", RegionId = "AF_FURNACE_HALL", ActionType = "Repair", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_AF_CLEAR_SHIPPING", TargetStableId = "INT_AF_CLEAR_SHIPPING", IntentType = "Objective", ObjectiveId = "AF_CLEAR_SHIPPING_ROUTE", RegionId = "AF_SHIPPING_BAY", ActionType = "Repair", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_AF_SHIPPING_GATE", TargetStableId = "INT_AF_SHIPPING_GATE", IntentType = "Objective", ObjectiveId = "AF_RELEASE_SHIPPING_GATE", RegionId = "AF_SHIPPING_BAY", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "FinalObjective" } },
			{ InteractionId = "INT_AF_SAFETY_LIGHTS", TargetStableId = "INT_AF_SAFETY_LIGHTS", IntentType = "Objective", ObjectiveId = "AF_RESTORE_SAFETY_LIGHTS", RegionId = "AF_CASTING_FLOOR", ActionType = "Repair", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_AF_SHIFT_RECORDS", TargetStableId = "INT_AF_SHIFT_RECORDS", IntentType = "Objective", ObjectiveId = "AF_RECOVER_SHIFT_RECORDS", RegionId = "AF_BREAK_ROOM_SHELTER", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
		},
		ThreatAbilities = { "AF_GROUNDING_BLOW", "AF_RIPPER_CHARGE", "AF_FORGE_LOCK", "AF_TEMPERED_HIDE" },
		HazardZones = {
			{ HazardId = "AF_FURNACE_PERIMETER", RegionId = "AF_FURNACE_HALL", HazardType = "IndustrialHazard" },
			{ HazardId = "AF_SHIPPING_BREACH_FIELD", RegionId = "AF_SHIPPING_BAY", HazardType = "DestructibleRoute" },
		},
		ResourceNodeIds = { "AF_NODE_WOOD_01", "AF_NODE_SCRAP_01", "AF_NODE_METAL_01", "AF_NODE_CLOTH_01", "AF_NODE_MEDICAL_01", "AF_NODE_ELECTRICAL_01", "AF_NODE_FUEL_01" },
		Resources = {
			{ ResourceId = "AF_RECEIVING_SALVAGE", RegionId = "AF_RECEIVING_YARD", ItemIds = { "ITEM_SCRAP", "ITEM_METAL" } },
			{ ResourceId = "AF_FURNACE_COMPONENT_CACHE", RegionId = "AF_FURNACE_HALL", ItemIds = { "ITEM_ELECTRICAL_COMPONENT", "ITEM_FUEL_CELL" } },
			{ ResourceId = "AF_PUMP_REPAIR_CACHE", RegionId = "AF_PUMP_COOLING_PLANT", ItemIds = { "ITEM_REPAIR_KIT", "ITEM_METAL" } },
		},
		ShelterZones = {
			{ ZoneId = "AF_SHELTER_BREAKROOM", RegionId = "AF_BREAK_ROOM_SHELTER", CandidateAllowedBuildables = { "KIT_COOLANT_LINE", "KIT_WORKLIGHT", "KIT_REINFORCED_SHELTER" } },
			{ ZoneId = "AF_SHELTER_CONTROL", RegionId = "AF_CONTROL_LOFT", CandidateAllowedBuildables = { "KIT_FIRE_SUPPRESSION", "KIT_WORKLIGHT" } },
		},
	},
	ForgottenValley = {
		MapId = "ForgottenValley",
		MapVersion = "TBD",
		ManifestStatus = "DesignOnly",
		RuntimeReady = false,
		Pillar = "Disaster",
		SurvivalPillar = "DisasterSurvival",
		ThreatArchetypeId = "TEMPEST",
		ControllerMode = "EnvironmentController",
		ControllerAnchorMarkerId = "FV_CONTROLLER_ANCHOR",
		SurvivorSpawnCandidates = { "FV_SURVIVOR_SPAWN_01", "FV_SURVIVOR_SPAWN_02", "FV_SURVIVOR_SPAWN_03", "FV_SURVIVOR_SPAWN_04", "FV_SURVIVOR_SPAWN_05", "FV_SURVIVOR_SPAWN_06", "FV_SURVIVOR_SPAWN_07", "FV_SURVIVOR_SPAWN_08", "FV_SURVIVOR_SPAWN_09", "FV_SURVIVOR_SPAWN_10", "FV_SURVIVOR_SPAWN_11" },
		ProtectedVolumes = { "FV_SPAWN_PROTECTION_VOLUME", "FV_FIRST_OBJECTIVE_PROTECTION_VOLUME" },
		Regions = { "FV_RESIDENTIAL_DISTRICT", "FV_CIVIC_EMERGENCY_DISTRICT", "FV_UTILITY_DISTRICT", "FV_FLOOD_CORRIDOR", "FV_MOUNTAIN_EVAC_ROUTE", "FV_HIGH_GROUND_SHELTER_ZONES", "FV_UNDERGROUND_SHELTER" },
		ExtractionMarkerId = "FV_EXTRACTION_MARKER_01",
		ExtractionReadinessObjectiveId = "FV_FINAL_EVAC",
		HazardRegionFolder = "HazardZones",
		RequiredObjectives = {
			node("FV_RESTORE_POWER", {}),
			node("FV_RESTORE_COMMS", { "FV_RESTORE_POWER" }),
			node("FV_CLEAR_EVAC_ROUTE", {}),
			node("FV_STAGE_EVACUATION", { "FV_RESTORE_COMMS", "FV_CLEAR_EVAC_ROUTE" }),
			node("FV_FINAL_EVAC", { "FV_STAGE_EVACUATION" }, "FinalEscape"),
		},
		OptionalObjectives = {
			node("FV_RESCUE_SURVIVORS", {}),
			node("FV_RESTORE_BEACONS", { "FV_RESTORE_POWER" }),
		},
		Interactions = {
			{ InteractionId = "INT_FV_POWER_PANEL", TargetStableId = "INT_FV_POWER_PANEL", IntentType = "Objective", ObjectiveId = "FV_RESTORE_POWER", RegionId = "FV_UTILITY_DISTRICT", ActionType = "Repair", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_FV_COMMS_CONSOLE", TargetStableId = "INT_FV_COMMS_CONSOLE", IntentType = "Objective", ObjectiveId = "FV_RESTORE_COMMS", RegionId = "FV_CIVIC_EMERGENCY_DISTRICT", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_FV_ROUTE_DEBRIS", TargetStableId = "INT_FV_ROUTE_DEBRIS", IntentType = "Objective", ObjectiveId = "FV_CLEAR_EVAC_ROUTE", RegionId = "FV_MOUNTAIN_EVAC_ROUTE", ActionType = "Repair", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_FV_EVAC_STAGING", TargetStableId = "INT_FV_EVAC_STAGING", IntentType = "Objective", ObjectiveId = "FV_STAGE_EVACUATION", RegionId = "FV_MOUNTAIN_EVAC_ROUTE", ActionType = "Deliver", AllowedRoles = { "Survivor" }, AllowedPhases = { "FinalObjective" } },
			{ InteractionId = "INT_FV_RESCUE", TargetStableId = "INT_FV_RESCUE", IntentType = "Objective", ObjectiveId = "FV_RESCUE_SURVIVORS", RegionId = "FV_RESIDENTIAL_DISTRICT", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_FV_BEACON", TargetStableId = "INT_FV_BEACON", IntentType = "Objective", ObjectiveId = "FV_RESTORE_BEACONS", RegionId = "FV_CIVIC_EMERGENCY_DISTRICT", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
		},
		ThreatAbilities = { "FV_PRESSURE_FRONT", "FV_FLASH_FLOOD", "FV_GRID_BLACKOUT", "FV_STRUCTURAL_SHOCK" },
		HazardZones = {
			{ HazardId = "FV_FLOOD_CORRIDOR", RegionId = "FV_FLOOD_CORRIDOR", HazardType = "FloodZone", FloodEligible = true },
			{ HazardId = "FV_CIVIC_STORM_FRONT", RegionId = "FV_CIVIC_EMERGENCY_DISTRICT", HazardType = "StormZone", FloodEligible = false },
			{ HazardId = "FV_UTILITY_GRID_ZONE", RegionId = "FV_UTILITY_DISTRICT", HazardType = "PowerGridZone", FloodEligible = false },
		},
		ResourceNodeIds = { "FV_NODE_WOOD_01", "FV_NODE_SCRAP_01", "FV_NODE_METAL_01", "FV_NODE_CLOTH_01", "FV_NODE_FOOD_01", "FV_NODE_MEDICAL_01", "FV_NODE_ELECTRICAL_01", "FV_NODE_FUEL_01" },
		Resources = {
			{ ResourceId = "FV_RESIDENTIAL_SUPPLIES", RegionId = "FV_RESIDENTIAL_DISTRICT", ItemIds = { "ITEM_WOOD", "ITEM_CLOTH", "ITEM_FOOD" } },
			{ ResourceId = "FV_CIVIC_MEDICAL_CACHE", RegionId = "FV_CIVIC_EMERGENCY_DISTRICT", ItemIds = { "ITEM_MEDICAL_SUPPLY" } },
			{ ResourceId = "FV_UTILITY_CACHE", RegionId = "FV_UTILITY_DISTRICT", ItemIds = { "ITEM_ELECTRICAL_COMPONENT", "ITEM_METAL", "ITEM_FUEL_CELL" } },
			{ ResourceId = "FV_FLOOD_CORRIDOR_SALVAGE", RegionId = "FV_FLOOD_CORRIDOR", ItemIds = { "ITEM_WOOD", "ITEM_SCRAP" } },
		},
		ShelterZones = {
			{ ZoneId = "FV_SHELTER_RESIDENTIAL", RegionId = "FV_RESIDENTIAL_DISTRICT", CandidateAllowedBuildables = { "KIT_FLOOD_BARRIER", "KIT_EMERGENCY_LIGHT", "KIT_REINFORCED_SHELTER" } },
			{ ZoneId = "FV_SHELTER_HIGH_GROUND", RegionId = "FV_HIGH_GROUND_SHELTER_ZONES", CandidateAllowedBuildables = { "KIT_SIGNAL_BEACON", "KIT_EMERGENCY_LIGHT", "KIT_REINFORCED_SHELTER" } },
			{ ZoneId = "FV_SHELTER_UNDERGROUND", RegionId = "FV_UNDERGROUND_SHELTER", CandidateAllowedBuildables = { "KIT_FLOOD_BARRIER", "KIT_EMERGENCY_LIGHT", "KIT_REINFORCED_SHELTER" } },
		},
	},
	CinderlineRidge = {
		MapId = "CinderlineRidge",
		MapVersion = "TBD",
		ManifestStatus = "DesignOnly",
		RuntimeReady = false,
		Pillar = "Disaster",
		SurvivalPillar = "DisasterSurvival",
		ThreatArchetypeId = "WILDFIRE",
		ControllerMode = "EnvironmentController",
		ControllerAnchorMarkerId = "CR_CONTROLLER_ANCHOR",
		SurvivorSpawnCandidates = { "CR_SURVIVOR_SPAWN_01", "CR_SURVIVOR_SPAWN_02", "CR_SURVIVOR_SPAWN_03", "CR_SURVIVOR_SPAWN_04", "CR_SURVIVOR_SPAWN_05", "CR_SURVIVOR_SPAWN_06", "CR_SURVIVOR_SPAWN_07", "CR_SURVIVOR_SPAWN_08", "CR_SURVIVOR_SPAWN_09", "CR_SURVIVOR_SPAWN_10", "CR_SURVIVOR_SPAWN_11" },
		ProtectedVolumes = { "CR_SPAWN_PROTECTION_VOLUME", "CR_FIRST_OBJECTIVE_PROTECTION_VOLUME" },
		Regions = { "CR_RANGER_STATION", "CR_WATER_TANK_CREEK", "CR_NORTH_FIREBREAK", "CR_QUARRY", "CR_RIDGE_ROAD", "CR_LOOKOUT", "CR_CAMPGROUND_SHELTER", "CR_EVAC_STAGING" },
		ExtractionMarkerId = "CR_EXTRACTION_MARKER_01",
		ExtractionReadinessObjectiveId = "CR_EXTRACTION_READY",
		HazardRegionFolder = "HazardZones",
		RequiredObjectives = {
			node("CR_RESTORE_WATER_PUMP", {}),
			node("CR_ESTABLISH_FIREBREAK", { "CR_RESTORE_WATER_PUMP" }),
			node("CR_CLEAR_RIDGE_ROUTE", { "CR_RESTORE_WATER_PUMP" }),
			node("CR_SIGNAL_EVACUATION", { "CR_ESTABLISH_FIREBREAK", "CR_CLEAR_RIDGE_ROUTE" }),
			node("CR_EXTRACTION_READY", { "CR_SIGNAL_EVACUATION" }, "FinalEscape"),
		},
		OptionalObjectives = {
			node("CR_RESCUE_CAMPERS", {}),
			node("CR_ACTIVATE_LOOKOUT_BEACON", {}),
		},
		Interactions = {
			{ InteractionId = "INT_CR_WATER_PUMP", TargetStableId = "INT_CR_WATER_PUMP", IntentType = "Objective", ObjectiveId = "CR_RESTORE_WATER_PUMP", RegionId = "CR_WATER_TANK_CREEK", ActionType = "Repair", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_CR_FIREBREAK", TargetStableId = "INT_CR_FIREBREAK", IntentType = "Objective", ObjectiveId = "CR_ESTABLISH_FIREBREAK", RegionId = "CR_NORTH_FIREBREAK", ActionType = "Repair", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_CR_RIDGE_ROUTE", TargetStableId = "INT_CR_RIDGE_ROUTE", IntentType = "Objective", ObjectiveId = "CR_CLEAR_RIDGE_ROUTE", RegionId = "CR_RIDGE_ROAD", ActionType = "Repair", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_CR_EVAC_SIGNAL", TargetStableId = "INT_CR_EVAC_SIGNAL", IntentType = "Objective", ObjectiveId = "CR_SIGNAL_EVACUATION", RegionId = "CR_EVAC_STAGING", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "FinalObjective" } },
			{ InteractionId = "INT_CR_RESCUE_CAMPERS", TargetStableId = "INT_CR_RESCUE_CAMPERS", IntentType = "Objective", ObjectiveId = "CR_RESCUE_CAMPERS", RegionId = "CR_CAMPGROUND_SHELTER", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
			{ InteractionId = "INT_CR_LOOKOUT_BEACON", TargetStableId = "INT_CR_LOOKOUT_BEACON", IntentType = "Objective", ObjectiveId = "CR_ACTIVATE_LOOKOUT_BEACON", RegionId = "CR_LOOKOUT", ActionType = "Interact", AllowedRoles = { "Survivor" }, AllowedPhases = { "Active", "Escalation" } },
		},
		ThreatAbilities = { "CR_WIND_SHIFT", "CR_SPOT_FIRE", "CR_SMOKE_SURGE", "CR_FALLING_TIMBER" },
		HazardZones = {
			{ HazardId = "CR_RANGER_FUEL_ZONE", RegionId = "CR_RANGER_STATION", HazardType = "FuelRegion", FuelLoad = 0.6 },
			{ HazardId = "CR_QUARRY_FUEL_ZONE", RegionId = "CR_QUARRY", HazardType = "FuelRegion", FuelLoad = 0.8 },
			{ HazardId = "CR_RIDGE_FIREBREAK", RegionId = "CR_NORTH_FIREBREAK", HazardType = "Firebreak", FuelLoad = 0, FirebreakActive = true },
		},
		ResourceNodeIds = { "CR_NODE_WOOD_01", "CR_NODE_SCRAP_01", "CR_NODE_METAL_01", "CR_NODE_CLOTH_01", "CR_NODE_FOOD_01", "CR_NODE_MEDICAL_01", "CR_NODE_FUEL_01", "CR_NODE_ELECTRICAL_01" },
		Resources = {
			{ ResourceId = "CR_RANGER_SUPPLY_CACHE", RegionId = "CR_RANGER_STATION", ItemIds = { "ITEM_FOOD", "ITEM_CLOTH", "ITEM_REPAIR_KIT" } },
			{ ResourceId = "CR_WATER_PUMP_COMPONENTS", RegionId = "CR_WATER_TANK_CREEK", ItemIds = { "ITEM_ELECTRICAL_COMPONENT", "ITEM_METAL" } },
			{ ResourceId = "CR_QUARRY_SALVAGE", RegionId = "CR_QUARRY", ItemIds = { "ITEM_WOOD", "ITEM_SCRAP", "ITEM_METAL" } },
		},
		ShelterZones = {
			{ ZoneId = "CR_SHELTER_CAMPGROUND", RegionId = "CR_CAMPGROUND_SHELTER", CandidateAllowedBuildables = { "KIT_SMOKE_FILTER", "KIT_WATER_HOSE", "KIT_REINFORCED_SHELTER" } },
			{ ZoneId = "CR_SHELTER_RANGER", RegionId = "CR_RANGER_STATION", CandidateAllowedBuildables = { "KIT_SMOKE_FILTER", "KIT_EMERGENCY_BEACON" } },
		},
	},
}

local ids = { "AshglassFoundry", "CinderlineRidge", "ForgottenValley", "HollowForest", "RookeryFairgrounds" }
local MapManifestCatalog = {}

function MapManifestCatalog.Get(mapId: string)
	return manifests[mapId]
end

function MapManifestCatalog.GetIds(): {string}
	return table.clone(ids)
end

function MapManifestCatalog.GetAll()
	return table.clone(manifests)
end

return table.freeze(MapManifestCatalog)
