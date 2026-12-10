-- FogOfWar (client, OWNER): the dark map. Every place none of our units can see is covered by a flat dark layer (cells);
-- places a unit sees are clear. Sight = the same cones WarServer.VisionService uses (sent every tick through
-- Remotes.VisionCones): each cone (yaw, angle, range) and the aware circle around a unit, cut short where a ray from
-- the unit's eye hits something solid (buildings, trees, walls; parts with Transparency >= 0.9 do not block).
-- While the fog is on: unseen enemies are hidden (attribute Spotted from VisionService), sight cones are not drawn
-- (VisionDisplay / BMPVisionDisplay / HMG lines read the player attribute FogOfWar) and weapon circles are dashed.
-- Numbers: ReplicatedStorage.FogConfig. Test button top-right: "FOG OF WAR: ON / OFF".
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("FogConfig"))
local VisionConfig = require(RS:WaitForChild("VisionConfig"))
local Registry = require(RS:WaitForChild("WarShared"):WaitForChild("EnemyRegistry"))
local player = Players.LocalPlayer

local fogOn = Config.DefaultOn
player:SetAttribute("FogOfWar", fogOn)

---------------------------------------------------------------- latest sight cones from the server
local cones = {}
RS:WaitForChild("Remotes"):WaitForChild("VisionCones").OnClientEvent:Connect(function(packet)
	cones = packet or {}
end)

---------------------------------------------------------------- the grid of dark blocks
local fx = workspace:FindFirstChild("ClientFX") or Instance.new("Folder")
fx.Name = "ClientFX"
fx.Parent = workspace
local S = Config.CellSize
-- The dark layer is drawn as rectangles: unseen cells are merged into as few parts as possible (runs along each row,
-- then the same run in the rows below joins the same part), so there are no seams between cells.
-- Everything is redrawn only when what is seen changes.
local nx, nz, minX, minZ, layerY = 0, 0, 0, 0, 0
local ready = false
local folder
local pool = {}
local lastSig = nil

local function part(k)
	local p = pool[k]
	if not p then
		p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Locked = true, false, false, false, false, true
		p.Material = Enum.Material.Neon -- not lit by the sun: stays dark from every camera angle
		p.Color = Config.Color
		p.Parent = folder
		pool[k] = p
	end
	p.Transparency = Config.Darkness
	return p
end

local function drawAll(vis)
	local rowsBits = table.create(nz)
	for j = 0, nz - 1 do
		local bits = table.create(nx)
		for i = 0, nx - 1 do
			bits[i + 1] = vis[j * nx + i + 1] and "1" or "0"
		end
		rowsBits[j + 1] = bits
	end
	local flat = table.create(nz)
	for j = 1, nz do
		flat[j] = table.concat(rowsBits[j])
	end
	local sig = table.concat(flat, "|")
	if sig == lastSig then
		return
	end
	lastSig = sig
	-- rectangles: open[start..":"..len] = { i0, len, j0, rows }
	local rects, open = {}, {}
	for j = 0, nz - 1 do
		local bits = rowsBits[j + 1]
		local nextOpen = {}
		local i = 0
		while i < nx do
			if bits[i + 1] == "0" then
				local start = i
				while i < nx and bits[i + 1] == "0" do
					i += 1
				end
				local key = start .. ":" .. (i - start)
				local r = open[key]
				if r then
					r[4] += 1
				else
					r = { start, i - start, j, 1 }
					table.insert(rects, r)
				end
				nextOpen[key] = r
			else
				i += 1
			end
		end
		open = nextOpen
	end
	for k, r in ipairs(rects) do
		local p = part(k)
		local w, d = r[2] * S, r[4] * S
		p.Size = Vector3.new(w, Config.LayerThickness, d)
		p.CFrame = CFrame.new(minX + r[1] * S + w / 2, layerY, minZ + r[3] * S + d / 2)
	end
	for k = #rects + 1, #pool do
		pool[k].Transparency = 1
	end
end

local function build()
	-- map size from the server (MiniMapServer measures Workspace.GroundAndTrenches): with StreamingEnabled the client
	-- may not have every ground part yet, so its own bounding box would be too small
	local t0 = os.clock()
	while not workspace:GetAttribute("MiniMapSize") and os.clock() - t0 < 30 do
		task.wait(0.5)
	end
	local center, size = workspace:GetAttribute("MiniMapCenter"), workspace:GetAttribute("MiniMapSize")
	if typeof(center) ~= "Vector3" or typeof(size) ~= "Vector3" then
		warn("[FogOfWar] map size unknown (Workspace attributes MiniMapCenter / MiniMapSize) - no fog")
		return
	end
	local M = Config.Margin
	minX, minZ = center.X - size.X / 2 - M, center.Z - size.Z / 2 - M
	nx, nz = math.ceil((size.X + 2 * M) / S), math.ceil((size.Z + 2 * M) / S)
	layerY = center.Y + size.Y / 2 + Config.LayerHeight -- one flat layer above the highest ground
	folder = Instance.new("Folder")
	folder.Name = "FogOfWar"
	folder.Parent = fx
	ready = true
end
task.spawn(build)

local function indexAt(x, z)
	local i, j = math.floor((x - minX) / S), math.floor((z - minZ) / S)
	if i < 0 or j < 0 or i >= nx or j >= nz then
		return nil
	end
	return j * nx + i + 1
end

