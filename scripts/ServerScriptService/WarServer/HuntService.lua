-- WarServer.HuntService (server, OWNER, 2026-12-02): HUNT mode for infantry squads, BMP and T-72.
-- Toggle from the client: Remotes.HuntCommand:FireServer("Set", {models}, on). Model attribute Hunting = true.
-- Every Interval seconds each hunting unit:
--   * already shooting -> holds still and keeps shooting;
--   * else picks an enemy our team knows about (TargetPriority: inside the centre base first, then nearest) and goes
--     to a firing spot Standoff studs from it that can SEE the enemy (line of fire). Units hunting the same enemy fan
--     out (different angles, MinSpacing apart) so vehicles do not jam;
--   * no enemy known -> patrols points around / through the centre base (PatrolRadii, PatrolTurn, PatrolWait);
--   * vehicles drive a PathfindingService route around buildings (the map has no TankRoad parts), waypoint by
--     waypoint; no progress for StuckSeconds -> another firing spot / another way round.
-- Any manual order (Move / Fire / Stop / Watch ...) turns HUNT off for that unit (TankCommands / InfantryService).
-- Debug attributes on the unit: HuntGoal (Vector3), HuntState.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local PathfindingService = game:GetService("PathfindingService")
local Registry = require(RS.WarShared.EnemyRegistry)
local U = require(RS.WarShared.WarUtil)
local Priority = require(script.Parent.TargetPriority)

local M = {}
M.Interval = 1
M.Standoff = { Vehicle = 70, Infantry = 40 }
M.MinSpacing = 16
M.ReorderDistance = 25
M.StuckSeconds = 8
M.PatrolRadii = { 45, 15, 70, 30 }
M.PatrolTurn = 80
M.PatrolWait = 4
M.Lookahead = 26 -- studs: vehicles drive to the route waypoint this far ahead
M.WaypointReach = 9

local vehicles = { get = function() return {} end, move = function() end, stop = function() end }
local infantry
local memo = setmetatable({}, { __mode = "k" })

function M.bindVehicles(get, move, stop)
	vehicles = { get = get, move = move, stop = stop }
end

local function flat(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end

local function ground(p)
	local hit = workspace:Raycast(Vector3.new(p.X, p.Y + 120, p.Z), Vector3.new(0, -300, 0), U.groundParams())
	return hit and hit.Position or nil, hit and hit.Normal or nil
end

local function baseCentre()
	local points = workspace:FindFirstChild("MatchPoints")
	local b = points and points:FindFirstChild("CenterBase")
	return b and b.Position or nil
end

local function canSee(spot, target)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { target.Model }
	for _, n in ipairs({ "CommandTanks", "CommandInfantry", "ClientFX", "WarFX" }) do
		local f = workspace:FindFirstChild(n) if f then table.insert(exclude, f) end
	end
	for _, tag in ipairs({ "TankReactiveTree", "TankPassThroughVegetation" }) do
		for _, v in ipairs(game:GetService("CollectionService"):GetTagged(tag)) do table.insert(exclude, v) end
	end
	local from = spot + Vector3.new(0, 4, 0)
	for _ = 1, 8 do
		params.FilterDescendantsInstances = exclude
		local hit = workspace:Raycast(from, target.Position - from, params)
		if not hit then return true end
		if hit.Instance.Transparency >= 0.9 then table.insert(exclude, hit.Instance) else return false end
	end
	return false
end

-- every hunting unit this tick
local function hunters()
	local list = {}
	for model, st in pairs(vehicles.get()) do
		if model.Parent and model:GetAttribute("Hunting") and not st.MovementOnly then
			table.insert(list, {
				Key = model, Kind = "Vehicle", Owner = st.Owner, Pos = st.Pos, St = st,
				Shooting = (st.Firing and st.FireTarget ~= nil) or st.AutoFiring == true,
				Moving = (st.Path ~= nil and #st.Path > 0) or st.PendingPath ~= nil or st.PlanningRoute == true or (st.V or 0) > 0.2,
				Order = function(p) vehicles.move(st, p) end,
				Hold = function() vehicles.stop(st) end,
			})
		end
	end
	local folder = workspace:FindFirstChild("CommandInfantry")
	if folder then
		local squads = {}
		for _, s in ipairs(folder:GetChildren()) do
			local h = s:FindFirstChildOfClass("Humanoid")
			local root = s:FindFirstChild("HumanoidRootPart")
			if s:GetAttribute("Hunting") and root and h and h.Health > 0 and not s:GetAttribute("Embarked") then
				local key = tostring(s:GetAttribute("OwnerUserId")) .. ":" .. tostring(s:GetAttribute("InfantrySlot"))
				local q = squads[key]
				if not q then
					q = { Leader = s, Sum = Vector3.zero, N = 0, Shooting = false }
					squads[key] = q
				end
				q.Sum += root.Position
				q.N += 1
				q.Shooting = q.Shooting or s:GetAttribute("FireActive") == true
			end
		end
		infantry = infantry or require(script.Parent.InfantryService)
		for _, q in pairs(squads) do
			local owner = Players:GetPlayerByUserId(q.Leader:GetAttribute("OwnerUserId") or 0)
			if owner then
				local leader = q.Leader
				table.insert(list, {
					Key = leader, Kind = "Infantry", Owner = owner, Pos = q.Sum / q.N,
					Shooting = q.Shooting, Moving = false,
					Order = function(p) infantry.Command(owner, "Move", p, leader) end,
					Hold = function() infantry.Command(owner, "Stop", q.Sum / q.N, leader) end,
				})
			end
		end
	end
	return list
end

-- firing / patrol spots around `from`, best first: free (MinSpacing), flat ground, and (with a target) able to see it
local function candidates(h, target, takenGoals, spin, patrolRadius)
	local from = target and target.Position or baseCentre()
	if not from then return {} end
	local radius = target and M.Standoff[h.Kind] or patrolRadius or 45
	local away = Vector3.new(h.Pos.X - from.X, 0, h.Pos.Z - from.Z)
	local baseYaw = away.Magnitude > 1 and math.atan2(-away.X, -away.Z) or 0
	local seeing, blind = {}, {}
	for i = 0, 11 do
		local step = (i % 2 == 1) and (i + 1) / 2 or -(i / 2)
		local yaw = baseYaw + math.rad(30 * step) + spin
		for _, r in ipairs(target and { radius, radius * 0.6 } or { radius }) do
			local g, n = ground(from + Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)) * r)
			if g and n and n.Y > 0.8 then
				local free = true
				for _, other in ipairs(takenGoals) do
					if flat(other, g) < M.MinSpacing then free = false break end
				end
				if free then
					if target and canSee(g, target) then table.insert(seeing, g) else table.insert(blind, g) end
				end
			end
		end
	end
	for _, g in ipairs(blind) do table.insert(seeing, g) end
	return seeing
