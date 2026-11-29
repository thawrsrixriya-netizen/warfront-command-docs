local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.T72Config)
local Vision = require(script.Parent.VisionService)
local Damage = require(script.Parent.Damage)
local Registry = require(RS.WarShared.EnemyRegistry)
local U = require(RS.WarShared.WarUtil)
local FX = RS.Remotes.CombatFX
local M = {}

function M.register(st, centre)
    Vision.register(st.Model, {
        Team = "Player",
        Profile = "BMP", -- zero awareness radius; all sight comes from GetCones
        GetYaws = function() return {} end,
        GetCones = function() return Config.cones(st.Yaw, st.Yaw + st.TurretYaw) end,
        GetEye = function() return centre(st) + Vector3.new(0, 2, 0) end,
    })
    st.AutoEnabled = true
    st.T72NextShot = {}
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

local function nearest(st, enemies, centre, origin, yaw, spec)
    local best, distance = nil, math.huge
    for _, enemy in enemies do
        local d = (enemy.Position - centre).Magnitude
        if d < distance and inArc(centre, enemy.Position, yaw, spec)
            and Vision.isVisible(enemy.Model, "Player")
            and clearShot(st, origin, enemy.Position, enemy.Model) then
            best, distance = enemy, d
        end
    end
    return best
end

function M.update(st, centre, now)
    if not st.AutoEnabled then return end
    local origin = st.GunMuzzleCF.Position
    local turretYaw = st.Yaw + st.TurretYaw
    local enemies = Registry.all(false)
    local cannon = Config.Cannon
    local target = nearest(st, enemies, centre, origin, turretYaw, cannon)
    local point = st.T72ManualTarget or (target and target.Position)
    st.Firing = point ~= nil
    st.FireTarget = point
    st.Model:SetAttribute("FireActive", st.Firing)
    if not point and st.WatchYaw then
        st.HoldMode = "World"
        st.HoldWorldYaw = st.WatchYaw
    else
        st.HoldMode = "Hull"
    end
    if point and st.Aligned and now >= (st.T72NextShot.Cannon or 0)
        and inArc(centre, point, turretYaw, {Range = cannon.Range, Angle = 6}) then
        local victim = not st.T72ManualTarget and target and target.Model
        if st.T72ManualTarget then
            for _, entry in Registry.inRadius(point, 2, "XZ") do
                if clearShot(st, origin, entry.Position, entry.Model) then
                    victim, point = entry.Model, entry.Position
                    break
                end
            end
        end
        if clearShot(st, origin, point, victim) then
            st.T72NextShot.Cannon = now + cannon.Interval
            st.Model:SetAttribute("LastShotAt", workspace:GetServerTimeNow())
            FX:FireAllClients("TankShot", origin, point, st.Model)
            local kind = victim and victim:GetAttribute("UnitType")
            if kind == "Tank" or kind == "MBT" then
                Damage.apply(victim, cannon.ArmorDamage, "T72Cannon", st.Owner)
            else
                Damage.radial(point, cannon.BlastRadius, {Amount = cannon.Damage, Source = "T72Cannon", Player = st.Owner})
            end
        end
    end
    for index, spec in Config.MachineGuns do
        if now >= (st.T72NextShot[index] or 0) then
            local yaw = spec.Turret and turretYaw or st.Yaw
            local mount = st.TurretCF.Position + Vector3.new(0, 1, 0)
            local enemy = nearest(st, enemies, centre, mount, yaw, spec)
            if enemy then
                st.T72NextShot[index] = now + spec.Interval
                Damage.apply(enemy.Model, spec.Damage, "T72MachineGun" .. index, st.Owner)
            end
        end
    end
end
return M