-- StarterPlayerScripts.EngineerControls  (LocalScript, OWNER 2026-12-12)
-- Engineer unit, hotbar slot 6: place the research depot (square preview = the friend's UnitPlacementVisual,
-- Q / E rotate), then select the engineer team (click one = all 6) and click the ground to walk there,
-- or U / "Upgrade" then click one of your units (vehicle or soldier = whole squad): the team walks to it and
-- upgrades it. Up to 2 units at once (the team splits; slower per unit). Yellow rings mark the chosen units.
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
local action = nil -- nil | "Upgrade"
local rings = {} -- [unit model] = ring part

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

local function setAction(a)
	action = a
	info.Text = a == "Upgrade" and "Click one of your units (Esc = cancel)" or "Click the ground: move"
end
local function deselect()
	selected = {}
	menu.Visible = false
	setAction(nil)
end

-- the 6 engineers are one team: selecting any of them selects all
local function selectUnits()
	InputMode.enter(CONTROL, deselect)
	selected = myEngineers()
	menu.Visible = #selected > 0
	setAction(nil)
end

local function stop()
	InputMode.blockClicks(0.25)
	Remote:FireServer("Stop", selected)
end
Panel.addButton(menu, "U  Upgrade a unit (max 2)", function()
	InputMode.blockClicks(0.25)
	setAction("Upgrade")
end, 40)
Panel.addButton(menu, "X  Stop", stop, 50)

-- clicked unit: a vehicle (CommandTanks) or a soldier (CommandInfantry); soldiers are small, so also the nearest
-- soldier / vehicle to the clicked point counts
local pickParams = RaycastParams.new()
pickParams.FilterType = Enum.RaycastFilterType.Exclude
local function unitAt(hit)
	-- own ray: Aim.groundHit skips vehicles on purpose (move clicks go to the ground under them)
	local list = { folder, workspace.CurrentCamera }
	if player.Character then table.insert(list, player.Character) end
	local fx = workspace:FindFirstChild("ClientFX")
	if fx then table.insert(list, fx) end
	pickParams.FilterDescendantsInstances = list
	local ray = Aim.mouseRay()
	local result = workspace:Raycast(ray.Origin, ray.Direction * 5000, pickParams)
	if result then hit = result.Position end
	local v = result and result.Instance
	while v and v ~= workspace do
		if v.Parent and (v.Parent.Name == "CommandTanks" or v.Parent.Name == "CommandInfantry") and v:IsA("Model") then return v end
		v = v.Parent
	end
	if not hit then return nil end
	local best, bd = nil, math.huge
	for _, spec in ipairs({ { "CommandTanks", 7 }, { "CommandInfantry", 3 } }) do
		local f = workspace:FindFirstChild(spec[1])
		for _, m in ipairs(f and f:GetChildren() or {}) do
			if m:IsA("Model") then
				local p = m:GetPivot().Position
				local d = Vector3.new(p.X - hit.X, 0, p.Z - hit.Z).Magnitude
				if d < spec[2] and d < bd then best, bd = m, d end
			end
		end
	end
	return best
end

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
	Action = function() return action end,
	Select = selectUnits,
	Key = function() return "EngineerTeam" end,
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
		if input.KeyCode == Enum.KeyCode.U then InputMode.blockClicks(0.25) setAction("Upgrade") return end
		if input.KeyCode == Enum.KeyCode.Escape then
			InputMode.blockClicks(0.25)
			if action then setAction(nil) else InputMode.exit(CONTROL) end
			return
		end
		if action == "Upgrade" and input.UserInputType == Enum.UserInputType.MouseButton1 and not processed and not InputMode.clicksBlocked() then
			InputMode.blockClicks(0.3)
			local hit, result = Aim.groundHit()
			local unit = unitAt(hit, result)
			if unit then Remote:FireServer("Upgrade", unit) end
			setAction(nil)
		end
	end
end)

