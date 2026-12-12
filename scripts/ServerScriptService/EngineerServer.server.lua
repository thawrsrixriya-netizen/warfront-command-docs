-- ServerScriptService.EngineerServer  (Script, OWNER 2026-12-12)
-- Engineer unit (numbers: ReplicatedStorage.EngineerConfig). Remotes.EngineerCommand:
--   FireServer("Place", position, yaw)        -- research depot + 6 engineers; money from EconomyConfig.Units.Engineer
--   FireServer("Move", { engineer models }, position)
--   FireServer("Stop", { engineer models })                 -- also forgets the chosen units
--   FireServer("Upgrade", unitModel)  -- the 6 engineers are ONE team: they walk to this unit (a vehicle, or any
--                                        soldier of a squad = the whole squad) and upgrade it. Up to MaxTargets (2)
--                                        units at once (the team splits 3 + 3); a 3rd choice replaces the oldest.
-- Everything goes to Workspace.EngineerUnits. Depot parts cannot be hit or collided with (vehicles drive through).
-- Upgrades: every Tick, each friendly unit inside a depot gains progress fast (DepotTime); a unit chosen by an
-- engineer team gains it while the engineers are near it: EngineerTime x SoloFactor on one unit, EngineerTime on two.
-- The depot has ObjectValues "Target" pointing at the chosen units (for the client rings). Attributes on the unit model: Upgrade<Stat>Level, Upgrade<Stat>Progress (0-1),
-- Upgrade<Stat>Mult (Damage: read by WarServer.Damage), UpgradeBy = "Depot" | "Engineers" while it is being upgraded.
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Config = require(RS:WaitForChild("EngineerConfig"))
local InfantryConfig = require(RS:WaitForChild("InfantryConfig"))
local Economy = require(script.Parent:WaitForChild("WarServer"):WaitForChild("Economy"))
local Check = require(RS:WaitForChild("WarShared"):WaitForChild("DefensePlacementCheck"))

local remotes = RS:WaitForChild("Remotes")
local remote = remotes:FindFirstChild("EngineerCommand") or Instance.new("RemoteEvent")
remote.Name = "EngineerCommand"
remote.Parent = remotes

local folder = workspace:FindFirstChild("EngineerUnits") or Instance.new("Folder")
folder.Name = "EngineerUnits"
folder.Parent = workspace

local TICK = 0.25
local teams = {} -- [player] = { Depot, Engineers = { { Model, Pos, Target, Yaw } }, Targets = { upgrade targets } }
local targetOf -- defined below
local last = {}

local function finite(v)
	return typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z
		and math.abs(v.X) < 1e5 and math.abs(v.Y) < 1e5 and math.abs(v.Z) < 1e5
end

local function exclude()
	local list = { folder }
	for _, n in ipairs({ "ClientFX", "WarFX", "CommandInfantry", "Aircraft" }) do
		local f = workspace:FindFirstChild(n)
		if f then table.insert(list, f) end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(list, p.Character) end
	end
	return list
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.IgnoreWater = true
local function groundAt(p)
	local list = exclude()
	local tanks = workspace:FindFirstChild("CommandTanks")
	if tanks then table.insert(list, tanks) end
	groundParams.FilterDescendantsInstances = list
	local hit = workspace:Raycast(Vector3.new(p.X, p.Y + 25, p.Z), Vector3.new(0, -80, 0), groundParams)
	return hit and hit.Position or p
end

local function part(parent, name, size, cf, color, material, query)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = query == true
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function label(adornee, text, offset)
	local b = Instance.new("BillboardGui")
	b.Name = "Label"
	b.Size = UDim2.fromOffset(160, 22)
	b.StudsOffsetWorldSpace = offset
	b.AlwaysOnTop = false
	b.MaxDistance = 400
	b.Adornee = adornee
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 220, 120)
	t.TextStrokeTransparency = 0.4
	t.Text = text
	t.Parent = b
	b.Parent = adornee
end

