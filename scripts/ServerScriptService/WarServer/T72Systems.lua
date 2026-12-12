-- WarServer.T72Systems: T-72 vision, idle behaviour and weapons (numbers in ReplicatedStorage.T72Config).
-- Called by TankCommands every Heartbeat after the hull / turret step.
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.T72Config)
local Vision = require(script.Parent.VisionService)
local Damage = require(script.Parent.Damage)
local TankImpact = require(script.Parent.TankImpact)
local ShellSpeed = require(RS.WarConfig).Tank.ShellSpeed
local Registry = require(RS.WarShared.EnemyRegistry)
local U = require(RS.WarShared.WarUtil)
local FX = RS.Remotes.CombatFX
local M = {}
local CounterFire = require(script.Parent.CounterFire)

function M.register(st, centre)
    Vision.register(st.Model, {
        Team = "Player",
        Profile = "BMP", -- zero awareness radius; all sight comes from GetCones
        OnAttacked = function(from, attacker)
            CounterFire.report(st, from, attacker)
            st.AutoEnabled = true
        end,
        GetYaws = function() return {} end,
        GetCones = function() return Config.cones(st.Yaw, st.Yaw + st.TurretYaw, st.T72CmdRel) end,
        GetEye = function() return centre(st) + Vector3.new(0, 2, 0) end,
    })
    st.AutoEnabled = true
    st.T72NextShot = {}
    -- machine-gun muzzles (Attachments RoofMGMuzzle / CoaxMuzzle in the template), relative to the turret pivot
    st.T72MGRel = {}
    local roof = st.Model.Turret:FindFirstChild("RoofMG")
    st.RoofMGYaw = 0
    local turretPivot = st.Model.Turret:GetPivot()
    for _, name in {"RoofMGMuzzle", "CoaxMuzzle"} do
        local att = st.Model.Turret:FindFirstChild(name, true)
        if att then
            local pivot = name == "RoofMGMuzzle" and roof and roof:GetPivot() or turretPivot
            st.T72MGRel[name] = pivot:ToObjectSpace(att.WorldCFrame)
        end
    end
    if roof then
        st.RoofMGRel = turretPivot:ToObjectSpace(roof:GetPivot())
        st.Model:SetAttribute("RoofMGRel", st.RoofMGRel)
        st.Model:SetAttribute("RoofMGYaw", 0)
        st.RoofMGScanAfter = os.clock() + Config.RoofMGScan.PauseMin
    end
    st.T72CmdRel = 0
    st.ScanPauseUntil = os.clock() + 2 + math.random() * 2
end

local function inArc(origin, point, yaw, spec)
    local delta = point - origin
    local flat = Vector3.new(delta.X, 0, delta.Z)
    local distance = flat.Magnitude
    return distance > 0.01 and distance <= spec.Range
        and flat.Unit:Dot(U.dirOf(yaw)) >= math.cos(math.rad(spec.Angle / 2))
end

local function clearShot(st, origin, point, target)
    local params = RaycastParams.new()
    local exclude = {st.Model}
    for _, p in game.Players:GetPlayers() do
        if p.Character then table.insert(exclude, p.Character) end
    end
    for _, tag in {"TankReactiveTree", "TankPassThroughVegetation"} do
        for _, model in game.CollectionService:GetTagged(tag) do table.insert(exclude, model) end
    end
    for _ = 1, 10 do
        params.FilterDescendantsInstances = exclude
        local hit = workspace:Raycast(origin, point - origin, params)
        if not hit then return true end
        if target and hit.Instance:IsDescendantOf(target) then return true end
        if hit.Instance.Transparency < 0.9 then
            return not target and (hit.Position - point).Magnitude < 0.5
        end
        table.insert(exclude, hit.Instance)
    end
    return false
end

local Priority = require(script.Parent.TargetPriority) -- owner 2026-12-02: base first, sticky cannon target
local function nearest(st, enemies, centre, origin, yaw, spec)
    local best, distance = nil, math.huge
    for _, enemy in enemies do
        local d = (enemy.Position - centre).Magnitude + (Priority.inBase(enemy.Position) and 0 or 1e6) -- enemies in the centre base first
        if d < distance and inArc(centre, enemy.Position, yaw, spec)
            and Priority.known(enemy.Model)
            and clearShot(st, origin, enemy.Position, enemy.Model) then
            best, distance = enemy, d
        end
    end
    return best
end

