-- WarServer.HMGService (server, OWNER, 2026-12-03): heavy machine gun nests bought in the SHOP.
-- Numbers: ReplicatedStorage.DefenseConfig.HMG. Placed by DefenseServer (Model "HMG": Base, Wall, MG131).
--  * One soldier mans it: infantry G (Enter) + click the nest  -> Remotes.DefenseCommand("Man", wallId, soldier).
--    The nearest free soldier of that squad walks to the seat and crouches behind the gun.
--  * Select the nest + G -> ("Unman", wallId): the gunner runs back to his squad.
--  * Select the nest + hold Q / E -> ("Swivel", wallId, -1 | 1): turns the gun (only Swivel deg each side).
--  * Manned: sight 100 deg / 90 + zoom 20 deg / 220 (both follow the gun), shoots the target picked by
--    TargetPriority (centre base first) inside the 100 deg arc of the gun, range 250, 20 dmg / 0.6 s,
--    200 rounds then 10 s reload. The gunner's own rifle and sight are off while he mans the gun.
--  * The sandbag front has 300 health (SandbagService); when it breaks or is removed the gunner leaves.
-- Model attributes: Manned, Ammo, AmmoMax, ReloadUntil (server time), GunYaw (deg, relative to the front).
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CFG = require(RS.DefenseConfig).HMG
local Registry = require(RS.WarShared.EnemyRegistry)
local U = require(RS.WarShared.WarUtil)
local Priority = require(script.Parent.TargetPriority)
local Vision = require(script.Parent.VisionService)
local Damage = require(script.Parent.Damage)
local Sandbags = require(script.Parent.SandbagService)
local FX = RS.Remotes.CombatFX
local InfantryRemote = RS.Remotes.InfantryCommand
local C = require(RS.InfantryConfig)

local M = {}
local nests = {} -- [model] = state
local byWall = {} -- [wallId] = model
local lastSwivel = {}

local function infantry() return require(script.Parent.InfantryService) end

local function frameOf(n) return n.Model.PrimaryPart.CFrame end
local function gunWorldYaw(n)
	local _, yaw = frameOf(n):ToOrientation()
	return yaw + math.rad(n.GunYaw)
end
local function eye(n) return frameOf(n).Position + Vector3.new(0, CFG.EyeHeight - n.Model.PrimaryPart.Size.Y / 2, 0) end

local function cones(n)
	local yaw = gunWorldYaw(n)
	return {
		{ Yaw = yaw, Range = CFG.Vision.Range, Angle = CFG.Vision.Angle },
		{ Yaw = yaw, Range = CFG.Zoom.Range, Angle = CFG.Zoom.Angle },
	}
end

function M.added(model, owner)
	local base = model.PrimaryPart
	local inner = model:FindFirstChild("MG131") and model.MG131:FindFirstChild("Gun")
	local mount = base:FindFirstChild("GunMount")
	local n = {
		Model = model, Owner = owner, GunYaw = 0, RestYaw = 0, Ammo = CFG.Magazine, NextShot = 0,
		Inner = inner, MountCF = mount and mount.WorldCFrame or base.CFrame,
	}
	if inner then n.InnerRel = n.MountCF:ToObjectSpace(inner:GetPivot()) end
	nests[model] = n
	byWall[model:GetAttribute("SandbagWall")] = model
	model:SetAttribute("Manned", false)
	model:SetAttribute("Ammo", n.Ammo)
	model:SetAttribute("AmmoMax", CFG.Magazine)
	model:SetAttribute("GunYaw", 0)
	-- the nest is a viewer only while manned (GetEye nil otherwise)
	Vision.register(model, {
		Team = "Player", Profile = "BMP",
		GetYaws = function() return {} end,
		GetCones = function() return (n.Gunner and n.Phase == "Manned") and cones(n) or {} end,
		GetEye = function() if n.Gunner and n.Phase == "Manned" then return eye(n) end return nil end,
	})
	model:SetAttribute("VisionProfile", "HMG")
end

local function release(n, toSquad)
	local st = n.Gunner
	n.Gunner, n.Phase, n.Target = nil, nil, nil
	n.Model:SetAttribute("Manned", false)
	if st then
		if toSquad and st.Model.Parent and st.Humanoid.Health > 0 then
			st.HMG = { Nest = n, Phase = "Return" }
		else
			st.HMG = nil
		end
		st.Model:SetAttribute("ManningHMG", nil)
	end