-- upgrade labels over units being upgraded (and their level)
local labels = {}
local labelAt = {} -- label -> { Part, Up }
RunService.RenderStepped:Connect(function()
	local cam = workspace.CurrentCamera
	for b, at in pairs(labelAt) do
		local part = at.Part
		if part and part.Parent then
			local world = part.Position + Vector3.new(0, at.Up, 0)
			local p, onScreen = cam:WorldToViewportPoint(world)
			local far = (cam.CFrame.Position - world).Magnitude > 350
			b.Visible = onScreen and not far
			if b.Visible then
				local inset = game:GetService("GuiService"):GetGuiInset()
				b.Position = UDim2.fromOffset(p.X, p.Y - inset.Y)
			end
		else
			b.Visible = false
		end
	end
end)
local NAMES = { Damage = "DMG" }
local function labelFor(m, adornee)
	local b = labels[m]
	if b and b.Parent then return b end
	-- drawn on the screen and moved every frame (like the friend's TankLabels): BillboardGuis do not show in this game
	b = Instance.new("Frame")
	b.Name = "UpgradeLabel"
	b.Size = UDim2.fromOffset(110, 30)
	b.AnchorPoint = Vector2.new(0.5, 1)
	b.BackgroundTransparency = 1
	b.Visible = false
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
				local adornee = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true) -- vehicles keep their parts in sub-models
				local squad = name == "CommandInfantry" and ("S" .. tostring(m:GetAttribute("OwnerUserId")) .. ":" .. tostring(m:GetAttribute("InfantrySlot")))
				if squad and seen[squad] then stat = nil end -- one label per squad
				if stat and by and adornee then
					seen[m] = true
					if squad then seen[squad] = true end
					local b = labelFor(m, adornee)
					labelAt[b] = { Part = adornee, Up = m:GetAttribute("CommandTank") and 12 or 4 } -- vehicles: above the depot sign
					local level = m:GetAttribute("Upgrade" .. stat .. "Level") or 0
					local max = m:GetAttribute("Upgrade" .. stat .. "Max") or level
					b.Text.Text = string.format("%s %d/%d%s", NAMES[stat] or stat, level, max, by == "Depot" and "  DEPOT" or "")
					b.Bar.Fill.Size = UDim2.fromScale(math.clamp(m:GetAttribute("Upgrade" .. stat .. "Progress") or 0, 0, 1), 1)
				end
			end
		end
	end
	for m, b in pairs(labels) do
		if not seen[m] then labelAt[b] = nil b:Destroy() labels[m] = nil end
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
	local depot = myDepot()
	local want = {}
	if depot then
		for _, v in ipairs(depot:GetChildren()) do
			if v:IsA("ObjectValue") and v.Name == "Target" and v.Value and v.Value.Parent then want[v.Value] = true end
		end
	end
	for m, r in pairs(rings) do
		if not want[m] then r:Destroy() rings[m] = nil end
	end
	for m in pairs(want) do
		local r = rings[m]
		if not r then
			local size = m:GetAttribute("CommandTank") and 14 or 6
			r = Instance.new("Part")
			r.Name = "EngineerTargetRing"
			r.Shape = Enum.PartType.Cylinder
			r.Size = Vector3.new(0.08, size, size)
			r.Anchored, r.CanCollide, r.CanQuery, r.CanTouch, r.CastShadow = true, false, false, false, false
			r.Material = Enum.Material.Neon
			r.Color = Color3.fromRGB(255, 200, 60)
			r.Transparency = 0.6
			r.Parent = workspace.CurrentCamera
			rings[m] = r
		end
		local p = m:GetPivot().Position
		local y = p.Y - (m:GetAttribute("CommandTank") and 1.2 or 1.2)
		r.CFrame = CFrame.new(p.X, y, p.Z) * CFrame.Angles(0, 0, math.rad(90))
	end
	acc += dt
	if acc >= 0.25 then
		acc = 0
		refreshLabels()
	end
end)
