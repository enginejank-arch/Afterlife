--!strict
-- Ruined Season | Cosmetic catalog contract.
-- Entries remain empty until final assets, approved grants, and real Creator Hub IDs exist.

local categories = {
	{ Id = "Featured", DisplayName = "Featured" },
	{ Id = "Survivors", DisplayName = "Survivors" },
	{ Id = "Threats", DisplayName = "Threats" },
	{ Id = "Emotes", DisplayName = "Emotes & Gestures" },
	{ Id = "Profiles", DisplayName = "Profiles" },
	{ Id = "Bundles", DisplayName = "Bundles" },
	{ Id = "Owned", DisplayName = "Owned" },
}

local equipSlots = {
	SurvivorOutfit = true,
	ThreatAppearance = true,
	LobbyEmote = true,
	ProfileBanner = true,
}

return table.freeze({
	Version = 1,
	CommerceEnabled = false, -- Enable only after receipt/entitlement integrity and product QA gates pass.
	Categories = table.freeze(categories),
	EquipSlots = table.freeze(equipSlots),

	-- CosmeticId -> immutable definition.
	-- Do not add an Active paid item until its real platform ID, grant version,
	-- approved asset, compatibility and support policy are recorded.
	Items = table.freeze({}),
})