end

function M.removed(model)
	local n = nests[model]
	if not n then return end
	release(n, true)
	nests[model] = nil
	Vision.unregister(model)
end

Sandbags.Broken:Connect(function(wallId)
	local model = byWall[wallId]
	byWall[wallId] = nil
	if model and nests[model] then
		M.removed(model)
		task.delay(4, function() if model.Parent then model:Destroy() end end)
	end
end)

local function nestOf(player, wallId)
	local model = type(wallId) == "number" and byWall[wallId]
	local n = model and nests[model]
	if not n or model:GetAttribute("OwnerUserId") ~= player.UserId then return nil end
	return n
end

local function groundY(p)
	local hit = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), U.groundParams())
	return hit and hit.Position.Y or p.Y
end

function M.command(player, action, wallId, extra)
	local n = nestOf(player, wallId)
	if not n then return end
	if action == "Man" then
		if n.Gunner then return end
		local Infantry = infantry()
		local picked = typeof(extra) == "Instance" and Infantry.state(extra)
		if not picked or picked.Owner ~= player then return end
		local best, bestD
		for _, st in ipairs(Infantry.squad(player, picked.Slot)) do
			if not st.Embarked and not st.HMG then
				local d = (st.Pos - frameOf(n).Position).Magnitude
				if not bestD or d < bestD then best, bestD = st, d end
			end
		end
		if not best then return end
		best.Path, best.NavGoal = nil, nil
		best.AutoFiring, best.FireTarget, best.ManualTargetModel = false, nil, nil
		pcall(function() require(script.Parent.InfantryRifleCombat).stop(best) end)
		best.HMG = { Nest = n, Phase = "Approach", Lift = best.Pos.Y - groundY(best.Pos) }
		best.Model:SetAttribute("ManningHMG", true)
		n.Gunner, n.Phase = best, "Approach"
	elseif action == "Unman" then
		release(n, true)
	elseif action == "Swivel" then
		if extra ~= 1 and extra ~= -1 then return end
		local now = os.clock()
		local dt = math.clamp(now - (lastSwivel[player] or now), 0, 0.2)
		lastSwivel[player] = now
		n.RestYaw = math.clamp(n.RestYaw + extra * CFG.ManualTurnSpeed * math.max(dt, 0.1), -CFG.Swivel, CFG.Swivel)
	end
end

-- called by InfantryService every step for a soldier with st.HMG; returns true = InfantryService skips him
function M.step(st, dt)
	local job = st.HMG
	local n = job.Nest
	if not n.Model.Parent and job.Phase ~= "Return" then st.HMG = nil return false end
	local Infantry = infantry()
	local goal, crouch
	if job.Phase == "Return" then
		local sum, cnt = Vector3.zero, 0
		for _, o in ipairs(Infantry.squad(st.Owner, st.Slot)) do
			if o ~= st and not o.HMG and not o.Embarked then sum += o.Pos cnt += 1 end
		end
		if cnt == 0 then st.HMG = nil return false end
		goal = sum / cnt
		if Vector3.new(goal.X - st.Pos.X, 0, goal.Z - st.Pos.Z).Magnitude < 3 then st.HMG = nil return false end
	else
		local seat = n.Model.PrimaryPart.GunnerSeat.WorldPosition
		goal = Vector3.new(seat.X, groundY(seat) + (job.Lift or 1.5), seat.Z)
		crouch = job.Phase == "Manned"
	end
	local delta = Vector3.new(goal.X - st.Pos.X, 0, goal.Z - st.Pos.Z)
	local moving = false
	if job.Phase ~= "Manned" then
		if delta.Magnitude > 0.4 then
			local step = math.min(C.RunSpeed * dt, delta.Magnitude)
			local p = st.Pos + delta.Unit * step
			st.Pos = Vector3.new(p.X, groundY(p) + (job.Lift or 1.5), p.Z)
			st.Yaw = math.atan2(-delta.X, -delta.Z)
			moving = true
		elseif job.Phase == "Approach" then
			job.Phase = "Manned"
			n.Phase = "Manned"
			n.Model:SetAttribute("Manned", true)
		end
	else
		st.Pos = goal
		st.Yaw = gunWorldYaw(n)
	end
	st.Moving = moving
	st.Crouched = crouch == true
	st.Model:SetAttribute("Moving", moving)
	st.Root.CFrame = CFrame.new(st.Pos) * CFrame.Angles(0, st.Yaw, 0)
	InfantryRemote:FireAllClients("State", st.Model, st.Root.CFrame, workspace:GetServerTimeNow(), moving, false, C.RunSpeed, crouch == true)
	return true