-- Plain-block depot: floor, two side walls, roof; open at the front and back.
local function buildDepot(player, cf)
	local s = Config.Depot.Size
	local model = Instance.new("Model")
	model.Name = "ResearchDepot"
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("EngineerDepot", true)
	model:SetAttribute("Health", Config.Depot.Health)
	model:SetAttribute("MaxHealth", Config.Depot.Health)
	model:SetAttribute("Width", s.X)
	model:SetAttribute("Length", s.Z)
	local base = cf * CFrame.new(0, -s.Y / 2, 0) -- cf from the placement check is the box centre
	local floor = part(model, "Floor", Vector3.new(s.X, 0.2, s.Z), base * CFrame.new(0, 0.1, 0), Color3.fromRGB(70, 74, 66), Enum.Material.Concrete)
	local wallT = 0.8
	for _, side in ipairs({ -1, 1 }) do
		part(model, "Wall", Vector3.new(wallT, s.Y, s.Z), base * CFrame.new(side * (s.X - wallT) / 2, s.Y / 2, 0), Color3.fromRGB(96, 104, 84), Enum.Material.Concrete)
	end
	local roof = part(model, "Roof", Vector3.new(s.X + 1, 0.6, s.Z + 1), base * CFrame.new(0, s.Y + 0.3, 0), Color3.fromRGB(78, 86, 70), Enum.Material.CorrodedMetal)
	-- yellow stripes on the floor at both open ends
	for _, z in ipairs({ -1, 1 }) do
		part(model, "Stripe", Vector3.new(s.X - 2 * wallT, 0.05, 0.6), base * CFrame.new(0, 0.23, z * (s.Z / 2 - 0.4)), Color3.fromRGB(240, 200, 40), Enum.Material.Neon)
	end
	model.PrimaryPart = floor
	label(roof, "RESEARCH DEPOT", Vector3.new(0, 2.5, 0))
	model.Parent = folder
	return model
end

local function formationOffsets(n)
	local list, cols, gap = {}, 3, Config.EngineerSpacing
	local rows = math.ceil(n / cols)
	for i = 0, n - 1 do
		local c, r = i % cols, math.floor(i / cols)
		table.insert(list, Vector3.new((c - (cols - 1) / 2) * gap, 0, (r - (rows - 1) / 2) * gap))
	end
	return list
end

local function setEngineerCF(e)
	local s = Config.EngineerSize
	local cf = CFrame.new(e.Pos + Vector3.new(0, s.Y / 2, 0)) * CFrame.Angles(0, e.Yaw, 0)
	e.Model:PivotTo(cf)
end

local function buildEngineer(player, index, pos, yaw)
	local s = Config.EngineerSize
	local model = Instance.new("Model")
	model.Name = "Engineer" .. index
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("Engineer", true)
	model:SetAttribute("EngineerIndex", index)
	model:SetAttribute("Health", Config.EngineerHealth)
	model:SetAttribute("MaxHealth", Config.EngineerHealth)
	local body = part(model, "Body", s, CFrame.new(), Color3.fromRGB(230, 150, 40), Enum.Material.SmoothPlastic, true)
	local head = part(model, "Head", Vector3.new(0.8, 0.8, 0.8), CFrame.new(0, s.Y / 2 + 0.4, 0), Color3.fromRGB(250, 210, 60), Enum.Material.SmoothPlastic, true)
	local front = part(model, "Front", Vector3.new(0.5, 0.3, 0.1), CFrame.new(0, s.Y / 2 + 0.45, -0.42), Color3.fromRGB(30, 30, 30), Enum.Material.SmoothPlastic, false)
	model.PrimaryPart = body
	local e = { Model = model, Pos = pos, Yaw = yaw, Target = nil }
	model.WorldPivot = CFrame.new()
	setEngineerCF(e)
	model.Parent = folder
	return e
end

local function teamCentre(team)
	local sum, n = Vector3.zero, 0
	for _, e in ipairs(team.Engineers) do
		if e.Model.Parent then sum += e.Pos n += 1 end
	end
	return n > 0 and sum / n or nil
end

local function place(player, pos, yaw)
	if not finite(pos) or type(yaw) ~= "number" or yaw ~= yaw then return end
	local team = teams[player]
	if team and team.Depot and team.Depot.Parent then
		Economy.tell(player, string.format("Limit reached (%d engineer team)", Config.MaxPerPlayer))
		return
	end
	if not Economy.canSummon(player, "Engineer") then return end
	local s = Config.Depot.Size
	local cf, why = Check.fit(pos, yaw, s, exclude())
	if not cf then
		Economy.tell(player, why)
		return
	end
	team = { Depot = buildDepot(player, cf), Engineers = {} }
	-- engineers line up just outside the depot's right wall
	local side = cf * CFrame.new(s.X / 2 + 4, -s.Y / 2, 0)
	for i, off in ipairs(formationOffsets(Config.Engineers)) do
		local p = groundAt((side * CFrame.new(off.Z, 0, off.X)).Position)
		table.insert(team.Engineers, buildEngineer(player, i, p, yaw))
	end
	teams[player] = team
	Economy.chargeSummon(player, "Engineer")
