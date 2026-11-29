-- LobbyUI (client, owner): the 2D lobby shown when a player joins. Colours: ReplicatedStorage.LobbyTheme.
-- Home page (owner's sketch 2026-11-29): left steel column with Play / Unit / Shop / Trade (SOON) and two small
-- squares (settings, leaderboard); right side a big picture (LobbyTheme.HomeImage) above three empty boxes.
-- PLAY opens the battlefield map (child module PlayScreen). UNIT, SHOP, TRADE and the two squares do nothing yet.
-- While the lobby is open it covers the match and swallows game keys. START on the SQUAD screen shows the friend's
-- loading screen (ReplicatedFirst.WarfrontLoading.Template), closes the lobby behind it and fades into the match
-- (same place for now - separate match places come later).
-- Other scripts: player attribute InLobby (true while open).
local Players = game:GetService("Players")
local ContextActionService = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer

local T = require(ReplicatedStorage:WaitForChild("LobbyTheme"))

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function line(props, parent) -- a thin white line
	props.BackgroundColor3 = props.BackgroundColor3 or T.Line
	props.BorderSizePixel = 0
	return new("Frame", props, parent)
end
local function outline(p, color, thickness)
	return new("UIStroke", { Color = color or T.Line, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end

local gui = new("ScreenGui", { Name = "Lobby", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 50, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))

---------------------------------------------------------------- background (blocks clicks to the match behind)
new("TextButton", { Name = "Background", Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.Bg, BorderSizePixel = 0 }, gui)

-- the home page (owner's sketch 2026-11-29); hidden while a sub-screen such as PLAY is open
local main = new("Frame", { Name = "Main", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, gui)
local frame = new("Frame", { Name = "Frame", Position = UDim2.fromOffset(24, 24), Size = UDim2.new(1, -48, 1, -48), BackgroundColor3 = T.Panel, BorderSizePixel = 0 }, main)
outline(frame)
line({ Name = "TopLine2", Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, 0, 0, 1) }, frame)

---------------------------------------------------------------- left column: steel panel with diagonal rain streaks
local LEFT_W = 0.27
local column = new("Frame", { Name = "Menu", Position = UDim2.fromOffset(0, 5), Size = UDim2.new(LEFT_W, 0, 1, -5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ClipsDescendants = true }, frame)
new("UIGradient", { Rotation = 90, Color = ColorSequence.new(T.PanelHi, T.Panel) }, column)
for i = -20, 60 do
	new("Frame", { Name = "Streak", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, i * 14, 0.5, 0), Size = UDim2.new(0, 1, 2.4, 0), Rotation = 18, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = (i % 3 == 0) and 0.9 or 0.95, BorderSizePixel = 0 }, column)
end
-- double vertical line between the column and the right side
line({ Name = "SplitA", Position = UDim2.new(LEFT_W, 0, 0, 5), Size = UDim2.new(0, 1, 1, -5) }, frame)
line({ Name = "SplitB", Position = UDim2.new(LEFT_W, 4, 0, 5), Size = UDim2.new(0, 1, 1, -5) }, frame)

local buttons = {}
local function pressAnim(b)
	local sc = b:FindFirstChildOfClass("UIScale") or new("UIScale", {}, b)
	sc.Scale = 0.94
	TweenService:Create(sc, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end
local function menuButton(i, title, disabled)
	local b = new("TextButton", {
		Name = string.upper(title),
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.15 + (i - 1) * 0.2),
		Size = UDim2.new(0.58, 0, 0, 66),
		BackgroundColor3 = T.Button,
		BorderSizePixel = 0,
	}, column)
	new("UISizeConstraint", { MinSize = Vector2.new(170, 0), MaxSize = Vector2.new(320, 90) }, b)
	local stroke = outline(b, disabled and T.LineDim or T.Line, 1)
	local label = new("TextLabel", { Name = "Title", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = T.Font, TextSize = 32, TextColor3 = disabled and T.Muted or T.Text, Text = title }, b)
	if disabled then
		new("TextLabel", { Name = "Tag", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 4), Size = UDim2.fromOffset(60, 14), Font = T.FontBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = T.Accent, Text = "SOON" }, b)
	end
	b.MouseEnter:Connect(function()
		if disabled then return end
		stroke.Color, stroke.Thickness = T.Accent, 2
		label.TextColor3 = T.AccentSoft
		TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = T.PanelHi }):Play()
	end)
	b.MouseLeave:Connect(function()
		if disabled then return end
		stroke.Color, stroke.Thickness = T.Line, 1
		label.TextColor3 = T.Text
		TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = T.Button }):Play()
	end)
	b.Activated:Connect(function()
		if not disabled then pressAnim(b) end
	end)
	buttons[string.upper(title)] = b
	return b
end
menuButton(1, "Play")
menuButton(2, "Unit")
menuButton(3, "Shop")
menuButton(4, "Trade", true)

-- two small square buttons in the bottom-left corner: settings, leaderboard
local function squareButton(x, name, icon)
	local b = new("ImageButton", { Name = name, AutoButtonColor = false, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, x, 1, -12), Size = UDim2.fromOffset(40, 40), BackgroundColor3 = T.Button, BorderSizePixel = 0, Image = "" }, column)
	local stroke = outline(b)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1, Image = icon, ImageColor3 = T.Text }, b)
	b.MouseEnter:Connect(function() stroke.Color, stroke.Thickness = T.Accent, 2 end)
	b.MouseLeave:Connect(function() stroke.Color, stroke.Thickness = T.Line, 1 end)
	b.Activated:Connect(function() pressAnim(b) end)
	buttons[name] = b
	return b