end

local function clearShot(from, target)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = {}
	for _, name in ipairs(U.EFFECT_FOLDERS) do local f = workspace:FindFirstChild(name) if f then table.insert(exclude, f) end end
	for _, name in ipairs({ "CommandInfantry", "CommandTanks", "PlacedDefenses" }) do local f = workspace:FindFirstChild(name) if f then table.insert(exclude, f) end end
	for _, tag in ipairs({ "TankReactiveTree", "TankPassThroughVegetation" }) do
		for _, v in ipairs(game:GetService("CollectionService"):GetTagged(tag)) do table.insert(exclude, v) end
	end
	for _ = 1, 10 do
		params.FilterDescendantsInstances = exclude
		local hit = workspace:Raycast(from, target.Position - from, params)
		if not hit or hit.Instance:IsDescendantOf(target.Model) then return true end
		if hit.Instance.Transparency >= 0.9 then table.insert(exclude, hit.Instance) else return false end
	end
	return false
end

local function relYaw(n, pos)
	local cf = frameOf(n)
	local d = cf:PointToObjectSpace(pos)
	return math.deg(math.atan2(-d.X, -d.Z))
end

local function renderGun(n)
	if not n.Inner or not n.InnerRel then return end
	if math.abs(n.GunYaw - (n.DrawnYaw or 999)) < 0.5 then return end
	n.DrawnYaw = n.GunYaw
	n.Inner:PivotTo(n.MountCF * CFrame.Angles(0, math.rad(n.GunYaw), 0) * n.InnerRel)
	n.Model:SetAttribute("GunYaw", math.floor(n.GunYaw * 10 + 0.5) / 10)
end

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	for model, n in pairs(nests) do
		if not model.Parent then nests[model] = nil continue end
		local st = n.Gunner
		if st and (not st.Model.Parent or st.Humanoid.Health <= 0) then release(n, false) st = nil end
		local wanted = n.RestYaw
		if st and n.Phase == "Manned" then
			if n.ReloadUntil and now >= n.ReloadUntil then
				n.ReloadUntil, n.Ammo = nil, CFG.Magazine
				model:SetAttribute("Ammo", n.Ammo)
				model:SetAttribute("ReloadUntil", nil)
			end
			local from = eye(n)
			local half = CFG.Arc / 2
			local function inArc(e) local r = relYaw(n, e.Position) return math.abs(r - n.GunYaw) <= half or math.abs(r) <= CFG.Swivel + half end
			local function inRange(e) return Vector3.new(e.Position.X - from.X, 0, e.Position.Z - from.Z).Magnitude <= CFG.Range end
			local e = Priority.choose(n.Target, from, Registry.all(false),
				function(c) return inRange(c) and inArc(c) and Priority.known(c.Model) and clearShot(from, c) end,
				function(c) return inRange(c) and inArc(c) and clearShot(from, c) end)
			n.Target = e and e.Model or nil
			if e then
				wanted = math.clamp(relYaw(n, e.Position), -CFG.Swivel, CFG.Swivel)
				local aimOk = math.abs(relYaw(n, e.Position) - n.GunYaw) <= half
				if aimOk and not n.ReloadUntil and now >= n.NextShot then
					n.NextShot = now + CFG.Interval
					Damage.apply(e.Model, CFG.Damage, "HMG", n.Owner)
					local muzzle = model:FindFirstChild("HMGMuzzle", true)
					local mpos = muzzle and muzzle.WorldPosition or from
					local impact = e.Position + Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5)
					FX:FireAllClients("Shell", mpos, impact, (impact - mpos).Magnitude / 700, "MG", model, "HMGMuzzle")
					n.Ammo -= 1
					model:SetAttribute("Ammo", n.Ammo)
					if n.Ammo <= 0 then
						n.ReloadUntil = now + CFG.Reload
						model:SetAttribute("ReloadUntil", workspace:GetServerTimeNow() + CFG.Reload)
					end
				end
			end
		end
		local step = CFG.TurnSpeed * dt
		n.GunYaw += math.clamp(wanted - n.GunYaw, -step, step)
		renderGun(n)
	end
end)

return M
