-- TankCommands: server authority for command tanks (max 3 per player).
-- Spawn / Move / Fire with ownership checks; smooth hull motion (turn-in-place for large
-- heading changes, steering for small ones, braking redirect + 1.5 s pause), suspension pitch,
-- road following, explicit tree collision, turret yaw about the true turret centre,
-- 3x3 visual burst fire (no damage yet), random Hull/World turret hold after each sequence.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local C = require(ReplicatedStorage:WaitForChild("WarConfig")).Tank
local U = require(ReplicatedStorage.WarShared.WarUtil)
local Roads = require(ServerScriptService.WarServer.TankRoadNavigation)
local Trees = require(ServerScriptService.WarServer.TankTreeImpact)
local Damage = require(ServerScriptService.WarServer.Damage)
local TankImpact = require(ServerScriptService.WarServer.TankImpact)
local Registry = require(ReplicatedStorage.WarShared.EnemyRegistry)
local BMPVision = require(ServerScriptService.WarServer.BMPVision)
local T72 = require(ServerScriptService.WarServer.T72Systems)
local Vision = require(ServerScriptService.WarServer.VisionService)
local BM21Vision = require(ReplicatedStorage.VisionConfig).Profiles.BM21
local T72Config = require(ReplicatedStorage.T72Config)
local BM21Rockets = require(ServerScriptService.WarServer.BM21Rockets) -- owner: BM-21 rocket fire
local TrenchSupport = require(ServerScriptService.WarServer.TankTrenchSupport)
local CollectionService = game:GetService("CollectionService")
local Bradley = require(ServerScriptService.WarServer.BradleyAI)
local VehicleCondition = require(ServerScriptService.WarServer.VehicleCondition)
local Sandbags = require(ServerScriptService.WarServer.SandbagService)
local moveTank
local beginHitDodge
local finishHitDodge
local CounterFire = require(ServerScriptService.WarServer.CounterFire)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local TankCommand = Remotes.TankCommand
local CombatFX = Remotes.CombatFX

local TEMPLATE_NAME = "CommandTankTemplate"
local tanksFolder = U.folder("CommandTanks")
local tanks = {} -- [Model] = state
Damage.ArmorStruck:Connect(function(model, attacker)
	local st = tanks[model]
	if st and st.IsBradley and not model:GetAttribute("Wrecked") then
		Bradley.onArmorStruck(st, attacker)
	end
end)
local geo -- template geometry (computed once)

---------------------------------------------------------------- template
local function findPart(model, name)
	local x = model:FindFirstChild(name, true)
	return x
end

local function prepareTemplate(template, visualName)
	local hull = template:FindFirstChild("Hull")
	local turret = template:FindFirstChild("Turret")
	local muzzle = turret and findPart(turret, "CommandMuzzle")
	if not (hull and turret and muzzle) then
		warn("[TankCommands] CommandTankTemplate needs Hull, Turret and Turret.CommandMuzzle")
		return nil
	end
	local pivot = template:GetPivot()
	local bbCF, bbSize = template:GetBoundingBox()
	local bottomY = bbCF.Position.Y - bbSize.Y / 2
	-- true turret centre = the turret part with the largest footprint (the ring/body),
	-- NOT the bounding-box centre (the barrel drags that forward)
	local ring, ringArea = nil, 0
	for _, d in ipairs(turret:GetDescendants()) do
		if d:IsA("BasePart") and d.Size.X * d.Size.Z > ringArea then
			ring, ringArea = d, d.Size.X * d.Size.Z
		end
	end
	local axis = pivot:PointToObjectSpace(ring and ring.Position or (turret:GetBoundingBox()).Position)
	local muzzleCF = muzzle:IsA("Attachment") and muzzle.WorldCFrame or muzzle.CFrame
	local gun = turret:FindFirstChild("Gun")
 assert(gun and gun:IsA("Model"), "Tank turret needs a separate Gun Model")
 local barrel
 for _,p in ipairs(gun:GetDescendants()) do
  if p:IsA("BasePart") and (not barrel or p.Size.Z > barrel.Size.Z) then barrel=p end
 end
 assert(barrel, "Gun barrel missing")
 local muzzlePos = muzzleCF.Position
 local forward = (muzzlePos-barrel.Position).Unit
 local breech = muzzlePos-forward*barrel.Size.Z
 local mount = CFrame.lookAlong(breech,forward)
 local sizeLocal = template:GetExtentsSize()
	local g = {
		Template = template,
		HullRel = pivot:ToObjectSpace(hull:GetPivot()),
		TurretRel = pivot:ToObjectSpace(turret:GetPivot()),
		Axis = Vector3.new(axis.X, 0, axis.Z),
		GroundOffset = pivot.Position.Y - bottomY,
		Width = sizeLocal.X,
		Length = sizeLocal.Z,
		HullCenterRel = pivot:PointToObjectSpace((hull:GetBoundingBox()).Position),
		MuzzleRel = turret:GetPivot():ToObjectSpace(muzzleCF),
		GunMountRel = turret:GetPivot():ToObjectSpace(mount),
		GunPivotRel = mount:ToObjectSpace(gun:GetPivot()),
		GunMuzzleRel = mount:ToObjectSpace(muzzleCF),
	}
	if not visualName then return g end
	-- client-side placement icon / footprint
	local old = ReplicatedStorage:FindFirstChild(visualName)
	if old then
		old:Destroy()
	end
	local vis = U.makeVisual(template:Clone())
	vis.Name = visualName
	vis:SetAttribute("Width", g.Width)
	vis:SetAttribute("Length", g.Length)
	vis.Parent = ReplicatedStorage
	return g
end

local function loadTemplate()
	local t = ServerStorage:FindFirstChild(TEMPLATE_NAME)
	if t and (not geo or geo.Template ~= t) then
		geo = prepareTemplate(t, "TankPlacementVisual")
	end
end
loadTemplate()
ServerStorage.ChildAdded:Connect(function(c)
	if c.Name == TEMPLATE_NAME then
		task.defer(loadTemplate)
	end
end)

---------------------------------------------------------------- helpers
local function ownedTanks(player)
	local list = {}
	for model, st in pairs(tanks) do
		if st.Owner == player and model.Parent and not model:GetAttribute("Wrecked") then
			list[st.Slot] = model
		end
	end
	return list
end

local function message(player, text)
	if player then TankCommand:FireClient(player, "Message", text) end
end

local groundParamsCache, groundParamsAt = nil, 0
local function groundParams()
	if not groundParamsCache or os.clock() - groundParamsAt > 1 then
		groundParamsCache = U.groundParams()
		groundParamsAt = os.clock()
	end
	return groundParamsCache
end

local function groundAt(pos)
	return U.groundY(pos.X, pos.Z, pos.Y + 12, groundParams())
end

local function headingErr(st, target)
	local d = U.flat(target - st.Pos)
	if not d then
		return 0
	end
	return U.wrapAngle(U.yawOf(d) - st.Yaw)
end

