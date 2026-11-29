local Config = {
    Commander = {Range = 180, Angle = 250, BlindSpot = 70}, -- 250 deg view that swings left/right but never into the rear 70 deg
    Gunner = {Range = 230, Angle = 20},
    Driver = {Range = 150, Angle = 140},
    Cannon = {Range = 450, Angle = 360, Interval = 6, Damage = 100, ArmorDamage = 200, BlastRadius = 10},
    MachineGuns = {
        {Range = 260, Angle = 330, Interval = 0.3, Damage = 8},
        {Range = 240, Angle = 30, Interval = 0.2, Damage = 4, Turret = true},
    },
}
-- Commander looks the way the turret points, clamped so the 250 deg view never covers the
-- rear blind spot: swing = (360 - 70 - 250) / 2 = 20 deg each side of the hull front.
function Config.commanderYaw(hullYaw, turretYaw)
    local c = Config.Commander
    local swing = math.rad(math.max(0, (360 - c.BlindSpot - c.Angle) / 2))
    local rel = (turretYaw - hullYaw + math.pi) % (2 * math.pi) - math.pi
    return hullYaw + math.clamp(rel, -swing, swing)
end
function Config.cones(hullYaw, turretYaw)
    return {
        {Yaw = Config.commanderYaw(hullYaw, turretYaw), Range = Config.Commander.Range, Angle = Config.Commander.Angle},
        {Yaw = turretYaw, Range = Config.Gunner.Range, Angle = Config.Gunner.Angle},
        {Yaw = hullYaw, Range = Config.Driver.Range, Angle = Config.Driver.Angle},
    }
end
return Config