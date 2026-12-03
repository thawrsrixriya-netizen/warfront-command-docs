-- SquadScreen (client, owner): lobby screen after PLAY -> map -> NEXT. "Tactical HUD" style (2026-12-03), same look
-- as the PLAY map screen: dark navy, cyan lines, orange for the main action / selected / warnings.
--   top: title + target place, PLAYER 2 "+" box (soon), the player's avatar (OPERATOR), a BRIEFING readout
--        (target, difficulty, units, loadout) and START (orange when at least one unit is equipped) + BACK.
--   bottom: difficulty (EASY/NORMAL/HARD/NIGHTMARE) | UNIT slots 1-6 | SKILL slots 1-3 + DEFENSE slots 1-4 |
--        the player's items (from the shop) with tabs UNITS / SKILLS / DEFENSE, a details strip and loadout points.
-- Click a card to see it and equip/unequip it; click a filled slot to empty it; click an empty "+" slot to jump
-- to that kind's tab (with a press animation). Units cost loadout points.
-- PLACEHOLDER: state is local only (nothing saved, no shop yet). Data: ReplicatedStorage.LobbyItemsConfig.
-- API: local s = SquadScreen.new(parentGui, onBack, onStart); s.Open(location); s.Close(); s.State()
-- onStart(state) runs when START is pressed with at least one unit in the loadout.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Items = require(ReplicatedStorage:WaitForChild("LobbyItemsConfig"))
local player = Players.LocalPlayer

local rgb = Color3.fromRGB
local C = {
	Bg = rgb(6, 15, 23), BgB = rgb(10, 24, 35),
	Panel = rgb(8, 21, 31), PanelHi = rgb(15, 35, 49), Slot = rgb(11, 27, 39), SlotFull = rgb(18, 42, 58),
	Cyan = rgb(98, 216, 234), CyanDim = rgb(44, 108, 126), Grid = rgb(54, 136, 156),
	Orange = rgb(244, 112, 56), OrangeDim = rgb(140, 66, 38),
	Text = rgb(222, 244, 248), Muted = rgb(100, 138, 148), Ok = rgb(110, 230, 150),
	Unit = rgb(86, 170, 244), Skill = rgb(244, 112, 56), Defense = rgb(120, 220, 140),
}
local KIND_COLOR = { Unit = C.Unit, Skill = C.Skill, Defense = C.Defense }
local MONO = Enum.Font.Code
local HOVER = C.Text -- hover edge colour

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function tween(o, t, props, style)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
local function label(parent, props)
	local l = new("TextLabel", { BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextColor3 = C.Text, TextSize = 14 }, parent)
	for k, v in pairs(props) do
		l[k] = v
	end
	return l
end
local function stroke(p, color, transparency, thickness)
	return new("UIStroke", { Color = color or C.Cyan, Transparency = transparency or 0.45, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end
local function brackets(p, color, len, thick, out)
	out = out or 0
	for _, c in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
		local ax, ay = c[1], c[2]
		local px, py = ax == 0 and -out or out, ay == 0 and -out or out
		new("Frame", { AnchorPoint = Vector2.new(ax, ay), Position = UDim2.new(ax, px, ay, py), Size = UDim2.fromOffset(len, thick), BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 6 }, p)
		new("Frame", { AnchorPoint = Vector2.new(ax, ay), Position = UDim2.new(ax, px, ay, py), Size = UDim2.fromOffset(thick, len), BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 6 }, p)
	end
end
local function hatch(parent, props, color, transparency)
	props.BackgroundColor3 = props.BackgroundColor3 or color
	props.BackgroundTransparency = props.BackgroundTransparency or 0.85
	props.BorderSizePixel = 0
	props.ClipsDescendants = true
	local box = new("Frame", props, parent)
	for i = -4, 40 do
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, i * 9, 0.5, 0), Size = UDim2.new(0, 3, 4, 0), Rotation = 40, BackgroundColor3 = color, BackgroundTransparency = transparency or 0.1, BorderSizePixel = 0 }, box)
	end
	return box
