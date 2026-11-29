-- CombatFXClient: renders server-broadcast combat effects locally on every client.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FX = require(ReplicatedStorage:WaitForChild("WarShared"):WaitForChild("FX"))
local CombatFX = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CombatFX")
local TankConfig = require(ReplicatedStorage:WaitForChild("WarConfig")).Tank

local TRACER_COLORS = { FX.Colors.Red, FX.Colors.Yellow, FX.Colors.Orange }

local Debris = game:GetService("Debris")

local function playT72Sound(emitter, name, id, volume, minimum, maximum, timeout)
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = "rbxassetid://" .. id
	sound.Volume = volume
	sound.RollOffMinDistance = minimum
	sound.RollOffMaxDistance = maximum
	sound.Parent = emitter
	sound.Ended:Once(function() sound:Destroy() end)
	Debris:AddItem(sound, timeout)
	sound:Play()
end

local function shotEmitter(name, position)
	return FX.part({Name = name, Size = Vector3.new(0.1, 0.1, 0.1), Transparency = 1, CFrame = CFrame.new(position)})
end

local function isT72(model)
	return typeof(model) == "Instance" and model:GetAttribute("VehicleType") == "T72"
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

CombatFX.OnClientEvent:Connect(function(kind, a, b, c, d, sourceModel, muzzleName)
	if kind == "Explosion" then
		FX.explosion(a, b)
	elseif kind == "Shell" then
		-- a = from, b = to, c = travel time, d = style (sourceModel + muzzleName: start at that Attachment)
		a = muzzleOf(sourceModel, muzzleName) or a
		local color = TRACER_COLORS[math.random(1, #TRACER_COLORS)]
		local width = (d == "Heavy" and 0.9) or (d == "Secondary" and 0.6) or 0.3
		local length = (d == "MG") and 8 or 14
		FX.tracer(a, b, color, width, (b - a).Magnitude / math.max(c, 0.01), length)
		FX.muzzleFlash(a, d == "Heavy" and 4 or 2)
		if d == "MG" and isT72(sourceModel) then
			local emitter = shotEmitter("T72MachineGunAudio", a)
			playT72Sound(emitter, "T72MachineGun", "107457358196366", 0.008, 18, 300, 2)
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
			if smoke and smoke:IsA("ParticleEmitter") then smoke:Emit(8) end
		end
		if isT72(c) then
			local emitter = shotEmitter("T72CannonAudio", a)
			playT72Sound(emitter, "T72CannonPrimary", "110804282683630", 2.4, 30, 650, 12)
			playT72Sound(emitter, "T72CannonLayer", "72590942224040", 1.6, 30, 650, 12)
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