end

local function routeFor(h, goal)
	if h.Kind ~= "Vehicle" then return { goal } end
	local geo = h.St.Geometry
	local path = PathfindingService:CreatePath({
		AgentRadius = math.max(3, (geo and geo.Width or 5) / 2 + 1.5),
		AgentHeight = 8,
		AgentCanJump = true, -- the ground has small seams / ledges; with false no route is ever found
		WaypointSpacing = 10,
	})
	local ok = pcall(function() path:ComputeAsync(h.Pos, goal) end)
	if not ok or path.Status ~= Enum.PathStatus.Success then return nil end
	local pts = {}
	for _, w in ipairs(path:GetWaypoints()) do table.insert(pts, w.Position) end
	return pts
end

local function drive(h, mem)
	local route = mem.Route
	if not route then return end
	while mem.Wp <= #route and flat(h.Pos, route[mem.Wp]) < M.WaypointReach do mem.Wp += 1 end
	if mem.Wp > #route then return end
	-- aim at the waypoint about Lookahead ahead
	local k, acc = mem.Wp, flat(h.Pos, route[mem.Wp])
	while k < #route and acc < M.Lookahead do
		acc += flat(route[k], route[k + 1])
		k += 1
	end
	if mem.OrderedWp ~= k or (not h.Moving and flat(h.Pos, route[k]) > M.WaypointReach) then
		mem.OrderedWp = k
		mem.LastOrder = os.clock()
		h.Order(route[k])
	end
end