-- Commander's view swings left / right by itself inside +-swing (never into the rear blind spot).
local function scanCommander(st, now, dt)
    local c = Config.Commander
    local swing = Config.commanderSwing()
    st.T72CmdRel = st.T72CmdRel or 0
    if now >= (st.T72CmdPauseUntil or 0) then
        if not st.T72CmdGoal then
            local side = st.T72CmdRel > 0 and -1 or 1
            st.T72CmdGoal = side * swing * (0.5 + math.random() * 0.5)
        end
        local err = st.T72CmdGoal - st.T72CmdRel
        local step = math.rad(c.ScanSpeed) * dt
        if math.abs(err) <= step then
            st.T72CmdRel = st.T72CmdGoal
            st.T72CmdGoal = nil
            st.T72CmdPauseUntil = now + c.PauseMin + math.random() * (c.PauseMax - c.PauseMin)
        else
            st.T72CmdRel += math.sign(err) * step
        end
    end
    if now - (st.T72CmdSent or 0) >= 0.1 then -- clients draw the commander cone from this
        st.T72CmdSent = now
        st.Model:SetAttribute("CommanderYaw", math.floor(st.T72CmdRel * 1000 + 0.5) / 1000)
    end
end

-- Turn the turret toward a hull-relative angle at the T-72 turret speed (Watch: no instant snap).
local function turnTurret(st, desiredRel, speed, dt)
    local e = U.wrapAngle(desiredRel - st.TurretYaw)
    st.TurretYaw = U.wrapAngle(st.TurretYaw + math.clamp(e, -speed * dt, speed * dt))
end

-- Idle turret scan, same pattern as the BMP (BMPVision): look at a nearby sector, pause, look again.
local function scanTurret(st, now, dt, maxSpeed)
    local S = Config.Scan
    if now < (st.ScanPauseUntil or 0) then
        st.ScanVelocity = 0
        return
    end
    if not st.ScanGoal then
        local limit = math.rad(S.HalfAngle)
        local current = math.clamp(U.wrapAngle(st.TurretYaw), -limit, limit)
        local step = math.rad(S.StepMin + math.random() * (S.StepMax - S.StepMin))
        local sign = math.random() < 0.5 and -1 or 1
        if math.abs(current) > math.rad(20) and math.random() < 0.8 then sign = current > 0 and -1 or 1 end
        st.ScanGoal = math.clamp(current + sign * step, -limit, limit)
    end
    local err = U.wrapAngle(st.ScanGoal - st.TurretYaw)
    local speed = math.min(math.rad(S.Speed), maxSpeed)
    local desired = math.clamp(err * 2, -speed, speed)
    local velocity = st.ScanVelocity or 0
    local acceleration = math.rad(S.Acceleration)
    velocity += math.clamp(desired - velocity, -acceleration * dt, acceleration * dt)
    local delta = velocity * dt
    if math.abs(err) < math.rad(0.25) or (delta * err > 0 and math.abs(delta) >= math.abs(err)) then
        st.TurretYaw = st.ScanGoal
        st.ScanGoal, st.ScanVelocity = nil, 0
        st.ScanPauseUntil = now + S.Pause + math.random() * (S.PauseMax - S.Pause)
    else
        st.ScanVelocity = velocity
        st.TurretYaw = U.wrapAngle(st.TurretYaw + delta)
    end
end

local function mgName(spec)
    return spec.Mount == "Coax" and "CoaxMuzzle" or "RoofMGMuzzle"
end

local function mgOrigin(st, spec)
    local rel = st.T72MGRel and st.T72MGRel[mgName(spec)]
    if rel and spec.Mount == "Roof" and st.RoofMGRel then
        return (st.TurretCF * st.RoofMGRel * CFrame.Angles(0, st.RoofMGYaw, 0) * rel).Position
    end
    if rel then return (st.TurretCF * rel).Position end
    return st.TurretCF.Position + Vector3.new(0, 1.8, 0)
end

local function scanRoofMG(st, now, dt)
    if now < st.RoofMGScanAfter then return end
    local scan = Config.RoofMGScan
    if not st.RoofMGScanGoal then
        local sign = st.RoofMGScanSign or (math.random() < 0.5 and -1 or 1)
        st.RoofMGScanGoal = math.rad(scan.HalfAngle * sign)
        st.RoofMGScanSign = -sign
    end
    local delta = U.wrapAngle(st.RoofMGScanGoal - st.RoofMGYaw)
    local step = math.rad(scan.Speed) * dt
    st.RoofMGYaw = U.wrapAngle(st.RoofMGYaw + math.clamp(delta, -step, step))
    st.Model:SetAttribute("RoofMGYaw", st.RoofMGYaw)
    if math.abs(delta) <= step then
        st.RoofMGScanGoal = nil
        st.RoofMGScanAfter = now + scan.PauseMin + math.random() * (scan.PauseMax - scan.PauseMin)
    end
end

