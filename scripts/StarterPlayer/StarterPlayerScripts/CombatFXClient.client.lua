-- CombatFXClient: renders server-broadcast combat effects locally on every client.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FX = require(ReplicatedStorage:WaitForChild("WarShared"):WaitForChild("FX"))
local CombatFX = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CombatFX")
local TankConfig = require(ReplicatedStorage:WaitForChild("WarConfig")).Tank

local TRACER_COLORS = { FX.Colors.Red, FX.Colors.Yellow, FX.Colors.Orange }

local Debris = game:GetService("Debris")
local ContentProvider = game:GetService("ContentProvider")
local T72CannonLayers = {
	{Name = "T72CannonPrimary", Id = "110804282683630", Volume = 2.4, Start = 0.02},
	{Name = "T72CannonLayer", Id = "72590942224040", Volume = 1.6, Start = 0.02},
	{Name = "T72CannonLayer3", Id = "136595860048361", Volume = 1.6, Start = 0.055},
	{Name = "T72CannonLayer4", Id = "115567133047135", Volume = 1.6, Start = 0.18},
}

task.spawn(function()
	local sounds = {}
	for _, layer in T72CannonLayers do
		local sound = Instance.new("Sound")
		sound.SoundId = "rbxassetid://" .. layer.Id
		table.insert(sounds, sound)
	end
	pcall(function() ContentProvider:PreloadAsync(sounds) end)
	for _, sound in sounds do sound:Destroy() end
end)

local function playT72Sound(emitter, name, id, volume, minimum, maximum, timeout, fadeTime, clipStart)
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = "rbxassetid://" .. id
	sound.Volume = volume
	sound.RollOffMinDistance = minimum
	sound.RollOffMaxDistance = maximum
	sound.Parent = emitter
	if clipStart then sound.TimePosition = clipStart end
	sound.Ended:Once(function() sound:Destroy() end)
	Debris:AddItem(sound, timeout)
	if fadeTime then
		local startedAt = os.clock()
		local function scheduleFade()
			local remainingCap = timeout - (os.clock() - startedAt)
			local remainingClip = (sound.TimeLength - sound.TimePosition) / sound.PlaybackSpeed
			local remaining = math.min(remainingCap, remainingClip)
			if remaining <= 0 then return end
			local duration = math.min(fadeTime, remaining)
			task.delay(remaining - duration, function()
				if sound.Parent then
					game:GetService("TweenService"):Create(sound, TweenInfo.new(duration, Enum.EasingStyle.Linear), {Volume = 0}):Play()
				end
			end)
		end
		if sound.IsLoaded then scheduleFade() else sound.Loaded:Once(scheduleFade) end
	end
	sound:Play()
end

local function shotEmitter(name, position)
	return FX.part({Name = name, Size = Vector3.new(0.1, 0.1, 0.1), Transparency = 1, CFrame = CFrame.new(position)})
end

local function isT72(model)
	return typeof(model) == "Instance" and model:GetAttribute("VehicleType") == "T72"
end

