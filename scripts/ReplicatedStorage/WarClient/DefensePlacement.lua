-- ReplicatedStorage.WarClient.DefensePlacement  (ModuleScript, OWNER, client)
-- Placing defences bought in the SHOP, and selecting placed sandbag walls.
--   DefensePlacement.start("Sandbags")  -- preview follows the mouse; hold Q / E to rotate, click to place,
--                                         X / Esc / right click cancels. InputMode "DefensePlace".
--   Click any sandbag wall (no other mode active): it is outlined and shows its health.
--   Your own placed wall: X, then X again within 3 s = remove it (nothing is paid back). Esc / click away = deselect.
--   DefensePlacement.price(kind) -> money cost (EconomyConfig.Defenses)
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local player = Players.LocalPlayer
local InputMode = require(script.Parent.InputMode)
local Aim = require(script.Parent.Aim)
local Check = require(RS.WarShared.DefensePlacementCheck)
local Placeable = require(RS.DefenseConfig).Placeable
local Prices = require(RS.EconomyConfig).Defenses or {}
local remote = RS:WaitForChild("Remotes"):WaitForChild("DefenseCommand")
local Templates = RS:WaitForChild("DefenseTemplates")

local MODE = "DefensePlace"
local HMGCFG = require(RS.DefenseConfig).HMG

-- heavy MG nests (owner 2026-12-03): a placed Model with attribute Placed = "HMG"
local function hmgOf(inst)
	while inst and inst ~= workspace do
		if inst:IsA("Model") and inst:GetAttribute("Placed") == "HMG" then return inst end
		inst = inst.Parent
	end
	return nil
end
local function setGhost(ghost, cf)
	if ghost:IsA("Model") then ghost:PivotTo(cf) else ghost.CFrame = cf end
end
local ROTATE_SPEED = 150 -- degrees per second while Q / E is held
local CONFIRM_SECONDS = 3
local GREEN, RED, WHITE = Color3.fromRGB(90, 220, 120), Color3.fromRGB(255, 80, 70), Color3.new(1, 1, 1)

local M = {}
function M.price(kind)
	local p = Prices[kind]
	return p and p.Cost
end

---------------------------------------------------------------- hint
local gui = Instance.new("ScreenGui")
gui.Name = "DefenseUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")
local hint = Instance.new("TextLabel")
hint.Name = "Hint"
hint.AnchorPoint = Vector2.new(0.5, 0)
hint.Position = UDim2.new(0.5, 0, 0, 170)
hint.Size = UDim2.fromOffset(560, 32)
hint.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
hint.BackgroundTransparency = 0.15
hint.TextColor3 = WHITE
hint.Font = Enum.Font.GothamBold
hint.TextSize = 14
hint.Visible = false
hint.Parent = gui
Instance.new("UICorner", hint).CornerRadius = UDim.new(0, 6)
local hintStroke = Instance.new("UIStroke", hint)
hintStroke.Color = Color3.fromRGB(70, 74, 82)
hintStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
local function setHint(text, color)
	hint.Text = text or ""
	hint.TextColor3 = color or WHITE
	hint.Visible = text ~= nil
end

local function exclude(extra)
	local list = {}
	for _, n in ipairs({ "ClientFX", "WarFX", "Defenses" }) do
		local f = workspace:FindFirstChild(n)
		if f then table.insert(list, f) end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(list, p.Character) end
	end
	if extra then table.insert(list, extra) end
	return list
end

---------------------------------------------------------------- placing
local placing = nil -- { Kind, Def, Ghost, Light, Yaw, Size, CF }

function M.start(kind)
	local def = Placeable[kind]
	local template = def and Templates:FindFirstChild(def.Template)
	if not template then return end
	M.deselect()
	InputMode.enter(MODE, function()
		if placing then placing.Ghost:Destroy() placing.Light:Destroy() end
		placing = nil
		setHint(nil)
	end)
	local ghost = template:Clone()
	ghost.Name = "DefenseGhost"
	local parts = ghost:IsA("BasePart") and { ghost } or {}
	if not ghost:IsA("BasePart") then
		for _, d in ipairs(ghost:GetDescendants()) do if d:IsA("BasePart") then table.insert(parts, d) end end
	end
	for _, p in ipairs(parts) do
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		if p.Transparency < 1 then p.Transparency = math.max(p.Transparency, 0.4) end
		p.CastShadow = false
	end
	local light = Instance.new("SelectionBox") -- green = can place, red = cannot
	light.LineThickness = 0.06
	light.SurfaceTransparency = 0.75
	light.Adornee = ghost
	light.Parent = gui
	ghost.Parent = workspace -- client-only preview (CanQuery off, so raycasts skip it)
	local _, yaw = workspace.CurrentCamera.CFrame:ToOrientation()
	placing = { Kind = kind, Def = def, Ghost = ghost, Light = light, Yaw = yaw, Size = template:IsA("Model") and template.PrimaryPart.Size or template.Size }
	setHint(def.Name .. "   ·   hold Q / E rotate   ·   click to place   ·   X cancel")