function M.update(st, centre, now)
    local dt = math.clamp(now - (st.T72Last or now), 0, 0.1)
    st.T72Last = now
    scanCommander(st, now, dt)
    if not st.AutoEnabled then return end
    local origin = st.GunMuzzleCF.Position
    local turretYaw = st.Yaw + st.TurretYaw
    local enemies = Registry.all(false)
    local cannon = Config.Cannon
    local target = Priority.choose(st.T72Target, centre, enemies,
        function(e) return inArc(centre, e.Position, turretYaw, cannon) and Priority.known(e.Model) and clearShot(st, origin, e.Position, e.Model) end,
        function(e) return inArc(centre, e.Position, turretYaw, cannon) and clearShot(st, origin, e.Position, e.Model) end)
    st.T72Target = target and target.Model or nil
    local attacker, responsePoint = CounterFire.target(st, now)
    local manualTarget = not responsePoint and st.T72ManualTarget or nil
    local point = responsePoint or manualTarget or (target and target.Position)
    st.Firing = point ~= nil
    st.FireTarget = point
    st.Model:SetAttribute("FireActive", st.Firing)
    st.HoldMode = "Hull"
    if point then
        st.ScanGoal, st.ScanVelocity = nil, 0
        st.ScanPauseUntil = now + Config.Scan.Pause
    else
        local speed = math.rad((st.Cfg and st.Cfg.TurretSpeed) or 22.5)
        if st.WatchYaw then
            turnTurret(st, U.wrapAngle(st.WatchYaw - st.Yaw), speed, dt)
        else
            scanTurret(st, now, dt, speed)
        end
    end
    if point and (not responsePoint or attacker) and st.Aligned and now >= (st.T72NextShot.Cannon or 0)
        and inArc(centre, point, turretYaw, {Range = cannon.Range, Angle = 6}) then
        local victim = attacker or (not manualTarget and target and target.Model)
        if manualTarget then
            for _, entry in Registry.inRadius(point, 2, "XZ") do
                if clearShot(st, origin, entry.Position, entry.Model) then
                    victim, point = entry.Model, entry.Position
                    break
                end
            end
        end
        if clearShot(st, origin, point, victim) then
            st.T72NextShot.Cannon = now + cannon.Interval
            st.Model:SetAttribute("LastShotYaw", turretYaw)
            st.Model:SetAttribute("LastShotAt", workspace:GetServerTimeNow())
            local miss = TankImpact.scatterInfantry(point, victim, cannon.BlastRadius)
            local impactKind = TankImpact.kind(miss or point, not miss and victim or nil, st.Model)
            point = miss or point
            FX:FireAllClients("TankShot", origin, point, st.Model, nil, impactKind)
            task.delay((point - origin).Magnitude / ShellSpeed, function()
                if victim and TankImpact.isArmor(victim) then
                    Damage.apply(victim, cannon.ArmorDamage, "T72Cannon", st.Owner, point, origin, st.Model)
                else
                    Damage.radial(point, cannon.BlastRadius, {
                        Amount = cannon.Damage, Source = "T72Cannon", Player = st.Owner, ImpactOrigin = origin, Unit = st.Model,
                    })
                end
            end)
        end
    end
    for index, spec in Config.MachineGuns do
        if now >= (st.T72NextShot[index] or 0) then
            local yaw = spec.Turret and turretYaw or st.Yaw
            local mount = mgOrigin(st, spec)
            local enemy = nearest(st, enemies, centre, mount, yaw, spec)
            if spec.Mount == "Roof" and st.RoofMGRel then
                if not enemy then
                    scanRoofMG(st, now, dt)
                    continue
                end
                st.RoofMGScanGoal = nil
                st.RoofMGScanAfter = now + Config.RoofMGScan.PauseMin
                local base = st.TurretCF * st.RoofMGRel
                local direction = U.flat(enemy.Position - base.Position)
                if direction then
                    local desired = U.wrapAngle(U.yawOf(direction) - U.yawOf(U.flat(base.LookVector)))
                    local delta = U.wrapAngle(desired - st.RoofMGYaw)
                    local step = math.rad(Config.RoofMGTurnSpeed) * dt
                    st.RoofMGYaw = U.wrapAngle(st.RoofMGYaw + math.clamp(delta, -step, step))
                    st.Model:SetAttribute("RoofMGYaw", st.RoofMGYaw)
                    if math.abs(U.wrapAngle(desired - st.RoofMGYaw)) > math.rad(3) then continue end
                    mount = mgOrigin(st, spec)
                    if not clearShot(st, mount, enemy.Position, enemy.Model) then continue end
                end
            end
            if enemy then
                st.T72NextShot[index] = now + spec.Interval
                Damage.apply(enemy.Model, spec.Damage, "T72MachineGun" .. index, st.Owner, nil, nil, st.Model)
                local impact = enemy.Position + Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5)
                FX:FireAllClients("Shell", mount, impact, (impact - mount).Magnitude / Config.TracerSpeed, "MG", st.Model, mgName(spec))
            end
        end
    end
end
return M
