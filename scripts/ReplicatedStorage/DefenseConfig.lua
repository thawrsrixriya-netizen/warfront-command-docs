-- ReplicatedStorage.DefenseConfig  (ModuleScript, OWNER)
-- Numbers for defenses (sandbags now; HMG / AA later) and the static enemy rifleman.
return {
	Sandbag = {
		PartName = "Sandbag",   -- every BasePart with this name in Workspace is a sandbag (the friend's map props)
		LinkDistance = 1.6,     -- bags closer than this belong to the same wall
		HealthPerBag = 20,      -- wall health = number of bags x this
		MinHealth = 100,        -- but never less than this
		CoverDistance = 8,      -- a unit up to this far behind a wall cannot be hit through it
		BagHitRadius = 0.9,     -- how close the shot line must pass a bag to count as blocked
		CoverHeight = 4,        -- bag and unit must be at about the same height (studs)
		BreakCleanup = 4,       -- seconds the broken bags lie on the ground before they vanish
		-- Whole-wall sandbag meshes (one part = one wall), e.g. the curved walls placed in the map
		MeshIds = { "rbxassetid://9902447754" },
		MeshWallHealth = 300,
	},
	-- Defences the player buys in the SHOP and places (price: EconomyConfig.Defenses)
	-- Heavy machine gun nest (owner 2026-12-03). Server: WarServer.HMGService. A soldier mans it with G.
	HMG = {
		Range = 250,        -- weapon range
		Damage = 20,        -- per shot, single target
		Interval = 0.6,     -- seconds between shots
		Magazine = 200,
		Reload = 10,        -- seconds
		Arc = 100,          -- firing / sight cone centred on the gun (degrees)
		Swivel = 30,        -- the gun turns at most this far left / right of the nest front
		TurnSpeed = 60,     -- degrees per second
		ManualTurnSpeed = 40, -- Q / E while the nest is selected
		Vision = { Angle = 100, Range = 90 },
		Zoom = { Angle = 20, Range = 220 },
		EyeHeight = 1.4,
	},
	Placeable = {
		Sandbags = { Name = "SANDBAGS", Template = "Sandbags", Health = 300, MaxPerPlayer = 20 },
		HMG = { Name = "HEAVY MG", Template = "HMG", Health = 300, MaxPerPlayer = 5 }, -- sandbag front (health) + MG 131; needs 1 soldier (G)
	},
	EnemyRifleman = {
		Tag = "EnemyShooter",   -- CollectionService tag on the bot model (copy the model to add more)
		Health = 100,
		Range = 130,            -- = our infantry sight range, so our soldiers can see who shoots them
		Damage = 12,            -- same as our AK-74
		TurnSpeed = 240,        -- degrees per second
		Reaction = 0.4,         -- seconds before the first shot at a new target
		ShotMin = 0.45, ShotMax = 0.95,  -- seconds between shots (semi-auto, like our infantry)
		BurstMin = 4, BurstMax = 7,      -- shots before a short pause
		PauseMin = 0.8, PauseMax = 1.6,
		Magazine = 30,
		Reload = 2.5,
		RemoveAfterDeath = 3,
	},
}