end

local function cancelPlacing()
	InputMode.blockClicks(0.25)
	InputMode.exit(MODE)
end

RunService.RenderStepped:Connect(function(dt)
	if not placing then return end
	if InputMode.get() ~= MODE then
		placing.Ghost:Destroy() placing.Light:Destroy()
		placing = nil
		setHint(nil)
		return
	end
	if not InputMode.isTyping() then
		if UIS:IsKeyDown(Enum.KeyCode.Q) then placing.Yaw += math.rad(ROTATE_SPEED) * dt end
		if UIS:IsKeyDown(Enum.KeyCode.E) then placing.Yaw -= math.rad(ROTATE_SPEED) * dt end
	end
	local pos = Aim.groundHit()
	local cf, why = nil, "Point at the ground"
	if pos then cf, why = Check.fit(pos, placing.Yaw, placing.Size, exclude(placing.Ghost)) end
	placing.CF = cf
	if cf then
		setGhost(placing.Ghost, cf)
	elseif pos then
		setGhost(placing.Ghost, CFrame.new(pos + Vector3.new(0, placing.Size.Y / 2, 0)) * CFrame.Angles(0, placing.Yaw, 0))
	end
	placing.Light.Color3 = cf and GREEN or RED
	placing.Light.SurfaceColor3 = cf and GREEN or RED
	local money = player:GetAttribute("Money") or 0
	local cost = M.price(placing.Kind) or 0
	if money < cost then
		setHint(string.format("Not enough money ($%d)   ·   X cancel", cost), RED)
	elseif cf then
		setHint(placing.Def.Name .. "   ·   hold Q / E rotate   ·   click to place   ·   X cancel")
	else
		setHint(why .. "   ·   hold Q / E rotate   ·   X cancel", RED)
	end
end)

---------------------------------------------------------------- selecting a wall
local sel = nil -- { Id, Parts, Main, Marks, Board, Fill, Hp, Action, Pending }

function M.deselect()
	if not sel then return end
	for _, x in ipairs(sel.Marks) do x:Destroy() end
	if sel.Board then sel.Board:Destroy() end
	sel = nil
end

local function partsOf(id, clicked)
	if clicked:GetAttribute("Placed") or clicked.Name ~= "Sandbag" then return { clicked } end
	local list = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("SandbagWall") == id then table.insert(list, d) end
	end
	return list
end

local function mine(part)
	return part:GetAttribute("Placed") ~= nil and part:GetAttribute("OwnerUserId") == player.UserId
end

local function refreshSelection()
	if not sel then return end
	local main = sel.Main
	local hp, max = main:GetAttribute("WallHealth"), main:GetAttribute("WallMaxHealth")
	if not main.Parent or not hp or hp <= 0 then M.deselect() return end
	local cam = workspace.CurrentCamera
	local v, onScreen = cam:WorldToViewportPoint(sel.Top.Position + Vector3.new(0, sel.Top.Size.Y / 2 + 1, 0))
	sel.Board.Visible = onScreen
	sel.Board.Position = UDim2.fromOffset(v.X, v.Y - GuiService:GetGuiInset().Y)
	sel.Fill.Size = UDim2.fromScale(math.clamp(hp / math.max(max or 1, 1), 0, 1), 1)
	sel.Hp.Text = string.format("%d / %d", math.ceil(hp), max or hp)
	if not mine(main) then
		sel.Action.Text, sel.Action.TextColor3 = main:GetAttribute("Placed") and "Another player's sandbags" or "Map sandbags", Color3.fromRGB(170, 170, 170)
	elseif sel.Pending and os.clock() < sel.Pending then
		sel.Action.Text, sel.Action.TextColor3 = "Press X again to REMOVE", RED
	elseif sel.HMG then
		sel.Pending = nil
		local m = sel.HMG
		local reloadUntil = m:GetAttribute("ReloadUntil")
		local ammo = reloadUntil and string.format("RELOAD %ds", math.max(0, math.ceil(reloadUntil - workspace:GetServerTimeNow()))) or string.format("%d/%d", m:GetAttribute("Ammo") or 0, m:GetAttribute("AmmoMax") or 0)
		if m:GetAttribute("Manned") then
			sel.Action.Text, sel.Action.TextColor3 = ammo .. "  ·  Q/E turn  ·  G out  ·  X remove", WHITE
		else
			sel.Action.Text, sel.Action.TextColor3 = "EMPTY: soldiers + G, click it  ·  X remove", Color3.fromRGB(214, 192, 130)
		end
	else
		sel.Pending = nil
		sel.Action.Text, sel.Action.TextColor3 = "X  remove", WHITE
	end
