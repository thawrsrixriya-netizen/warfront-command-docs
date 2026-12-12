-- WarServer.BM21Rockets (owner, 2026-12-01): BM-21 automatic rocket fire. Numbers: ReplicatedStorage.BM21Config.
-- Called by TankCommands every Heartbeat for the BM-21 (st.MovementOnly).
--  * Must stand still SettleTime (10 s) before it turns the launcher and fires.
--  * Aims at the spot with the most enemies (enemies our team can see, within Range): the centre of the biggest
--    group that fits in one blast. The launcher must point there first (turn speed VisionConfig BM21.Launcher.TurnSpeed).
--  * One rocket every Interval; 75% land 0-50 studs off; flight 1-6 s by distance; damage on landing.
--  * 40 rockets, then Reload 400 s. Model attributes: Rockets, RocketsMax, RocketsReloadUntil / RocketsReadyAt (server time), RocketState.
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.BM21Config)
local Vision = require(script.Parent.VisionService)
local Damage = require(script.Parent.Damage)
local Registry = require(RS.WarShared.EnemyRegistry)
local U = require(RS.WarShared.WarUtil)
local FX = RS.Remotes.CombatFX
local Priority = require(script.Parent.TargetPriority)
local M = {}
local CounterFire = require(script.Parent.CounterFire)

function M.register(st)
	st.Rockets = Config.Rockets
	st.Model:SetAttribute("Rockets", st.Rockets)
	st.Model:SetAttribute("RocketsMax", Config.Rockets)
	st.Model:SetAttribute("RocketState", "Settling")
end

local function setState(st, state)
	if st.RocketState ~= state then
		st.RocketState = state
		st.Model:SetAttribute("RocketState", state)
	end
end

local function ground(p)
	local params = U.groundParams()
	local hit = workspace:Raycast(Vector3.new(p.X, p.Y + 150, p.Z), Vector3.new(0, -400, 0), params)
	return hit and hit.Position or p
end

local function flatDistance(a, b)
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- centre of the biggest group of visible enemies that one blast can cover
local function bestAim(origin, current)
	local list = {}
	for _, e in ipairs(Registry.all(false)) do
		local d = flatDistance(e.Position, origin)
		if d <= Config.Range and d >= Config.MinRange and Priority.known(e.Model) then
			table.insert(list, e)
		end
	end
	-- enemies inside the centre base come first: if any are in range, only they count
	local inside = {}
	for _, e in ipairs(list) do if Priority.inBase(e.Position) then table.insert(inside, e) end end
	if #inside > 0 then list = inside end
	local best, bestN
	-- keep the current aim (no turning back and forth) while its group is still at least 75% as big as the best one
	local function groupAt(p)
		local sum, n = Vector3.zero, 0
		for _, b in ipairs(list) do
			if flatDistance(p, b.Position) <= Config.BlastRadius then sum += b.Position n += 1 end
		end
		return n > 0 and sum / n or nil, n
	end
	for _, a in ipairs(list) do
		local sum, n = Vector3.zero, 0
		for _, b in ipairs(list) do
			if flatDistance(a.Position, b.Position) <= Config.BlastRadius then
				sum += b.Position
				n += 1
			end
		end
		if not bestN or n > bestN then
			best, bestN = sum / n, n
		end
	end
	if current and best then
		local keep, n = groupAt(current)
		if keep and n >= bestN * 0.75 then best = keep end
	end
	if best and flatDistance(best, origin) > Config.Range then
		best = origin + (Vector3.new(best.X, origin.Y, best.Z) - origin).Unit * Config.Range
	end
	return best
end

function M.elevation(st, centre, aim)
	local launch = centre + Vector3.yAxis * Config.LaunchHeight
	local offset = aim - launch
	local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
	local rise = 4 * math.clamp(distance * Config.ArcHeight, 10, 120) + offset.Y
	return math.clamp(math.atan2(rise, distance) - st.BM21RestElevation, 0, math.rad(45))