local dustRandom = Random.new()
local function kickUpT72Dust(model)
	local folder = model:FindFirstChild("GroundDust")
	local source = folder and folder:FindFirstChild("Dust")
	local hull = model:FindFirstChild("Hull")
	if not (source and hull) then return end
	local center = hull:GetPivot()
	local width = model:GetAttribute("TreeCollisionWidth") or 5.6
	local length = model:GetAttribute("TreeCollisionLength") or 11
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = {workspace.CommandTanks, FX.folder()}
	params.RespectCanCollide = true
	-- Always cover the front and both sides; sample additional bands without replacement.
	local halfWidth, halfLength = width / 2, length / 2
	local bands = {
		{-width, width, -halfLength - 15, -halfLength - 7},
		{-halfWidth - 12, -halfWidth - 3, -length / 6, length / 3},
		{halfWidth + 3, halfWidth + 12, -length / 6, length / 3},
		{-width * 1.5, 0, -halfLength - 7, -halfLength - 3},
		{0, width * 1.5, -halfLength - 7, -halfLength - 3},
		{-halfWidth - 13, -halfWidth - 3, -halfLength - 4, -length / 6},
		{halfWidth + 3, halfWidth + 13, -halfLength - 4, -length / 6},
		{-width * 1.1, width * 1.1, -halfLength - 20, -halfLength - 15},
	}
	local heading = CFrame.new(center.Position) * CFrame.Angles(0, model:GetAttribute("TankYaw") or 0, 0)
	local count = dustRandom:NextInteger(5, 8)
	for i = 1, count do
		if i > 3 then
			local j = dustRandom:NextInteger(i, #bands)
			bands[i], bands[j] = bands[j], bands[i]
		end
		local band = bands[i]
		local offset = Vector3.new(dustRandom:NextNumber(band[1], band[2]), 0, dustRandom:NextNumber(band[3], band[4]))
		local point = heading:PointToWorldSpace(offset)
		local hit = workspace:Raycast(point + Vector3.new(0, 6, 0), Vector3.new(0, -18, 0), params)
		if hit then
			local origin = hit.Position + Vector3.new(0, 0.15, 0)
			local spot = FX.part({Name = "T72GroundDust", Size = Vector3.one * 0.1, Transparency = 1, CFrame = CFrame.new(origin)})
			local dust = source:Clone()
			dust.Parent = spot
			dust:Emit(7)
			Debris:AddItem(spot, dust.Lifetime.Max + 0.2)
		end
	end
end

-- [SHARED:MuzzleFX] BEGIN (owner, 2026-11-29): shots start at the muzzle Attachment of the model this client draws
local function muzzleOf(model, name)
	if typeof(model) ~= "Instance" or type(name) ~= "string" or not model:IsDescendantOf(workspace) then return nil end
	local m = model:FindFirstChild(name, true)
	if m and m:IsA("Attachment") then return m.WorldPosition end
	if m and m:IsA("BasePart") then return m.Position end
	return nil
end
-- [SHARED:MuzzleFX] END

-- [SHARED:BM21Rocket] BEGIN (owner, 2026-12-01): BM-21 rocket in a ballistic arc, blast ring = 30-stud damage radius
local BM21Config = require(ReplicatedStorage:WaitForChild("BM21Config"))
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local rocketVisual = ReplicatedStorage:WaitForChild("BM21RocketVisual")
local launchSound = rocketVisual:WaitForChild("LaunchSound")
local dustTemplate = rocketVisual:WaitForChild("BackblastDust")
local trailHold, trailFade = 12, 2
task.spawn(function()
	pcall(function() ContentProvider:PreloadAsync({rocketVisual, launchSound}) end)
end)

local function playRocketLaunch(position)
	local emitter = FX.part({Name = "BM21LaunchAudio", Transparency = 1, CFrame = CFrame.new(position)})
	local sound = launchSound:Clone()
	sound.Parent = emitter
	sound.Ended:Once(function() emitter:Destroy() end)
	Debris:AddItem(emitter, 12)
	sound:Play()
end
local function rocketStart(model, fallback)
	local hull = typeof(model) == "Instance" and model:IsDescendantOf(workspace) and model:FindFirstChild("Hull")
	local launcher = hull and hull:FindFirstChild("Launcher")
	if launcher then
		local muzzle = launcher:FindFirstChild("BM21Muzzle", true)
		if muzzle then return muzzle.WorldPosition, muzzle.WorldCFrame end
		local cf, size = launcher:GetBoundingBox()
		return cf.Position + Vector3.new(0, size.Y / 2, 0)
	end
	return fallback
end
local function kickUpBM21Dust(model, muzzle)
	local hull = model and model:FindFirstChild("Hull")
	if not (hull and muzzle) then return end
	local forward = muzzle.LookVector * Vector3.new(1, 0, 1)
	if forward.Magnitude < 0.001 then return end
	local rear = -forward.Unit
	local right = rear:Cross(Vector3.yAxis)
	local hullCF = hull:GetPivot()
	local width = model:GetAttribute("TreeCollisionWidth") or 4
	local length = model:GetAttribute("TreeCollisionLength") or 11
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = {workspace.CommandTanks, FX.folder()}
	params.RespectCanCollide = true
	local rearCount = dustRandom:NextInteger(4, 6)
	for i = 1, rearCount + 2 do
		local point
		if i <= rearCount then
			point = muzzle.Position + rear * dustRandom:NextNumber(3, length + 4)
				+ right * dustRandom:NextNumber(-width, width)
		else
			local side = i == rearCount + 1 and -1 or 1
			point = hullCF:PointToWorldSpace(Vector3.new(side * dustRandom:NextNumber(width * 0.6, width + 3),
				0, dustRandom:NextNumber(-length / 2, length / 2)))
		end
		local hit = workspace:Raycast(point + Vector3.yAxis * 12, -Vector3.yAxis * 36, params)
		if hit then
			local spot = FX.part({Name = "BM21BackblastDust", Size = Vector3.one * 0.1,
				Transparency = 1, CFrame = CFrame.new(hit.Position + Vector3.yAxis * 0.15)})
			local dust = dustTemplate:Clone()
			dust.Parent = spot
			dust:Emit(i <= rearCount and 5 or 3)
			Debris:AddItem(spot, dust.Lifetime.Max / math.max(dust.TimeScale, 0.01) + 0.2)
		end
	end
end

local function createRocketTrail()
	local carrier = FX.part({Name = "BM21AirTrail", Size = Vector3.one * 0.1, Transparency = 1})
	local smoke = dustTemplate:Clone()
	smoke.Name = "FlightSmoke"
	smoke.Speed = NumberRange.new(0)
	smoke.Acceleration = Vector3.zero
	smoke.LockedToPart = false
	smoke.VelocityInheritance = 0
	smoke.TimeScale = 1
	smoke.Lifetime = NumberRange.new(trailHold + trailFade)
	smoke.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.95), NumberSequenceKeypoint.new(1, 1.9)})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(trailHold / (trailHold + trailFade), 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Parent = carrier
	return carrier, smoke
end

local function rocketFlight(from, to, flight, model, muzzle)
	local dist = (Vector3.new(to.X, 0, to.Z) - Vector3.new(from.X, 0, from.Z)).Magnitude
	local apex = math.clamp(dist * BM21Config.ArcHeight, 10, 120)
	local function at(a) return from:Lerp(to, a) + Vector3.new(0, 4 * apex * a * (1 - a), 0) end
	local rocket = rocketVisual:Clone()
	rocket.Name = "BM21Rocket"
	rocket.LaunchSound:Destroy()
	local departure = at(0.01) - from
	rocket.CFrame = CFrame.lookAlong(from, departure.Unit)
	rocket.Parent = workspace
	playRocketLaunch(from)
	FX.muzzleFlash(from, 2.5)
	kickUpBM21Dust(model, muzzle)
	local carrier, trail = createRocketTrail()
	local function leaveSmoke()
		carrier.CFrame = rocket.CFrame * CFrame.new(0, 0, rocket.Size.Z / 2)
		trail:Emit(1)
	end
	leaveSmoke()
	local start, lastPuff = os.clock(), os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local a = math.clamp((os.clock() - start) / math.max(flight, 0.05), 0, 1)
		local p = at(a)
		local tangent = to - from + Vector3.yAxis * (4 * apex * (1 - 2 * a))
		if tangent.Magnitude > 1e-3 then rocket.CFrame = CFrame.lookAlong(p, tangent.Unit) end
		local now = os.clock()
		if now - lastPuff >= 0.06 then
			lastPuff = now
			leaveSmoke()
		end
		if a >= 1 then
			conn:Disconnect()
			rocket:Destroy()
			Debris:AddItem(carrier, trailHold + trailFade + 0.2)
			FX.flash(to + Vector3.new(0, 2, 0), 16, FX.Colors.Fire, 0.35)
			FX.flash(to + Vector3.new(0, 1.2, 0), 8, FX.Colors.Yellow, 0.2)
			FX.blastRing(to, BM21Config.BlastRadius * 2, Color3.fromRGB(255, 140, 40), 0.4)
			FX.debris(to, 18, 40, 0.7, { Color3.fromRGB(92, 70, 48), Color3.fromRGB(110, 86, 60), Color3.fromRGB(70, 55, 40) }, 1.3)
			FX.particles(to, { Count = 12, Size = 10, Life = 2.6, Speed = 10, Rise = 3, Color = Color3.fromRGB(78, 72, 64), StartAlpha = 0.2 })
		end
	end)
