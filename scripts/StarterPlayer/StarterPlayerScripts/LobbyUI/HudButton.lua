-- HudButton (client, owner): the lobby's "PLAY-style" button, shared by PlayScreen (NEXT, BACK) and SquadScreen
-- (START, BACK). Same look as the home page PLAY button: bright gold gradient, diagonal stripes, black round icon,
-- a small line above a big italic title, gold corner marks. Hover grows 6 % with a thick white edge, the text slides.
-- Kinds: "Primary" = gold when enabled, dark + muted when disabled (NEXT, START); "Secondary" = always dark with a gold
-- strip, like UNIT / SHOP on the home page (BACK). Colours: ReplicatedStorage.LobbyTheme.Hud.
-- API: local hb = HudButton.new(parent, { Name, Position, Size (Y in offset), AnchorPoint, Title, Sub, Icon, Kind })
--      hb.Button (TextButton - connect .Activated; attribute "Enabled"), hb.Holder, hb:SetEnabled(bool), hb:SetSub(text)
local TweenService = game:GetService("TweenService")
local C = require(game:GetService("ReplicatedStorage"):WaitForChild("LobbyTheme")).Hud
local ITALIC = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local WHITE = Color3.new(1, 1, 1)

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function tween(o, t, props)
	TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

local HudButton = {}
HudButton.__index = HudButton

function HudButton.new(parent, o)
	local self = setmetatable({}, HudButton)
	self.Kind = o.Kind or "Primary"
	local h = (o.Size and o.Size.Y.Offset > 0) and o.Size.Y.Offset or 80
	local holder = new("Frame", { Name = o.Name or "HudButton", AnchorPoint = o.AnchorPoint or Vector2.zero, Position = o.Position or UDim2.new(), Size = o.Size, BackgroundTransparency = 1, ZIndex = 5 }, parent)
	local b = new("TextButton", { Name = "Button", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 5 }, holder)
	self.Gradient = new("UIGradient", { Rotation = 15 }, b)
	self.Scale = new("UIScale", {}, b)
	self.Stroke = new("UIStroke", { Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	-- diagonal stripes on the right half
	local stripes = new("Frame", { Name = "Stripes", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.5, 1), BackgroundTransparency = 1, ClipsDescendants = true }, b)
	for i = 0, 22 do
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, i * 18, 0.5, 0), Size = UDim2.new(0, i % 2 == 0 and 6 or 2, 2.5, 0), Rotation = 28, BackgroundColor3 = WHITE, BackgroundTransparency = 0.85, BorderSizePixel = 0 }, stripes)
	end
	new("UIGradient", { Transparency = NumberSequence.new(1, 0) }, stripes)
	self.Strip = new("Frame", { Name = "Accent", Size = UDim2.new(0, 6, 1, 0), BorderSizePixel = 0 }, b)
	local content = new("Frame", { Name = "Content", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, b)
	self.Content = content
	local x = 22
	if o.Icon then
		local d = math.floor(h * 0.6)
		self.Ring = new("Frame", { Name = "Icon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 18, 0.5, 0), Size = UDim2.fromOffset(d, d), BorderSizePixel = 0 }, content)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, self.Ring)
		self.IconText = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(math.floor(d * 0.06), 0), Size = UDim2.fromScale(1, 1), Font = Enum.Font.Arial, TextSize = math.floor(d * 0.5), Text = o.Icon }, self.Ring)
		x = 18 + d + 14
	end
	local hasSub = o.Sub ~= nil
	local titleSize = o.TitleSize or math.floor(h * (hasSub and 0.46 or 0.5))
	self.SubLabel = new("TextLabel", { Name = "Sub", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, x, 0.5, -titleSize * 0.42), Size = UDim2.new(1, -x - 12, 0, 14), FontFace = BOLD, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = o.Sub or "", Visible = hasSub }, content)
	self.Title = new("TextLabel", { Name = "Title", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, x - 2, 0.5, hasSub and math.floor(h * 0.1) or 0), Size = UDim2.new(1, -x - 12, 0, titleSize + 8), FontFace = ITALIC, TextSize = titleSize, TextXAlignment = Enum.TextXAlignment.Left, Text = o.Title or "" }, content)
	-- gold corner marks around primary buttons (on the holder so the button's clip does not cut them)
	if self.Kind == "Primary" then
		for _, c in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
			local a = Vector2.new(c[1], c[2])
			local px, py = c[1] == 0 and -6 or 6, c[2] == 0 and -6 or 6
			new("Frame", { AnchorPoint = a, Position = UDim2.new(c[1], px, c[2], py), Size = UDim2.fromOffset(16, 2), BackgroundColor3 = C.Cyan, BorderSizePixel = 0 }, holder)
			new("Frame", { AnchorPoint = a, Position = UDim2.new(c[1], px, c[2], py), Size = UDim2.fromOffset(2, 16), BackgroundColor3 = C.Cyan, BorderSizePixel = 0 }, holder)
		end
	end
	self.Button, self.Holder = b, holder
	self.Hovered = false
	b.MouseEnter:Connect(function()
		self.Hovered = true
		self:_refreshHover()
	end)
	b.MouseLeave:Connect(function()
		self.Hovered = false
		self:_refreshHover()
	end)
	b.MouseButton1Down:Connect(function()
		if self:_active() then
			self.Scale.Scale = 0.95
			tween(self.Scale, 0.2, { Scale = self.Hovered and 1.06 or 1 })
		end
	end)
	self:SetEnabled(o.Enabled ~= false)
	return self
end

function HudButton:_active()
	return self.Kind == "Secondary" or self.Enabled
end

function HudButton:_refreshHover()
	local on = self.Hovered and self:_active()
	tween(self.Scale, 0.16, { Scale = on and 1.06 or 1 })
	tween(self.Stroke, 0.16, { Color = on and WHITE or self.BaseStroke, Transparency = on and 0 or self.BaseT, Thickness = on and 3 or 1 })
	tween(self.Content, 0.16, { Position = UDim2.fromOffset(on and 10 or 0, 0) })
	tween(self.Strip, 0.16, { Size = UDim2.new(0, on and 12 or 6, 1, 0) })
end

function HudButton:SetEnabled(on)
	self.Enabled = on
	local gold = self.Kind == "Primary" and on
	local secondary = self.Kind == "Secondary"
	self.Gradient.Color = gold and ColorSequence.new(C.OrangeHi, C.Orange) or ColorSequence.new(C.PanelHi, C.Bg)
	self.BaseStroke = gold and C.OrangeHi or C.Edge
	self.BaseT = gold and 0.3 or (secondary and 0.45 or 0.7)
	self.Stroke.Color, self.Stroke.Transparency = self.BaseStroke, self.BaseT
	self.Strip.BackgroundColor3 = gold and C.Bg or (secondary and C.Orange or C.CyanDim)
	self.Title.TextColor3 = gold and C.Bg or (secondary and C.Text or C.Muted)
	self.SubLabel.TextColor3 = gold and C.Bg or C.Cyan
	if self.Ring then
		self.Ring.BackgroundColor3 = gold and C.Bg or C.PanelHi
		self.IconText.TextColor3 = gold and C.OrangeHi or (secondary and C.Text or C.Muted)
	end
	self.Button:SetAttribute("Enabled", on)
	self:_refreshHover()
end

function HudButton:SetSub(text)
	self.SubLabel.Text = text or ""
end

return HudButton