end

local function select(part)
	M.deselect()
	local id = part:GetAttribute("SandbagWall")
	local parts = partsOf(id, part)
	local hmgModel = hmgOf(part)
	local marks = {}
	if #parts == 1 then
		local h = Instance.new("Highlight")
		h.FillTransparency = 1
		h.OutlineColor = WHITE
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.Adornee = hmgModel or parts[1]
		h.Parent = gui
		table.insert(marks, h)
	else
		for _, p in ipairs(parts) do
			local box = Instance.new("SelectionBox")
			box.Color3 = WHITE
			box.LineThickness = 0.03
			box.SurfaceTransparency = 1
			box.Adornee = p
			box.Parent = gui
			table.insert(marks, box)
		end
	end
	local top = part
	for _, p in ipairs(parts) do if p.Position.Y > top.Position.Y then top = p end end
	local board = Instance.new("Frame") -- screen panel that follows the wall (placed in refreshSelection)
	board.Name = "WallInfo"
	board.AnchorPoint = Vector2.new(0.5, 1)
	board.Size = UDim2.fromOffset(hmgModel and 240 or 170, 52)
	board.BackgroundTransparency = 1
	board.Parent = gui
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	bg.BackgroundTransparency = 0.15
	bg.Parent = board
	Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 6)
	local function text(y, h, size, font)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromOffset(8, y)
		t.Size = UDim2.new(1, -16, 0, h)
		t.TextColor3 = WHITE
		t.TextSize = size
		t.Font = font
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.Parent = bg
		return t
	end
	local title = text(3, 16, 13, Enum.Font.GothamBlack)
	title.Text = hmgModel and "HEAVY MG" or "SANDBAGS"
	local hpText = text(3, 16, 12, Enum.Font.GothamBold)
	hpText.TextXAlignment = Enum.TextXAlignment.Right
	local bar = Instance.new("Frame")
	bar.Position = UDim2.fromOffset(8, 21)
	bar.Size = UDim2.new(1, -16, 0, 7)
	bar.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	bar.BorderSizePixel = 0
	bar.Parent = bg
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = Color3.fromRGB(214, 180, 110)
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = bar
	local action = text(31, 16, 12, Enum.Font.GothamBold)
	sel = { Id = id, Parts = parts, Main = part, Top = top, Marks = marks, Board = board, Fill = fill, Hp = hpText, Action = action, HMG = hmgModel }
	refreshSelection()
end

RunService.RenderStepped:Connect(refreshSelection)

-- [HMG] Q / E turns the selected nest's gun; its sight (dashed) and weapon arc (solid) are drawn on the ground
local Dash = require(script.Parent:WaitForChild("DashPattern"))
local lineFolder = Instance.new("Folder")
lineFolder.Name = "HMGLines"
lineFolder.Parent = workspace:FindFirstChild("ClientFX") or workspace
local pool, used = {}, 0
local function seg(a, b)
	used += 1
	local p = pool[used]
	if not p then
		p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = WHITE
		p.Parent = lineFolder
		pool[used] = p
	end
	p.Transparency = 0.35
	p.Size = Vector3.new(0.15, 0.025, math.max((b - a).Magnitude, 0.05))
	p.CFrame = CFrame.lookAt((a + b) / 2, b)
end
local gp = RaycastParams.new()
gp.FilterType = Enum.RaycastFilterType.Exclude
local function ground(p)
	gp.FilterDescendantsInstances = { lineFolder, workspace:FindFirstChild("CommandInfantry"), workspace:FindFirstChild("CommandTanks"), workspace:FindFirstChild("PlacedDefenses") }
	local hit = workspace:Raycast(p + Vector3.new(0, 15, 0), Vector3.new(0, -70, 0), gp)
	return Vector3.new(p.X, (hit and hit.Position.Y or p.Y) + 0.6, p.Z)
end
local function dirOf(yaw) return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)) end
local function path(points, dashed)
	local phase = 0
	for i = 1, #points - 1 do
		if dashed then phase = Dash.each(points[i], points[i + 1], phase, seg) else seg(points[i], points[i + 1]) end
	end