end

local function ownEngineers(player, list)
	local team = teams[player]
	local out = {}
	if not team or type(list) ~= "table" then return out end
	local wanted = {}
	for _, m in ipairs(list) do
		if typeof(m) == "Instance" then wanted[m] = true end
	end
	for _, e in ipairs(team.Engineers) do
		if wanted[e.Model] and e.Model.Parent then table.insert(out, e) end
	end
	return out
end

-- what kind of unit this is, for EngineerConfig.Upgrades
local function tankKind(m)
	return m:GetAttribute("VehicleType") or "BMP"
end
local function soldierKind(m)
	local slot = m:GetAttribute("InfantrySlot")
	return (type(slot) == "number" and slot > InfantryConfig.MaxPerPlayer) and "Sniper" or "Infantry"
end
local function liveTank(m)
	local tanks = workspace:FindFirstChild("CommandTanks")
	return tanks and m.Parent == tanks and m:IsA("Model") and m:GetAttribute("CommandTank") and m:GetAttribute("OwnerUserId")
		and not m:GetAttribute("Wrecked") and (m:GetAttribute("TankHealth") or 1) > 0
end
local function liveSoldier(m)
	local inf = workspace:FindFirstChild("CommandInfantry")
	local h = m:FindFirstChildOfClass("Humanoid")
	return inf and m.Parent == inf and h and h.Health > 0 and m:FindFirstChild("HumanoidRootPart") and m:GetAttribute("OwnerUserId")
end

-- a clicked part / model -> upgrade target { Key, Tank = model } or { Key, Owner, Slot } (a whole squad)
targetOf = function(inst)
	local v = inst
	while v and v ~= workspace do
		if v:IsA("Model") and liveTank(v) then return { Key = v, Tank = v } end
		if v:IsA("Model") and liveSoldier(v) then
			local owner, slot = v:GetAttribute("OwnerUserId"), v:GetAttribute("InfantrySlot")
			return { Key = tostring(owner) .. ":" .. tostring(slot), Owner = owner, Slot = slot }
		end
		v = v.Parent
	end
end

-- living members of a target: { { Model, Kind, Pos } }
local function members(t)
	local list = {}
	if t.Tank then
		if liveTank(t.Tank) then table.insert(list, { Model = t.Tank, Kind = tankKind(t.Tank), Pos = t.Tank:GetPivot().Position }) end
	else
		local inf = workspace:FindFirstChild("CommandInfantry")
		for _, m in ipairs(inf and inf:GetChildren() or {}) do
			if m:GetAttribute("OwnerUserId") == t.Owner and m:GetAttribute("InfantrySlot") == t.Slot and liveSoldier(m) then
				table.insert(list, { Model = m, Kind = soldierKind(m), Pos = m.HumanoidRootPart.Position })
			end
		end
	end
	return list
end

