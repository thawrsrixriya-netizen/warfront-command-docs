-- ServerScriptService.EnemyShooterServer  (Script, OWNER)
-- Static enemy riflemen: any Model tagged DefenseConfig.EnemyRifleman.Tag ("EnemyShooter").
-- They never walk; they turn and shoot the nearest of our infantry in Range that they have a clear line to.
-- Same rhythm as our infantry's auto-fire (semi shots, short pauses, magazine + reload).
-- A unit standing close behind a sandbag wall is not hit: the bullet hits the wall and lowers its health.
-- To add more: copy the model (Ctrl+D) and move it. It is an enemy (tag "Enemy"), so our units shoot back.
-- Attribute Invincible = true (set on Workspace.EnemyRifleman): takes no damage, for testing. Untick it to make it killable.
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local C = require(RS.DefenseConfig).EnemyRifleman
local SandbagName = require(RS.DefenseConfig).Sandbag.PartName
local WarServer = script.Parent.WarServer
local Damage = require(WarServer.Damage)
local Vision = require(WarServer.VisionService)
local Sandbags = require(WarServer.SandbagService)
local U = require(RS.WarShared.WarUtil)
local Remote = RS:WaitForChild("Remotes"):WaitForChild("InfantryCommand")
Sandbags.init()

local rng = Random.new()
local bots = {}

local function rootOf(m) return m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end

local function add(m)
	if bots[m] or not m:IsA("Model") or not m:IsDescendantOf(workspace) then return end
	local h, r = m:FindFirstChildOfClass("Humanoid"), rootOf(m)
	if not h or not r then return end
	h.MaxHealth = C.Health
	h.Health = C.Health
	if not m:GetAttribute("UnitType") then m:SetAttribute("UnitType", "Soldier") end
	if not CS:HasTag(m, "Enemy") then CS:AddTag(m, "Enemy") end
	for _, p in ipairs(m:GetDescendants()) do if p:IsA("BasePart") then p.Anchored = true end end
	local _, yaw = r.CFrame:ToOrientation()
	bots[m] = { Model = m, Humanoid = h, Root = r, Muzzle = m:FindFirstChild("Muzzle", true), Yaw = yaw,
		Ammo = C.Magazine, ReloadUntil = 0, NextShot = 0, Shots = 0, BurstLen = rng:NextInteger(C.BurstMin, C.BurstMax),
		NextPick = 0 }
	h.Died:Once(function()
		bots[m] = nil
		task.delay(C.RemoveAfterDeath, function() if m.Parent then m:Destroy() end end)
	end)
end
for _, m in ipairs(CS:GetTagged(C.Tag)) do add(m) end
CS:GetInstanceAddedSignal(C.Tag):Connect(add)
CS:GetInstanceRemovedSignal(C.Tag):Connect(function(m) bots[m] = nil end)

local function clearLine(from, to, bot)
	local list = { bot }
	for _, n in ipairs(U.EFFECT_FOLDERS) do local f = workspace:FindFirstChild(n) if f then table.insert(list, f) end end
	local d = workspace:FindFirstChild("Defenses") if d then table.insert(list, d) end
	for _, p in ipairs(game.Players:GetPlayers()) do if p.Character then table.insert(list, p.Character) end end
	for _, tag in ipairs({ "TankReactiveTree", "TankPassThroughVegetation" }) do
		for _, v in ipairs(CS:GetTagged(tag)) do table.insert(list, v) end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for _ = 1, 10 do
		params.FilterDescendantsInstances = list
		local hit = workspace:Raycast(from, to - from, params)
		if not hit then return true end
		-- see-through parts and sandbags do not block the line (sandbags use the cover rule instead)
		if hit.Instance.Transparency >= 0.9 or hit.Instance.Name == SandbagName then
			table.insert(list, hit.Instance)
		else
			return false
		end
	end
	return false
end

local function pick(st)
	local units = workspace:FindFirstChild("CommandInfantry")
	if not units then return nil end
	local eye = st.Root.Position + Vector3.new(0, 0.6, 0)
	local best, bestD = nil, math.huge
	for _, m in ipairs(units:GetChildren()) do
		local h, r = m:FindFirstChildOfClass("Humanoid"), rootOf(m)
		if h and r and h.Health > 0 and m:GetAttribute("OwnerUserId") and not m:GetAttribute("Embarked") then
			local d = flat(r.Position - st.Root.Position).Magnitude
			if d <= C.Range and d < bestD and clearLine(eye, r.Position, st.Model) then best, bestD = m, d end
		end
	end
	return best
end

local function fire(st, target, now)
	local tr = rootOf(target)
	local from = st.Muzzle and st.Muzzle.WorldPosition or st.Root.Position + Vector3.new(0, 0.6, 0)
	local wall, point = Sandbags.coverBetween(st.Root.Position, tr.Position)
	local impact
	if wall then
		impact = point + Vector3.new(0, 0.15, 0)
		Sandbags.damage(wall, C.Damage)
	else
		impact = tr.Position
		Damage.applyToUnit(target, C.Damage, "EnemyRifle")
		Vision.notifyAttacked(target, st.Root.Position)
	end
	Remote:FireAllClients("Shot", st.Model, from, impact)
	st.Ammo -= 1
	st.Shots += 1
	local wait = rng:NextNumber(C.ShotMin, C.ShotMax)
	if st.Shots >= st.BurstLen then
		wait += rng:NextNumber(C.PauseMin, C.PauseMax)
		st.Shots = 0
		st.BurstLen = rng:NextInteger(C.BurstMin, C.BurstMax)
	end
	st.NextShot = now + wait
	if st.Ammo <= 0 then st.Ammo = C.Magazine st.ReloadUntil = now + C.Reload end
end

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	for m, st in pairs(bots) do
		if not m.Parent or st.Humanoid.Health <= 0 then bots[m] = nil continue end
		if now >= st.NextPick then
			st.NextPick = now + 0.25
			local t = pick(st)
			if t ~= st.Target then
				st.Target = t
				st.NextShot = math.max(st.NextShot, now + C.Reaction)
			end
			m:SetAttribute("FireActive", t ~= nil)
		end
		local t = st.Target
		local tr = t and t.Parent and rootOf(t)
		if tr then
			local d = flat(tr.Position - st.Root.Position)
			local wanted = math.atan2(-d.X, -d.Z)
			local err = (wanted - st.Yaw + math.pi) % (2 * math.pi) - math.pi
			local step = math.rad(C.TurnSpeed) * dt
			st.Yaw += math.clamp(err, -step, step)
			local cf = st.Root.CFrame
			local offset = cf:ToObjectSpace(m:GetPivot())
			m:PivotTo(CFrame.new(cf.Position) * CFrame.Angles(0, st.Yaw, 0) * offset)
			if math.abs(err) < math.rad(5) and now >= st.NextShot and now >= st.ReloadUntil then fire(st, t, now) end
		end
	end
end)
