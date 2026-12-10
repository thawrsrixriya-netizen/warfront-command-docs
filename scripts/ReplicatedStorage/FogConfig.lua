-- FogConfig (OWNER): the dark map ("fog of war"). Used by StarterPlayerScripts.FogOfWar (client).
-- Places none of our units can see get a thin dark shade lying on the ground (like a cloud shadow); seen places are
-- clear. Sight comes from the same cones as WarServer.VisionService (VisionConfig profiles), sent to clients through
-- Remotes.VisionCones.
return {
	DefaultOn = true,          -- fog on when a player joins (the test button top-right turns it on / off)
	CellSize = 4,              -- studs per cell (smaller = smoother edges, more work)
	ChunkCells = 16,           -- cells per chunk side; only chunks whose seen cells changed are redrawn
	Margin = 24,               -- extra cells around GroundAndTrenches
	Darkness = 0.55,           -- Transparency of the shade (0 = black, 1 = invisible); 0.55 = thin shadow
	Color = Color3.fromRGB(0, 0, 0),
	Lift = 0.18,               -- shade floats this much above the ground (no flicker)
	Thickness = 0.08,
	HeightStep = 0.5,          -- ground heights are rounded to this so neighbour cells can be merged into one part
	UpdateEvery = 0.2,         -- seconds between visibility updates (the server sends cones every 0.2 s too)
	RaySpacing = 4,            -- studs between sight rays at the end of a cone (fewer = faster, rougher edges)
	MaxRaysPerCone = 200,
	HideUnseenEnemies = true,  -- enemies that are not Spotted are invisible while the fog is on
}