---------------------------------------------------------------- render
-- The server only computes the pose. Every client renders the parts itself (TankRender) from
-- 4 replicated attributes, so 39+ part CFrames are not replicated every frame (that caused lag).
local PUBLISH_INTERVAL = 0.05
local function render(st, force)
	local geo = st.Geometry
	local base = CFrame.new(st.Pos) * CFrame.Angles(0, st.Yaw, 0)
	-- suspension pitch about the ground point under the hull centre
	local pc = Vector3.new(geo.HullCenterRel.X, -geo.GroundOffset, geo.HullCenterRel.Z)
	local visual = base * CFrame.new(pc) * CFrame.Angles(math.rad(st.Pitch), 0, 0) * CFrame.new(-pc)
	if not st.MovementOnly then
	local turretCF = visual * CFrame.new(geo.Axis) * CFrame.Angles(0, st.TurretYaw, 0) * CFrame.new(-geo.Axis) * geo.TurretRel
	st.TurretCF = turretCF
	local gunFrame = turretCF * geo.GunMountRel * CFrame.Angles(st.GunPitch or 0, 0, 0)
	st.GunMuzzleCF = gunFrame * geo.GunMuzzleRel
	if force then
		st.Hull:PivotTo(visual * geo.HullRel)
		st.Turret:PivotTo(turretCF)
		st.Turret.Gun:PivotTo(gunFrame * geo.GunPivotRel)
	end
	end
	if force and st.MovementOnly then st.Hull:PivotTo(visual * geo.HullRel) end
	local now = os.clock()
	local key = string.format("%.3f,%.3f,%.3f,%.4f,%.3f,%.4f,%.4f", st.Pos.X, st.Pos.Y, st.Pos.Z, st.Yaw, st.Pitch, st.TurretYaw, st.GunPitch or 0)
	if force or (now - (st.LastPublish or 0) >= PUBLISH_INTERVAL and key ~= st.LastKey) then
		st.LastPublish = now
		st.LastKey = key
		local m = st.Model
		m:SetAttribute("TankPos", st.Pos)
		m:SetAttribute("TankYaw", st.Yaw)
		m:SetAttribute("TankPitch", st.Pitch)
		m:SetAttribute("TurretYaw", st.TurretYaw)
		m:SetAttribute("GunPitch", st.GunPitch or 0)
		m:SetAttribute("TankT", workspace:GetServerTimeNow()) -- set last: marks a complete snapshot
		m.WorldPivot = base -- keep the tank's own pivot with the tank (GetPivot users)
		if st.BradleyRoot then st.BradleyRoot.CFrame = visual * CFrame.new(geo.HullCenterRel) end
	end
end

---------------------------------------------------------------- firing
local function muzzlePosition(st)
	return st.GunMuzzleCF.Position
end

local function hullCentre(st)
	local geo = st.Geometry
	return (CFrame.new(st.Pos) * CFrame.Angles(0, st.Yaw, 0)) * geo.HullCenterRel
end

-- the fixed target point may leave the allowed band while the hull moves: hold fire until it is back
local function targetInRange(st)
	local c = hullCentre(st)
	local d = Vector3.new(st.FireTarget.X - c.X, 0, st.FireTarget.Z - c.Z).Magnitude
	return d >= (st.AutoFiring and 0 or C.MinRange) and d <= C.AimRectLength
end

local shellRicochetChance = 0.30

local function shoot(st)
	local from = muzzlePosition(st)
	local target = st.FireTarget
	if st.AutoFiring and (not BMPVision.allowed(st) or not BMPVision.clearShot(st, from, target)) then return false end
	local victim = st.AutoFiring and st.AutoTarget or nil
	if not st.AutoFiring then
		local closest = 2
		for _, entry in Registry.inRadius(target, closest, "XZ") do
			if entry.Distance <= closest then
				victim, closest = entry.Model, entry.Distance
			end
		end
	end
	local miss = TankImpact.scatterInfantry(target, victim, C.ShellRadius)
	local impactKind = TankImpact.kind(miss or target, not miss and victim or nil, st.Model)
	target = miss or target
	local ricochetEnd
	local flatShot = Vector3.new(target.X - from.X, 0, target.Z - from.Z)
	if impactKind == "Soil" and flatShot.Magnitude > 0.01 and math.random() < shellRicochetChance then
		local direction = flatShot.Unit
		local sideways = direction:Cross(Vector3.yAxis)
		local angle = math.rad(math.random(1, 75))
		local horizontal = (direction + sideways * (math.random(-5, 5) / 25)).Unit
		local bounce = horizontal * math.cos(angle) + Vector3.yAxis * math.sin(angle)
		ricochetEnd = target + bounce * math.random(180, 260)
	end
	CombatFX:FireAllClients("TankShot", from, target, st.Model, ricochetEnd, impactKind)
	local travel = (target - from).Magnitude / C.ShellSpeed
	local perRound = C.ShotDamage
	task.delay(travel, function()
		Damage.radial(target, C.ShellRadius, { Amount = perRound, Mode = "XZ", Source = "Tank", Player = st.Owner, ImpactOrigin = from, Unit = st.Model })
		if impactKind ~= "Soil" then return end
		local ok, err = pcall(function() require(game.ServerScriptService.WarServer.BMPCraters).create(target) end)
		if not ok then warn("[BMP crater]", err) end
	end)
	return true
end

local function setHold(st)
	st.HoldMode = math.random() < 0.5 and "Hull" or "World"
	st.HoldWorldYaw = U.wrapAngle(st.Yaw + st.TurretYaw)
	st.Model:SetAttribute("TurretHoldMode", st.HoldMode)
end

-- Fire: one round, FireInterval cooldown, next round, at the SAME target until a new Fire order
-- or Stop. After OverheatShots rounds the gun must cool for OverheatTime. Heat and the cooldown
-- belong to the tank (a new Fire order cannot skip them); an idle gun cools fully after
-- OverheatTime without firing.
local function clearOverheat(st)
	st.OverheatUntil = nil
	st.Heat = 0
	st.Model:SetAttribute("Overheated", false)
	st.Model:SetAttribute("OverheatEndsAt", nil)
	st.Model:SetAttribute("Heat", 0)
end

local function recordShot(st)
	st.LastShot = os.clock()
	st.Model:SetAttribute("LastShotAt", workspace:GetServerTimeNow())
	st.Heat = (st.Heat or 0) + 1
	st.Model:SetAttribute("Heat", st.Heat)
	if st.Heat >= C.OverheatShots then
		st.OverheatUntil = os.clock() + C.OverheatTime
		st.Model:SetAttribute("OverheatEndsAt", workspace:GetServerTimeNow() + C.OverheatTime)
		st.Model:SetAttribute("Overheated", true)
	end
end

local function fireSequence(st, target)
	if st.Model:GetAttribute("FirepowerDisabled") then return end
	st.FireSeq += 1
	local seq = st.FireSeq
	st.Firing = true
	st.FireTarget = target
	st.Model:SetAttribute("FireActive", true)
	local function alive()
		return st.Model.Parent ~= nil and seq == st.FireSeq and not st.Model:GetAttribute("FirepowerDisabled")
	end
	while alive() do
		if st.OverheatUntil then
			if os.clock() < st.OverheatUntil then
				task.wait()
				continue
			end
			clearOverheat(st)
		end
		local ready = (st.LastShot or -math.huge) + C.FireInterval
		if os.clock() < ready or not (st.Aligned and targetInRange(st)) then
			task.wait()
			continue
		end
		if os.clock() - (st.LastShot or -math.huge) >= C.OverheatTime then
			st.Heat = 0 -- the gun cooled down while idle
		end
		if shoot(st) == false then task.wait(0.1); continue end
		recordShot(st)
	end
end

local function stopFire(st)
	st.FireSeq += 1 -- ends any running sequence
	if st.Firing then
		st.Firing = false
		st.FireTarget = nil
		setHold(st)
	end
	st.Model:SetAttribute("FireActive", false)
end

---------------------------------------------------------------- per-frame motion
-- Recovery preserves the route: reverse clear of contact, retry, then drive around.
local CollectionService=game:GetService("CollectionService")
local VEGETATION_TAG="TankPassThroughVegetation"
local function markVegetation(v)
 if not (v:IsA("Model") or v:IsA("BasePart")) then return end
 local n=v.Name:lower()
 if n:find("crate",1,true) then return end
 if n:find("grass",1,true) or n:find("bush",1,true) or n:find("shrub",1,true) or n:find("หญ้า",1,true) then
  CollectionService:AddTag(v,VEGETATION_TAG)
 end
