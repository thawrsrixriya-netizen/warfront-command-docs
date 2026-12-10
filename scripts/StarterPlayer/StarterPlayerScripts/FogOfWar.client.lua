-- FogOfWar (client, OWNER): the dark map. Every place none of our units can see gets a thin dark shade on the ground;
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
-- The shade lies on the ground: every cell knows its ground height (raycast down onto GroundAndTrenches / Terrain only,
-- so roofs and trees are not covered). The map is split into chunks; in a chunk, unseen cells with the same ground
-- height are merged into rectangles (one part each). A chunk is only redrawn when what is seen in it changes.
local nx, nz, minX, minZ = 0, 0, 0, 0
local ready = false
local folder
local height = {} -- [cell index] = rounded ground Y, or nil (no ground there yet)
local chunks = {} -- [k] = { I0, J0, I1, J1, Sig, Pool = {} }
local C = Config.ChunkCells

local function part(ch, k)
	local p = ch.Pool[k]
	if not p then
		p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Locked = true, false, false, false, false, true
		p.Material = Enum.Material.SmoothPlastic
		p.Reflectance = 0
		p.Color = Config.Color
		p.Parent = folder
		ch.Pool[k] = p
	end
	p.Transparency = Config.Darkness
	return p
end

local function drawChunk(ch, vis)
	-- signature: which cells are dark (and their height, so late-streamed ground redraws too)
	local sig = table.create((ch.I1 - ch.I0 + 1) * (ch.J1 - ch.J0 + 1))
	for j = ch.J0, ch.J1 do
		for i = ch.I0, ch.I1 do
			local idx = j * nx + i + 1
			local h = height[idx]
			sig[#sig + 1] = (h == nil or vis[idx]) and "_" or h
		end
	end
	local str = table.concat(sig, ",")
	if str == ch.Sig then
		return
	end
	ch.Sig = str
	local rects, open = {}, {}
	for j = ch.J0, ch.J1 do
		local nextOpen = {}
		local i = ch.I0
		while i <= ch.I1 do
			local idx = j * nx + i + 1
			local h = height[idx]
			if h ~= nil and not vis[idx] then
				local start = i
				while i <= ch.I1 do
					local id2 = j * nx + i + 1
					if height[id2] == h and not vis[id2] then
						i += 1
					else
						break
					end
				end
				local key = start .. ":" .. (i - start) .. ":" .. h
				local r = open[key]
				if r then
					r[4] += 1
				else
					r = { start, i - start, j, 1, h }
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
		local p = part(ch, k)
		local w, d = r[2] * S, r[4] * S
		p.Size = Vector3.new(w, Config.Thickness, d)
		p.CFrame = CFrame.new(minX + r[1] * S + w / 2, r[5] + Config.Lift, minZ + r[3] * S + d / 2)
	end
	for k = #rects + 1, #ch.Pool do
		ch.Pool[k].Transparency = 1
	end
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
local topY, botY = 0, 0
local function sampleHeights(onlyMissing)
	local list = { workspace.Terrain }
	local g = workspace:FindFirstChild("GroundAndTrenches")
	if g then
		table.insert(list, g)
	end
	groundParams.FilterDescendantsInstances = list
	local missing = 0
	local step = Config.HeightStep
	for j = 0, nz - 1 do
		for i = 0, nx - 1 do
			local idx = j * nx + i + 1
			if not onlyMissing or height[idx] == nil then
				local x, z = minX + (i + 0.5) * S, minZ + (j + 0.5) * S
				local hit = workspace:Raycast(Vector3.new(x, topY, z), Vector3.new(0, botY - topY, 0), groundParams)
				if hit then
					height[idx] = math.floor(hit.Position.Y / step + 0.5) * step
				else
					missing += 1
				end
			end
		end
		if j % 8 == 0 then
			task.wait()
		end
	end
	return missing
end

local function build()
	-- map size from the server (MiniMapServer measures Workspace.GroundAndTrenches)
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
	topY, botY = center.Y + size.Y / 2 + 50, center.Y - size.Y / 2 - 20
	folder = Instance.new("Folder")
	folder.Name = "FogOfWar"
	folder.Parent = fx
	for cj = 0, math.ceil(nz / C) - 1 do
		for ci = 0, math.ceil(nx / C) - 1 do
			table.insert(chunks, { I0 = ci * C, J0 = cj * C, I1 = math.min(nx, (ci + 1) * C) - 1, J1 = math.min(nz, (cj + 1) * C) - 1, Sig = nil, Pool = {} })
		end
	end
	sampleHeights(false)
	ready = true
	-- ground that was not streamed in yet: try again every 3 s, up to 1 minute
	for _ = 1, 20 do
		task.wait(3)
		if sampleHeights(true) == 0 then
			break
		end
	end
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

local TAU = math.pi * 2
local function wrapPi(x)
	return (x + math.pi) % TAU - math.pi
end
-- Each cone: cast sight rays (each stops at the first solid thing), then every cell inside the cone is seen when it is
-- nearer than the ray closest to its direction. Checking cells (not stepping along rays) leaves no holes.
local function computeVisible()
	local vis = {}
	if os.clock() - excludeAt > 2 then
		refreshExclude()
	end
	for _, v in ipairs(cones) do
		local eye, aware, list = v[1], v[2], v[3]
		if typeof(eye) == "Vector3" then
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
				local dists = table.create(n + 1)
				for k = 0, n do
					dists[k + 1] = rayDistance(eye, dirOf(yaw - half + (2 * half) * k / n), range)
				end
				local i0, i1 = math.floor((eye.X - range - minX) / S), math.floor((eye.X + range - minX) / S)
				local j0, j1 = math.floor((eye.Z - range - minZ) / S), math.floor((eye.Z + range - minZ) / S)
				i0, j0 = math.max(i0, 0), math.max(j0, 0)
				i1, j1 = math.min(i1, nx - 1), math.min(j1, nz - 1)
				local full = angle >= 360
				for j = j0, j1 do
					local dz = minZ + (j + 0.5) * S - eye.Z
					for i = i0, i1 do
						local dx = minX + (i + 0.5) * S - eye.X
						local d = math.sqrt(dx * dx + dz * dz)
						if d <= range then
							-- yaw of this cell (same convention as dirOf: forward = (-sin, -cos))
							local off = wrapPi(math.atan2(-dx, -dz) - (yaw - half))
							if off < 0 then
								off += TAU
							end
							if full or off <= 2 * half then
								local k = math.clamp(math.floor(off / (2 * half) * n + 0.5), 0, n)
								if d <= dists[k + 1] + S * 0.75 or d <= S * 1.5 then
									vis[j * nx + i + 1] = true
								end
							end
						end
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
		local vis = computeVisible()
		for _, ch in ipairs(chunks) do
			drawChunk(ch, vis)
		end
	else
		for _, ch in ipairs(chunks) do
			ch.Sig = nil -- redraw everything when the fog comes back on
		end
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
