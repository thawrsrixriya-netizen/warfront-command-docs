-- SquadScreen (client, owner): lobby screen after PLAY -> map -> NEXT. Layout "B+" (owner picked, 2026-12-04):
--   centre: a holographic table with 6 PADS = the squad. Pad number = hotbar key in the match. Back row (pads 1-3)
--           smaller, front row (4-6) bigger. Click a pad -> picker beside it. Hover a filled pad -> card with SWAP /
--           REMOVE. Loadout points bar above the table.
--   left:   small COMMANDER card (your own 3D avatar, drag to turn), BRIEFING, how-to.
--   right:  SKILL tiles 1-3 and DEFENSE tiles 1-4 (click -> picker).
--   bottom: difficulty EASY / NORMAL / HARD / NIGHTMARE + START (HudButton) ; top: title, P2 invite (soon), BACK.
-- Everything sits on a 1600 x 900 stage scaled to the screen (UIScale), so it keeps the mock-up's proportions.
-- Unit models: ReplicatedStorage.LobbyModels (copies made by ServerScriptService.LobbyModelsServer).
-- state.Units has 6 entries, "" = empty pad, so UnitSlots.setLoadout keeps pad number = hotbar slot.
-- PLACEHOLDER: nothing is saved, no shop yet. Data: ReplicatedStorage.LobbyItemsConfig. Colours: LobbyTheme.Hud.
-- API: local s = SquadScreen.new(parentGui, onBack, onStart); s.Open(location); s.Close(); s.State()
-- onStart(state) runs when START is pressed with at least one unit on a pad.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Items = require(ReplicatedStorage:WaitForChild("LobbyItemsConfig"))
local player = Players.LocalPlayer

local C = require(ReplicatedStorage:WaitForChild("LobbyTheme")).Hud
local MONO = Enum.Font.Code
local ITALIC = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local KIND_COLOR = { Unit = C.Unit, Skill = C.Skill, Defense = C.Defense }
local W, H = 1600, 900
local PADS = 6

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
local function text(parent, props)
	props.BackgroundTransparency = 1
	if not props.FontFace then
		props.Font = props.Font or MONO
	end
	props.TextColor3 = props.TextColor3 or C.Text
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	return new("TextLabel", props, parent)
end
local function stroke(p, color, transparency, thickness)
	return new("UIStroke", { Color = color or C.Edge, Transparency = transparency or 0.45, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end
local function round(p)
	return new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, p)
end
local function header(parent, x, y, w, left, right)
	local h = new("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, 20), BackgroundTransparency = 1 }, parent)
	text(h, { Size = UDim2.new(1, 0, 0, 14), TextSize = 13, Text = left })
	local r = text(h, { Size = UDim2.new(1, 0, 0, 14), TextSize = 12, TextColor3 = C.Cyan, TextXAlignment = Enum.TextXAlignment.Right, Text = right or "" })
	new("Frame", { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.CyanDim, BorderSizePixel = 0 }, h)
	new("Frame", { Position = UDim2.fromOffset(0, 17), Size = UDim2.fromOffset(26, 3), BackgroundColor3 = C.Orange, BorderSizePixel = 0 }, h)
	return h, r
end
local function seg(parent, x1, y1, x2, y2, color, thick, transp)
	local dx, dy = x2 - x1, y2 - y1
	return new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2), Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + 1, thick), Rotation = math.deg(math.atan2(dy, dx)), BackgroundColor3 = color, BackgroundTransparency = transp, BorderSizePixel = 0 }, parent)
end

local byId = {}
for _, it in ipairs(Items.Items) do
	byId[it.Id] = it
end

---------------------------------------------------------------- 3D model views (ViewportFrame)
local lobbyModels = ReplicatedStorage:FindFirstChild("LobbyModels")
local views = {} -- every live unit view, so the render loop can turn them
local function newView(parent, props)
	props.BackgroundTransparency = 1
	props.Ambient = Color3.fromRGB(150, 140, 120)
	props.LightColor = Color3.fromRGB(255, 238, 205)
	props.LightDirection = Vector3.new(-0.6, -1, -0.4)
	local vf = new("ViewportFrame", props, parent)
	local cam = new("Camera", { FieldOfView = 30 }, vf)
	vf.CurrentCamera = cam
	local v = { Frame = vf, Camera = cam, Id = nil, Model = nil, Dist = 10, Phase = math.random() * 6.28 }
	table.insert(views, v)
	return v
end
local function setView(v, id)
	if v.Id == id and (v.Model or not id or id == "") then
		return
	end
	v.Id = id
	if v.Model then
		v.Model:Destroy()
		v.Model = nil
	end
	if not id or id == "" or not lobbyModels then
		return
	end
	local src = lobbyModels:FindFirstChild(id)
	if not src then
		return
	end
	local m = src:Clone()
	local cf, size = m:GetBoundingBox()
	m:PivotTo(CFrame.new(-cf.Position) * m:GetPivot())
	m.Parent = v.Frame
	v.Model = m
	v.Dist = (math.max(size.X, size.Z, size.Y * 1.3) / 2) / math.tan(math.rad(15)) * 0.95
	v.Lift = size.Y * 0.32 -- look a bit above the centre so the model stands low, on the pad