---------------------------------------------------------------- sight rays (same blocking rules as the server)
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
local baseExclude, excludeAt = {}, 0
local function refreshExclude()
	excludeAt = os.clock()
	baseExclude = { fx }
	for _, name in ipairs({ "CommandInfantry", "CommandTanks", "PlacedDefenses", "Enemies", "Aircraft" }) do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(baseExclude, f)
		end
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(baseExclude, pl.Character)
		end
	end
end
local function rayDistance(eye, dir, range)
	local exclude = table.clone(baseExclude)
	local origin, travelled = eye, 0
	for _ = 1, 5 do
		rp.FilterDescendantsInstances = exclude
		local hit = workspace:Raycast(origin, dir * (range - travelled), rp)
		if not hit then
			return range
		end
		local d = (hit.Position - origin).Magnitude
		if hit.Instance.Transparency >= VisionConfig.SeeThroughTransparency then
			table.insert(exclude, hit.Instance)
			travelled += d
			origin = hit.Position
		else
			return travelled + d
		end
	end
	return range
end
local function dirOf(yaw)
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

local function computeVisible()
	local vis = {}
	if os.clock() - excludeAt > 2 then
		refreshExclude()
	end
	local step = S * 0.5
	for _, v in ipairs(cones) do
		local eye, aware, list = v[1], v[2], v[3]
		if typeof(eye) == "Vector3" then
			local idx = indexAt(eye.X, eye.Z)
			if idx then
				vis[idx] = true
			end
			local sweeps = {}
			for _, c in ipairs(list or {}) do
				table.insert(sweeps, c)
			end
			if aware and aware > 0 then
				table.insert(sweeps, { 0, 360, aware })
			end
			for _, c in ipairs(sweeps) do
				local yaw, angle, range = c[1], math.min(c[2], 360), c[3]
				local half = math.rad(angle / 2)
				local n = math.clamp(math.ceil(2 * half * range / Config.RaySpacing), 4, Config.MaxRaysPerCone)
				for k = 0, n do
					local a = yaw - half + (2 * half) * k / n
					local dir = dirOf(a)
					local dist = rayDistance(eye, dir, range)
					local t = 0
					while t <= dist do
						local p = eye + dir * t
						local id = indexAt(p.X, p.Z)
						if id then
							vis[id] = true
						end
						t += step
					end
				end
			end
		end
	end
	return vis
end

---------------------------------------------------------------- hide enemies nobody sees
local hidden = {} -- model -> true
local function setHidden(model, hide)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then
			d.LocalTransparencyModifier = hide and 1 or 0
		elseif d:IsA("BillboardGui") or d:IsA("SurfaceGui") then
			if hide then
				if d.Enabled then
					d:SetAttribute("FogWasEnabled", true)
					d.Enabled = false
				end
			elseif d:GetAttribute("FogWasEnabled") then
				d.Enabled = true
				d:SetAttribute("FogWasEnabled", nil)
			end
		end
	end
	-- health bars that live in PlayerGui but point at this enemy
	for _, g in ipairs(player.PlayerGui:GetDescendants()) do
		if g:IsA("BillboardGui") and g.Adornee and g.Adornee:IsDescendantOf(model) then
			if hide then
				if g.Enabled then
					g:SetAttribute("FogWasEnabled", true)
					g.Enabled = false
				end
			elseif g:GetAttribute("FogWasEnabled") then
				g.Enabled = true
				g:SetAttribute("FogWasEnabled", nil)
			end
		end
	end
	hidden[model] = hide or nil
end
local function updateEnemies()
	local live = {}
	for _, e in ipairs(Registry.all(false)) do
		local m = e.Model
		live[m] = true
		local hide = fogOn and Config.HideUnseenEnemies and m:GetAttribute("Spotted") ~= true
		if hide or hidden[m] then
			setHidden(m, hide) -- re-applied every update while hidden (new parts / bars get hidden too)
		end
	end
	for m in pairs(hidden) do
		if not live[m] then
			hidden[m] = nil
		end
	end
end

---------------------------------------------------------------- update loop
local lastUpdate = 0
RunService.Heartbeat:Connect(function()
	if not ready then
		return
	end
	local now = os.clock()
	if now - lastUpdate < Config.UpdateEvery then
		return
	end
	lastUpdate = now
	if fogOn then
		drawAll(computeVisible())
	else
		lastSig = nil -- redraw everything when the fog comes back on
	end
	folder.Parent = fogOn and fx or nil
	updateEnemies()
end)

---------------------------------------------------------------- test button (top right)
local gui = Instance.new("ScreenGui")
gui.Name = "FogToggle"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")
local btn = Instance.new("TextButton")
btn.Name = "Toggle"
btn.AnchorPoint = Vector2.new(1, 0)
btn.Position = UDim2.new(1, -16, 0, 64)
btn.Size = UDim2.fromOffset(196, 34)
btn.BackgroundColor3 = Color3.fromRGB(24, 27, 33)
btn.BorderSizePixel = 0
btn.AutoButtonColor = false
btn.Font = Enum.Font.GothamBold
btn.TextSize = 13
btn.TextColor3 = Color3.fromRGB(240, 240, 235)
btn.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 6)
corner.Parent = btn
local stroke = Instance.new("UIStroke")
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
stroke.Thickness = 1
stroke.Parent = btn
local function paint()
	btn.Text = fogOn and "FOG OF WAR: ON (TEST)" or "FOG OF WAR: OFF (TEST)"
	stroke.Color = fogOn and Color3.fromRGB(236, 196, 110) or Color3.fromRGB(110, 112, 115)
end
paint()
btn.Activated:Connect(function()
	fogOn = not fogOn
	player:SetAttribute("FogOfWar", fogOn)
	lastUpdate = 0 -- refresh right away
	paint()
end)
