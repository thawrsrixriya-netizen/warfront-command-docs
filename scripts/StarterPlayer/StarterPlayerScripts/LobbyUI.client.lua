-- LobbyUI (client, owner): the lobby shown when a player joins. Colours + home camera: ReplicatedStorage.LobbyTheme.
-- Home page (owner, 2026-12-03): the live 3D map behind the menu (camera LobbyTheme.HomeCamera on the friend's Grad
-- rocket scene). Camera and menu drift with the mouse. Top-left: player card + logo; left: PLAY (big) / UNIT / SHOP /
-- TRADE (SOON); top-right: settings + leaderboard squares. Hover = the button grows with a white outline.
-- Colours: LobbyTheme.Hud (gold lines, white edges, black, bright gold PLAY) - the same as the PLAY map and SQUAD pages. Changing page plays a
-- short wipe (black band with a gold edge).
-- PLAY opens the battlefield map (child module PlayScreen). UNIT, SHOP, TRADE and the two squares do nothing yet.
-- While the lobby is open it covers the match and swallows game keys. START on the SQUAD screen shows the friend's
-- loading screen (ReplicatedFirst.WarfrontLoading.Template), closes the lobby behind it and fades into the match
-- (same place for now - separate match places come later). On close the camera goes back to the character.
-- Other scripts: player attribute InLobby (true while open).
local Players = game:GetService("Players")
local ContextActionService = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local player = Players.LocalPlayer

local T = require(ReplicatedStorage:WaitForChild("LobbyTheme"))
local H = T.Hud -- shared "tactical HUD" colours of every lobby page (cyan lines, orange main action)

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
local ITALIC = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

local gui = new("ScreenGui", { Name = "Lobby", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 50, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))

---------------------------------------------------------------- background (blocks clicks to the match behind)
-- see-through on the home page (the 3D map shows), solid behind the sub-screens (PLAY map, SQUAD)
local background = new("TextButton", { Name = "Background", Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.Bg, BorderSizePixel = 0 }, gui)

local main = new("Frame", { Name = "Main", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, gui)
local function syncBackground()
	background.BackgroundTransparency = main.Visible and 1 or 0
end
main:GetPropertyChangedSignal("Visible"):Connect(syncBackground)
syncBackground()

-- dark fades so the white text reads over the 3D scene
local function shade(name, props, rotation, from, to)
	props.Name = name
	props.BackgroundColor3 = Color3.new(0, 0, 0)
	props.BorderSizePixel = 0
	local f = new("Frame", props, main)
	new("UIGradient", { Rotation = rotation, Transparency = NumberSequence.new(from, to) }, f)
	return f
end
shade("ShadeLeft", { Size = UDim2.fromScale(0.58, 1) }, 0, 0.12, 1)
shade("ShadeTop", { Size = UDim2.new(1, 0, 0, 150) }, 90, 0.4, 1)
shade("ShadeBottom", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 220) }, -90, 0.25, 1)

-- left side, laid out for a 1080 px tall screen and scaled to the real height
local left = new("Frame", { Name = "Left", Size = UDim2.fromOffset(640, 1080), BackgroundTransparency = 1 }, main)
local leftScale = new("UIScale", {}, left)
local right = new("Frame", { Name = "TopRight", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(200, 110), BackgroundTransparency = 1 }, main)
local rightScale = new("UIScale", {}, right)
local function rescale()
	local h = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.Y) or 1080
	local s = math.clamp(h / 1080, 0.55, 1.4)
	leftScale.Scale, rightScale.Scale = s, s
end
rescale()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

---------------------------------------------------------------- player card (top-left)
local card = new("Frame", { Name = "PlayerCard", Position = UDim2.fromOffset(36, 28), Size = UDim2.fromOffset(340, 64), BackgroundTransparency = 1 }, left)
local avatar = new("ImageLabel", { Name = "Avatar", Size = UDim2.fromOffset(60, 60), BackgroundColor3 = T.Panel, BackgroundTransparency = 0.2, BorderSizePixel = 0, Image = "" }, card)
new("UIStroke", { Color = H.Cyan, Thickness = 2 }, avatar)
task.spawn(function()
	local ok, img = pcall(function()
		return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
	end)
	if ok then
		avatar.Image = img
	end
end)
new("TextLabel", { Name = "DisplayName", BackgroundTransparency = 1, Position = UDim2.fromOffset(74, 6), Size = UDim2.fromOffset(260, 28), FontFace = ITALIC, TextSize = 24, TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = string.upper(player.DisplayName) }, card)
new("TextLabel", { Name = "UserName", BackgroundTransparency = 1, Position = UDim2.fromOffset(74, 34), Size = UDim2.fromOffset(260, 18), FontFace = BOLD, TextSize = 14, TextColor3 = H.Cyan, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = "@" .. player.Name }, card)