end
local function aimView(v, t)
	if v.Model then
		local a = v.Phase + t * 0.35
		local target = Vector3.new(0, v.Lift or 0, 0)
		v.Camera.CFrame = CFrame.lookAt(target + Vector3.new(math.sin(a) * v.Dist, v.Dist * 0.32, math.cos(a) * v.Dist), target)
	end
end

local SquadScreen = {}

function SquadScreen.new(parentGui, onBack, onStart)
	local root = new("Frame", { Name = "SquadScreen", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Bg, BorderSizePixel = 0, Visible = false, ZIndex = 2 }, parentGui)
	for i = 1, 19 do
		new("Frame", { Position = UDim2.fromScale(i / 20, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = C.Grid, BackgroundTransparency = 0.93, BorderSizePixel = 0 }, root)
	end
	for i = 1, 11 do
		new("Frame", { Position = UDim2.fromScale(0, i / 12), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.Grid, BackgroundTransparency = 0.93, BorderSizePixel = 0 }, root)
	end
	local stage = new("Frame", { Name = "Stage", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1 }, root)
	local stageScale = new("UIScale", {}, stage)
	local function fit()
		local s = root.AbsoluteSize
		stageScale.Scale = math.max(0.3, math.min(s.X / W, s.Y / H))
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	-- state (local placeholder)
	local state = { Difficulty = Items.DefaultDifficulty, Units = {}, Skills = {}, Defense = {}, Location = nil }
	for i = 1, PADS do
		state.Units[i] = Items.Default.Units[i] or ""
	end
	for _, id in ipairs(Items.Default.Skills) do
		table.insert(state.Skills, id)
	end
	for _, id in ipairs(Items.Default.Defense) do
		table.insert(state.Defense, id)
	end
	local listFor = { Skill = state.Skills, Defense = state.Defense }
	local maxFor = { Skill = Items.SkillSlots, Defense = Items.DefenseSlots }
	local refresh -- forward

	local function usedPoints()
		local n = 0
		for _, id in ipairs(state.Units) do
			n += (byId[id] and byId[id].Points or 0)
		end
		return n
	end
	local function unitCount()
		local n = 0
		for _, id in ipairs(state.Units) do
			if id ~= "" then
				n += 1
			end
		end
		return n
	end
	local function padOf(id)
		for i, v in ipairs(state.Units) do
			if v == id then
				return i
			end
		end
		return nil
	end

	------------------------------------------------------------ top bar
	text(stage, { Position = UDim2.fromOffset(40, 20), Size = UDim2.fromOffset(200, 48), FontFace = ITALIC, TextSize = 46, Text = "SQUAD" })
	text(stage, { Position = UDim2.fromOffset(196, 30), Size = UDim2.fromOffset(400, 14), TextSize = 13, TextColor3 = C.Cyan, Text = "DEPLOYMENT  //  LOADOUT" })
	local locLabel = text(stage, { Position = UDim2.fromOffset(196, 48), Size = UDim2.fromOffset(400, 14), TextSize = 13, TextColor3 = C.Orange, Text = "" })
	new("Frame", { Position = UDim2.fromOffset(40, 84), Size = UDim2.fromOffset(W - 80, 1), BackgroundColor3 = C.CyanDim, BorderSizePixel = 0 }, stage)
	new("Frame", { Position = UDim2.fromOffset(40, 82), Size = UDim2.fromOffset(96, 3), BackgroundColor3 = C.Cyan, BorderSizePixel = 0 }, stage)
	local HudButton = require(script.Parent:WaitForChild("HudButton"))
	local back = HudButton.new(stage, { Name = "Back", Kind = "Secondary", Position = UDim2.fromOffset(W - 40 - 180, 18), Size = UDim2.fromOffset(180, 52), Title = "BACK", Icon = "\u{00AB}" }).Button
	back.Activated:Connect(function()
		if onBack then
			onBack()
		end
	end)
	local p2 = new("TextButton", { Name = "Player2", Position = UDim2.fromOffset(W - 40 - 180 - 20 - 44, 22), Size = UDim2.fromOffset(44, 44), BackgroundColor3 = C.Panel, BorderSizePixel = 0, AutoButtonColor = false, FontFace = ITALIC, TextSize = 24, TextColor3 = C.Cyan, Text = "+" }, stage)
	stroke(p2, C.Cyan, 0.4)
	text(stage, { Position = UDim2.fromOffset(W - 40 - 180 - 20 - 44 - 100, 36), Size = UDim2.fromOffset(92, 14), TextSize = 11, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Right, Text = "P2 \u{00B7} SOON" })

	------------------------------------------------------------ left: commander, briefing, how-to
	local _, readyLabel = header(stage, 40, 112, 250, "COMMANDER", "\u{25CF} READY")
	readyLabel.TextColor3 = C.Ok
	local cmd = new("Frame", { Position = UDim2.fromOffset(40, 142), Size = UDim2.fromOffset(250, 150), BackgroundColor3 = C.Panel, BorderSizePixel = 0 }, stage)
	stroke(cmd, C.Edge, 0.6)
	local ring = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(60, 128), Size = UDim2.fromOffset(90, 22), BackgroundTransparency = 1 }, cmd)
	round(ring)
	stroke(ring, C.Cyan, 0, 2)
	local avatarVF = new("ViewportFrame", { Name = "Avatar", Position = UDim2.fromOffset(10, 6), Size = UDim2.fromOffset(100, 136), BackgroundTransparency = 1, Ambient = Color3.fromRGB(160, 150, 135), LightColor = Color3.fromRGB(255, 240, 210), LightDirection = Vector3.new(-0.5, -1, 0.6) }, cmd)
	local avatarCam = new("Camera", { FieldOfView = 30 }, avatarVF)
	avatarVF.CurrentCamera = avatarCam
	text(cmd, { Position = UDim2.fromOffset(124, 46), Size = UDim2.fromOffset(120, 22), FontFace = ITALIC, TextSize = 18, TextTruncate = Enum.TextTruncate.AtEnd, Text = string.upper(player.DisplayName) })
	text(cmd, { Position = UDim2.fromOffset(124, 72), Size = UDim2.fromOffset(120, 12), TextSize = 10, TextColor3 = C.Muted, Text = "\u{2039} DRAG TO TURN \u{203A}" })
	local avatarModel, avatarBase, avatarYaw = nil, nil, math.rad(20)
	local function placeAvatar()
		if avatarModel and avatarBase then
			avatarModel:PivotTo(CFrame.Angles(0, avatarYaw, 0) * avatarBase)
		end
	end
	local function buildAvatar()
		local ch = player.Character
		if avatarModel or not ch then
			return
		end
		local was = ch.Archivable
		ch.Archivable = true
		local ok, copy = pcall(function()
			return ch:Clone()
		end)
		ch.Archivable = was
		if not ok or not copy then
			return
		end
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("ForceField") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		local hum = copy:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
		local cf, size = copy:GetBoundingBox()
		copy:PivotTo(CFrame.new(-cf.Position) * copy:GetPivot())
		avatarBase = copy:GetPivot()
		copy.Parent = avatarVF
		avatarModel = copy
		local d = (size.Y / 2) / math.tan(math.rad(15)) * 1.08
		avatarCam.CFrame = CFrame.lookAt(Vector3.new(0, size.Y * 0.05, -d), Vector3.new(0, 0, 0))
		placeAvatar()
	end
	local dragging = false
	avatarVF.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			avatarYaw += input.Delta.X * 0.012
			placeAvatar()
		end
	end)

	local brief = new("Frame", { Position = UDim2.fromOffset(40, 306), Size = UDim2.fromOffset(250, 160), BackgroundColor3 = C.Orange, BackgroundTransparency = 0.95, BorderSizePixel = 0 }, stage)
	stroke(brief, C.Cyan, 0.55)
	text(brief, { Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(220, 16), TextSize = 12, TextColor3 = C.Cyan, Text = "// BRIEFING" })
	local briefRows = {}
	for i, key in ipairs({ "TARGET", "WAVES", "UNITS", "SKILLS", "DEFENSE" }) do
		local y = 30 + (i - 1) * 24
		text(brief, { Position = UDim2.fromOffset(14, y), Size = UDim2.fromOffset(90, 18), TextSize = 12, TextColor3 = C.Muted, Text = key })
		briefRows[key] = text(brief, { Position = UDim2.fromOffset(90, y), Size = UDim2.fromOffset(146, 18), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd, Text = "--" })
	end
	text(stage, { Position = UDim2.fromOffset(40, 482), Size = UDim2.fromOffset(250, 80), TextSize = 11, TextColor3 = C.Muted, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, LineHeight = 1.4,
		Text = "HOW TO\nCLICK A PAD \u{2014} PICK A UNIT\nHOVER A UNIT \u{2014} SWAP / REMOVE\nPAD NUMBER = HOTBAR KEY" })

	------------------------------------------------------------ centre: header + loadout bar
	local _, unitsCount = header(stage, 320, 112, 900, "SQUAD FORMATION", "")
	text(stage, { Position = UDim2.fromOffset(320, 142), Size = UDim2.fromOffset(80, 14), TextSize = 12, TextColor3 = C.Muted, Text = "LOADOUT" })
	local barBack = new("Frame", { Position = UDim2.fromOffset(400, 145), Size = UDim2.fromOffset(660, 8), BackgroundColor3 = C.PanelHi, BorderSizePixel = 0 }, stage)
	stroke(barBack, C.Edge, 0.7)
	local barFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.Orange, BorderSizePixel = 0 }, barBack)
	local ptsLabel = text(stage, { Position = UDim2.fromOffset(1070, 142), Size = UDim2.fromOffset(150, 14), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })

	------------------------------------------------------------ centre: the holo table (trapezoid, perspective grid)
	local tbl = new("Frame", { Name = "Table", Position = UDim2.fromOffset(300, 200), Size = UDim2.fromOffset(940, 540), BackgroundTransparency = 1 }, stage)
	local TL, TR, BR, BL = Vector2.new(190, 50), Vector2.new(750, 50), Vector2.new(920, 470), Vector2.new(20, 470)
	for y = 50, 466, 6 do
		local f = (y - 50) / 420
		local lx, rx = TL.X + (BL.X - TL.X) * f, TR.X + (BR.X - TR.X) * f
		new("Frame", { Position = UDim2.fromOffset(lx, y), Size = UDim2.fromOffset(rx - lx, 6), BackgroundColor3 = C.Orange, BackgroundTransparency = 0.94 + 0.04 * (1 - f), BorderSizePixel = 0 }, tbl)
	end
	for _, x in ipairs({ 283, 377, 470, 563, 657 }) do
		local bx = 470 + (x - 470) * (900 / 560)
		seg(tbl, x, 50, bx, 470, C.Cyan, 1, 0.82)
	end
	for _, y in ipairs({ 120, 200, 290, 380 }) do
		local f = (y - 50) / 420
		seg(tbl, TL.X + (BL.X - TL.X) * f, y, TR.X + (BR.X - TR.X) * f, y, C.Cyan, 1, 0.82)
	end
	seg(tbl, TL.X, TL.Y, TR.X, TR.Y, C.Orange, 2, 0)
	seg(tbl, TR.X, TR.Y, BR.X, BR.Y, C.Orange, 2, 0)
	seg(tbl, BR.X, BR.Y, BL.X, BL.Y, C.Orange, 2, 0)
	seg(tbl, BL.X, BL.Y, TL.X, TL.Y, C.Orange, 2, 0)
	seg(tbl, BL.X, BL.Y + 30, BR.X, BR.Y + 30, C.CyanDim, 2, 0)
	seg(tbl, BL.X, BL.Y, BL.X, BL.Y + 30, C.CyanDim, 2, 0)
	seg(tbl, BR.X, BR.Y, BR.X, BR.Y + 30, C.CyanDim, 2, 0)
	local scanLine = new("Frame", { Size = UDim2.fromOffset(10, 2), BackgroundColor3 = C.OrangeHi, BackgroundTransparency = 0.4, BorderSizePixel = 0 }, tbl)
	text(tbl, { Position = UDim2.fromOffset(370, 26), Size = UDim2.fromOffset(200, 14), TextSize = 11, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Center, Text = "PADS 1\u{2013}3" })
	text(tbl, { Position = UDim2.fromOffset(370, 508), Size = UDim2.fromOffset(200, 14), TextSize = 11, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Center, Text = "PADS 4\u{2013}6" })

	------------------------------------------------------------ pads
	local PAD_POS = {
		{ 575, 352, false }, { 770, 340, false }, { 965, 352, false },
		{ 510, 610, true }, { 770, 625, true }, { 1030, 610, true },
	}
	local pads = {}
	local openPicker, closePicker -- forward
	local hoverPad, overCard = nil, false
	local card -- hover card (built below)
	local function showCard(i)
		local p = pads[i]
		local id = state.Units[i]
		if id == "" or not card then
			return
		end
		local it = byId[id]
		card.Name_.Text = string.upper(it and it.Name or id)
		card.Info.Text = string.format("%d PTS \u{00B7} KEY %d", it and it.Points or 0, i)
		card.Frame.Position = UDim2.fromOffset(p.X - p.PadW / 2 - 214, p.Y - p.ModelH)
		card.Frame.Visible = true
		card.Pad = i
	end
	local function hideCardSoon()
		task.delay(0.15, function()
			if not hoverPad and not overCard and card then
				card.Frame.Visible = false
			end
		end)
	end
	for i, pp in ipairs(PAD_POS) do
		local front = pp[3]
		local padW, padH = front and 170 or 120, front and 44 or 30
		local modelW, modelH = front and 210 or 160, front and 130 or 100
		local b = new("TextButton", { Name = "Pad" .. i, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(pp[1], pp[2] - modelH), Size = UDim2.fromOffset(modelW, modelH + padH / 2 + 34), BackgroundTransparency = 1, ZIndex = 3 }, stage)
		local padF = new("Frame", { Name = "Disc", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(modelW / 2, modelH), Size = UDim2.fromOffset(padW, padH), BackgroundColor3 = C.Orange, BackgroundTransparency = 0.8, BorderSizePixel = 0, ZIndex = 3 }, b)
		round(padF)
		local padStroke = stroke(padF, C.Orange, 0, 2)
		local plus = text(padF, { Size = UDim2.fromScale(1, 1), FontFace = ITALIC, TextSize = front and 26 or 20, TextColor3 = C.Cyan, TextXAlignment = Enum.TextXAlignment.Center, Text = "+", ZIndex = 3 })
		local v = newView(b, { Name = "Model", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(modelW / 2, modelH + 6), Size = UDim2.fromOffset(modelW, modelH), ZIndex = 4 })
		local chip = new("Frame", { Name = "Chip", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(modelW / 2, modelH + padH / 2 + 6), Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = C.Bg, BackgroundTransparency = 0.12, BorderSizePixel = 0, ZIndex = 4 }, b)
		local chipStroke = stroke(chip, C.Edge, 0.6)
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 7) }, chip)
		new("UIPadding", { PaddingRight = UDim.new(0, 9) }, chip)
		local key = text(chip, { LayoutOrder = 1, Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 0, BackgroundColor3 = C.Cyan, TextColor3 = C.Bg, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Text = tostring(i), ZIndex = 4 })
		key.BackgroundTransparency = 0
		local nameL = text(chip, { LayoutOrder = 2, Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, FontFace = ITALIC, TextSize = front and 15 or 14, Text = "", ZIndex = 4 })
		local ptsL = text(chip, { LayoutOrder = 3, Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, TextSize = 11, TextColor3 = C.Cyan, Text = "", ZIndex = 4 })
		pads[i] = { Button = b, Disc = padF, Stroke = padStroke, Plus = plus, View = v, Chip = chip, ChipStroke = chipStroke, Name_ = nameL, Pts = ptsL, X = pp[1], Y = pp[2], PadW = padW, ModelH = modelH, Front = front }
		b.MouseEnter:Connect(function()
			hoverPad = i
			if state.Units[i] ~= "" then
				showCard(i)
			end
		end)
		b.MouseLeave:Connect(function()
			if hoverPad == i then
				hoverPad = nil
			end
			hideCardSoon()
		end)
		b.Activated:Connect(function()
			openPicker("Unit", i)
		end)
	end

	-- hover card on a filled pad: name, points, key + SWAP / REMOVE
	do
		local f = new("Frame", { Name = "PadCard", Size = UDim2.fromOffset(200, 98), BackgroundColor3 = C.Panel, BorderSizePixel = 0, Visible = false, ZIndex = 20 }, stage)
		stroke(f, C.Edge, 0.3)
		local nm = text(f, { Position = UDim2.fromOffset(12, 8), Size = UDim2.fromOffset(176, 20), FontFace = ITALIC, TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd, Text = "", ZIndex = 20 })
		local info = text(f, { Position = UDim2.fromOffset(12, 30), Size = UDim2.fromOffset(176, 14), TextSize = 11, TextColor3 = C.Cyan, Text = "", ZIndex = 20 })
		local function btn(x, label)
			local b = new("TextButton", { Position = UDim2.fromOffset(x, 56), Size = UDim2.fromOffset(84, 30), BackgroundColor3 = C.PanelHi, BorderSizePixel = 0, AutoButtonColor = false, Font = MONO, TextSize = 11, TextColor3 = C.Text, Text = label, ZIndex = 20 }, f)
			local st = stroke(b, C.Edge, 0.6)
			b.MouseEnter:Connect(function()
				st.Transparency = 0
			end)
			b.MouseLeave:Connect(function()
				st.Transparency = 0.6
			end)
			return b
		end
		local swap = btn(12, "SWAP")
		local remove = btn(104, "REMOVE")
		card = { Frame = f, Name_ = nm, Info = info, Pad = nil }
		f.MouseEnter:Connect(function()
			overCard = true
		end)
		f.MouseLeave:Connect(function()
			overCard = false
			hideCardSoon()
		end)
		swap.Activated:Connect(function()
			if card.Pad then
				f.Visible = false
				openPicker("Unit", card.Pad)
			end
		end)
		remove.Activated:Connect(function()
			if card.Pad then
				state.Units[card.Pad] = ""
				f.Visible = false
				refresh()
			end
		end)
	end

	------------------------------------------------------------ right: skill + defense tiles
	local tiles = { Skill = {}, Defense = {} }
	local function makeTile(kind, i, x, y, w, h)
		local b = new("TextButton", { Name = kind .. i, Text = "", AutoButtonColor = false, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = C.Panel, BorderSizePixel = 0 }, stage)
		local st = stroke(b, C.Edge, 0.6)
		local badge = text(b, { Size = UDim2.fromOffset(24, 20), BackgroundTransparency = 0, BackgroundColor3 = C.Cyan, TextColor3 = C.Bg, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Text = tostring(i) })
		badge.BackgroundTransparency = 0
		local bar = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = KIND_COLOR[kind], BorderSizePixel = 0, Visible = false }, b)
		local main = text(b, { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 30), FontFace = ITALIC, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center, Text = "+" })
		local sub = text(b, { Position = UDim2.new(0, 4, 1, -26), Size = UDim2.new(1, -8, 0, 14), TextSize = 10, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Text = "" })
		b.MouseEnter:Connect(function()
			st.Transparency, st.Color = 0, C.Text
		end)
		b.MouseLeave:Connect(function()
			st.Transparency, st.Color = 0.6, C.Edge
		end)
		b.Activated:Connect(function()
			openPicker(kind, i)
		end)
		tiles[kind][i] = { Button = b, Stroke = st, Bar = bar, Main = main, Sub = sub }
	end
	local _, skillCount = header(stage, 1260, 112, 300, "SKILLS", "")
	for i = 1, Items.SkillSlots do
		makeTile("Skill", i, 1260 + (i - 1) * 102, 142, 96, 92)
	end
	local _, defCount = header(stage, 1260, 256, 300, "DEFENSE", "")
	for i = 1, Items.DefenseSlots do
		local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
		makeTile("Defense", i, 1260 + col * 153, 286 + row * 100, 147, 92)
	end

	------------------------------------------------------------ bottom: difficulty + START
	text(stage, { Position = UDim2.fromOffset(320, 818), Size = UDim2.fromOffset(100, 14), TextSize = 12, TextColor3 = C.Muted, Text = "DIFFICULTY" })
	local seg4 = new("Frame", { Position = UDim2.fromOffset(420, 788), Size = UDim2.fromOffset(780, 74), BackgroundColor3 = C.Panel, BorderSizePixel = 0 }, stage)
	stroke(seg4, C.Edge, 0.6)
	local diffButtons = {}
	local nd = #Items.Difficulties
	for i, d in ipairs(Items.Difficulties) do
		local b = new("TextButton", { Name = d.Id, Text = "", AutoButtonColor = false, Position = UDim2.fromScale((i - 1) / nd, 0), Size = UDim2.fromScale(1 / nd, 1), BackgroundColor3 = C.Orange, BackgroundTransparency = 1, BorderSizePixel = 0 }, seg4)
		if i < nd then
			new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = C.Edge, BackgroundTransparency = 0.8, BorderSizePixel = 0 }, b)
		end
		local t = text(b, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, 0, 0, 26), FontFace = ITALIC, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center, Text = d.Label })
		local w = text(b, { Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 14), TextSize = 11, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Center, Text = d.Waves .. " WAVES" })
		diffButtons[d.Id] = { Button = b, Title = t, Waves = w }
		b.Activated:Connect(function()
			state.Difficulty = d.Id
			refresh()
		end)
	end
	local startHB = HudButton.new(stage, { Name = "Start", Kind = "Primary", Position = UDim2.fromOffset(W - 40 - 330, 780), Size = UDim2.fromOffset(330, 90), Title = "START", Sub = "", Icon = "\u{25B6}" })
	local starting = false
	startHB.Button.Activated:Connect(function()
		if starting or unitCount() == 0 then
			return
		end
		starting = true
		if onStart then
			onStart(state)
		end
		task.delay(1, function()
			starting = false
		end)
	end)

	------------------------------------------------------------ picker (one panel, rebuilt for the clicked pad / tile)
	local blocker = new("TextButton", { Name = "PickerBlocker", Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 25 }, stage)
	local picker = new("Frame", { Name = "Picker", Size = UDim2.fromOffset(320, 100), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.Panel, BorderSizePixel = 0, Visible = false, ZIndex = 30 }, stage)
	stroke(picker, C.Orange, 0, 1)
	new("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, picker)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, picker)
	local pickTitle = text(picker, { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 16), TextSize = 12, Text = "", ZIndex = 30 })
	local pickHint = text(picker, { LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = 11, TextColor3 = C.Orange, TextWrapped = true, Text = "", Visible = false, ZIndex = 30 })
	local pickBody = new("Frame", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 30 }, picker)
	local pickFor = nil -- { Kind, Index }
	local pickViews = {}
	local hintToken = 0
	local function hint(msg)
		hintToken += 1
		local tk = hintToken
		pickHint.Text = msg
		pickHint.Visible = true
		task.delay(2.5, function()
			if tk == hintToken then
				pickHint.Visible = false
			end
		end)
	end
	function closePicker()
		picker.Visible = false
		blocker.Visible = false
		pickFor = nil
		for _, v in ipairs(pickViews) do
			local at = table.find(views, v)
			if at then
				table.remove(views, at)
			end
		end
		table.clear(pickViews)
		refresh()
	end
	blocker.Activated:Connect(closePicker)
	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Escape and picker.Visible then
			closePicker()
		end
	end)

	local function chooseUnit(i, item)
		if not item.Owned then
			hint("Not owned yet \u{2014} buy it in the SHOP (coming soon).")
			return
		end
		local cur = state.Units[i]
		if cur == item.Id then
			closePicker()
			return
		end
		local from = padOf(item.Id)
		local newPts = usedPoints() - (byId[cur] and byId[cur].Points or 0) + (from and 0 or (item.Points or 0))
		if from then
			newPts = usedPoints() -- moving between pads keeps the total
		end
		if newPts > Items.LoadoutPoints then
			hint("Not enough loadout points (" .. usedPoints() .. "/" .. Items.LoadoutPoints .. ").")
			return
		end
		if from then
			state.Units[from] = cur -- swap the two pads
		end
		state.Units[i] = item.Id
		closePicker()
	end
	local function chooseOther(kind, i, item)
		if not item.Owned then
			hint("Not owned yet \u{2014} buy it in the SHOP (coming soon).")
			return
		end
		local list = listFor[kind]
		local at = table.find(list, item.Id)
		local idx = math.min(i, #list + 1)
		if at then
			if at ~= idx and list[idx] then
				list[at], list[idx] = list[idx], list[at]
			end
		elseif list[idx] then
			list[idx] = item.Id
		elseif #list < maxFor[kind] then
			table.insert(list, item.Id)
		end
		closePicker()
	end

	function openPicker(kind, i)
		closePicker()
		pickFor = { Kind = kind, Index = i }
		card.Frame.Visible = false
		for _, c in ipairs(pickBody:GetChildren()) do
			c:Destroy()
		end
		local cur = kind == "Unit" and state.Units[i] or (listFor[kind][i] or "")
		if kind == "Unit" then
			pickTitle.Text = string.format("PAD %d \u{00B7} KEY %d", i, i)
			new("UIGridLayout", { CellSize = UDim2.fromOffset(143, 104), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder }, pickBody)
		else
			pickTitle.Text = string.format("%s %d", string.upper(kind), i)
			new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, pickBody)
		end
		local order = 0
		for _, item in ipairs(Items.Items) do
			if item.Kind == kind then
				order += 1
				local status, statusColor = "", C.Cyan
				if not item.Owned then
					status, statusColor = "[ SHOP ]", C.Muted
				elseif item.Id == cur then
					status, statusColor = "HERE", C.Ok
				elseif kind == "Unit" and padOf(item.Id) then
					status = "ON PAD " .. padOf(item.Id)
				elseif kind ~= "Unit" and table.find(listFor[kind], item.Id) then
					status = "IN SLOT " .. table.find(listFor[kind], item.Id)
				elseif item.Points then
					status = item.Points .. " PTS"
				end
				local b
				if kind == "Unit" then
					b = new("TextButton", { Name = item.Id, LayoutOrder = order, Text = "", AutoButtonColor = false, BackgroundColor3 = item.Owned and C.PanelHi or C.Panel, BorderSizePixel = 0, ZIndex = 30 }, pickBody)
					local v = newView(b, { Position = UDim2.fromOffset(6, 4), Size = UDim2.fromOffset(131, 56), ZIndex = 31 })
					table.insert(pickViews, v)
					setView(v, item.Id)
					text(b, { Position = UDim2.fromOffset(8, 62), Size = UDim2.fromOffset(128, 18), FontFace = ITALIC, TextSize = 14, TextColor3 = item.Owned and C.Text or C.Muted, TextTruncate = Enum.TextTruncate.AtEnd, Text = string.upper(item.Name), ZIndex = 31 })
					text(b, { Position = UDim2.fromOffset(8, 82), Size = UDim2.fromOffset(128, 14), TextSize = 10, TextColor3 = statusColor, Text = status, ZIndex = 31 })
				else
					b = new("TextButton", { Name = item.Id, LayoutOrder = order, Text = "", AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 42), BackgroundColor3 = item.Owned and C.PanelHi or C.Panel, BorderSizePixel = 0, ZIndex = 30 }, pickBody)
					new("Frame", { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = KIND_COLOR[kind], BorderSizePixel = 0, ZIndex = 31 }, b)
					text(b, { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -110, 1, 0), FontFace = ITALIC, TextSize = 15, TextColor3 = item.Owned and C.Text or C.Muted, TextTruncate = Enum.TextTruncate.AtEnd, Text = string.upper(item.Name), ZIndex = 31 })
					text(b, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.fromOffset(90, 42), TextSize = 10, TextColor3 = statusColor, TextXAlignment = Enum.TextXAlignment.Right, Text = status, ZIndex = 31 })
				end
				local st = stroke(b, item.Id == cur and C.Orange or C.Edge, item.Owned and 0.5 or 0.8)
				b.MouseEnter:Connect(function()
					st.Transparency = 0
				end)
				b.MouseLeave:Connect(function()
					st.Transparency = item.Owned and 0.5 or 0.8
				end)
				b.Activated:Connect(function()
					if kind == "Unit" then
						chooseUnit(i, item)
					else
						chooseOther(kind, i, item)
					end
				end)
			end
		end
		if cur ~= "" then
			order += 1
			local clear = new("TextButton", { Name = "Clear", LayoutOrder = order, Text = "EMPTY THIS SLOT", AutoButtonColor = false, Size = kind == "Unit" and UDim2.new() or UDim2.new(1, 0, 0, 34), BackgroundColor3 = C.Panel, BorderSizePixel = 0, Font = MONO, TextSize = 11, TextColor3 = C.Text, ZIndex = 30 }, pickBody)
			stroke(clear, C.Edge, 0.6)
			clear.Activated:Connect(function()
				if kind == "Unit" then
					state.Units[i] = ""
				else
					table.remove(listFor[kind], i)
				end
				closePicker()
			end)
		end
		-- place it beside the pad / tile
		if kind == "Unit" then
			local p = pads[i]
			picker.Position = UDim2.fromOffset(math.min(p.X + p.PadW / 2 + 24, W - 340), math.clamp(p.Y - p.ModelH - 30, 100, H - 340))
		else
			local tb = tiles[kind][i].Button
			picker.Position = UDim2.fromOffset(1260 - 340, tb.Position.Y.Offset)
		end
		pickHint.Visible = false
		picker.Visible = true
		blocker.Visible = true
		refresh()		-- keep the whole picker on screen: 7+ unit cards = 4 rows (owner 2026-12-12, engineer card)
		task.defer(function()
			local scale = stage:FindFirstChildOfClass("UIScale")
			local h = picker.AbsoluteSize.Y / (scale and scale.Scale or 1)
			if picker.Position.Y.Offset + h > H - 10 then
				picker.Position = UDim2.fromOffset(picker.Position.X.Offset, math.max(10, H - 10 - h))
			end
		end)
	end

	------------------------------------------------------------ refresh everything from state
	function refresh()
		-- pads
		for i, p in ipairs(pads) do
			local id = state.Units[i]
			local it = byId[id]
			local choosing = pickFor and pickFor.Kind == "Unit" and pickFor.Index == i
			setView(p.View, id)
			p.Plus.Visible = id == "" or not p.View.Model
			p.Plus.Text = id ~= "" and string.upper(it and it.Short or id) or "+"
			p.Plus.TextSize = id ~= "" and 14 or (p.Front and 26 or 20)
			p.Disc.BackgroundTransparency = id ~= "" and 0.75 or 0.92
			p.Stroke.Color = (choosing or id ~= "") and C.Orange or C.CyanDim
			p.Stroke.Thickness = choosing and 3 or 2
			p.Stroke.Transparency = (choosing or id ~= "") and 0 or 0.2
			p.Name_.Text = id ~= "" and string.upper(it and it.Name or id) or (choosing and "CHOOSING\u{2026}" or "EMPTY")
			p.Name_.TextColor3 = id ~= "" and C.Text or (choosing and C.Orange or C.Muted)
			p.Name_.FontFace = id ~= "" and ITALIC or Font.fromEnum(MONO)
			p.Pts.Text = (it and it.Points) and tostring(it.Points) or ""
			p.ChipStroke.Color = choosing and C.Orange or C.Edge
			p.ChipStroke.Transparency = choosing and 0 or 0.6
		end
		-- tiles
		for kind, list in pairs(tiles) do
			for i, t in ipairs(list) do
				local id = listFor[kind][i]
				local it = id and byId[id]
				local choosing = pickFor and pickFor.Kind == kind and pickFor.Index == i
				t.Main.Text = it and it.Short or "+"
				t.Main.TextColor3 = it and C.Text or C.Cyan
				t.Sub.Text = it and string.upper(it.Name) or ""
				t.Bar.Visible = it ~= nil
				t.Stroke.Color = choosing and C.Orange or C.Edge
				t.Stroke.Transparency = choosing and 0 or 0.6
			end
		end
		-- counts, loadout, briefing, difficulty, START
		local used, count = usedPoints(), unitCount()
		unitsCount.Text = string.format("%d / %d UNITS", count, PADS)
		skillCount.Text = string.format("%d / %d", #state.Skills, Items.SkillSlots)
		defCount.Text = string.format("%d / %d", #state.Defense, Items.DefenseSlots)
		barFill.Size = UDim2.fromScale(math.clamp(used / math.max(Items.LoadoutPoints, 1), 0, 1), 1)
		if used > 0 then
			barFill.Size = UDim2.new(barFill.Size.X.Scale, 4, 1, 0)
		end
		ptsLabel.Text = string.format("%d / %d PTS", used, Items.LoadoutPoints)
		local names = {}
		for _, id in ipairs(state.Units) do
			if id ~= "" then
				table.insert(names, byId[id] and byId[id].Short or id)
			end
		end
		local diff
		for _, d in ipairs(Items.Difficulties) do
			if d.Id == state.Difficulty then
				diff = d
			end
		end
		briefRows.TARGET.Text = state.Location and string.upper(state.Location.Name) or "--"
		briefRows.WAVES.Text = diff and string.format("%d \u{00B7} %s", diff.Waves, diff.Label) or "--"
		briefRows.UNITS.Text = #names > 0 and table.concat(names, " \u{00B7} ") or "--"
		briefRows.UNITS.TextColor3 = #names > 0 and C.Text or C.Orange
		briefRows.SKILLS.Text = string.format("%d / %d", #state.Skills, Items.SkillSlots)
		briefRows.DEFENSE.Text = string.format("%d / %d", #state.Defense, Items.DefenseSlots)
		for id, d in pairs(diffButtons) do
			local on = id == state.Difficulty
			d.Button.BackgroundTransparency = on and 0 or 1
			d.Title.TextColor3 = on and C.Bg or C.Text
			d.Waves.TextColor3 = on and C.Bg or C.Muted
		end
		startHB:SetEnabled(count > 0)
		startHB:SetSub(count > 0 and ("DEPLOY  //  " .. (diff and diff.Label or "")) or "ADD AT LEAST 1 UNIT")
	end

	------------------------------------------------------------ open / close + per-frame animation
	local conn
	local openedAt = 0
	local function step()
		local t = os.clock()
		for _, v in ipairs(views) do
			if v.Frame.Parent and v.Frame.Visible then
				aimView(v, t)
			end
		end
		-- scan line sweeping down the table
		local f = ((t - openedAt) % 4) / 4
		local y = 50 + 420 * f
		local lx, rx = TL.X + (BL.X - TL.X) * f, TR.X + (BR.X - TR.X) * f
		scanLine.Position = UDim2.fromOffset(lx, y)
		scanLine.Size = UDim2.fromOffset(rx - lx, 2)
		-- slide in
		local k = math.clamp((t - openedAt) / 0.35, 0, 1)
		stage.Position = UDim2.new(0.5, 0, 0.5, (1 - (1 - k) ^ 3) * 0 + (1 - k) ^ 3 * 30)
	end

	local screen = {}
	function screen.Open(location)
		state.Location = location
		locLabel.Text = location and ("TARGET: " .. string.upper(location.Name)) or ""
		root.Visible = true
		fit()
		openedAt = os.clock()
		if not lobbyModels then
			lobbyModels = ReplicatedStorage:FindFirstChild("LobbyModels")
			if not lobbyModels then
				task.spawn(function()
					lobbyModels = ReplicatedStorage:WaitForChild("LobbyModels", 20)
					for _, p in ipairs(pads) do
						p.View.Id = nil
					end
					refresh()
				end)
			end
		end
		buildAvatar()
		if conn then
			conn:Disconnect()
		end
		conn = RunService.RenderStepped:Connect(step)
		refresh()
	end
	function screen.Close()
		if picker.Visible then
			closePicker()
		end
		card.Frame.Visible = false
		root.Visible = false
		if conn then
			conn:Disconnect()
			conn = nil
		end
	end
	function screen.State()
		return state
	end
	refresh()
	return screen
end

return SquadScreen
