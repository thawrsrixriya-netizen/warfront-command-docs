-- StarterPlayerScripts.EngineerControls  (LocalScript, OWNER 2026-12-12)
-- Engineer unit, hotbar slot 6: place the research depot (square preview = the friend's UnitPlacementVisual,
-- Q / E rotate), then select the engineers (click / drag box) and click the ground to walk there.
-- Shows a small upgrade label over units that are being upgraded. Server: ServerScriptService.EngineerServer.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local Config = require(RS:WaitForChild("EngineerConfig"))
local Client = RS:WaitForChild("WarClient")
local InputMode = require(Client:WaitForChild("InputMode"))
local Aim = require(Client:WaitForChild("Aim"))
local Selection = require(Client:WaitForChild("UnitSelection"))
local UnitSlots = require(Client:WaitForChild("UnitSlots"))
local Panel = require(Client:WaitForChild("UnitCommandPanel"))
local Visual = require(Client:WaitForChild("UnitPlacementVisual"))
local Remote = RS:WaitForChild("Remotes"):WaitForChild("EngineerCommand")
local Check = require(RS:WaitForChild("WarShared"):WaitForChild("DefensePlacementCheck")) -- same rule as the server

local PLACE, CONTROL = "EngineerPlace", "EngineerControl"
local folder = workspace:WaitForChild("EngineerUnits")
local preview, yaw = nil, 0
local selected = {}
local ring = nil

local function mine(m)
	return m:GetAttribute("OwnerUserId") == player.UserId
end
local function myEngineers()
	local list = {}
	for _, m in ipairs(folder:GetChildren()) do
		if m:GetAttribute("Engineer") and mine(m) then table.insert(list, m) end
	end
	return list
end
local function myDepot()
	for _, m in ipairs(folder:GetChildren()) do
		if m:GetAttribute("EngineerDepot") and mine(m) then return m end
	end
end

-- command menu (left column)
local gui = Instance.new("ScreenGui")
gui.Name = "EngineerControls"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local menu = Instance.new("Frame")
menu.Name = "EngineerMenu"
menu.Visible = false
menu.Parent = gui
local info = Instance.new("TextLabel")
info.Name = "Info"
info.BackgroundTransparency = 1
info.Font = Enum.Font.Gotham
info.TextColor3 = Color3.fromRGB(200, 205, 215)
info.Text = "Click the ground: move"
info.Parent = menu
Panel.adopt(menu, { Title = "ENGINEERS" })

local function clearRing()
	if ring then ring:Destroy() ring = nil end
end
local function deselect()
	selected = {}
	menu.Visible = false
	clearRing()
end

local function selectUnits(list)
	InputMode.enter(CONTROL, deselect)
	selected = {}
	for _, m in ipairs(list) do table.insert(selected, m) end
	menu.Visible = #selected > 0
	clearRing()
	ring = Instance.new("Part")
	ring.Name = "EngineerRadius"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.08, Config.EngineerRadius * 2, Config.EngineerRadius * 2)
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.CastShadow = true, false, false, false, false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 200, 60)
	ring.Transparency = 0.8
	ring.Parent = workspace.CurrentCamera
end

local function stop()
	InputMode.blockClicks(0.25)
	Remote:FireServer("Stop", selected)
end
Panel.addButton(menu, "X  Stop", stop, 50)

local function engineerFromHit(result)
	local v = result and result.Instance
	while v and v ~= workspace do
		if v.Parent == folder then
			return (v:GetAttribute("Engineer") and mine(v)) and v or nil
		end
		v = v.Parent
	end
end

Selection.register("Engineer", {
	Mode = CONTROL,
	Action = function() return nil end,
	Select = selectUnits,
	Close = function() InputMode.exit(CONTROL) end,
	Units = myEngineers,
	Position = function(m) return m:GetPivot().Position end,
	Hit = engineerFromHit,
	OtherClick = function(result)
		if #selected == 0 or not result then return false end
		Remote:FireServer("Move", selected, result.Position)
		return true
	end,
})

-- placement
local function clearPreview()
	if preview then preview:Destroy() preview = nil end
end
local function startPlacement()
	if myDepot() then
		InputMode.blockClicks(0.25)
		return
	end
	if InputMode.get() == PLACE then InputMode.exit(PLACE) return end
	local look = workspace.CurrentCamera.CFrame.LookVector
	yaw = math.atan2(-look.X, -look.Z)
	InputMode.enter(PLACE, clearPreview)
	local s = Config.Depot.Size
	preview = Visual.new("EngineerDepotPreview", Vector3.new(s.X, 0.1, s.Z), workspace.CurrentCamera)
end

local function buildIcon(vp)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.Parent = vp
	vp.CurrentCamera = cam
	local m = Instance.new("Model")
	local function block(size, cf, color)
		local p = Instance.new("Part")
		p.Size, p.CFrame, p.Color, p.Anchored = size, cf, color, true
		p.Parent = m
	end
	block(Vector3.new(4, 0.3, 5), CFrame.new(0, 0, 0), Color3.fromRGB(70, 74, 66))
	block(Vector3.new(0.4, 2.5, 5), CFrame.new(-1.8, 1.3, 0), Color3.fromRGB(96, 104, 84))
	block(Vector3.new(0.4, 2.5, 5), CFrame.new(1.8, 1.3, 0), Color3.fromRGB(96, 104, 84))
	block(Vector3.new(4.4, 0.3, 5.4), CFrame.new(0, 2.7, 0), Color3.fromRGB(78, 86, 70))
	block(Vector3.new(0.7, 1.6, 0.5), CFrame.new(3, 0.95, 1), Color3.fromRGB(230, 150, 40))
	block(Vector3.new(0.5, 0.5, 0.5), CFrame.new(3, 2, 1), Color3.fromRGB(250, 210, 60))
	m:PivotTo(CFrame.Angles(0, math.rad(-35), 0))
	m.Parent = vp
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 4.5, 8), Vector3.new(0.4, 1, 0))
	return true