end
local function cone(c, yaw, angle, range, dashed)
	local half = math.rad(angle / 2)
	for _, side in ipairs({ yaw + half, yaw - half }) do
		local pts = {}
		local n = math.clamp(math.ceil(range / 10), 1, 30)
		for i = 0, n do table.insert(pts, ground(c + dirOf(side) * range * i / n)) end
		path(pts, dashed)
	end
	local pts = {}
	local n = math.clamp(math.ceil(2 * half * range / 10), 6, 80)
	for i = 0, n do table.insert(pts, ground(c + dirOf(yaw + half - 2 * half * i / n) * range)) end
	path(pts, dashed)
end
local swivelAt = 0
RunService.RenderStepped:Connect(function()
	used = 0
	if sel and sel.HMG and sel.HMG.Parent and mine(sel.Main) then
		local m = sel.HMG
		local cf = m.PrimaryPart.CFrame
		local _, baseYaw = cf:ToOrientation()
		local yaw = baseYaw + math.rad(m:GetAttribute("GunYaw") or 0)
		local c = cf.Position
		local fog = player:GetAttribute("FogOfWar") == true -- fog of war: no sight cones, gun arc dashed
		if not fog then
			cone(c, yaw, HMGCFG.Vision.Angle, HMGCFG.Vision.Range, true)
			cone(c, yaw, HMGCFG.Zoom.Angle, HMGCFG.Zoom.Range, true)
		end
		cone(c, yaw, HMGCFG.Arc, HMGCFG.Range, fog)
		if InputMode.get() == nil and not InputMode.isTyping() and os.clock() - swivelAt >= 0.1 then
			local dir = (UIS:IsKeyDown(Enum.KeyCode.Q) and 1 or 0) - (UIS:IsKeyDown(Enum.KeyCode.E) and 1 or 0)
			if dir ~= 0 then
				swivelAt = os.clock()
				remote:FireServer("Swivel", sel.Id, dir)
			end
		end
	end
	for i = used + 1, #pool do pool[i].Transparency = 1 end
end)

---------------------------------------------------------------- input
UIS.InputBegan:Connect(function(input, processed)
	if InputMode.isTyping() then return end
	local mode = InputMode.get()
	local key = input.KeyCode
	if placing and mode == MODE then
		if input.UserInputType == Enum.UserInputType.MouseButton1 and not processed then
			if InputMode.clicksBlocked() then return end
			if placing.CF and (player:GetAttribute("Money") or 0) >= (M.price(placing.Kind) or 0) then
				remote:FireServer("Place", placing.Kind, placing.CF)
				cancelPlacing()
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 or key == Enum.KeyCode.X or key == Enum.KeyCode.Escape then
			cancelPlacing()
		end
		return
	end
	if processed and key ~= Enum.KeyCode.Escape then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if mode ~= nil or InputMode.clicksBlocked() then return end
		local _, result = Aim.groundHit()
		local part = result and result.Instance
		local nest = part and hmgOf(part)
		if part and not nest then -- clicking the gunner picks his gun
			local unit = part:FindFirstAncestorOfClass("Model")
			while unit and unit.Parent and unit.Parent ~= workspace and unit.Parent.Name ~= "CommandInfantry" do unit = unit.Parent:FindFirstAncestorOfClass("Model") or unit.Parent end
			if unit and unit:IsA("Model") and unit:GetAttribute("ManningHMG") then
				local folder = workspace:FindFirstChild("PlacedDefenses")
				for _, m in ipairs(folder and folder:GetChildren() or {}) do
					if m:GetAttribute("Placed") == "HMG" and (m:GetPivot().Position - unit:GetPivot().Position).Magnitude < 5 then nest = m end
				end
			end
		end
		if nest and nest:FindFirstChild("Wall") then part = nest.Wall end
		if part and part:GetAttribute("SandbagWall") and part:GetAttribute("WallHealth") then
			if not sel or sel.Main ~= part then select(part) end
		else
			M.deselect()
		end
	elseif sel and key == Enum.KeyCode.Escape then
		M.deselect()
	elseif sel and sel.HMG and key == Enum.KeyCode.G and mode == nil and mine(sel.Main) then
		remote:FireServer("Unman", sel.Id)
	elseif sel and key == Enum.KeyCode.X and mode == nil and mine(sel.Main) then
		if sel.Pending and os.clock() < sel.Pending then
			remote:FireServer("Remove", sel.Id)
			M.deselect()
		else
			sel.Pending = os.clock() + CONFIRM_SECONDS
		end
	end
end)

InputMode.Changed:Connect(function(mode)
	if mode ~= nil and mode ~= MODE then M.deselect() end
end)

return M