end
squareButton(12, "Settings", "rbxasset://textures/ui/Settings/MenuBarIcons/GameSettingsTab.png")
squareButton(60, "Leaderboard", "rbxasset://textures/ui/Settings/MenuBarIcons/PlayersTabIcon.png")

---------------------------------------------------------------- right side: big picture on top, three boxes below
local right = new("Frame", { Name = "Right", Position = UDim2.new(LEFT_W, 5, 0, 5), Size = UDim2.new(1 - LEFT_W, -5, 1, -5), BackgroundTransparency = 1 }, frame)
local PIC_H = 0.64
local picture = new("ImageLabel", { Name = "Picture", Size = UDim2.new(1, 0, PIC_H, 0), BackgroundColor3 = T.PanelHi, BorderSizePixel = 0, Image = T.HomeImage or "", ScaleType = Enum.ScaleType.Crop, ClipsDescendants = true }, right)
if (T.HomeImage or "") == "" then
	new("TextLabel", { Name = "Placeholder", BackgroundTransparency = 1, Position = UDim2.fromScale(0, 0.12), Size = UDim2.new(1, 0, 0, 40), Font = T.Font, TextSize = 26, TextColor3 = T.Text, TextTransparency = 0.25, Text = "TEMPORARY IMAGE" }, picture)
end
-- a soft dark fade at the bottom of the picture
local fade = new("Frame", { Name = "Fade", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0.35), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0 }, picture)
new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0.45) }, fade)
-- double horizontal line under the picture
line({ Name = "SplitC", Position = UDim2.new(0, 0, PIC_H, 0), Size = UDim2.new(1, 0, 0, 1) }, right)
line({ Name = "SplitD", Position = UDim2.new(0, 0, PIC_H, 4), Size = UDim2.new(1, 0, 0, 1) }, right)
local row = new("Frame", { Name = "Boxes", Position = UDim2.new(0, 14, PIC_H, 20), Size = UDim2.new(1, -28, 1 - PIC_H, -34), BackgroundTransparency = 1 }, right)
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0.03, 0), SortOrder = Enum.SortOrder.LayoutOrder }, row)
for i = 1, 3 do
	local box = new("Frame", { Name = "Box" .. i, LayoutOrder = i, Size = UDim2.new(0.313, 0, 1, 0), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55, BorderSizePixel = 0 }, row)
	outline(box)
end

---------------------------------------------------------------- open / close (admin test)
local SINK = "LobbySinkKeys"
local KEYS = {
	Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six,
	Enum.KeyCode.M, Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Space,
	Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.Z, Enum.KeyCode.F, Enum.KeyCode.T, Enum.KeyCode.C, Enum.KeyCode.G,
	Enum.KeyCode.X, Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right,
}
local function setOpen(open)
	gui.Enabled = open
	player:SetAttribute("InLobby", open)
	if open then
		ContextActionService:BindActionAtPriority(SINK, function()
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value + 200, table.unpack(KEYS))
	else
		ContextActionService:UnbindAction(SINK)
	end
end



---------------------------------------------------------------- PLAY -> battlefield map screen (child module PlayScreen)
local PlayScreen = require(script:WaitForChild("PlayScreen"))
local SquadScreen = require(script:WaitForChild("SquadScreen"))
local play, squad
-- map NEXT -> squad screen (child module SquadScreen); squad BACK -> map
-- START: friend's loading screen (a copy of its Template) covers the screen, the lobby closes behind it,
-- then it fades out into the match. Input is blocked while it shows.
local function startMatch(state)
	local template = game:GetService("ReplicatedFirst"):FindFirstChild("WarfrontLoading")
	template = template and template:FindFirstChild("Template")
	local minimum = template and template.Parent:GetAttribute("MinimumDisplaySeconds") or 1.35
	local cover, canvas
	if template then
		cover = template:Clone()
		cover.Name = "MatchLoadingScreen"
		canvas = cover:FindFirstChild("BlackScreen")
		if canvas then
			canvas.GroupTransparency = 1
		end
		cover.Parent = player.PlayerGui
	end
	ContextActionService:BindActionAtPriority("LobbyStartLoading", function()
		return Enum.ContextActionResult.Sink
	end, false, 10000, Enum.UserInputType.Keyboard, Enum.UserInputType.MouseButton1, Enum.UserInputType.MouseButton2, Enum.UserInputType.MouseWheel, Enum.UserInputType.Touch)
	if canvas then
		TweenService:Create(canvas, TweenInfo.new(0.35), { GroupTransparency = 0 }):Play()
		task.wait(0.4)
	end
	player:SetAttribute("LobbyDifficulty", state and state.Difficulty or nil)
	-- the equipped units decide the match hotbar (slot order = SQUAD slot order)
	local units = state and state.Units or {}
	player:SetAttribute("LobbyUnits", table.concat(units, ","))
	require(game:GetService("ReplicatedStorage"):WaitForChild("WarClient"):WaitForChild("UnitSlots")).setLoadout(units)
	squad.Close()
	main.Visible = true
	setOpen(false)
	task.wait(math.max(minimum, 1.5))
	if canvas then
		local t = TweenService:Create(canvas, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 1 })
		t:Play()
		t.Completed:Wait()
	end
	ContextActionService:UnbindAction("LobbyStartLoading")
	if cover then
		cover:Destroy()
	end
end

squad = SquadScreen.new(gui, function()
	squad.Close()
	play.Open()
end, function(state)
	task.spawn(startMatch, state)
end)
play = PlayScreen.new(gui, function()
	play.Close()
	main.Visible = true
end, function(location)
	play.Close()
	squad.Open(location)
end)
buttons.PLAY.Activated:Connect(function()
	main.Visible = false
	play.Open()
end)

setOpen(true)