end
-- [SHARED:BM21Rocket] END

CombatFX.OnClientEvent:Connect(function(kind, a, b, c, d, sourceModel, muzzleName)
	if kind == "Rocket" then
		-- a = BM-21 model, b = server start, c = landing point, d = flight time (s)
		local origin, muzzle = rocketStart(a, b)
		rocketFlight(origin, c, d, a, muzzle)
		return
	end
	if kind == "Explosion" then
		FX.explosion(a, b)
	elseif kind == "Shell" then
		-- a = from, b = to, c = travel time, d = style (sourceModel + muzzleName: start at that Attachment)
		if type(sourceModel) == "number" then -- AC-130: sourceModel = owner UserId -> the plane this client draws
			local planes = workspace:FindFirstChild("AC130Visuals")
			sourceModel = planes and planes:FindFirstChild("AC130_" .. sourceModel) or nil
		end
		a = muzzleOf(sourceModel, muzzleName) or a
		local color = TRACER_COLORS[math.random(1, #TRACER_COLORS)]
		local width = (d == "Heavy" and 0.9) or (d == "Secondary" and 0.6) or 0.3
		local length = (d == "MG") and 8 or 14
		FX.tracer(a, b, color, width, (b - a).Magnitude / math.max(c, 0.01), length)
		FX.muzzleFlash(a, d == "Heavy" and 4 or 2)
		if d == "MG" and isT72(sourceModel) then
			local emitter = shotEmitter("T72MachineGunAudio", a)
			local soundId = muzzleName == "RoofMGMuzzle" and "118308266053955" or "107457358196366"
			local volume = muzzleName == "RoofMGMuzzle" and 0.045 or 0.008
			playT72Sound(emitter, "T72MachineGun", soundId, volume, 18, 300, 2)
			Debris:AddItem(emitter, 2)
		end
	elseif kind == "TankShot" then
		-- Visuals must not depend on audio settings or sound loading.
		-- a = muzzle, b = impact (c = tank model: start at its CommandMuzzle as drawn here)
		a = muzzleOf(c, "CommandMuzzle") or a
		FX.muzzleFlash(a, 2.2)
		local travel = FX.tracer(a, b, FX.Colors.Yellow, 0.22, TankConfig.ShellSpeed, 5)
		task.delay(travel, function()
			FX.explosion(b, "TankShell")
		end)
		-- Emit selected smoke at the actual gun attachment; particles drift after the shot.
		if typeof(c)=="Instance" and c:IsDescendantOf(workspace) then
			local muzzle=c:FindFirstChild("CommandMuzzle",true)
			local smoke=muzzle and muzzle:FindFirstChild("BMPMuzzleSmoke")
			if smoke and smoke:IsA("ParticleEmitter") then
				local duration = smoke:GetAttribute("EmissionDuration")
				if duration then
					smoke.Enabled = true
					task.delay(duration, function()
						if smoke.Parent then smoke.Enabled = false end
					end)
				else
					smoke:Emit(smoke:GetAttribute("BurstCount") or 8)
				end
			end
		end
		if isT72(c) then
			kickUpT72Dust(c)
			local emitter = shotEmitter("T72CannonAudio", a)
			for _, layer in T72CannonLayers do
				playT72Sound(emitter, layer.Name, layer.Id, layer.Volume, 30, 650, 3, 0.8, layer.Start)
			end
			Debris:AddItem(emitter, 12)
			local hull = c:FindFirstChild("Hull")
			local part = hull and hull:FindFirstChildWhichIsA("BasePart", true)
			playT72Sound(part or emitter, "T72Reload", "128890982340036", 0.075, 15, 150, 6)
			return
		end
		local audioOk, audioError = pcall(function()
		-- Sound and projectile start in the same TankShot event, once per fired round.
		local emitter = FX.part({Name="BMPMainGunAudio", Size=Vector3.new(0.1,0.1,0.1), Transparency=1, CFrame=CFrame.new(a)})
		local sound = Instance.new("Sound")
		sound.Name = "BMPMainGun"
		sound.SoundId = TankConfig.MainGunSoundId
		sound.Volume = 0.03
		sound.RollOffMinDistance = 30
		sound.RollOffMaxDistance = 650
		sound.PlaybackRegion = NumberRange.new(TankConfig.MainGunClipStart, TankConfig.MainGunClipEnd)
		sound.PlaybackRegionsEnabled = true
		sound.Parent = emitter
		sound.Ended:Once(function() emitter:Destroy() end)
		sound.TimePosition = TankConfig.MainGunClipStart
		sound:Play()
		game:GetService("Debris"):AddItem(emitter, 12)
		end)
		if not audioOk then warn("[BMP shot audio]", audioError) end
	end
end)