remote.OnServerEvent:Connect(function(player, action, a, b)
	if os.clock() - (last[player] or 0) < 0.15 then return end
	last[player] = os.clock()
	if action == "Place" then
		place(player, a, b)
	elseif action == "Move" then
		if not finite(b) then return end
		local list = ownEngineers(player, a)
		if #list == 0 then return end
		local offsets = formationOffsets(#list)
		local centre = Vector3.zero
		for _, e in ipairs(list) do centre += e.Pos end
		centre /= #list
		local dir = Vector3.new(b.X - centre.X, 0, b.Z - centre.Z)
		local yaw = dir.Magnitude > 0.5 and math.atan2(-dir.X, -dir.Z) or list[1].Yaw
		local rot = CFrame.Angles(0, yaw, 0)
		for i, e in ipairs(list) do
			e.Target = b + rot:VectorToWorldSpace(offsets[i])
		end
		teams[player].Targets = {} -- walking somewhere else = stop upgrading
	elseif action == "Stop" then
		for _, e in ipairs(ownEngineers(player, a)) do e.Target = nil end
		if teams[player] then teams[player].Targets = {} end
	elseif action == "Upgrade" then
		local team = teams[player]
		local target = typeof(a) == "Instance" and targetOf(a)
		if not team or not target then return end
		team.Targets = team.Targets or {}
		for _, t in ipairs(team.Targets) do
			if t.Key == target.Key then return end
		end
		table.insert(team.Targets, target)
		while #team.Targets > Config.MaxTargets do table.remove(team.Targets, 1) end
	end
end)

-- walking (straight line, feet on the ground)
RunService.Heartbeat:Connect(function(dt)
	for _, team in pairs(teams) do
		for _, e in ipairs(team.Engineers) do
			if e.Target and e.Model.Parent then
				local d = Vector3.new(e.Target.X - e.Pos.X, 0, e.Target.Z - e.Pos.Z)
				local dist = d.Magnitude
				if dist < 0.3 then
					e.Target = nil
					e.Model:SetAttribute("Moving", false)
				else
					local step = math.min(dist, Config.EngineerSpeed * dt)
					local nxt = e.Pos + d.Unit * step
					e.Pos = groundAt(nxt)
					e.Yaw = math.atan2(-d.X, -d.Z)
					e.Model:SetAttribute("Moving", true)
					setEngineerCF(e)
				end
			end
		end
	end
end)

-- every friendly unit: a vehicle, or a whole infantry / sniper squad (owner 2026-12-12: a squad is upgraded as ONE
-- unit; every soldier carries the same level / progress). { Key, Kind, Members = { models }, Positions = { Vector3 } }
local function friendlyUnits()
	local list, squads = {}, {}
	local tanks = workspace:FindFirstChild("CommandTanks")
	if tanks then
		for _, m in ipairs(tanks:GetChildren()) do
			if liveTank(m) then
				table.insert(list, { Key = m, Kind = tankKind(m), Members = { m }, Positions = { m:GetPivot().Position } })
			end
		end
	end
	local inf = workspace:FindFirstChild("CommandInfantry")
	if inf then
		for _, m in ipairs(inf:GetChildren()) do
			if liveSoldier(m) then
				local key = tostring(m:GetAttribute("OwnerUserId")) .. ":" .. tostring(m:GetAttribute("InfantrySlot"))
				local u = squads[key]
				if not u then
					u = { Key = key, Kind = soldierKind(m), Members = {}, Positions = {} }
					squads[key] = u
					table.insert(list, u)
				end
				table.insert(u.Members, m)
				table.insert(u.Positions, m.HumanoidRootPart.Position)
			end
		end
	end
	return list
end

local function insideDepot(depot, p)
	local floor = depot.PrimaryPart
	if not floor then return false end
	local s, mg = Config.Depot.Size, Config.Depot.Margin
	local lp = floor.CFrame:PointToObjectSpace(p)
	return math.abs(lp.X) <= s.X / 2 + mg and math.abs(lp.Z) <= s.Z / 2 + mg and lp.Y > -4 and lp.Y < s.Y + 4
end

-- next stat this unit can still upgrade, or nil
local function nextUpgrade(m, kind)
	for _, stat in ipairs(Config.UpgradeOrder) do
		local spec = Config.Upgrades[stat] and Config.Upgrades[stat][kind]
		if spec and (m:GetAttribute("Upgrade" .. stat .. "Level") or 0) < spec.Max then
			return stat, spec
		end
	end
end

local function applyLevel(m, stat, spec, level)
	m:SetAttribute("Upgrade" .. stat .. "Level", level)
	m:SetAttribute("Upgrade" .. stat .. "Max", spec.Max)
	m:SetAttribute("Upgrade" .. stat .. "Mult", 1 + level * spec.PerLevel)
end

-- one step of progress for a whole unit (all squad members get the same values)
local function addProgress(u, by, factor)
	local lead = u.Members[1]
	local stat, spec = nextUpgrade(lead, u.Kind)
	if not stat then return false end
	local time = (by == "Depot" and spec.DepotTime or spec.EngineerTime) * (factor or 1)
	local key = "Upgrade" .. stat .. "Progress"
	local level = lead:GetAttribute("Upgrade" .. stat .. "Level") or 0
	local progress = 0
	for _, m in ipairs(u.Members) do -- the furthest member counts (squads stay in step)
		local l = m:GetAttribute("Upgrade" .. stat .. "Level") or 0
		local p = m:GetAttribute(key) or 0
		if l > level or (l == level and p > progress) then level, progress = l, p end
	end
	progress += TICK / time
	if progress >= 1 then
		level += 1
		progress = 0
	end
	for _, m in ipairs(u.Members) do
		applyLevel(m, stat, spec, level)
		m:SetAttribute(key, progress)
		m:SetAttribute("UpgradeStat", stat)
		m:SetAttribute("UpgradeBy", by)
	end
	return true
end

-- engineers stand in a ring around their unit; team splits 3 + 3 when it has two units
local function groupsOf(team)
	local n = #team.Targets
	local groups = {}
	for i = 1, n do groups[i] = {} end
	local k = 0
	for _, e in ipairs(team.Engineers) do
		if e.Model.Parent then
			k += 1
			table.insert(groups[(k - 1) % n + 1], e)
		end
	end
	return groups
end

local function syncTargetValues(team)
	local depot = team.Depot
	if not depot or not depot.Parent then return end
	local want, have = {}, {}
	for _, t in ipairs(team.Targets) do
		local list = members(t)
		if list[1] then want[list[1].Model] = true end
	end
	for _, v in ipairs(depot:GetChildren()) do
		if v:IsA("ObjectValue") and v.Name == "Target" then
			if want[v.Value] and not have[v.Value] then have[v.Value] = true else v:Destroy() end
		end
	end
	for m in pairs(want) do
		if not have[m] then
			local v = Instance.new("ObjectValue")
			v.Name = "Target"
			v.Value = m
			v.Parent = depot
		end
	end
end

task.spawn(function()
	while true do
		task.wait(TICK)
		local units = friendlyUnits()
		local byKey, handled = {}, {}
		for _, u in ipairs(units) do byKey[u.Key] = u end
		-- depot: fast, for every friendly unit with any member inside
		local depots = {}
		for _, team in pairs(teams) do
			if team.Depot and team.Depot.Parent then table.insert(depots, team.Depot) end
		end
		if #depots > 0 then
			for _, u in ipairs(units) do
				local inside = false
				for _, p in ipairs(u.Positions) do
					for _, dp in ipairs(depots) do
						if insideDepot(dp, p) then inside = true break end
					end
					if inside then break end
				end
				if inside and addProgress(u, "Depot") then handled[u.Key] = true end
			end
		end
		-- engineer teams: only the units they were sent to
		for _, team in pairs(teams) do
			team.Targets = team.Targets or {}
			for i = #team.Targets, 1, -1 do -- drop dead / fully upgraded targets
				local u = byKey[team.Targets[i].Key]
				if not u or not nextUpgrade(u.Members[1], u.Kind) then table.remove(team.Targets, i) end
			end
			local n = #team.Targets
			if n > 0 then
				local groups = groupsOf(team)
				for i, t in ipairs(team.Targets) do
					local u = byKey[t.Key]
					local centre = Vector3.zero
					for _, p in ipairs(u.Positions) do centre += p end
					centre /= #u.Positions
					local group = groups[i]
					local gc, gn = Vector3.zero, 0
					for j, eng in ipairs(group) do
						local ang = (j - 1) / math.max(#group, 1) * math.pi * 2
						local slot = centre + Vector3.new(math.cos(ang), 0, math.sin(ang)) * Config.FollowDistance
						if Vector3.new(slot.X - eng.Pos.X, 0, slot.Z - eng.Pos.Z).Magnitude > 2.5 then eng.Target = slot end
						gc += eng.Pos
						gn += 1
					end
					if gn > 0 and not handled[u.Key] then
						gc /= gn
						if Vector3.new(gc.X - centre.X, 0, gc.Z - centre.Z).Magnitude <= Config.EngineerRadius then
							local factor = n == 1 and (Config.SoloFactor[u.Kind] or Config.SoloFactor.Default) or 1
							if addProgress(u, "Engineers", factor) then handled[u.Key] = true end
						end
					end
				end
			end
			syncTargetValues(team)
		end
		-- labels off for units no longer being upgraded
		for _, u in ipairs(units) do
			if not handled[u.Key] then
				for _, m in ipairs(u.Members) do
					if m:GetAttribute("UpgradeBy") then m:SetAttribute("UpgradeBy", nil) end
				end
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	local team = teams[p]
	if team then
		if team.Depot then team.Depot:Destroy() end
		for _, e in ipairs(team.Engineers) do e.Model:Destroy() end
	end
	teams[p] = nil
	last[p] = nil
end)