end

UnitSlots.register(6, {
	Name = "ENGINEER",
	Economy = "Engineer",
	LoadoutId = "Engineer",
	Mode = PLACE,
	Call = startPlacement,
	Count = function() return myDepot() and 1 or 0, Config.MaxPerPlayer end,
	BuildIcon = buildIcon,
	Hint = "Q / E rotate, click to place depot + 6 engineers",
})

UIS.InputBegan:Connect(function(input, processed)
	if InputMode.isTyping() then return end
	local mode = InputMode.get()
	if mode == PLACE then
		if input.KeyCode == Enum.KeyCode.Q then yaw += math.rad(15) return end
		if input.KeyCode == Enum.KeyCode.E then yaw -= math.rad(15) return end
		if input.KeyCode == Enum.KeyCode.X or input.KeyCode == Enum.KeyCode.Escape then
			InputMode.blockClicks(0.25) InputMode.exit(PLACE) return
		end
		if processed or input.UserInputType ~= Enum.UserInputType.MouseButton1 or InputMode.clicksBlocked() then return end
		local hit = Aim.groundHit()
		if hit then
			InputMode.blockClicks(0.3)
			Remote:FireServer("Place", hit, yaw)
			InputMode.exit(PLACE)
		end
	elseif mode == CONTROL then
		if input.KeyCode == Enum.KeyCode.X then stop() return end
		if input.KeyCode == Enum.KeyCode.Escape then InputMode.blockClicks(0.25) InputMode.exit(CONTROL) return end
	end
end)

-- upgrade labels over units being upgraded (and their level)
local labels = {}
local NAMES = { Damage = "DMG" }
local function labelFor(m, adornee)
	local b = labels[m]
	if b and b.Parent then return b end
	b = Instance.new("BillboardGui")
	b.Name = "UpgradeLabel"
	b.Size = UDim2.fromOffset(110, 30)
	b.StudsOffsetWorldSpace = Vector3.new(0, m:GetAttribute("CommandTank") and 7 or 4, 0)
	b.AlwaysOnTop = true
	b.MaxDistance = 350
	b.Adornee = adornee
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.Size = UDim2.new(1, 0, 0, 16)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 220, 120)
	t.TextStrokeTransparency = 0.3
	t.Parent = b
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Position = UDim2.fromOffset(15, 19)
	bar.Size = UDim2.fromOffset(80, 6)
	bar.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	bar.BorderSizePixel = 0
	bar.Parent = b
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = Color3.fromRGB(255, 200, 60)
	fill.Parent = bar
	b.Parent = gui
	labels[m] = b
	return b
end

local function refreshLabels()
	local seen = {}
	for _, name in ipairs({ "CommandTanks", "CommandInfantry" }) do
		local f = workspace:FindFirstChild(name)
		if f then
			for _, m in ipairs(f:GetChildren()) do
				local stat = m:GetAttribute("UpgradeStat")
				local by = m:GetAttribute("UpgradeBy")
				local adornee = m.PrimaryPart or m:FindFirstChild("HumanoidRootPart") or m:FindFirstChildWhichIsA("BasePart")
				if stat and by and adornee then
					seen[m] = true
					local b = labelFor(m, adornee)
					local level = m:GetAttribute("Upgrade" .. stat .. "Level") or 0
					local max = m:GetAttribute("Upgrade" .. stat .. "Max") or level
					b.Text.Text = string.format("%s %d/%d%s", NAMES[stat] or stat, level, max, by == "Depot" and "  DEPOT" or "")
					b.Bar.Fill.Size = UDim2.fromScale(math.clamp(m:GetAttribute("Upgrade" .. stat .. "Progress") or 0, 0, 1), 1)
				end
			end
		end
	end
	for m, b in pairs(labels) do
		if not seen[m] then b:Destroy() labels[m] = nil end
	end
end

local acc = 0
RunService.RenderStepped:Connect(function(dt)
	if preview then
		local hit = Aim.groundHit()
		if hit then
			Visual.move(preview, CFrame.new(hit + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, yaw, 0))
			-- green = can place, red = server would refuse (not flat / something in the way)
			local list = { folder, workspace.CurrentCamera }
			if player.Character then table.insert(list, player.Character) end
			for _, n in ipairs({ "ClientFX", "WarFX", "CommandInfantry" }) do
				local f = workspace:FindFirstChild(n)
				if f then table.insert(list, f) end
			end
			local ok = Check.fit(hit, yaw, Config.Depot.Size, list) ~= nil
			local foot = preview:FindFirstChild("Footprint")
			if foot then foot.Color = ok and Color3.fromRGB(120, 255, 120) or Color3.fromRGB(255, 80, 70) end
		end
	end
	if ring then
		local sum, n = Vector3.zero, 0
		for i = #selected, 1, -1 do
			if selected[i].Parent then sum += selected[i]:GetPivot().Position n += 1 else table.remove(selected, i) end
		end
		if n > 0 then
			local c = sum / n
			ring.CFrame = CFrame.new(c.X, c.Y - Config.EngineerSize.Y / 2 + 0.05, c.Z) * CFrame.Angles(0, 0, math.rad(90))
		end
	end
	acc += dt
	if acc >= 0.25 then
		acc = 0
		refreshLabels()
	end
end)
