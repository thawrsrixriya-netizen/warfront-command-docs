-- StarterPlayerScripts.BM21RocketHUD (client, OWNER, 2026-12-01)
-- Small panel above each of YOUR BM-21s: rockets left (bar + "27 / 40") and what it is doing:
-- MOVING, READY IN 6s (standing-still countdown), NO TARGET, AIMING, FIRING, RELOAD 5:12.
-- Reads the server attributes set by WarServer.BM21Rockets on the vehicle model.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local T = require(RS:WaitForChild("LobbyTheme"))
local Config = require(RS:WaitForChild("BM21Config"))
local player = Players.LocalPlayer
local tanks = workspace:WaitForChild("CommandTanks")

local GuiService = game:GetService("GuiService")
local folder = Instance.new("ScreenGui") -- screen panel placed over the vehicle every frame (like the tank number labels)
folder.Name = "BM21RocketHUD"
folder.ResetOnSpawn = false
folder.DisplayOrder = 2
folder.Parent = player:WaitForChild("PlayerGui")

local boards = {} -- [model] = { Gui, Fill, Count, State }

local function make(model)
	local hull = model:FindFirstChild("Hull")
	local adornee = hull and (hull.PrimaryPart or hull:FindFirstChildWhichIsA("BasePart", true))
	if not adornee then return nil end
	local gui = Instance.new("Frame")
	gui.Name = model.Name
	gui.AnchorPoint = Vector2.new(0.5, 1)
	gui.Size = UDim2.fromOffset(118, 36)
	gui.BackgroundTransparency = 1
	gui.Parent = folder
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = T.Bg
	bg.BackgroundTransparency = 0.2
	bg.BorderSizePixel = 0
	bg.Parent = gui
	Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 4)
	local stroke = Instance.new("UIStroke", bg)
	stroke.Color = T.LineDim
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local function text(y, size, font, align)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromOffset(6, y)
		t.Size = UDim2.new(1, -12, 0, 14)
		t.Font = font
		t.TextSize = size
		t.TextColor3 = T.Text
		t.TextXAlignment = align or Enum.TextXAlignment.Left
		t.Parent = bg
		return t
	end
	local title = text(2, 11, T.Font)
	title.Text = "ROCKETS"
	local count = text(2, 11, T.FontBold, Enum.TextXAlignment.Right)
	local bar = Instance.new("Frame")
	bar.Position = UDim2.fromOffset(6, 17)
	bar.Size = UDim2.new(1, -12, 0, 4)
	bar.BackgroundColor3 = T.PanelHi
	bar.BorderSizePixel = 0
	bar.Parent = bg
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = T.Accent
	fill.BorderSizePixel = 0
	fill.Parent = bar
	local state = text(21, 11, T.FontBold)
	return { Gui = gui, Fill = fill, Count = count, State = state, Adornee = adornee }
end

local function fmt(seconds)
	seconds = math.max(0, math.ceil(seconds))
	if seconds >= 60 then return string.format("%d:%02d", seconds // 60, seconds % 60) end
	return seconds .. "s"
end

RunService.RenderStepped:Connect(function()
	local now = workspace:GetServerTimeNow()
	local alive = {}
	for _, m in ipairs(tanks:GetChildren()) do
		if m:GetAttribute("VehicleType") == "BM21" and m:GetAttribute("OwnerUserId") == player.UserId and m:GetAttribute("RocketsMax") then
			alive[m] = true
			local b = boards[m]
			if not b then
				b = make(m)
				boards[m] = b
			end
			if b then
				local top = m:GetPivot().Position + Vector3.new(0, 10, 0) -- above the vehicle number label
				local v, onScreen = workspace.CurrentCamera:WorldToViewportPoint(top)
				b.Gui.Visible = onScreen and v.Z < 1500
				b.Gui.Position = UDim2.fromOffset(v.X, v.Y - GuiService:GetGuiInset().Y)
				local max = m:GetAttribute("RocketsMax") or 40
				local left = m:GetAttribute("Rockets") or 0
				local reloadUntil = m:GetAttribute("RocketsReloadUntil")
				local st = m:GetAttribute("RocketState")
				local text, color, ratio = "", T.Muted, left / math.max(max, 1)
				if reloadUntil then
					text, color = "RELOAD " .. fmt(reloadUntil - now), T.Danger
					local total = Config.Reload
					ratio = 1 - math.clamp((reloadUntil - now) / total, 0, 1)
				elseif st == "Moving" then
					text = "MOVING"
				elseif st == "Settling" then
					text = "READY IN " .. fmt((m:GetAttribute("RocketsReadyAt") or now) - now)
				elseif st == "NoTarget" then
					text = "NO TARGET"
				elseif st == "Turning" then
					text, color = "AIMING", T.AccentSoft
				elseif st == "Firing" then
					text, color = "FIRING", T.Ok
				end
				b.Count.Text = reloadUntil and ("0 / " .. max) or string.format("%d / %d", left, max)
				b.State.Text, b.State.TextColor3 = text, color
				b.Fill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
				b.Fill.BackgroundColor3 = reloadUntil and T.Danger or T.Accent
			end
		end
	end
	for m, b in pairs(boards) do
		if not alive[m] then
			if b then b.Gui:Destroy() end
			boards[m] = nil
		end
	end
end)
