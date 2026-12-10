-- FogConfig (OWNER): the dark map ("fog of war"). Used by StarterPlayerScripts.FogOfWar (client).
-- Places none of our units can see are covered by one flat dark layer (made of cells); seen cells are clear. Sight comes from the same
-- cones as WarServer.VisionService (VisionConfig profiles), sent to clients through Remotes.VisionCones.
return {
	DefaultOn = true,          -- fog on when a player joins (the test button top-right turns it on / off)
	CellSize = 8,              -- studs per cell (smaller = smoother edges; the dark parts are merged per row)
	LayerHeight = 24,          -- the dark layer floats this high above the top of the ground (covers houses, trees)
	LayerThickness = 0.4,
	Margin = 36,               -- extra dark cells around GroundAndTrenches
	Darkness = 0.3,            -- Transparency of an unseen block (0 = black, 1 = invisible)
	Color = Color3.fromRGB(4, 5, 8),
	UpdateEvery = 0.2,         -- seconds between visibility updates (the server sends cones every 0.2 s too)
	RaySpacing = 7,            -- studs between sight rays at the end of a cone (fewer = faster, rougher edges)
	MaxRaysPerCone = 160,
	HideUnseenEnemies = true,  -- enemies that are not Spotted are invisible while the fog is on
}