end
for _,v in ipairs(workspace:GetDescendants()) do markVegetation(v) end
workspace.DescendantAdded:Connect(markVegetation)

-- OBB/SAT collision uses authoritative vehicle poses, not client-rendered mesh locations.
local function penetration(pos,yaw,otherPos,otherYaw,geo,otherGeo)
 local f,r=U.dirOf(yaw),Vector3.new(math.cos(yaw),0,-math.sin(yaw))
 local of,orr=U.dirOf(otherYaw),Vector3.new(math.cos(otherYaw),0,-math.sin(otherYaw))
 local delta=otherPos-pos
 local depth=math.huge
 for _,axis in ipairs({f,r,of,orr}) do
  local radius=math.abs(axis:Dot(f))*geo.Length/2+math.abs(axis:Dot(r))*geo.Width/2
  radius+=math.abs(axis:Dot(of))*otherGeo.Length/2+math.abs(axis:Dot(orr))*otherGeo.Width/2+0.2
  local overlap=radius-math.abs(delta:Dot(axis))
  if overlap<=0 then return 0 end
  depth=math.min(depth,overlap)
 end
 return depth
end
local function vehicleAt(st,nextPos)
 for model,other in pairs(tanks) do
  if model~=st.Model and model.Parent and math.abs(nextPos.Y-other.Pos.Y)<3 then
   local newDepth=penetration(nextPos,st.Yaw,other.Pos,other.Yaw,st.Geometry,other.Geometry)
   if newDepth>0 then
    local oldDepth=penetration(st.Pos,st.CollisionStartYaw or st.Yaw,other.Pos,other.Yaw,st.Geometry,other.Geometry)
    -- Allow vehicles spawned overlapping to drive apart, but never drive deeper inside.
    if oldDepth<=0 or newDepth>=oldDepth-1e-5 then return model end
   end
  end
 end
end

local sandbagRay = RaycastParams.new()
sandbagRay.FilterType = Enum.RaycastFilterType.Include
sandbagRay.RespectCanCollide = true
local sandbagOverlap = OverlapParams.new()
sandbagOverlap.FilterType = Enum.RaycastFilterType.Include
sandbagOverlap.RespectCanCollide = true
sandbagOverlap.MaxParts = 1
local sandbagParamsAt = -math.huge
local hasSandbags = false

local function sandbagAt(st, nextPos, heading)
	local now = os.clock()
	if now - sandbagParamsAt > 0.5 then
		local parts = {}
		for _, wall in Sandbags.walls() do
			if wall.Broken then continue end
			for _, part in wall.Bags do
				if part.Parent and part.CanCollide then table.insert(parts, part) end
			end
		end
		sandbagRay.FilterDescendantsInstances = parts
		sandbagOverlap.FilterDescendantsInstances = parts
		hasSandbags = #parts > 0
		sandbagParamsAt = now
	end
	if not hasSandbags then return nil end

	local geo = st.Geometry
	local base = CFrame.lookAlong(st.Pos + Vector3.yAxis * (0.75 - geo.GroundOffset), heading)
	base *= CFrame.new(geo.HullCenterRel.X, 0, geo.HullCenterRel.Z)
	local size = Vector3.new(geo.Width * 0.93, 1.45, geo.Length * 0.93)
	local travel = nextPos - st.Pos
	if travel.Magnitude > 0.001 then
		local hit = workspace:Blockcast(base, size, travel, sandbagRay)
		if hit then return hit.Instance end
	end
	return workspace:GetPartBoundsInBox(base + travel, size, sandbagOverlap)[1]
end

local obstacleParams, obstacleParamsAt
local function obstacleAt(st, nextPos, heading)
	local geo = st.Geometry
 if not obstacleParams or os.clock()-(obstacleParamsAt or 0)>0.5 then
  obstacleParams=U.groundParams()
  obstacleParams.RespectCanCollide=true
  obstacleParamsAt=os.clock()
 end
 -- Use the chassis height rather than the Bradley asset's high origin.
 local chassisHeight=st.IsBradley and (1.5-geo.GroundOffset) or .2
 local centre=st.Pos+Vector3.yAxis*chassisHeight
 local hit=workspace:Blockcast(CFrame.lookAlong(centre,heading),
  Vector3.new(geo.Width*0.85,1.3,geo.Length*0.85),nextPos-st.Pos,obstacleParams)
 if hit then return hit.Instance end
 if st.IsBradley then return sandbagAt(st,nextPos,heading) end
end
local ForestNavigation=require(ServerScriptService.WarServer.TankForestNavigation)
local function sidesBlocked(st)
	local geo = st.Geometry
 local heading=U.dirOf(st.Yaw)
 local right=Vector3.new(math.cos(st.Yaw),0,-math.sin(st.Yaw))
 local function blocked(sign)
  local p=st.Pos+right*(geo.Width*.5*sign)
  if vehicleAt(st,p) or obstacleAt(st,p,heading) then return true end
  for _,tree in ipairs(game:GetService("CollectionService"):GetTagged("TankReactiveTree")) do
   if tree:IsDescendantOf(workspace) and not tree:GetAttribute("TreeFallen") then
    local trunk=tree:FindFirstChild("TankTrunk1",true)
    if trunk then
     local d=trunk.WorldPosition-p
     local radius=trunk:GetAttribute("TreeCollisionRadius") or 1
     local x=math.max(math.abs(d:Dot(right))-geo.Width*.5,0)
     local z=math.max(math.abs(d:Dot(heading))-geo.Length*.5,0)
     if x*x+z*z<radius*radius then return true end
    end
   end
  end
  return false
 end
 return blocked(-1) and blocked(1)
end

local function detour(st,recovery)
	local geo = st.Geometry
 if not st.Path or st.PlanningRoute then return end
 local resume=table.clone(st.DetourResumePath or st.Path)
 while #resume>1 and (Vector3.new(resume[1].X,0,resume[1].Z)-Vector3.new(st.Pos.X,0,st.Pos.Z)).Magnitude<1 do table.remove(resume,1) end
 local goal=resume[1]
 if not goal then return end
 st.DetourResumePath=table.clone(resume)
 st.PlanVersion=(st.PlanVersion or 0)+1
 local version=st.PlanVersion
 st.PlanningRoute=true
 st.V=0
 st.Model:SetAttribute("RecoveryState","Planning")
 local start=st.Pos
 local startYaw=st.Yaw
 local vehicles={}
 for model,other in pairs(tanks) do if model~=st.Model and model.Parent then table.insert(vehicles,other.Pos) end end
 task.spawn(function()
  local ok,path,reason=pcall(ForestNavigation.plan,start,goal,geo.Width,geo.Length,vehicles,startYaw)
  if st.PlanVersion~=version or not st.Model.Parent then return end
  st.PlanningRoute=false
  if not ok or not path then
   -- Keep the original destination and back out farther if no rolling turn fits.
   st.ReverseEscapeAttempts=(st.ReverseEscapeAttempts or 0)+1
   if not recovery.RearBlocked and st.ReverseEscapeAttempts<=6 then
    st.Path=table.clone(resume) st.ForestArcs=nil st.ForestAvoidMode=true
    st.Recovery={Start=st.Pos,Started=os.clock(),Heading=U.dirOf(st.Yaw),Obstacle=recovery.Obstacle,
     Avoid=true,EscapeSign=-1,InitialYaw=st.Yaw,EscapeYaw=recovery.EscapeYaw or st.CommandStartYaw or st.Yaw}
    st.Model:SetAttribute("RecoveryState","Reversing")
    return
   end
   st.Path=nil
   st.V=0
   st.Model:SetAttribute("RecoveryState","Blocked")
   message(st.Owner,"No clear route through these trees. Choose a wider opening.")
   if not ok then warn("[TankForestNavigation]",path) end
   return
  end
  st.ReverseEscapeAttempts=0
  st.ForestArcs=path
  st.ForestAvoidMode=true
  st.Path=table.clone(resume)
  st.DetourWaypointCount=1
  st.RouteReverse=nil
  st.Model:SetAttribute("RecoveryState","ForestDetour")
 end)