---------------------------------------------------------------- logo
local logo = new("Frame", { Name = "Logo", Position = UDim2.fromOffset(34, 120), Size = UDim2.fromOffset(520, 150), BackgroundTransparency = 1, Rotation = -3 }, left)
local logoTop = new("TextLabel", { Name = "Warfront", BackgroundTransparency = 1, Size = UDim2.fromOffset(520, 86), FontFace = ITALIC, TextSize = 84, TextColor3 = T.Text, TextXAlignment = Enum.TextXAlignment.Left, Text = "WARFRONT" }, logo)
new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 3, Transparency = 0.35 }, logoTop)
local logoBottom = new("TextLabel", { Name = "Command", BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 78), Size = UDim2.fromOffset(420, 52), FontFace = ITALIC, TextSize = 50, TextColor3 = H.Orange, TextXAlignment = Enum.TextXAlignment.Left, Text = "COMMAND" }, logo)
new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2, Transparency = 0.4 }, logoBottom)
new("Frame", { Name = "Bar", Position = UDim2.fromOffset(268, 100), Size = UDim2.fromOffset(200, 4), BackgroundColor3 = H.Orange, BorderSizePixel = 0 }, logo)
new("Frame", { Name = "Bar2", Position = UDim2.fromOffset(268, 110), Size = UDim2.fromOffset(120, 2), BackgroundColor3 = H.Cyan, BackgroundTransparency = 0.3, BorderSizePixel = 0 }, logo)

---------------------------------------------------------------- menu buttons
local menu = new("Frame", { Name = "Menu", Position = UDim2.fromOffset(40, 318), Size = UDim2.fromOffset(500, 520), BackgroundTransparency = 1 }, left)
local buttons = {}
local function stripes(parent, transparency)
	local box = new("Frame", { Name = "Stripes", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.5, 1), BackgroundTransparency = 1, ClipsDescendants = true }, parent)
	for i = 0, 14 do
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, i * 18, 0.5, 0), Size = UDim2.new(0, i % 2 == 0 and 6 or 2, 2.5, 0), Rotation = 28, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = transparency, BorderSizePixel = 0 }, box)
	end
	new("UIGradient", { Transparency = NumberSequence.new(1, 0) }, box)
	return box
