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
	-- home page background = the live 3D map seen through this camera (Grad rocket scene). Eye = camera position,
	-- Look = point it looks at, FOV in degrees; Yaw / Pitch = degrees the view turns toward the mouse, Slide = studs.
	HomeCamera = { Eye = Vector3.new(11, 4.5, -1510), Look = Vector3.new(-6, 7.5, -1542), FOV = 62, Yaw = 2.5, Pitch = 1.5, Slide = 0.6 },
}