end
local function recover(st, obstacle, isTree, travelSign)
 if st.LastObstacle==obstacle then st.RecoveryAttempts=(st.RecoveryAttempts or 0)+1
 else
  st.LastObstacle=obstacle
  st.RecoveryAttempts=1
  -- Roll once per encountered obstacle, not again on every contact/frame.
  st.TreeRetryMode=isTree and math.random(1,3) or nil
  -- 1: one impact then detour; 2: two impacts then detour; 3: keep retrying until fallen.
  st.TreeRetryLimit=st.TreeRetryMode and (st.TreeRetryMode==3 and math.huge or st.TreeRetryMode) or nil
  st.Model:SetAttribute("TreeRetryMode",st.TreeRetryMode)
  st.Model:SetAttribute("TreeRetryLimit",st.TreeRetryMode and (st.TreeRetryMode==3 and -1 or st.TreeRetryMode) or nil)
 end
 if isTree then
  st.TreeChoices=st.TreeChoices or {}
  local choice=st.TreeChoices[obstacle]
  if not choice then
   choice={Mode=st.TreeRetryMode,Attempts=0}
   st.TreeChoices[obstacle]=choice
  end
  choice.Attempts+=1
  st.TreeRetryMode=choice.Mode
  st.TreeRetryLimit=choice.Mode==3 and math.huge or choice.Mode
  st.RecoveryAttempts=choice.Attempts
  st.Model:SetAttribute("TreeRetryMode",choice.Mode)
 end
 st.RecoveryTotal=(st.RecoveryTotal or 0)+1
 if st.RecoveryAttempts>6 or st.RecoveryTotal>12 then
  st.V=0; st.Path=nil; st.Recovery=nil
  st.Model:SetAttribute("RecoveryState","Blocked")
  message(st.Owner,"Tank cannot find a clear route; choose a new destination")
  return
 end
 st.Recovery={Start=st.Pos,Started=os.clock(),Heading=U.dirOf(st.Yaw),Obstacle=obstacle,
  Avoid=st.RecoveryAttempts >= (isTree and (st.TreeRetryLimit or 1) or 2),
  EscapeSign=-(travelSign or 1), InitialYaw=st.Yaw,
  EscapeYaw=sidesBlocked(st) and (st.CommandStartYaw or st.Yaw) or st.Yaw}
 st.V=0
 if st.ForestAvoidMode then st.Recovery.Avoid=true end
 st.Model:SetAttribute("RecoveryState","Reversing")
end