end
local function menuButton(y, key, title, sub, opts)
	opts = opts or {}
	local big, disabled = opts.big, opts.disabled
	local w, h = big and 480 or 420, big and 128 or 78
	local holder = new("Frame", { Name = key .. "Slot", Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1 }, menu)
	local b = new("TextButton", {
		Name = key,
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = big and Color3.new(1, 1, 1) or H.Bg,
		BackgroundTransparency = big and 0 or 0.25,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, holder)
	if big then
		for _, c in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
			local o = Vector2.new(c[1], c[2])
			local px, py = c[1] == 0 and -6 or 6, c[2] == 0 and -6 or 6
			new("Frame", { AnchorPoint = o, Position = UDim2.new(c[1], px, c[2], py), Size = UDim2.fromOffset(16, 2), BackgroundColor3 = H.Cyan, BorderSizePixel = 0 }, holder)
			new("Frame", { AnchorPoint = o, Position = UDim2.new(c[1], px, c[2], py), Size = UDim2.fromOffset(2, 16), BackgroundColor3 = H.Cyan, BorderSizePixel = 0 }, holder)
		end
		new("UIGradient", { Rotation = 15, Color = ColorSequence.new(H.OrangeHi, H.Orange) }, b)
	else
		new("UIGradient", { Rotation = 0, Color = ColorSequence.new(H.PanelHi, H.Bg) }, b)
	end
	local scale = new("UIScale", {}, b)
	local baseStroke = big and 0.3 or 0.45
	local baseColor = big and H.OrangeHi or H.Edge
	local stroke = new("UIStroke", { Color = baseColor, Thickness = 1, Transparency = baseStroke, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	stripes(b, big and 0.82 or 0.9)
	local strip = new("Frame", { Name = "Accent", Size = UDim2.new(0, 6, 1, 0), BackgroundColor3 = big and H.Bg or (disabled and H.CyanDim or H.Orange), BorderSizePixel = 0 }, b)
	local content = new("Frame", { Name = "Content", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, b)
	local textX = 26
	if big then
		local ring = new("Frame", { Name = "PlayIcon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 26, 0.5, 0), Size = UDim2.fromOffset(70, 70), BackgroundColor3 = H.Bg, BorderSizePixel = 0 }, content)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, ring)
		new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(5, 0), Size = UDim2.fromScale(1, 1), Font = Enum.Font.Arial, TextSize = 34, TextColor3 = H.OrangeHi, Text = "\u{25B6}" }, ring)
		textX = 114
	end
	local dark = big and H.Bg or H.Text
	new("TextLabel", { Name = "Sub", BackgroundTransparency = 1, Position = UDim2.fromOffset(textX, big and 20 or 10), Size = UDim2.fromOffset(w - textX - 20, 16), FontFace = BOLD, TextSize = big and 15 or 13, TextColor3 = big and H.Bg or (disabled and H.Muted or H.Cyan), TextXAlignment = Enum.TextXAlignment.Left, Text = sub }, content)
	local label = new("TextLabel", { Name = "Title", BackgroundTransparency = 1, Position = UDim2.fromOffset(textX - 2, big and 36 or 26), Size = UDim2.fromOffset(w - textX - 20, big and 72 or 46), FontFace = ITALIC, TextSize = big and 66 or 40, TextColor3 = disabled and H.Muted or dark, TextXAlignment = Enum.TextXAlignment.Left, Text = title }, content)
	if disabled then
		new("TextLabel", { Name = "Tag", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 0), Size = UDim2.fromOffset(80, 20), FontFace = BOLD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = H.Orange, Text = "SOON" }, b)
	end
	local function hover(on)
		if disabled then
			return
		end
		tween(scale, 0.16, { Scale = on and 1.06 or 1 })
		tween(stroke, 0.16, { Color = on and Color3.new(1, 1, 1) or baseColor, Transparency = on and 0 or baseStroke, Thickness = on and 3 or 1 })
		tween(content, 0.16, { Position = UDim2.fromOffset(on and 10 or 0, 0) })
		tween(strip, 0.16, { Size = UDim2.new(0, on and 12 or 6, 1, 0) })
		if not big then
			tween(b, 0.16, { BackgroundTransparency = on and 0.05 or 0.25 })
		end
	end
	b.MouseEnter:Connect(function() hover(true) end)
	b.MouseLeave:Connect(function() hover(false) end)
	b.Activated:Connect(function()
		if disabled then
			return
		end
		scale.Scale = 0.96
		tween(scale, 0.2, { Scale = 1.06 }, Enum.EasingStyle.Back)
	end)
	buttons[key] = b
	return b
end
menuButton(0, "PLAY", "PLAY", "SELECT MAP  \u{2022}  SQUAD  \u{2022}  DEPLOY", { big = true })
menuButton(150, "UNIT", "UNIT", "YOUR UNITS")
menuButton(242, "SHOP", "SHOP", "EQUIPMENT")
menuButton(334, "TRADE", "TRADE", "TRADE WITH PLAYERS", { disabled = true })

---------------------------------------------------------------- settings + leaderboard squares (top-right)
local function squareButton(x, name, icon)
	local b = new("ImageButton", { Name = name, AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, x, 0, 28), Size = UDim2.fromOffset(54, 54), BackgroundColor3 = H.Panel, BackgroundTransparency = 0.25, BorderSizePixel = 0, Image = "" }, right)
	local scale = new("UIScale", {}, b)
	local stroke = new("UIStroke", { Color = H.Edge, Thickness = 1, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 1, Image = icon, ImageColor3 = H.Text }, b)
	b.MouseEnter:Connect(function()
		tween(scale, 0.14, { Scale = 1.1 })
		tween(stroke, 0.14, { Transparency = 0, Thickness = 2 })
	end)
	b.MouseLeave:Connect(function()
		tween(scale, 0.14, { Scale = 1 })
		tween(stroke, 0.14, { Transparency = 0.6, Thickness = 1 })
	end)
	b.Activated:Connect(function()
		scale.Scale = 0.92
		tween(scale, 0.2, { Scale = 1.1 }, Enum.EasingStyle.Back)
	end)
	buttons[name] = b
	return b
end
squareButton(-30, "Settings", "rbxasset://textures/ui/Settings/MenuBarIcons/GameSettingsTab.png")
squareButton(-96, "Leaderboard", "rbxasset://textures/ui/Settings/MenuBarIcons/PlayersTabIcon.png")

---------------------------------------------------------------- 3D view + mouse drift (only while the lobby is open)
local HC = T.HomeCamera
local VIEW_STEP = "LobbyHomeView"
local mx, my = 0, 0
local savedFov
local function homeStep(dt)
	local cam = workspace.CurrentCamera
	local vp = cam.ViewportSize
	local m = UserInputService:GetMouseLocation()
	local tx = math.clamp(m.X / math.max(vp.X, 1) * 2 - 1, -1, 1)
	local ty = math.clamp(m.Y / math.max(vp.Y, 1) * 2 - 1, -1, 1)
	local a = 1 - math.exp(-dt * 4)
	mx += (tx - mx) * a
	my += (ty - my) * a
	local t = os.clock()
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = HC.FOV
	cam.CFrame = CFrame.lookAt(HC.Eye, HC.Look)
		* CFrame.new(mx * HC.Slide, -my * HC.Slide * 0.5, 0)
		* CFrame.Angles(math.rad(-my * HC.Pitch + math.sin(t * 0.5) * 0.2), math.rad(-mx * HC.Yaw + math.sin(t * 0.33) * 0.3), 0)
	-- the menu drifts the other way (no Rotation: a rotated parent turns off ClipsDescendants)
	left.Position = UDim2.fromOffset(-mx * 16, -my * 10)
	right.Position = UDim2.new(1, -mx * 10, 0, -my * 6)
end
local streamToken = 0
local function startView()
	savedFov = workspace.CurrentCamera.FieldOfView
	RunService:BindToRenderStep(VIEW_STEP, Enum.RenderPriority.Camera.Value + 5, homeStep)
	streamToken += 1
	local token = streamToken
	task.spawn(function() -- keep the scene loaded (StreamingEnabled)
		while token == streamToken do
			pcall(function()
				player:RequestStreamAroundAsync(HC.Look, 10)
			end)
			task.wait(8)
		end
	end)
end
local function stopView()
	streamToken += 1
	RunService:UnbindFromRenderStep(VIEW_STEP)
	local cam = workspace.CurrentCamera
	cam.FieldOfView = savedFov or 70
	cam.CameraType = Enum.CameraType.Custom
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		cam.CameraSubject = humanoid
	end
end

---------------------------------------------------------------- open / close (admin test)
local SINK = "LobbySinkKeys"
local KEYS = {
	Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six,
	Enum.KeyCode.M, Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Space,
	Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.Z, Enum.KeyCode.F, Enum.KeyCode.T, Enum.KeyCode.C, Enum.KeyCode.G,
	Enum.KeyCode.X, Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right,
}
-- the match HUD would show through the see-through home page: other screens are switched off while the lobby is
-- open and switched back on when it closes (only the ones this script switched off). Loading screens (DisplayOrder
-- above the lobby) are left alone.
local hidden = {}
local hideToken = 0
local function hideOthers()
	hideToken += 1
	local token = hideToken
	task.spawn(function()
		while token == hideToken do
			for _, g in ipairs(player.PlayerGui:GetChildren()) do
				if g ~= gui and g:IsA("ScreenGui") and g.Enabled and g.DisplayOrder <= gui.DisplayOrder and g.Name ~= "MatchLoadingScreen" then
					hidden[g] = true
					g.Enabled = false
				end
			end
			task.wait(0.5)
		end
	end)
end
local function showOthers()
	hideToken += 1
	for g in pairs(hidden) do
		if g.Parent then
			g.Enabled = true
		end
	end
	hidden = {}
end
local viewOn = false
local function setOpen(open)
	if open ~= viewOn then
		viewOn = open
		if open then
			startView()
			hideOthers()
		else
			stopView()
			showOthers()
		end
	end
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

-- page change: a navy band with a cyan edge sweeps left -> right; the pages swap while it covers the screen
local wipe = new("Frame", { Name = "Wipe", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(0, 0), Size = UDim2.new(1.4, 0, 1, 0), BackgroundColor3 = H.Bg, BorderSizePixel = 0, ZIndex = 50, Visible = false }, gui)
new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.18, 0), NumberSequenceKeypoint.new(1, 0) }) }, wipe)
new("Frame", { Name = "Edge", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = H.Cyan, BorderSizePixel = 0, ZIndex = 51 }, wipe)
new("Frame", { Name = "Glow", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 0), Size = UDim2.new(0, 60, 1, 0), BackgroundColor3 = H.Cyan, BackgroundTransparency = 0.85, BorderSizePixel = 0, ZIndex = 51 }, wipe)
local wiping = false
local function transition(swap)
	if wiping then
		return
	end
	wiping = true
	wipe.Position = UDim2.fromScale(0, 0)
	wipe.Visible = true
	local a = TweenService:Create(wipe, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(1.2, 0) })
	a:Play()
	a.Completed:Wait()
	swap()
	local b = TweenService:Create(wipe, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromScale(2.45, 0) })
	b:Play()
	b.Completed:Wait()
	wipe.Visible = false
	wiping = false
end

squad = SquadScreen.new(gui, function()
	transition(function()
		squad.Close()
		play.Open()
	end)
end, function(state)
	task.spawn(startMatch, state)
end)
play = PlayScreen.new(gui, function()
	transition(function()
		play.Close()
		main.Visible = true
	end)
end, function(location)
	transition(function()
		play.Close()
		squad.Open(location)
	end)
end)
buttons.PLAY.Activated:Connect(function()
	transition(function()
		main.Visible = false
		play.Open()
	end)
end)

setOpen(true)
