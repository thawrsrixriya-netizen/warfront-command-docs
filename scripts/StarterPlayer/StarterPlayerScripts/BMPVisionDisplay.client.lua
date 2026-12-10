local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local RS=game:GetService("ReplicatedStorage")
local Config=require(RS:WaitForChild("VisionConfig"))
local T72Config=require(RS:WaitForChild("T72Config"))
local PassengerVision=require(RS.WarShared.BMPPassengerVision)
local U=require(RS.WarShared.WarUtil)
local player=Players.LocalPlayer
local folder=Instance.new("Folder"); folder.Name="BMPVisionDisplay"; folder.Parent=U.folder("ClientFX")
local pool,used={},0
local D=Config.Display
local Behavior=require(RS.BMPBehaviorConfig)
local VisualState=require(RS.WarClient.TankVisualState)
local Projection=require(RS.WarClient.GroundLineProjection)
local params,paramsAt=nil,0
local function castGround(p)
 if not params or os.clock()-paramsAt>1 then params=U.groundParams(); paramsAt=os.clock() end
 local hit=workspace:Raycast(p+Vector3.new(0,15,0),Vector3.new(0,-70,0),params)
 return hit
end
local projection=Projection.new(castGround,.6) -- lines float 0.6 studs above the ground (owner 2026-12-03, was .22)
local function ground(p) return projection:Project(p) end
local function line(a,b,color)
 used+=1; local p=pool[used]
 if not p then p=Instance.new("Part"); p.Name="VisionLine"; p.Anchored=true; p.CanCollide=false; p.CanTouch=false; p.CanQuery=false; p.CastShadow=false; p.Material=Enum.Material.Neon; p.Parent=folder; pool[used]=p end
 local size=Vector3.new(Behavior.LineWidth,.025,math.max((b-a).Magnitude,.01))
 local cf=CFrame.lookAt((a+b)/2,b)
 if (p.Size-size).Magnitude>.0001 then p.Size=size end
 if p.CFrame~=cf then p.CFrame=cf end
 if p.Color~=Color3.new(1,1,1) then p.Color=Color3.new(1,1,1) end
 if p.Transparency~=.35 then p.Transparency=.35 end
end
-- [SHARED:DashedVision] BEGIN (owner: vision cones dashed, weapon ranges solid)
local Dash=require(RS.WarClient.DashPattern)
local function edge(a,b,color,dashed,phase)
 if not dashed then line(a,b,color) return 0 end
 return Dash.each(a,b,phase or 0,function(p,q) line(p,q,color) end)
end
local cmdShown={}
local function commanderYaw(m,dt)
 local goal=m:GetAttribute("CommanderYaw") or 0
 local v=cmdShown[m] or goal
 v+=(goal-v)*math.min(1,dt*10)
 cmdShown[m]=v
 return v
end
-- [SHARED:DashedVision] END
-- [SHARED:LineLift] owner 2026-12-03: every edge is drawn in short pieces (<= STEP studs) that each follow the ground,
-- so long cone edges / big rings no longer cut through hills and buildings.
local STEP=10
local function follow(from,to,color,dashed,phase)
 local n=math.clamp(math.ceil((Vector3.new(to.X-from.X,0,to.Z-from.Z)).Magnitude/STEP),1,60)
 local prev=ground(from)
 for i=1,n do local p=ground(from:Lerp(to,i/n)); phase=edge(prev,p,color,dashed,phase); prev=p end
 return phase
end
local function cone(c,yaw,prof,dashed)
 -- [SHARED:FogOfWar] BEGIN (owner: with the fog of war on, sight cones are hidden and weapon arcs are dashed)
 if player:GetAttribute("FogOfWar")==true then if dashed then return end dashed=true end
 -- [SHARED:FogOfWar] END
 local half=math.rad(prof.VisionAngle/2)
 local R=prof.VisionRange
 if prof.VisionAngle<360 then follow(c,c+U.dirOf(yaw+half)*R,D.ConeColor,dashed); follow(c,c+U.dirOf(yaw-half)*R,D.ConeColor,dashed) end
 local segments=math.clamp(math.ceil(2*half*R/STEP),D.ArcSegments,160)
 local prev=ground(c+U.dirOf(yaw+half)*R)
 local phase=0
 for i=1,segments do local p=ground(c+U.dirOf(yaw+half-2*half*i/segments)*R); phase=edge(prev,p,D.ConeColor,dashed,phase); prev=p end
end
local tanks=workspace:WaitForChild("CommandTanks")
RunService:BindToRenderStep("BMPVisionDisplay",Enum.RenderPriority.Camera.Value+11,function(dt)
 used=0
 projection:BeginFrame(dt)
 local slots={}
 for n in tostring(player:GetAttribute("BMPVisionSelectedSlots") or ""):gmatch("%d+") do slots[tonumber(n)]=true end
 for _,m in ipairs(tanks:GetChildren()) do
  if m:GetAttribute("OwnerUserId")==player.UserId and slots[m:GetAttribute("TankSlot")] and (m:GetAttribute("VisionProfile")=="BMP" or m:GetAttribute("VisionProfile")=="BM21") then
   local rendered=VisualState.Poses[m]
   local pos=rendered and rendered.Pos or m:GetAttribute("TankPos"); local yaw=rendered and rendered.Yaw or m:GetAttribute("TankYaw") or 0
   local rel=m:GetAttribute("HullCenterRel") or Vector3.zero
   if pos then
    local c=(CFrame.new(pos)*CFrame.Angles(0,yaw,0))*rel
    if m:GetAttribute("VisionProfile")=="BM21" then
     local profile = Config.Profiles.BM21
     local launcherYaw = yaw + (rendered and rendered.Turret or m:GetAttribute("TurretYaw") or 0)
     cone(c,yaw,profile,true)
     cone(c,launcherYaw,profile.Launcher,true)
     continue
    end
    if m:GetAttribute("VehicleType")=="T72" then
     local turretYaw=yaw+(rendered and rendered.Turret or m:GetAttribute("TurretYaw") or 0)
     for _,arc in T72Config.cones(yaw,turretYaw,commanderYaw(m,dt)) do cone(c,arc.Yaw,{VisionAngle=arc.Angle,VisionRange=arc.Range},true) end
     cone(c,yaw,{VisionAngle=360,VisionRange=T72Config.Cannon.Range})
     for _,gun in T72Config.MachineGuns do cone(c,gun.Turret and turretYaw or yaw,{VisionAngle=gun.Angle,VisionRange=gun.Range}) end
     continue
    end
    local prof=Config.Profiles.BMP
    cone(c,yaw,prof,true)
    for _,side in ipairs(PassengerVision.cones(m,yaw)) do
     cone(c,side.Yaw,{VisionAngle=side.Angle,VisionRange=side.Range},true)
    end
    cone(c,yaw+(rendered and rendered.Turret or m:GetAttribute("TurretYaw") or 0),prof,true)
    local prev=ground(c+Vector3.new(prof.WeaponRange,0,0))
    local ringN=math.clamp(math.ceil(2*math.pi*prof.WeaponRange/STEP),D.RingSegments,200)
    for i=1,ringN do local a=2*math.pi*i/ringN; local p=ground(c+Vector3.new(math.cos(a)*prof.WeaponRange,0,math.sin(a)*prof.WeaponRange)); if player:GetAttribute("FogOfWar")==true then edge(prev,p,D.RangeColor,true) else line(prev,p,D.RangeColor) end; prev=p end -- [SHARED:FogOfWar] dashed ring with fog
   end
  end
 end
 for i=used+1,#pool do pool[i].Transparency=1 end
end)