local function stepTank(st, dt)
	local C = st.Cfg or C -- T-72: own speeds (T72Config.tankConfig), everything else = WarConfig.Tank
	local geo = st.Geometry
	local turnRate = math.rad(C.MaxTurnSpeed)
	local vBefore = st.V
	if st.OverheatUntil and os.clock() >= st.OverheatUntil then
		clearOverheat(st) -- cooled down even if not firing
	end
	local braking = false

 local initialYaw = st.Yaw
 st.CollisionStartYaw=initialYaw
 local initialPos = st.Pos
 if st.Path and st.Path[1] and not st.Recovery and not st.PlanningRoute and not st.ForestArcs and not st.Model:GetAttribute("Unloading") then
  local wp=st.Path[1] local d=Vector3.new(wp.X-st.Pos.X,0,wp.Z-st.Pos.Z).Magnitude
  if not st.ProgressWaypoint or (st.ProgressWaypoint-wp).Magnitude>.45 then
   st.ProgressWaypoint=wp st.ProgressBest=d st.ProgressAt=os.clock()
  elseif d<(st.ProgressBest or math.huge)-.45 then
   st.ProgressBest=d st.ProgressAt=os.clock()
  elseif os.clock()-(st.ProgressAt or os.clock())>3.5 then
   st.ProgressAt=os.clock() st.NavStallAttempts=(st.NavStallAttempts or 0)+1
   if st.NavStallAttempts<=6 then detour(st,{Obstacle=st.LastObstacle,Avoid=true,EscapeYaw=st.CommandStartYaw or st.Yaw})
   else st.Path=nil st.V=0 st.Model:SetAttribute("RecoveryState","Blocked") end
  end
 end

 -- Every heading change is a rolling arc; there is no stationary pivot or redirect pause.
 st.Phase = "drive"
 st.TurningInPlace = false
 if st.PendingPath then
  st.Path, st.OnRoad = st.PendingPath, st.PendingOnRoad
  st.PendingPath = nil
 end
 if not st.Model:GetAttribute("Unloading") then
  st.Model:SetAttribute("DisembarkStopped",false)
  if st.UnloadResumePath then st.Path=st.UnloadResumePath st.OnRoad=st.UnloadResumeOnRoad st.UnloadResumePath=nil end
 end
 local motionSign=1
 local activeArc
 if st.Model:GetAttribute("Unloading") and not st.Model:GetAttribute("ParkingForUnload") then
  -- Brake with the existing deceleration and suspension, preserving the current gear.
  motionSign=st.Recovery and (st.Recovery.EscapeSign or -1) or st.DriveSign or 1
  st.V=math.max(0,st.V-C.BrakeDecel*dt)
  braking=vBefore>.01
  if st.V<.01 then st.V=0 end
  st.Model:SetAttribute("DisembarkStopped",st.V==0)
 elseif st.PlanningRoute then
  st.Model:SetAttribute("DisembarkStopped",false)
  st.V=0
 elseif st.Recovery then
  local recovery=st.Recovery
  local backed=(st.Pos-recovery.Start).Magnitude
  if backed>=8 or os.clock()-recovery.Started>3.5 then
   st.Recovery=nil
   st.V=0
   if recovery.Avoid then detour(st,recovery)
   else st.Model:SetAttribute("RecoveryState","Retry") end
  else
   motionSign=recovery.EscapeSign or -1
   st.V=math.min(4,st.V+C.Accel*dt)
   -- Recover the corridor heading while rolling backwards rather than backing diagonally into its walls.
   local desiredYaw=backed<C.CollisionStep and st.Yaw or recovery.EscapeYaw or st.Yaw
   local error=U.wrapAngle(desiredYaw-st.Yaw)
   local rate=math.rad(C.RollingTurnSpeed)*math.clamp(st.V/.5,0,1)
   st.Yaw=U.wrapAngle(st.Yaw+math.clamp(error,-rate*dt,rate*dt))

  end
 elseif st.ForestArcs and #st.ForestArcs>0 then
  activeArc=st.ForestArcs[1]
  activeArc.Remaining=activeArc.Remaining or activeArc.Length
  motionSign=activeArc.Gear
  st.DriveSign=motionSign
  local stopDistance=activeArc.Remaining
  for n=2,#st.ForestArcs do
   if st.ForestArcs[n].Gear~=motionSign then break end
   stopDistance+=st.ForestArcs[n].Length
  end
  local targetSpeed=math.min(motionSign<0 and 3.5 or 7, math.sqrt(2*C.BrakeDecel*math.max(stopDistance,0.02)))
  if st.V<targetSpeed then st.V=math.min(targetSpeed,st.V+C.Accel*dt)
  else st.V=math.max(targetSpeed,st.V-C.BrakeDecel*dt) end
  st.Model:SetAttribute("ForestGear",motionSign)
 elseif st.Path and #st.Path > 0 then
  local wp = st.Path[1]
  local delta = Vector3.new(wp.X-st.Pos.X,0,wp.Z-st.Pos.Z)
  local dist = delta.Magnitude
  local arrivalRadius=(st.DetourWaypointCount and #st.Path>1) and 1.4 or 0.45
  if dist <= arrivalRadius then
   table.remove(st.Path,1)
   st.RouteReverse=nil
   if st.DetourWaypointCount then
    st.DetourWaypointCount-=1
    if st.DetourWaypointCount<=0 then
     st.DetourWaypointCount=nil
     st.DetourResumePath=nil
     st.Model:SetAttribute("RecoveryState",nil)
    end
   end
   if #st.Path == 0 then
    st.Path=nil; st.V=0
    if st.Model:GetAttribute("ParkingForUnload") then st.Model:SetAttribute("ParkingForUnload",false) end
    st.RecoveryAttempts=0; st.LastObstacle=nil
    st.Model:SetAttribute("RecoveryState",nil)
   end
  else
   local err = headingErr(st,wp)
   -- A nearby waypoint behind the hull is a reversing correction, not a full driving circle.
   if st.RouteReverse==nil or (not st.RouteReverse and dist<14 and math.abs(err)>math.rad(105)) then
    st.RouteReverse=dist<=18 and math.abs(err)>math.rad(105)
   end
   local desiredSign=st.RouteReverse and -1 or 1
   st.DriveSign=st.DriveSign or 1
   local changingDirection=desiredSign~=st.DriveSign and st.V>0.1
   if not changingDirection then st.DriveSign=desiredSign end
   motionSign=st.DriveSign
   if motionSign<0 then err=U.wrapAngle(err+math.pi) end
   local angle = math.abs(err)
   local boxed=motionSign>0 and angle>math.rad(8) and sidesBlocked(st)
   local rate = math.rad(C.RollingTurnSpeed)
   local remaining = dist
   for n=1,#st.Path-1 do
    remaining += (Vector3.new(st.Path[n+1].X,0,st.Path[n+1].Z)-Vector3.new(st.Path[n].X,0,st.Path[n].Z)).Magnitude
   end
   local desired = math.min(C.MaxSpeed,math.sqrt(2*C.Accel*math.max(remaining-0.15,0)))
   desired *= math.clamp(1-angle/math.pi,0.25,1)
   if motionSign<0 then desired=math.min(desired,5.5) end
   if changingDirection or boxed then desired=0 end
   if angle > math.rad(8) then
    local fitRadius=dist/(2*math.max(math.sin(math.min(angle,math.pi/2)),0.1))
    desired=math.min(desired,math.max(0.12,fitRadius*rate*0.9))
   end
   if st.V < desired then st.V=math.min(desired,st.V+C.Accel*dt)
   else st.V=math.max(desired,st.V-C.BrakeDecel*dt) end
   -- Steering is tied to forward speed, including a U-turn toward a rear destination.
   local steerRate=rate*math.clamp(angle/math.rad(15),0.2,1)*math.clamp(st.V/0.5,0,1)
   if not changingDirection and not boxed then st.Yaw=U.wrapAngle(st.Yaw+math.clamp(err,-steerRate*dt,steerRate*dt)) end
   if boxed and st.V<=.1 then
    recover(st,nil,false,1)
    if st.Recovery then st.Recovery.Avoid=true st.Recovery.EscapeYaw=st.Yaw end
   end
  end
 else
  st.V=math.max(0,st.V-C.Accel*dt)
 end

	-- translate with swept tree collision (sub-steps <= CollisionStep)
	local heading = U.dirOf(st.Yaw)
	local distance = st.V * dt
 if activeArc then distance=math.min(distance,activeArc.Remaining) end
	if distance > 0 then
		local steps = math.max(1, math.ceil(distance / C.CollisionStep))
		local stepLen = distance / steps
		for _ = 1, steps do
			local previousYaw=st.Yaw
   local arcDelta=activeArc and activeArc.Curve*stepLen*motionSign or 0
   local stepHeading=U.dirOf(st.Yaw+arcDelta/2)
   local nextYaw=U.wrapAngle(st.Yaw+arcDelta)
   local nextPos = st.Pos + stepHeading * (stepLen * motionSign)
   if st.IsBradley and not st.Dodge and not Bradley.canAdvance(st,nextPos) then
    Bradley.stopDriving(st)
    st.BradleyMoveAt=0
    st.V=0
    break
   end
   heading=U.dirOf(nextYaw)
   st.Yaw=nextYaw
			local treeBlocked,treeObstacle=Trees.check(st.Model,nextPos,heading,geo.Width,geo.Length,motionSign>0)
   local vehicleObstacle=vehicleAt(st,nextPos)
   local solidObstacle=vehicleObstacle or obstacleAt(st,nextPos,heading)
   if solidObstacle and not vehicleObstacle and Trees.impactPole(solidObstacle,stepHeading*motionSign) then
    solidObstacle=obstacleAt(st,nextPos,heading)
   end
   if treeBlocked or solidObstacle then
    st.Yaw=previousYaw
    st.ForestArcs=nil
    st.V=0
    if st.Recovery then
     local recovery=st.Recovery
     st.Recovery=nil
     recovery.Avoid=true
     recovery.RearBlocked=motionSign<0
     detour(st,recovery)
    else
     recover(st,treeObstacle or solidObstacle,treeBlocked,motionSign)
    end
    break
   end
			st.Pos = nextPos
   if activeArc then activeArc.Remaining=math.max(0,activeArc.Remaining-stepLen) end
		end
		local gy = groundAt(st.Pos)
		gy = TrenchSupport.height(st.Pos,st.Yaw,geo,groundParams(),gy)
		st.Pos = Vector3.new(st.Pos.X, gy + geo.GroundOffset, st.Pos.Z)
	end

	if activeArc and st.ForestArcs and activeArc.Remaining<0.001 then
  table.remove(st.ForestArcs,1)
  local nextArc=st.ForestArcs[1]
  if not nextArc or nextArc.Gear~=activeArc.Gear then st.V=0 end
  if not nextArc then st.ForestArcs=nil; st.Model:SetAttribute("ForestGear",nil) end
 end
 if (st.Pos-initialPos).Magnitude < 1e-6 then st.Yaw=initialYaw end

	-- suspension pitch (visual only): nose up when accelerating, down when braking
	local accel = (st.V - vBefore) / math.max(dt, 1e-3)
	local target = 0
	if braking then
		target = -C.PitchBrake
	elseif accel > 0.5 then
		target = C.PitchNormal
	elseif accel < -0.5 then
		target = -C.PitchNormal
	end
	local k, c = 45, 7
	st.PitchVel += ((target - st.Pitch) * k - st.PitchVel * c) * dt
	st.Pitch += st.PitchVel * dt

	-- F-Kill keeps the weapon mount at its current angle.
	if st.Model:GetAttribute("FirepowerDisabled") then
		render(st)
		return
	end
	-- turret
	local turretTarget = (st.Firing and st.FireTarget) or st.CounterAim
	if turretTarget then
		local axisWorld = (CFrame.new(st.Pos) * CFrame.Angles(0, st.Yaw, 0)) * geo.Axis
		local d = U.flat(turretTarget - axisWorld)
		if d then
			local desiredRel = U.wrapAngle(U.yawOf(d) - st.Yaw)
			local e = U.wrapAngle(desiredRel - st.TurretYaw)
			local rate = math.rad(C.TurretSpeed) * math.clamp(math.abs(e) / math.rad(10), 0.2, 1)
			st.TurretYaw = U.wrapAngle(st.TurretYaw + math.clamp(e, -rate * dt, rate * dt))
			st.Aligned = math.abs(U.wrapAngle(desiredRel - st.TurretYaw)) <= math.rad(C.TurretTolerance)
		end
	elseif st.HoldMode == "World" then
		st.TurretYaw = U.wrapAngle(st.HoldWorldYaw - st.Yaw)
	end
 -- Aim elevation in the turret's local mounting frame, compensating hull pitch.
 if st.Firing and st.FireTarget and st.TurretCF then
  local mount = st.TurretCF * geo.GunMountRel
  local target = mount:PointToObjectSpace(st.FireTarget)
  local elevation = math.atan2(target.Y, math.sqrt(target.X*target.X+target.Z*target.Z))
  local desired = math.clamp(elevation, math.rad(C.GunMinElevation), math.rad(C.GunMaxElevation))
  local pitch = st.GunPitch or 0
  local step = math.rad(C.GunElevationSpeed)*dt
  st.GunPitch = pitch + math.clamp(desired-pitch,-step,step)
  st.Aligned = st.Aligned and math.abs(elevation-st.GunPitch)<=math.rad(C.GunElevationTolerance)
 end
 if st.MovementOnly then
  local desired = (st.BM21AimYaw and U.wrapAngle(st.BM21AimYaw - st.Yaw)) or (st.WatchYaw and U.wrapAngle(st.WatchYaw - st.Yaw)) or st.TurretYaw -- rocket target first
  local step = math.rad(BM21Vision.Launcher.TurnSpeed) * dt
  local delta = U.wrapAngle(desired - st.TurretYaw)
  st.TurretYaw = U.wrapAngle(st.TurretYaw + math.clamp(delta, -step, step))
  local elevation = 0
  if st.BM21AimYaw and st.BM21Aim then
   elevation = BM21Rockets.elevation(st, hullCentre(st), st.BM21Aim)
  end
  local elevationStep = math.rad(40) * dt
  st.GunPitch += math.clamp(elevation - st.GunPitch, -elevationStep, elevationStep)
 end
 render(st)
end

RunService.Heartbeat:Connect(function(dt)
	for model, st in pairs(tanks) do
		if model.Parent then
			if model:GetAttribute("Wrecked") then
				if not st.Wrecked then
					st.Wrecked = true
					if st.Dodge then finishHitDodge(st, false) end
					stopFire(st)
					Bradley.stopDriving(st)
					st.V = 0
					Vision.unregister(model)
				end
				continue
			end
			if model:GetAttribute("MobilityDisabled") and not st.MobilityDisabled then
				st.MobilityDisabled = true
				if st.Dodge then finishHitDodge(st, false) end
				Bradley.stopDriving(st)
				st.UnloadResumePath = nil
				st.V = 0
				model:SetAttribute("AutoMove", false)
				model:SetAttribute("ParkingForUnload", false)
			end
			local now = os.clock()
			local dodge = st.Dodge
			if dodge and (now >= dodge.EndsAt or model:GetAttribute("Unloading")
				or not (st.Path or st.Recovery or st.PendingPath or st.PlanningRoute or st.ForestArcs)) then
				finishHitDodge(st, not model:GetAttribute("Unloading"))
			end
			if st.HitDodgePending then
				local origin = st.HitDodgeOrigin
				st.HitDodgePending, st.HitDodgeOrigin = nil, nil
				beginHitDodge(st, origin, now)
			end
			local fireDisabled = model:GetAttribute("FirepowerDisabled")
			if fireDisabled and not st.FirepowerDisabled then
				st.FirepowerDisabled = true
				stopFire(st)
				st.AutoTarget = nil
				model:SetAttribute("AutoTarget", nil)
			end
			if st.IsBradley then
				Bradley.update(st, hullCentre(st), os.clock(), moveTank)
			elseif not fireDisabled and not st.IsT72 and not st.MovementOnly then
				BMPVision.update(st, fireSequence, stopFire, hullCentre)
			end
			stepTank(st, math.min(dt, 0.1))
			if st.IsBradley and not fireDisabled and st.Firing and st.Aligned and not st.OverheatUntil then
				local idle = os.clock() - (st.LastShot or -math.huge)
				if idle >= C.FireInterval and Bradley.fire(st, hullCentre(st)) then
					if idle >= C.OverheatTime then st.Heat = 0 end
					recordShot(st)
				end
			end
			if not fireDisabled then
				if st.IsT72 then T72.update(st, hullCentre(st), os.clock()) end
				if st.MovementOnly then BM21Rockets.update(st, hullCentre(st), os.clock()) end
			end
		else
			tanks[model] = nil
			Trees.forget(model)
		end
	end
end)

---------------------------------------------------------------- commands
-- [SHARED:Economy] BEGIN  (owner's money system, see doc "To ChatGPT" rule 2.4; do not change or remove)
local Economy = require(game:GetService("ServerScriptService").WarServer.Economy)
-- [SHARED:Economy] END
local t72Geometry
do -- T-72 is a normal unit now (hotbar slot 3), not Studio-only
	local template = ServerStorage:FindFirstChild("CommandT72Template")
	if template then t72Geometry = prepareTemplate(template, "T72PlacementVisual") end
end
local bm21Geometry
do
    local template = ServerStorage:FindFirstChild("CommandBM21Template")
    if template then
        local hull = template.Hull
        local box, size = hull:GetBoundingBox()
        local pivot = template:GetPivot()
        bm21Geometry = {
            Template = template,
            HullRel = pivot:ToObjectSpace(hull:GetPivot()),
            HullCenterRel = pivot:PointToObjectSpace(box.Position),
            GroundOffset = pivot.Position.Y - (box.Position.Y - size.Y / 2),
            Width = size.X,
            Length = size.Z,
        }
        local visual = U.makeVisual(template:Clone())
        visual.Name = "BM21PlacementVisual"
        visual:SetAttribute("Width", size.X)
        visual:SetAttribute("Length", size.Z)
        visual.Parent = ReplicatedStorage
    end
end
local bradleyGeometry
local function spawnTank(player, point, yaw, isT72, movementOnly, isBradley)
    if movementOnly and not bm21Geometry then return end
    local geometry = movementOnly and bm21Geometry or geo
	if isT72 then
		local template = ServerStorage:FindFirstChild("CommandT72Template")
		if template and (not t72Geometry or t72Geometry.Template ~= template) then
			t72Geometry = prepareTemplate(template, "T72PlacementVisual")
		end
		geometry = template and t72Geometry or nil
	end
	if isBradley then
		local template = ServerStorage:FindFirstChild("EnemyBradleyTemplate")
		if template and (not bradleyGeometry or bradleyGeometry.Template ~= template) then
			bradleyGeometry = prepareTemplate(template)
		end
		geometry = template and bradleyGeometry
	end
	local geo = geometry
	if not geo then
		message(player, "Tank model is missing")
		return
	end
	local slot
	if not isBradley then
		-- [SHARED:Economy] BEGIN  (owner's money system, see doc "To ChatGPT" rule 2.4; do not change or remove)
		if not Economy.canSummon(player, movementOnly and "BM21" or isT72 and "MBT" or "BMP") then
			return
		end
		-- [SHARED:Economy] END
		local owned = ownedTanks(player)
		-- each vehicle type has its own limit (BMP / T-72 / BM-21: C.MaxPerPlayer each); TankSlot stays unique per player
		local kind = movementOnly and "BM21" or isT72 and "T72" or "BMP"
		local sameKind = 0
		for _, m in pairs(owned) do
			if (m:GetAttribute("VehicleType") or "BMP") == kind then sameKind += 1 end
		end
		if sameKind < C.MaxPerPlayer then
			for i = 1, C.MaxPerPlayer * 3 do
				if not owned[i] then
					slot = i
					break
				end
			end
		end
		if not slot then
			local label = kind == "T72" and "T-72" or kind == "BM21" and "BM-21" or "BMP"
			message(player, string.format("%s limit reached (%d/%d)", label, C.MaxPerPlayer, C.MaxPerPlayer))
			return
		end
	end
	local model = geo.Template:Clone()
	model.Name = isBradley and "EnemyBradley" or string.format("CommandTank_%d_%d", player.UserId, slot)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	if isBradley then
		model:SetAttribute("VehicleType", "Bradley")
		model:SetAttribute("UnitType", "Tank")
		model:SetAttribute("TestBot", "Bradley")
		CollectionService:AddTag(model, "Enemy")
	else
		model:SetAttribute("OwnerUserId", player.UserId)
		model:SetAttribute("CommandTank", true)
		model:SetAttribute("TankSlot", slot)
		if movementOnly then model:SetAttribute("VehicleType", "BM21")
		elseif isT72 then model:SetAttribute("VehicleType", "T72") end
	end
	model:SetAttribute("GroundOffset", geo.GroundOffset)
	model:SetAttribute("TreeCollisionWidth", geo.Width)
	model:SetAttribute("TreeCollisionLength", geo.Length)
	model:SetAttribute("TurretHoldMode", "Hull")
	model:SetAttribute("AutoMove", false)
	-- geometry the clients need to render the tank locally
	model:SetAttribute("HullRel", geo.HullRel)
	model:SetAttribute("TurretRel", geo.TurretRel)
	model:SetAttribute("TurretAxis", geo.Axis)
	model:SetAttribute("HullCenterRel", geo.HullCenterRel)
	model:SetAttribute("GunMountRel", geo.GunMountRel)
	model:SetAttribute("GunPivotRel", geo.GunPivotRel)
	local gy = groundAt(Vector3.new(point.X, point.Y + 5, point.Z))
 gy = TrenchSupport.height(Vector3.new(point.X,gy+geo.GroundOffset,point.Z),yaw,geo,groundParams(),gy)
	local st = {
		Model = model,
		Geometry = geo,
		IsT72 = isT72,
		Cfg = isT72 and T72Config.tankConfig(C) or nil,
		MovementOnly = movementOnly,
		BM21RestElevation = movementOnly and model.Hull.Launcher:GetAttribute("RestElevation") or 0,
		IsBradley = isBradley == true,
		Owner = not isBradley and player or nil,
		Slot = slot,
		Hull = model.Hull,
		Turret = model:FindFirstChild("Turret"),
		Muzzle = findPart(model, "CommandMuzzle"),
		Pos = Vector3.new(point.X, gy + geo.GroundOffset, point.Z),
		Yaw = U.wrapAngle(yaw),
		V = 0,
		Phase = "drive",
		Pitch = 0,
		PitchVel = 0,
		TurretYaw = 0,
		GunPitch = 0,
		HoldMode = "Hull",
		HoldWorldYaw = 0,
		FireSeq = 0,
		Firing = false,
		Aligned = false,
	}
	-- Reject overlapping placement on the server before reserving a slot or exposing the model.
	if vehicleAt(st, st.Pos) or (isBradley and sandbagAt(st, st.Pos, U.dirOf(st.Yaw))) then
		model:Destroy()
		message(player, "Cannot place the vehicle on an obstacle. Choose a clear position.")
		return
	end
	if isBradley then
		local _, hullSize = st.Hull:GetBoundingBox()
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Size = hullSize
		root.Anchored, root.CanCollide, root.CanTouch = true, false, false
		root.Transparency = 1
		root.Parent = model
		st.BradleyRoot = root
		st.BradleyHome = st.Pos
		local humanoid = Instance.new("Humanoid")
		humanoid.RequiresNeck = false
		humanoid.BreakJointsOnDeath = false
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.MaxHealth = Bradley.Health
		humanoid.Health = Bradley.Health
		humanoid.Parent = model
		humanoid.Died:Once(function()
			VehicleCondition.wreck(model)
		end)
	end
	tanks[model] = st
	render(st, true)
	model.Parent = tanksFolder
	if isBradley then return model end
	if movementOnly then
		Vision.register(model, {
			Team = "Player",
			Profile = "BM21",
			OnAttacked = function(from, attacker) CounterFire.report(st, from, attacker) end,
			GetYaw = function() return st.Yaw end,
			GetCones = function()
				local launcher = BM21Vision.Launcher
				return {{Yaw = st.Yaw + st.TurretYaw, Range = launcher.VisionRange, Angle = launcher.VisionAngle}}
			end,
			GetEye = function() return hullCentre(st) + Vector3.new(0, BM21Vision.EyeHeight, 0) end,
		})
		BM21Rockets.register(st)
	elseif isT72 then
		T72.register(st, hullCentre)
	else
		BMPVision.register(st, hullCentre)
	end
	TankCommand:FireClient(player, "Spawned", model, slot)
	-- [SHARED:Economy] BEGIN  (owner's money system, see doc "To ChatGPT" rule 2.4; do not change or remove)
	Economy.chargeSummon(player, movementOnly and "BM21" or isT72 and "MBT" or "BMP")
	-- [SHARED:Economy] END
end

local spawnBradley = Instance.new("BindableFunction")
spawnBradley.Name = "SpawnEnemyBradley"
spawnBradley.OnInvoke = function(player, point, yaw)
	return spawnTank(player, point, yaw, false, false, true)
end
spawnBradley.Parent = ServerScriptService.WarServer

moveTank = function(player, st, point, direct)
	if st.Model:GetAttribute("MobilityDisabled") then return end
 st.CommandStartYaw=st.Yaw
 st.NavStallAttempts=0 st.ProgressWaypoint=nil
	local route
	if not direct then route = Roads.route(st.Pos, point) end
	local path, onRoad
	if route == false then
		message(player, "Road is not connected to that point")
		return
	elseif route then
		path, onRoad = route, true
	else
		path, onRoad = { point }, false
	end
	st.Path, st.OnRoad = path, onRoad
	st.Recovery=nil
	st.PlanVersion=(st.PlanVersion or 0)+1
	st.PlanningRoute=false
	st.ForestArcs=nil
	st.ForestAvoidMode=false
	st.TreeChoices={}
	st.RecoveryTotal=0
 st.ReverseEscapeAttempts=0
	st.RouteReverse=nil
	st.DriveSign=1
	st.DetourResumePath=nil
	st.DetourWaypointCount=nil
	st.DetourObstacle=nil
	st.DetourSide=nil
	st.RecoveryAttempts=0
	st.LastObstacle=nil
	st.Model:SetAttribute("RecoveryState", nil)
	st.Phase = "drive"
	st.PendingPath = nil
	st.TurningInPlace = false
 local backwards=U.flat(point-st.Pos)
 if backwards and math.abs(U.wrapAngle(U.yawOf(backwards)-st.Yaw))>math.rad(105) and sidesBlocked(st) then
  st.RouteReverse=true
 end

end

local dodgeCooldown, dodgeTimeout = 5.5, 4.5

beginHitDodge = function(st, origin, now)
	local model = st.Model
	if st.Dodge or now < (st.NextHitDodge or 0) or model:GetAttribute("MobilityDisabled")
		or model:GetAttribute("Wrecked") or model:GetAttribute("Unloading") then return end
	st.NextHitDodge = now + dodgeCooldown

	local forward = U.dirOf(st.Yaw)
	local right = Vector3.new(math.cos(st.Yaw), 0, -math.sin(st.Yaw))
	local away = typeof(origin) == "Vector3" and U.flat(st.Pos - origin)
	local side = if away and math.abs(right:Dot(away)) > 0.15 then (right:Dot(away) >= 0 and 1 or -1) else -(st.LastDodgeSide or -1)
	local gear = if away and forward:Dot(away) < -0.2 then -1 else 1
	local ground = groundParams()
	local best
	for _, offset in {
		forward * (gear * 11) + right * (side * 7),
		forward * (gear * 11) - right * (side * 7),
		forward * gear * 9,
		-forward * gear * 9,
	} do
		local nextPos = st.Pos + offset
		local floor = workspace:Raycast(nextPos + Vector3.yAxis * 6, -Vector3.yAxis * 14, ground)
		local heading = U.flat(offset)
		if floor and floor.Normal.Y >= 0.62
			and math.abs(floor.Position.Y - (st.Pos.Y - st.Geometry.GroundOffset)) <= 1.8
			and not vehicleAt(st, nextPos) and not obstacleAt(st, nextPos, forward)
			and not sandbagAt(st, nextPos, heading) then
			best = floor.Position
			break
		end
	end
	if not best then return end

	local oldPath = st.DetourResumePath or st.PendingPath or st.Path
	local resume = st.Owner and oldPath and oldPath[#oldPath]
	st.Dodge = {EndsAt = now + dodgeTimeout, Resume = resume}
	st.LastDodgeSide = side
	moveTank(nil, st, best, true)
	if forward:Dot(best - st.Pos) < 0 then st.RouteReverse = true end
	model:SetAttribute("Dodging", true)
end

finishHitDodge = function(st, resume)
	local dodge = st.Dodge
	st.Dodge = nil
	st.Model:SetAttribute("Dodging", nil)
	Bradley.stopDriving(st)
	if resume and dodge.Resume and not st.Model:GetAttribute("MobilityDisabled") then
		moveTank(st.Owner, st, dodge.Resume)
	end
end

VehicleCondition.Hit:Connect(function(model, origin)
	local st = tanks[model]
	if st and not st.Dodge then
		st.HitDodgePending = true
		st.HitDodgeOrigin = origin
	end
end)

local parkingEvent=ServerScriptService.WarServer:FindFirstChild("BMPParkingRequest") or Instance.new("BindableEvent")
parkingEvent.Name="BMPParkingRequest" parkingEvent.Parent=ServerScriptService.WarServer
parkingEvent.Event:Connect(function(player,model,point)
 local st=tanks[model]
 if not st or st.Owner~=player or not U.isFiniteVector(point) or (point-st.Pos).Magnitude>C.MaxSpeed*3 then
  if model and model.Parent then model:SetAttribute("ParkingForUnload",false) end return
 end
 local resume=st.Path and table.clone(st.Path) local road=st.OnRoad
 moveTank(player,st,point) st.UnloadResumePath=resume st.UnloadResumeOnRoad=road
end)
local function fireTank(st, point)
	local geo = st.Geometry

	-- same clamp as the client preview: white circle centre stays in [MinRange+r, Length-r]
	local r = C.TargetCircleDiameter / 2
	local centre = (CFrame.new(st.Pos) * CFrame.Angles(0, st.Yaw, 0)) * geo.HullCenterRel
	local d = Vector3.new(point.X - centre.X, 0, point.Z - centre.Z)
	local dist = d.Magnitude
	if dist < 1e-3 then
		return
	end
	local clamped = math.clamp(dist, C.MinRange + r, C.AimRectLength - r)
	local p = centre + d / dist * clamped
	local gy = groundAt(Vector3.new(p.X, point.Y + 5, p.Z))
	task.spawn(fireSequence, st, Vector3.new(p.X, gy, p.Z))
end

-- [SHARED:Hunt] BEGIN (owner 2026-12-02): HUNT mode (WarServer.HuntService) drives BMP / T-72 through moveTank
require(ServerScriptService.WarServer.HuntService).bindVehicles(
	function() return tanks end,
	function(st, point) if not st.Dodge then moveTank(st.Owner, st, point) end end,
	function(st) if st.Dodge then return end st.Path = nil; st.PendingPath = nil; st.Recovery = nil; st.PlanVersion = (st.PlanVersion or 0) + 1 end)
-- [SHARED:Hunt] END
TankCommand.OnServerEvent:Connect(function(player, action, point, yaw, tank)
	if not U.isFiniteVector(point) then
		return
	end
	if action == "SpawnBM21" then
		if U.isFiniteNumber(yaw) then spawnTank(player, point, yaw, false, true) end
		return
	end
	if action == "SpawnT72" then
		if U.isFiniteNumber(yaw) then spawnTank(player, point, yaw, true) end
		return
	end
	if action == "Spawn" then
		if U.isFiniteNumber(yaw) then
			spawnTank(player, point, yaw)
		end
		return
	end
	local st = typeof(tank) == "Instance" and tanks[tank]
	if not st or st.Owner ~= player or tank:GetAttribute("Wrecked") then
		return -- ownership enforced on the server
	end
	if action == "Move" and tank:GetAttribute("MobilityDisabled") then
		message(player, "M-Kill: vehicle cannot move")
		return
	end
	if (action == "Fire" or action == "Watch") and tank:GetAttribute("FirepowerDisabled") then
		message(player, "F-Kill: weapons disabled")
		return
	end
	if (action == "Move" or action == "Stop") and st.Dodge then finishHitDodge(st, false) end
	if action == "Stop" then st.CounterUntil = nil end
	-- [SHARED:Hunt] owner 2026-12-02: any manual order ends HUNT mode for this vehicle
	st.Model:SetAttribute("Hunting", nil)
	if st.MovementOnly then
		if action == "Watch" then
			local direction = U.flat(point)
			if direction then
				st.WatchYaw = U.yawOf(direction)
				st.Model:SetAttribute("WatchYaw", st.WatchYaw)
			end
		elseif action == "CancelWatch" then
			st.WatchYaw = nil
			st.Model:SetAttribute("WatchYaw", nil)
		elseif action == "Move" then
			moveTank(player, st, point)
		end
		if action == "Stop" then st.Path = nil; st.PendingPath = nil; st.Recovery = nil; st.PlanVersion = (st.PlanVersion or 0) + 1 end
		return
	end
	if st.IsT72 and action == "Fire" then
		local centre = hullCentre(st)
		local delta = point - centre
		if Vector3.new(delta.X, 0, delta.Z).Magnitude <= T72Config.Cannon.Range then
			st.T72ManualTarget = point
			st.AutoEnabled = true
		end
		return
	elseif st.IsT72 and action == "Stop" then
		st.T72ManualTarget = nil
		st.AutoEnabled = false
		stopFire(st)
		return
	end
	if action == "Watch" then
		local d=U.flat(point)
		if not d then return end
		st.WatchYaw=U.yawOf(d)
		st.Model:SetAttribute("WatchYaw",st.WatchYaw)
		st.AutoEnabled=true
		if st.IsT72 then
			st.T72ManualTarget = nil
		elseif st.Firing and not st.AutoFiring then
			local Vision=require(ServerScriptService.WarServer.VisionService)
			local enemy=Vision.nearestVisible(st.FireTarget,10,"Player")
			stopFire(st)
			if enemy then st.AutoTarget=enemy end
		end
	elseif action=="CancelWatch" then
		st.WatchYaw=nil
		st.Model:SetAttribute("WatchYaw",nil)
		st.ScanLast=os.clock()
	elseif action == "Move" then
  st.UnloadResumePath=nil
		st.AutoEnabled = true
		moveTank(player, st, point)
	elseif action == "Fire" then
		if st.AutoFiring then stopFire(st) end
		st.AutoFiring = false
		st.AutoTarget = nil
		st.AutoEnabled = true
		fireTank(st, point)
	elseif action == "Stop" then
		st.AutoEnabled = true
		st.AutoFiring = false
		st.AutoTarget = nil
		stopFire(st)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	for model, st in pairs(tanks) do
		if st.Owner == player and not model:GetAttribute("Wrecked") then
			tanks[model] = nil
			Trees.forget(model)
			model:Destroy()
		end
	end
end)
