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
	-- "Tactical HUD" colours used by EVERY lobby page (home, PLAY map, SQUAD) since 2026-12-03 (option A):
	-- dark navy, cyan lines, orange = main action (PLAY / NEXT / START), selected item and warnings.
	-- Change a colour here and all three pages follow. (The keys above stay for other scripts, e.g. BM21RocketHUD.)
	Hud = {
		Bg = rgb(6, 15, 23), BgB = rgb(10, 24, 35),
		Sea = rgb(8, 20, 30), Land = rgb(12, 33, 46),
		Contour = rgb(58, 176, 198), Coast = rgb(130, 230, 244), Depth = rgb(38, 104, 124),
		Grid = rgb(54, 136, 156), River = rgb(70, 140, 214), Road = rgb(110, 184, 200),
		Cyan = rgb(98, 216, 234), CyanDim = rgb(44, 108, 126),
		Orange = rgb(244, 112, 56), OrangeHi = rgb(255, 150, 96), OrangeDim = rgb(140, 66, 38),
		Panel = rgb(8, 21, 31), PanelHi = rgb(15, 35, 49), Slot = rgb(11, 27, 39), SlotFull = rgb(18, 42, 58),
		Text = rgb(222, 244, 248), Muted = rgb(100, 138, 148), Ok = rgb(110, 230, 150),
		Unit = rgb(86, 170, 244), Skill = rgb(244, 112, 56), Defense = rgb(120, 220, 140),
	},
	-- home page background = the live 3D map seen through this camera (Grad rocket scene). Eye = camera position,
	-- Look = point it looks at, FOV in degrees; Yaw / Pitch = degrees the view turns toward the mouse, Slide = studs.
	HomeCamera = { Eye = Vector3.new(11, 4.5, -1510), Look = Vector3.new(-6, 7.5, -1542), FOV = 62, Yaw = 2.5, Pitch = 1.5, Slide = 0.6 },
}
