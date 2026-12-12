-- ReplicatedStorage.EngineerConfig  (ModuleScript, OWNER 2026-12-12)
-- Engineer unit: one placement = a research depot + 6 engineers. Units inside the depot are upgraded fast,
-- units near the engineers (who can walk anywhere) are upgraded slower. Server: ServerScriptService.EngineerServer,
-- client: StarterPlayerScripts.EngineerControls. ALL NUMBERS ARE PROPOSALS (owner said "propose"), change freely.
return {
	MaxPerPlayer = 1,          -- engineer units (depot + team) per player. PROPOSED
	Engineers = 6,
	EngineerHealth = 60,       -- PROPOSED; enemies cannot hit engineers yet
	EngineerSpeed = 6,         -- studs / s (infantry runs 7). PROPOSED
	EngineerSize = Vector3.new(1.1, 2.5, 0.8), -- plain block until a model exists
	EngineerSpacing = 3,       -- formation gap
	EngineerRadius = 15,       -- units this close to the engineer team centre are upgraded (slow rate). PROPOSED
	Depot = {
		Size = Vector3.new(14, 8, 20), -- width, height, length; open front and back so vehicles drive through. PROPOSED
		Health = 800,          -- PROPOSED; enemies cannot hit the depot yet
		Margin = 1,            -- a unit counts as inside when its centre is within the floor + this
	},
	-- Which unit gets which upgrade, how many levels, and how fast.
	-- Key = unit kind: BMP / T72 / BM21 (vehicle VehicleType, BMP has none) and Infantry / Sniper (soldiers).
	-- PerLevel = +damage per level (0.15 = +15 %). DepotTime / EngineerTime = seconds for one level.
	-- Only "Damage" exists for now; Health / VisionRange / VisionAngle come later in the same shape.
	Upgrades = {
		Damage = {
			BMP = { Max = 3, PerLevel = 0.15, DepotTime = 8, EngineerTime = 24 },
			T72 = { Max = 3, PerLevel = 0.10, DepotTime = 10, EngineerTime = 30 },
			BM21 = { Max = 2, PerLevel = 0.15, DepotTime = 10, EngineerTime = 30 },
			Infantry = { Max = 3, PerLevel = 0.10, DepotTime = 6, EngineerTime = 18 },
			Sniper = { Max = 2, PerLevel = 0.15, DepotTime = 6, EngineerTime = 18 },
		},
	},
	UpgradeOrder = { "Damage" }, -- when a unit has several upgrades left, they are done in this order
}
