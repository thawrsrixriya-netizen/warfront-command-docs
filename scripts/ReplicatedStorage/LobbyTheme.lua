-- ReplicatedStorage.LobbyTheme  (ModuleScript, OWNER)
-- One colour theme for every lobby screen: "field ops" = charcoal panels, thin white lines, white bold text,
-- sand/khaki accent for hover, selected and main buttons (START, NEXT). Red only for warnings.
local rgb = Color3.fromRGB
return {
	Bg = rgb(16, 17, 19),          -- page background
	Panel = rgb(26, 28, 31),       -- panels / columns
	PanelHi = rgb(40, 43, 47),     -- lighter panel (gradients, hover)
	Button = rgb(6, 7, 8),         -- menu buttons (black)
	Slot = rgb(20, 21, 24), SlotBox = rgb(34, 36, 40), SlotFull = rgb(50, 53, 57),
	Line = rgb(232, 232, 228),     -- the thin white lines
	LineDim = rgb(110, 112, 115),
	Accent = rgb(214, 192, 130),   -- sand: hover / selected
	AccentSoft = rgb(232, 216, 168),
	AccentA = rgb(176, 154, 96), AccentB = rgb(108, 93, 54), -- main button gradient (START, NEXT)
	Text = rgb(244, 244, 240),
	Muted = rgb(138, 140, 143),
	Danger = rgb(220, 72, 60),
	Ok = rgb(120, 205, 125),
	Font = Enum.Font.GothamBlack,
	FontBold = Enum.Font.GothamBold,
	-- Colours used by EVERY lobby page (home, PLAY map, SQUAD). Since 2026-12-03 (v666): GOLD + WHITE + BLACK -
	-- black backgrounds, gold as the main colour (lines, contour lines, labels, corner marks), white thin edges,
	-- bright gold fill for the main action (PLAY / NEXT / START) and the selected item.
	-- Key names are kept from the first (cyan/orange) version so the pages need no renames:
	--   Cyan = main gold, CyanDim = dark gold, Orange = bright gold (main action / selected), Edge = white edges.
	-- Change a colour here and all three pages follow. (The keys above stay for other scripts, e.g. BM21RocketHUD.)
	Hud = {
		Bg = rgb(8, 8, 9), BgB = rgb(20, 19, 17),
		Sea = rgb(11, 11, 12), Land = rgb(25, 23, 19),
		Contour = rgb(190, 160, 92), Coast = rgb(240, 234, 218), Depth = rgb(85, 74, 50),
		Grid = rgb(140, 124, 88), River = rgb(200, 196, 184), Road = rgb(176, 160, 122),
		Cyan = rgb(218, 184, 104), CyanDim = rgb(112, 96, 62),
		Orange = rgb(236, 196, 110), OrangeHi = rgb(250, 224, 156), OrangeDim = rgb(130, 104, 56),
		Edge = rgb(236, 234, 228),
		Panel = rgb(13, 13, 14), PanelHi = rgb(28, 26, 22), Slot = rgb(17, 17, 18), SlotFull = rgb(34, 31, 25),
		Text = rgb(246, 244, 238), Muted = rgb(138, 134, 124), Ok = rgb(120, 205, 125),
		Unit = rgb(120, 180, 235), Skill = rgb(236, 140, 70), Defense = rgb(130, 205, 120),
	},
	-- home page background = the live 3D map seen through this camera (Grad rocket scene). Eye = camera position,
	-- Look = point it looks at, FOV in degrees; Yaw / Pitch = degrees the view turns toward the mouse, Slide = studs.
	HomeCamera = { Eye = Vector3.new(11, 4.5, -1510), Look = Vector3.new(-6, 7.5, -1542), FOV = 62, Yaw = 2.5, Pitch = 1.5, Slide = 0.6 },
}