local function tick()
	local list = hunters()
	if #list == 0 then return end
	local known = {}
	for _, e in ipairs(Registry.all(false)) do
		if Priority.known(e.Model) then table.insert(known, e) end
	end
	local taken = {}
	local now = os.clock()
	for _, h in ipairs(list) do
		local mem = memo[h.Key]
		if not mem then
			mem = { LastPos = h.Pos, LastMoved = now, Spin = 0, LastOrder = 0, Wp = 1 }
			memo[h.Key] = mem
		end
		if flat(h.Pos, mem.LastPos) > 3 then mem.LastPos, mem.LastMoved = h.Pos, now end
		if h.Kind == "Infantry" then h.Moving = now - mem.LastMoved < 2.5 end
		if h.Shooting then
			if h.Moving and mem.Goal then h.Hold() end
			mem.Goal, mem.Route = nil, nil
			h.Key:SetAttribute("HuntState", "Shooting")
			continue
		end
		local best, bestScore
		for _, e in ipairs(known) do
			local score = flat(e.Position, h.Pos) + (Priority.inBase(e.Position) and 0 or 1e6)
			if not bestScore or score < bestScore then best, bestScore = e, score end
		end
		if mem.Goal and flat(h.Pos, mem.Goal) > 8 and now - mem.LastMoved > M.StuckSeconds then
			mem.Spin += math.rad(60) -- stuck: another spot / way round
			mem.Goal, mem.Route = nil, nil
			mem.LastMoved = now
		end
		local targetModel = best and best.Model or nil
		local needNew = not mem.Goal or mem.TargetModel ~= targetModel
			or (best and mem.TargetPos and flat(best.Position, mem.TargetPos) > M.ReorderDistance)
		if not best and mem.Goal and flat(h.Pos, mem.Goal) <= 14 then
			mem.ArrivedAt = mem.ArrivedAt or now
			if now - mem.ArrivedAt >= M.PatrolWait then
				mem.Patrol = (mem.Patrol or 0) + 1
				mem.ArrivedAt = nil
				needNew = true
			end
		else
			mem.ArrivedAt = nil
		end
		if needNew then
			local others = {}
			for _, o in ipairs(taken) do table.insert(others, o) end
			for key, om in pairs(memo) do
				if key ~= h.Key and om.Goal then table.insert(others, om.Goal) end
			end
			local step = mem.Patrol or 0
			local list2 = best and candidates(h, best, others, mem.Spin)
				or candidates(h, nil, others, mem.Spin + math.rad(M.PatrolTurn * step), M.PatrolRadii[step % #M.PatrolRadii + 1])
			mem.TargetModel, mem.TargetPos = targetModel, best and best.Position or nil
			mem.Goal, mem.Route = nil, nil
			for i, g in ipairs(list2) do
				if i > 6 then break end
				local route = routeFor(h, g)
				if route then
					mem.Goal, mem.Route, mem.Wp, mem.OrderedWp = g, route, 1, nil
					break
				end
			end
			h.Key:SetAttribute("HuntGoal", mem.Goal)
			h.Key:SetAttribute("HuntState", mem.Goal and (best and "Chasing" or "Patrol") or "NoSpot")
			if mem.Goal then
				table.insert(taken, mem.Goal)
				mem.LastMoved = now
				if h.Kind == "Vehicle" then drive(h, mem) else mem.LastOrder = now h.Order(mem.Goal) end
			else
				mem.Spin += math.rad(60)
			end
		elseif mem.Goal then
			table.insert(taken, mem.Goal)
			if h.Kind == "Vehicle" then
				drive(h, mem)
			elseif not h.Moving and flat(h.Pos, mem.Goal) > 10 and now - mem.LastOrder > 6 then
				mem.LastOrder = now
				h.Order(mem.Goal)
			end
			h.Key:SetAttribute("HuntState", (best and "Chasing" or "Patrol") .. (h.Moving and " moving" or " idle"))
		end
	end
end

local started = false
function M.Init()
	if started then return end
	started = true
	local remotes = RS:WaitForChild("Remotes")
	local remote = remotes:FindFirstChild("HuntCommand")
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = "HuntCommand"
		remote.Parent = remotes
	end
	remote.OnServerEvent:Connect(function(player, action, models, on)
		if action ~= "Set" or type(models) ~= "table" or #models > 40 then return end
		for _, model in ipairs(models) do
			if typeof(model) == "Instance" and model:GetAttribute("OwnerUserId") == player.UserId then
				local isVehicle = model.Parent == workspace:FindFirstChild("CommandTanks") and model:GetAttribute("VehicleType") ~= "BM21"
				local isSoldier = model.Parent == workspace:FindFirstChild("CommandInfantry")
				if isVehicle then
					model:SetAttribute("Hunting", on == true or nil)
					memo[model] = nil
				elseif isSoldier then
					local slot = model:GetAttribute("InfantrySlot")
					for _, s in ipairs(model.Parent:GetChildren()) do
						if s:GetAttribute("OwnerUserId") == player.UserId and s:GetAttribute("InfantrySlot") == slot then
							s:SetAttribute("Hunting", on == true or nil)
							memo[s] = nil
						end
					end
				end
				if not on then model:SetAttribute("HuntState", nil) model:SetAttribute("HuntGoal", nil) end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(M.Interval)
			local ok, err = pcall(tick)
			if not ok then warn("[HuntService]", err) end
		end
	end)
	-- vehicles follow their routes more often than the 1 s planning tick
	task.spawn(function()
		while true do
			task.wait(0.25)
			pcall(function()
				for model, st in pairs(vehicles.get()) do
					local mem = memo[model]
					if mem and mem.Route and model:GetAttribute("Hunting") then
						drive({ Key = model, Kind = "Vehicle", Pos = st.Pos, St = st,
							Moving = (st.Path ~= nil and #st.Path > 0) or (st.V or 0) > 0.2,
							Order = function(p) vehicles.move(st, p) end }, mem)
					end
				end
			end)
		end
	end)
end

return M
