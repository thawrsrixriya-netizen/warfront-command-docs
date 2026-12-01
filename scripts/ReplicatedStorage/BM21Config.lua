-- ReplicatedStorage.BM21Config: BM-21 rocket artillery (server: WarServer.BM21Rockets; effects: CombatFXClient).
-- Built by the owner (Claude) on 2026-12-01 at the owner's request; the BM-21 itself is the friend's unit.
return {
	Range = 500,          -- studs, max firing distance (flat)
	MinRange = 0,
	BlastRadius = 30,     -- studs, AOE of each rocket
	Damage = 75,          -- per rocket, to every enemy inside the blast
	Interval = 0.75,      -- seconds between rockets
	Rockets = 40,         -- per load
	Reload = 400,         -- seconds to reload when all 40 are gone
	SettleTime = 10,      -- must stand still this long before turning the launcher and firing
	AimTolerance = 3,     -- degrees: the launcher must point at the target before it fires
	RetargetInterval = 0.5, -- seconds between "where are the most enemies?" checks
	MissChance = 0.75,    -- 75% of rockets land off the aim point ...
	MissRadius = 50,      -- ... somewhere 0-50 studs away (random); the rest land on it
	FlightMin = 1,        -- seconds in the air at 0 studs ...
	FlightMax = 6,        -- ... and at max range (linear in between): far targets have time to move
	LaunchHeight = 3.5,   -- studs above the hull centre (server start point; clients use the Launcher model)
	ArcHeight = 0.25,     -- visual arc top = distance x this (clamped 10..120 studs)
}