end
-- small mono heading with a line and an orange tick
local function header(parent, text, props)
	local h = new("Frame", { Name = "Header", Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
	for k, v in pairs(props or {}) do
		h[k] = v
	end
	label(h, { Size = UDim2.new(1, 0, 0, 14), Font = MONO, TextSize = 13, TextColor3 = C.Cyan, TextXAlignment = Enum.TextXAlignment.Left, Text = text })
	new("Frame", { Position = UDim2.fromOffset(0, 17), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.CyanDim, BorderSizePixel = 0 }, h)
	new("Frame", { Position = UDim2.fromOffset(0, 16), Size = UDim2.fromOffset(24, 3), BackgroundColor3 = C.Orange, BorderSizePixel = 0 }, h)
	return h
end

-- hover for every clickable box: the box's own edge turns white and a soft cyan glow fades in. A stroke's normal
-- colour is kept in its "Base" attribute (refreshAll writes it) and is restored when the mouse leaves.
local function addHover(button, mainStroke)
	local glow = new("UIStroke", { Name = "HoverGlow", Color = C.Cyan, Thickness = 5, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, button)
	button.MouseEnter:Connect(function()
		button:SetAttribute("Hovered", true)
		if mainStroke then
			mainStroke.Color = HOVER
		end
		tween(glow, 0.12, { Transparency = 0.7 })
	end)
	button.MouseLeave:Connect(function()
		button:SetAttribute("Hovered", false)
		if mainStroke then
			mainStroke.Color = mainStroke:GetAttribute("Base") or mainStroke.Color
		end
		tween(glow, 0.18, { Transparency = 1 })
	end)
	return glow
end

local byId = {}
for _, it in ipairs(Items.Items) do
	byId[it.Id] = it
end

local SquadScreen = {}

function SquadScreen.new(parentGui, onBack, onStart)
	local root = new("Frame", { Name = "SquadScreen", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false, ZIndex = 2 }, parentGui)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.BgB, C.Bg) }, root)
	-- faint background grid
	local bgGrid = new("Frame", { Name = "BgGrid", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, root)
	for i = 1, 19 do
		new("Frame", { Position = UDim2.fromScale(i / 20, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = C.Grid, BackgroundTransparency = 0.93, BorderSizePixel = 0 }, bgGrid)
	end
	for i = 1, 11 do
		new("Frame", { Position = UDim2.fromScale(0, i / 12), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.Grid, BackgroundTransparency = 0.93, BorderSizePixel = 0 }, bgGrid)
	end

	-- state (local placeholder)
	local state = { Difficulty = Items.DefaultDifficulty, Units = {}, Skills = {}, Defense = {}, Location = nil }
	local selectedItem

	------------------------------------------------------------ top bar
	local TOP = 92
	local top = new("Frame", { Name = "TopBar", Size = UDim2.new(1, 0, 0, TOP), BackgroundTransparency = 1 }, root)
	label(top, { Name = "Title", Position = UDim2.fromOffset(24, 16), Size = UDim2.fromOffset(200, 40), Font = Enum.Font.GothamBlack, TextSize = 36, TextXAlignment = Enum.TextXAlignment.Left, Text = "SQUAD" })
	label(top, { Name = "Sub", Position = UDim2.fromOffset(168, 22), Size = UDim2.fromOffset(500, 14), Font = MONO, TextSize = 13, TextColor3 = C.Cyan, TextXAlignment = Enum.TextXAlignment.Left, Text = "DEPLOYMENT  //  LOADOUT" })
	local locLabel = label(top, { Name = "Location", Position = UDim2.fromOffset(168, 38), Size = UDim2.fromOffset(500, 14), Font = MONO, TextSize = 12, TextColor3 = C.Orange, TextXAlignment = Enum.TextXAlignment.Left, Text = "" })
	hatch(top, { Name = "Hatch", Position = UDim2.fromOffset(460, 30), Size = UDim2.fromOffset(120, 12) }, C.Orange, 0.15)
	new("Frame", { Name = "Rule", Position = UDim2.new(0, 24, 0, TOP - 14), Size = UDim2.new(1, -48, 0, 1), BackgroundColor3 = C.CyanDim, BorderSizePixel = 0 }, top)
	new("Frame", { Name = "RuleAccent", Position = UDim2.new(0, 24, 0, TOP - 15), Size = UDim2.fromOffset(90, 3), BackgroundColor3 = C.Cyan, BorderSizePixel = 0 }, top)
	local back = new("TextButton", { Name = "Back", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -24, 0, 18), Size = UDim2.fromOffset(150, 44), BackgroundColor3 = C.Panel, BorderSizePixel = 0, Font = Enum.Font.GothamBlack, TextSize = 20, TextColor3 = C.Text, Text = "BACK", AutoButtonColor = false, ZIndex = 5 }, root)
	local backStroke = stroke(back, C.Cyan, 0.3)
	brackets(back, C.Cyan, 8, 2, 3)
	back.MouseEnter:Connect(function()
		tween(back, 0.12, { BackgroundColor3 = C.PanelHi })
		tween(backStroke, 0.12, { Transparency = 0, Thickness = 2 })
	end)
	back.MouseLeave:Connect(function()
		tween(back, 0.12, { BackgroundColor3 = C.Panel })
		tween(backStroke, 0.12, { Transparency = 0.3, Thickness = 1 })
	end)
	back.Activated:Connect(function()
		if onBack then
			onBack()
		end
	end)

	------------------------------------------------------------ upper area: player 2, operator (avatar), briefing + START
	local upper = new("Frame", { Name = "Upper", Position = UDim2.new(0, 24, 0, TOP), Size = UDim2.new(1, -48, 0.52, -TOP - 12), BackgroundTransparency = 1 }, root)
	local charBox = new("Frame", { Name = "Character", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.new(0, 240, 1, 0), BackgroundColor3 = C.Panel, BorderSizePixel = 0, ClipsDescendants = true }, upper)
	stroke(charBox, C.Cyan, 0.45)
	brackets(charBox, C.Cyan, 14, 2, 0)
	local charHead = new("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundColor3 = C.PanelHi, BorderSizePixel = 0 }, charBox)
	label(charHead, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, 0), Font = MONO, TextSize = 12, TextColor3 = C.Cyan, TextXAlignment = Enum.TextXAlignment.Left, Text = "OPERATOR" })
	label(charHead, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, 0), Font = MONO, TextSize = 12, TextColor3 = C.Ok, TextXAlignment = Enum.TextXAlignment.Right, Text = "\u{25CF} READY" })
	local avatar = new("ImageLabel", { Name = "Avatar", Position = UDim2.fromOffset(6, 30), Size = UDim2.new(1, -12, 1, -64), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = "" }, charBox)
	label(charBox, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -12, 0, 20), Font = Enum.Font.GothamBlack, TextSize = 15, Text = string.upper(player.DisplayName) })
	local charScan = new("Frame", { Name = "Scan", Size = UDim2.new(1, 0, 0, 60), BackgroundColor3 = C.Cyan, BorderSizePixel = 0 }, charBox)
	new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.9, 0.88), NumberSequenceKeypoint.new(1, 0.6) }) }, charScan)
	task.spawn(function()
		local ok, img = pcall(function()
			return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.AvatarThumbnail, Enum.ThumbnailSize.Size420x420)
		end)
		if ok then
			avatar.Image = img
		end
	end)

	local p2 = new("TextButton", { Name = "Player2", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0.5, -150, 0.45, 0), Size = UDim2.fromOffset(84, 84), BackgroundColor3 = C.Panel, BorderSizePixel = 0, Font = Enum.Font.GothamBlack, TextSize = 40, TextColor3 = C.Cyan, Text = "+", AutoButtonColor = false }, upper)
	local p2Stroke = stroke(p2, C.Cyan, 0.4)
	p2Stroke:SetAttribute("Base", C.Cyan)
	brackets(p2, C.Cyan, 10, 2, 3)
	addHover(p2, p2Stroke)
	label(upper, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, -192, 0.45, 50), Size = UDim2.fromOffset(160, 18), TextSize = 14, Text = "PLAYER 2" })
	label(upper, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, -192, 0.45, 68), Size = UDim2.fromOffset(160, 14), Font = MONO, TextSize = 12, TextColor3 = C.Muted, Text = "INVITE - SOON" })

	-- briefing (real numbers) above START
	local brief = new("Frame", { Name = "Briefing", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.new(0, 320, 1, -96), BackgroundColor3 = C.Panel, BackgroundTransparency = 0.1, BorderSizePixel = 0 }, upper)
	stroke(brief, C.Cyan, 0.5)
	local briefHead = new("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = C.PanelHi, BorderSizePixel = 0 }, brief)
	hatch(briefHead, { Size = UDim2.fromOffset(32, 26), BackgroundTransparency = 0.6 }, C.Orange, 0.2)
	label(briefHead, { Position = UDim2.fromOffset(42, 0), Size = UDim2.new(1, -52, 1, 0), Font = MONO, TextSize = 13, TextColor3 = C.Cyan, TextXAlignment = Enum.TextXAlignment.Left, Text = "BRIEFING" })
	local briefRows = {}
	for i, key in ipairs({ "TARGET", "DIFFICULTY", "UNITS", "SKILLS", "DEFENSE", "LOADOUT" }) do
		local y = 32 + (i - 1) * 20
		label(brief, { Position = UDim2.fromOffset(12, y), Size = UDim2.fromOffset(110, 18), Font = MONO, TextSize = 13, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Left, Text = key })
		briefRows[key] = label(brief, { Position = UDim2.fromOffset(120, y), Size = UDim2.new(1, -132, 0, 18), Font = MONO, TextSize = 13, TextColor3 = C.Text, TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd, Text = "--" })
	end

	------------------------------------------------------------ START
	local start = new("TextButton", { Name = "Start", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 0, 1, 0), Size = UDim2.fromOffset(320, 84), BackgroundColor3 = C.Orange, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, upper)
	local startStroke = stroke(start, C.Orange, 0, 1)
	brackets(start, C.Orange, 12, 2, 4)
	local startScale = new("UIScale", {}, start)
	local startText = label(start, { Size = UDim2.new(1, 0, 1, -16), Font = Enum.Font.GothamBlack, TextSize = 38, TextColor3 = C.Bg, Text = "START  \u{00BB}" })
	local startHint = label(start, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, 0, 0, 14), Font = MONO, TextSize = 12, TextColor3 = C.Bg, Text = "" })
	start.MouseEnter:Connect(function()
		tween(startScale, 0.14, { Scale = #state.Units > 0 and 1.04 or 1 })
	end)
	start.MouseLeave:Connect(function()
		tween(startScale, 0.14, { Scale = 1 })
	end)
	local starting = false
	start.Activated:Connect(function()
		if starting or #state.Units == 0 then
			return
		end
		starting = true
		startScale.Scale = 0.92
		tween(startScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		if onStart then
			onStart(state)
		end
		task.delay(1, function()
			starting = false
		end)
	end)

	------------------------------------------------------------ bottom area
	local bottom = new("Frame", { Name = "Bottom", Position = UDim2.new(0, 24, 0.52, 0), Size = UDim2.new(1, -48, 0.48, -20), BackgroundTransparency = 1 }, root)
	local HEAD = 24
	local function column(name, x, w, heading)
		local col = new("Frame", { Name = name, Position = UDim2.fromScale(x, 0), Size = UDim2.new(w, -12, 1, 0), BackgroundTransparency = 1 }, bottom)
		if heading then
			header(col, heading)
		end
		return col
	end

	local refreshAll -- forward (used by difficulty, slots, cards)
	-- difficulty
	local diffCol = column("Difficulty", 0, 0.17, "DIFFICULTY")
	local diffButtons = {}
	local function refreshDifficulty()
		for id, d in pairs(diffButtons) do
			local on = id == state.Difficulty
			d.Stroke.Color = on and C.Orange or C.Cyan
			d.Stroke:SetAttribute("Base", d.Stroke.Color)
			d.Stroke.Transparency = on and 0 or 0.6
			d.Title.TextColor3 = on and C.Orange or C.Text
			d.Button.BackgroundColor3 = on and C.PanelHi or C.Panel
			d.Tick.Visible = on
		end
	end
	local nd = #Items.Difficulties
	for i, d in ipairs(Items.Difficulties) do
		local b = new("TextButton", { Name = d.Id, Text = "", AutoButtonColor = false, Position = UDim2.new(0, 0, (i - 1) / nd, HEAD + 4 - (i - 1) * (HEAD + 4) / nd), Size = UDim2.new(1, 0, 1 / nd, -(HEAD + 4) / nd - 6), BackgroundColor3 = C.Panel, BorderSizePixel = 0 }, diffCol)
		local st = stroke(b, C.Cyan, 0.6)
		addHover(b, st)
		local tick = new("Frame", { Name = "Tick", Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = C.Orange, BorderSizePixel = 0, Visible = false }, b)
		local t = label(b, { Size = UDim2.new(1, 0, 0.7, 0), Font = Enum.Font.GothamBlack, TextSize = 22, Text = d.Label })
		label(b, { Position = UDim2.fromScale(0, 0.6), Size = UDim2.new(1, 0, 0.3, 0), Font = MONO, TextSize = 12, TextColor3 = C.Muted, Text = d.Waves .. " WAVES" })
		diffButtons[d.Id] = { Button = b, Stroke = st, Title = t, Tick = tick }
		b.Activated:Connect(function()
			state.Difficulty = d.Id
			refreshDifficulty()
			if refreshAll then
				refreshAll()
			end
		end)
	end

	-- slots
	local slotFrames = { Unit = {}, Skill = {}, Defense = {} }
	local listFor = { Unit = state.Units, Skill = state.Skills, Defense = state.Defense }
	local currentTab = "Unit"
	local focusItems -- forward: flashes the items box
	local function pressAnim(button)
		local sc = button:FindFirstChildOfClass("UIScale") or new("UIScale", {}, button)
		sc.Scale = 0.9
		tween(sc, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	local function makeSlot(parent, kind, index, pos, size)
		local b = new("TextButton", { Name = kind .. index, Text = "", AutoButtonColor = false, Position = pos, Size = size, BackgroundColor3 = C.Slot, BorderSizePixel = 0 }, parent)
		local st = stroke(b, C.CyanDim, 0.1, 1)
		addHover(b, st)
		local num = new("Frame", { Name = "Number", Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(22, 18), BackgroundColor3 = C.Cyan, BorderSizePixel = 0, ZIndex = 3 }, b)
		label(num, { Size = UDim2.fromScale(1, 1), Font = MONO, TextSize = 13, TextColor3 = C.Bg, ZIndex = 3, Text = tostring(index) })
		local bar = new("Frame", { Name = "KindBar", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = KIND_COLOR[kind], BorderSizePixel = 0, Visible = false }, b)
		local name = label(b, { Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBlack, TextSize = 18, Text = "+" })
		local extra = label(b, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -8, 1, -3), Size = UDim2.fromOffset(50, 13), Font = MONO, TextSize = 11, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })
		slotFrames[kind][index] = { Button = b, Stroke = st, Name = name, Extra = extra, Bar = bar }
		b.Activated:Connect(function()
			pressAnim(b)
			local list = listFor[kind]
			local id = list[index]
			if id then
				table.remove(list, index) -- empty the slot (later slots move up)
				selectedItem = byId[id]
			else
				currentTab = kind -- empty "+": jump straight to that kind's items
				if focusItems then
					focusItems()
				end
			end
			refreshAll()
		end)
	end

	local unitCol = column("Units", 0.17, 0.11, "UNIT")
	for i = 1, Items.UnitSlots do
		makeSlot(unitCol, "Unit", i, UDim2.new(0, 0, (i - 1) / Items.UnitSlots, HEAD + 4 - (i - 1) * (HEAD + 4) / Items.UnitSlots), UDim2.new(1, 0, 1 / Items.UnitSlots, -(HEAD + 4) / Items.UnitSlots - 8))
	end
	local skillCol = column("Skills", 0.28, 0.14, "SKILL")
	local nS, nD = Items.SkillSlots, Items.DefenseSlots
	local rows = nS + nD
	local SUB = 24
	local avail = function(i)
		return UDim2.new(0, 0, (i - 1) / rows, HEAD + 4 - (i - 1) * (HEAD + 4 + SUB) / rows)
	end
	local rowSize = UDim2.new(1, 0, 1 / rows, -(HEAD + 4 + SUB) / rows - 7)
	for i = 1, nS do
		makeSlot(skillCol, "Skill", i, avail(i), rowSize)
	end
	header(skillCol, "DEFENSE", { Position = UDim2.new(0, 0, nS / rows, HEAD + 4 - nS * (HEAD + 4 + SUB) / rows) })
	for i = 1, nD do
		local p = avail(nS + i)
		makeSlot(skillCol, "Defense", i, UDim2.new(p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset + SUB), rowSize)
	end

	------------------------------------------------------------ inventory
	header(bottom, "YOUR ITEMS (FROM SHOP)", { Position = UDim2.fromScale(0.42, 0), Size = UDim2.new(0.58, 0, 0, 20) })
	local inv = new("Frame", { Name = "Inventory", Position = UDim2.new(0.42, 0, 0, HEAD + 4), Size = UDim2.new(0.58, 0, 1, -(HEAD + 4)), BackgroundColor3 = C.Panel, BackgroundTransparency = 0.05, BorderSizePixel = 0 }, bottom)
	local invStroke = stroke(inv, C.Cyan, 0.45)
	brackets(inv, C.Cyan, 14, 2, 0)
	-- details strip
	local detail = new("Frame", { Name = "Detail", Position = UDim2.fromOffset(12, 10), Size = UDim2.new(1, -24, 0, 64), BackgroundColor3 = C.PanelHi, BorderSizePixel = 0 }, inv)
	new("Frame", { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = C.Orange, BorderSizePixel = 0 }, detail)
	local dName = label(detail, { Position = UDim2.fromOffset(14, 6), Size = UDim2.new(0.62, -14, 0, 20), Font = Enum.Font.GothamBlack, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, Text = "SELECT AN ITEM" })
	local dDesc = label(detail, { Position = UDim2.fromOffset(14, 28), Size = UDim2.new(0.62, -14, 0, 32), Font = Enum.Font.Gotham, TextSize = 12, TextWrapped = true, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "Click a card to equip it, click a slot on the left to empty it." })
	local pointsLabel = label(detail, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.new(0.38, -12, 0, 40), Font = MONO, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })
	-- tabs
	local tabs = {}
	local tabRow = new("Frame", { Name = "Tabs", Position = UDim2.fromOffset(12, 82), Size = UDim2.new(1, -24, 0, 30), BackgroundTransparency = 1 }, inv)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, tabRow)
	local grid = new("ScrollingFrame", { Name = "Cards", Position = UDim2.fromOffset(12, 120), Size = UDim2.new(1, -24, 1, -130), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = C.Cyan, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, inv)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(118, 96), CellPadding = UDim2.fromOffset(14, 14) }, grid)
	-- room around the cards so their border/hover glow is not cut off by the scrolling frame's clipping
	new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, grid)

	function focusItems()
		-- brief white flash on the items box so the eye follows the jump
		invStroke.Color, invStroke.Transparency = C.Text, 0
		tween(invStroke, 0.35, { Color = C.Cyan, Transparency = 0.45 })
	end

	local function usedPoints()
		local n = 0
		for _, id in ipairs(state.Units) do
			n += (byId[id] and byId[id].Points or 0)
		end
		return n
	end
	local function isEquipped(id)
		for _, list in pairs(listFor) do
			if table.find(list, id) then
				return true
			end
		end
		return false
	end
	local function maxFor(kind)
		return kind == "Unit" and Items.UnitSlots or kind == "Skill" and Items.SkillSlots or Items.DefenseSlots
	end
	local flashToken = 0
	local flashing = false
	local function flash(text)
		flashToken += 1
		local my = flashToken
		flashing = true
		dDesc.Text = text
		dDesc.TextColor3 = C.Orange
		task.delay(2, function()
			if my == flashToken then
				flashing = false
				dDesc.TextColor3 = C.Muted
				refreshAll()
			end
		end)
	end

	local function toggle(item)
		selectedItem = item
		local list = listFor[item.Kind]
		local at = table.find(list, item.Id)
		if at then
			table.remove(list, at)
		elseif not item.Owned then
			refreshAll()
			flash("Not owned yet - buy it in the SHOP (coming soon).")
			return
		elseif #list >= maxFor(item.Kind) then
			refreshAll()
			flash("All " .. string.lower(item.Kind) .. " slots are full. Click a slot to empty it.")
			return
		elseif item.Kind == "Unit" and usedPoints() + (item.Points or 0) > Items.LoadoutPoints then
			refreshAll()
			flash("Not enough loadout points (" .. usedPoints() .. "/" .. Items.LoadoutPoints .. ").")
			return
		else
			table.insert(list, item.Id)
		end
		refreshAll()
	end

	local function buildCards()
		for _, c in ipairs(grid:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		for _, item in ipairs(Items.Items) do
			if item.Kind == currentTab then
				local equipped = isEquipped(item.Id)
				local card = new("TextButton", { Name = item.Id, Text = "", AutoButtonColor = false, BackgroundColor3 = equipped and C.SlotFull or C.Slot, BorderSizePixel = 0 }, grid)
				local base = (selectedItem == item) and C.Text or (equipped and C.Orange or C.CyanDim)
				local cardStroke = stroke(card, base, 0, (selectedItem == item or equipped) and 2 or 1)
				cardStroke:SetAttribute("Base", base)
				new("Frame", { Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = KIND_COLOR[item.Kind], BorderSizePixel = 0 }, card)
				label(card, { Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 40), Font = Enum.Font.GothamBlack, TextSize = 24, TextColor3 = item.Owned and C.Text or C.Muted, Text = item.Short })
				label(card, { Position = UDim2.fromOffset(4, 52), Size = UDim2.new(1, -8, 0, 16), TextSize = 11, TextColor3 = item.Owned and C.Text or C.Muted, TextTruncate = Enum.TextTruncate.AtEnd, Text = item.Name })
				local status = not item.Owned and "[ SHOP ]" or (equipped and "EQUIPPED" or (item.Points and (item.Points .. " PTS") or ""))
				label(card, { Position = UDim2.new(0, 4, 1, -22), Size = UDim2.new(1, -8, 0, 16), Font = MONO, TextSize = 11, TextColor3 = not item.Owned and C.OrangeDim or (equipped and C.Orange or C.Muted), Text = status })
				card.Activated:Connect(function()
					toggle(item)
				end)
				card.MouseButton1Down:Connect(function()
					pressAnim(card)
				end)
				local hov = addHover(card, cardStroke)
				if card.GuiState == Enum.GuiState.Hover then
					hov.Transparency = 0.7 -- rebuilt under the mouse: keep the glow
					cardStroke.Color = HOVER
				end
			end
		end
	end

	for order, t in ipairs({ { "Unit", "UNITS" }, { "Skill", "SKILLS" }, { "Defense", "DEFENSE" } }) do
		local b = new("TextButton", { Name = t[1], LayoutOrder = order, Size = UDim2.fromOffset(120, 30), BackgroundColor3 = C.Slot, BorderSizePixel = 0, Font = Enum.Font.GothamBlack, TextSize = 13, TextColor3 = C.Text, Text = t[2], AutoButtonColor = false }, tabRow)
		local st = stroke(b, C.Cyan, 0.6)
		tabs[t[1]] = { Button = b, Stroke = st }
		addHover(b, st)
		b.Activated:Connect(function()
			pressAnim(b)
			currentTab = t[1]
			refreshAll()
		end)
	end

	local function names(list)
		local out = {}
		for _, id in ipairs(list) do
			table.insert(out, byId[id] and byId[id].Short or id)
		end
		return #out > 0 and table.concat(out, " ") or "--"
	end

	function refreshAll()
		for kind, frames in pairs(slotFrames) do
			local list = listFor[kind]
			for i, f in pairs(frames) do
				local item = list[i] and byId[list[i]]
				f.Name.Text = item and item.Short or "+"
				f.Name.TextColor3 = item and C.Text or C.CyanDim
				f.Name.TextSize = item and 18 or 24
				f.Button.BackgroundColor3 = item and C.SlotFull or C.Slot
				f.Extra.Text = (item and item.Points) and (item.Points .. " PTS") or ""
				f.Bar.Visible = item ~= nil
				local base = item and C.Cyan or C.CyanDim
				f.Stroke:SetAttribute("Base", base)
				f.Stroke.Color = f.Button:GetAttribute("Hovered") and HOVER or base
				f.Stroke.Transparency = item and 0.2 or 0.1
			end
		end
		for id, t in pairs(tabs) do
			local on = id == currentTab
			t.Button.BackgroundColor3 = on and C.PanelHi or C.Slot
			t.Button.TextColor3 = on and C.Orange or C.Text
			local base = on and C.Orange or C.Cyan
			t.Stroke:SetAttribute("Base", base)
			if not t.Button:GetAttribute("Hovered") then
				t.Stroke.Color = base
			end
			t.Stroke.Transparency = on and 0 or 0.6
		end
		local used = usedPoints()
		pointsLabel.Text = "LOADOUT " .. used .. "/" .. Items.LoadoutPoints
		pointsLabel.TextColor3 = used >= Items.LoadoutPoints and C.Orange or C.Text
		if selectedItem and not flashing then
			dName.Text = selectedItem.Name .. (selectedItem.Points and ("  -  " .. selectedItem.Points .. " PTS") or "")
			dDesc.Text = selectedItem.Desc or ""
		end
		-- START + briefing
		local ready = #state.Units > 0
		start.BackgroundColor3 = ready and C.Orange or C.Panel
		startStroke.Color = ready and C.Orange or C.Cyan
		startStroke.Transparency = ready and 0 or 0.6
		startText.TextColor3 = ready and C.Bg or C.Muted
		startHint.TextColor3 = ready and C.Bg or C.Orange
		startHint.Text = ready and ("DEPLOY  //  " .. (state.Difficulty and string.upper(state.Difficulty) or "")) or "ADD AT LEAST 1 UNIT"
		briefRows.TARGET.Text = state.Location and string.upper(state.Location.Name) or "--"
		briefRows.DIFFICULTY.Text = state.Difficulty and string.upper(state.Difficulty) or "--"
		briefRows.UNITS.Text = string.format("%d/%d  %s", #state.Units, Items.UnitSlots, names(state.Units))
		briefRows.SKILLS.Text = string.format("%d/%d  %s", #state.Skills, Items.SkillSlots, names(state.Skills))
		briefRows.DEFENSE.Text = string.format("%d/%d  %s", #state.Defense, Items.DefenseSlots, names(state.Defense))
		briefRows.LOADOUT.Text = used .. "/" .. Items.LoadoutPoints .. " PTS"
		briefRows.UNITS.TextColor3 = ready and C.Text or C.Orange
		buildCards()
	end

	-- default loadout
	for _, id in ipairs(Items.Default.Units) do
		table.insert(state.Units, id)
	end
	for _, id in ipairs(Items.Default.Skills) do
		table.insert(state.Skills, id)
	end
	for _, id in ipairs(Items.Default.Defense) do
		table.insert(state.Defense, id)
	end
	refreshDifficulty()
	refreshAll()

	------------------------------------------------------------ animation while open: operator scan line, slide-in
	local conn
	local openedAt = 0
	local UPPER_POS, BOTTOM_POS = upper.Position, bottom.Position
	local function step()
		local t = os.clock() - openedAt
		charScan.Position = UDim2.new(0, 0, (t % 3) / 3 * 1.3 - 0.3, 0)
		local k = math.clamp(t / 0.4, 0, 1)
		k = 1 - (1 - k) ^ 3
		upper.Position = UPPER_POS + UDim2.fromOffset(0, -(1 - k) * 40)
		bottom.Position = BOTTOM_POS + UDim2.fromOffset(0, (1 - k) * 60)
	end

	local screen = {}
	function screen.Open(location)
		state.Location = location
		locLabel.Text = location and ("TARGET: " .. string.upper(location.Name)) or ""
		root.Visible = true
		openedAt = os.clock()
		if conn then
			conn:Disconnect()
		end
		conn = RunService.RenderStepped:Connect(step)
		refreshAll()
	end
	function screen.Close()
		root.Visible = false
		if conn then
			conn:Disconnect()
			conn = nil
		end
	end
	function screen.State()
		return state
	end
	return screen
end

return SquadScreen
