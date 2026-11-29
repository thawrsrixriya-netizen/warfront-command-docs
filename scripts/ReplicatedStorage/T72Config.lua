local Config = {
    -- Movement / turret compared with the BMP (WarConfig.Tank): 35% slower driving, 25% slower turret.
    MoveSpeedScale = 0.65,
    TurretSpeedScale = 0.75,
    -- Commander: 250 deg view, rear 70 deg is a blind spot, so the view can swing (360 - 70 - 250) / 2 = 20 deg
    -- each side of the hull front. It scans left / right by itself.
    Commander = {Range = 180, Angle = 250, BlindSpot = 70, ScanSpeed = 14, PauseMin = 1.5, PauseMax = 4},
    Gunner = {Range = 230, Angle = 20},
    Driver = {Range = 150, Angle = 140},
    -- Idle turret scan (same feel as the BMP, BMPBehaviorConfig): random sectors within +-HalfAngle of the hull front.
    Scan = {HalfAngle = 40, Speed = 7, Acceleration = 10, StepMin = 8, StepMax = 22, Pause = 3, PauseMax = 6},
    Cannon = {Range = 450, Angle = 360, Interval = 6, Damage = 100, ArmorDamage = 200, BlastRadius = 10},
    MachineGuns = {
        -- Mount: "Roof" = commander's gun on the turret roof, "Coax" = next to the main gun.
        {Range = 260, Angle = 330, Interval = 0.3, Damage = 8, Mount = "Roof"},
        {Range = 240, Angle = 30, Interval = 0.2, Damage = 4, Turret = true, Mount = "Coax"},
    },
    TracerSpeed = 700, -- studs/s, machine-gun tracer travel speed
}

-- TankCommands uses this as the T-72's WarConfig.Tank (everything else stays the BMP value).
function Config.tankConfig(base)
    return setmetatable({
        MaxSpeed = base.MaxSpeed * Config.MoveSpeedScale,
        TurretSpeed = base.TurretSpeed * Config.TurretSpeedScale,
    }, {__index = base})
end

function Config.commanderSwing()
    local c = Config.Commander
    return math.rad(math.max(0, (360 - c.BlindSpot - c.Angle) / 2))
end

-- commanderRel = commander look direction relative to the hull (radians), from the server scan
-- (model attribute "CommanderYaw" on clients). Missing = straight ahead.
function Config.cones(hullYaw, turretYaw, commanderRel)
    local swing = Config.commanderSwing()
    return {
        {Yaw = hullYaw + math.clamp(commanderRel or 0, -swing, swing), Range = Config.Commander.Range, Angle = Config.Commander.Angle},
        {Yaw = turretYaw, Range = Config.Gunner.Range, Angle = Config.Gunner.Angle},
        {Yaw = hullYaw, Range = Config.Driver.Range, Angle = Config.Driver.Angle},
    }
end
return Config