end

function M.update(st, centre, now)
	if not st.Rockets then return end
	if st.RocketReloadUntil then
		if now < st.RocketReloadUntil then
			st.BM21AimYaw, st.BM21AlignedSince = nil, nil
			setState(st, "Reloading")
			return
		end
		st.RocketReloadUntil = nil
		st.Rockets = Config.Rockets
		st.Model:SetAttribute("Rockets", st.Rockets)
		st.Model:SetAttribute("RocketsReloadUntil", nil)
	end
	local moving = st.V > 0.05 or (st.Path ~= nil and #st.Path > 0)
	if moving then
		st.BM21StillSince, st.BM21AimYaw, st.BM21Aim, st.BM21AlignedSince = nil, nil, nil, nil
		setState(st, "Moving")
		return
	end
	if not st.BM21StillSince then
		st.BM21StillSince = now
		st.Model:SetAttribute("RocketsReadyAt", workspace:GetServerTimeNow() + Config.SettleTime) -- for the on-screen countdown
	end
	if now - st.BM21StillSince < Config.SettleTime then
		setState(st, "Settling")
		return
	end
	local attacker, responsePoint = CounterFire.target(st, now)
	local responseDistance = responsePoint and flatDistance(centre, responsePoint)
	if attacker and responseDistance >= Config.MinRange and responseDistance <= Config.Range then
		st.BM21Aim = responsePoint
		st.BM21NextPick = nil
	elseif now >= (st.BM21NextPick or 0) then
		st.BM21NextPick = now + Config.RetargetInterval
		st.BM21Aim = bestAim(centre, st.BM21Aim)
	end
	local aim = st.BM21Aim
	local flat = aim and U.flat(aim - centre)
	if not flat then
		st.BM21AimYaw, st.BM21AlignedSince = nil, nil
		setState(st, "NoTarget")
		return
	end
	st.BM21AimYaw = U.yawOf(flat)
	local yawError = math.abs(U.wrapAngle(st.BM21AimYaw - (st.Yaw + st.TurretYaw)))
	local pitchError = math.abs(M.elevation(st, centre, aim) - st.GunPitch)
	if yawError > math.rad(Config.AimTolerance) or pitchError > math.rad(1) then
		st.BM21AlignedSince = nil
		setState(st, "Turning")
		return
	end
	st.BM21AlignedSince = st.BM21AlignedSince or now
	-- Allow the interpolated client pose to catch up before the shot.
	if now - st.BM21AlignedSince < 0.2 then
		setState(st, "Turning")
		return
	end
	setState(st, "Firing")
	if now < (st.BM21NextShot or 0) then return end
	st.BM21NextShot = now + Config.Interval
	local impact = aim
	if math.random() < Config.MissChance then
		local r = Config.MissRadius * math.sqrt(math.random())
		local a = math.random() * 2 * math.pi
		impact += Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	end
	impact = ground(impact)
	local from = centre + Vector3.new(0, Config.LaunchHeight, 0)
	local flight = Config.FlightMin + (Config.FlightMax - Config.FlightMin) * math.clamp(flatDistance(impact, from) / Config.Range, 0, 1)
	FX:FireAllClients("Rocket", st.Model, from, impact, flight)
	local owner, unit = st.Owner, st.Model
	task.delay(flight, function()
		Damage.radial(impact, Config.BlastRadius, { Amount = Config.Damage, Source = "BM21Rocket", Player = owner, Unit = unit })
	end)
	st.Rockets -= 1
	st.Model:SetAttribute("Rockets", st.Rockets)
	if st.Rockets <= 0 then
		st.RocketReloadUntil = now + Config.Reload
		st.Model:SetAttribute("RocketsReloadUntil", workspace:GetServerTimeNow() + Config.Reload)
		st.BM21AimYaw = nil
		setState(st, "Reloading")
	end
end

return M
