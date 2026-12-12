-- Damage (server only): every weapon deals damage through here.
-- Only registered, living enemies can be damaged (never players or friendly NPCs).
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
assert(RunService:IsServer(), "Damage module is server-only")

local Registry = require(ReplicatedStorage:WaitForChild("WarShared"):WaitForChild("EnemyRegistry"))

local VehicleCondition = require(script.Parent.VehicleCondition)
local TankImpact = require(script.Parent.TankImpact)
local Ragdoll = require(script.Parent.InfantryRagdoll)
local Blood = require(script.Parent.InfantryBlood)
local Helmet = require(script.Parent.InfantryHelmet)
local Damage = {}

local random = Random.new()
local waitingForSecondHit = setmetatable({}, {__mode = "k"})

local function tankInfantryDamage(humanoid)
	if waitingForSecondHit[humanoid] or random:NextInteger(1, 2) == 1 then
		return humanoid.Health
	end
	return humanoid.Health * 0.65
end

local function markTankInfantryHit(model, humanoid, origin)
	waitingForSecondHit[humanoid] = if humanoid.Health > 0 then true else nil
	Blood.markTankHit(model, origin)
	local direction = TankImpact.blastDirection(model, nil, origin)
	if direction then Helmet.onTankHit(model, direction) end
end

local dealt = Instance.new("BindableEvent")
-- Fires (model, amount, source) after damage is applied; useful for logs/tests.
Damage.Dealt = dealt.Event
local killed = Instance.new("BindableEvent")
-- Fires (model, source, attacker) when this damage kills an enemy; attacker = Player or nil.
Damage.Killed = killed.Event

local armorStruck = Instance.new("BindableEvent")
Damage.ArmorStruck = armorStruck.Event

function Damage.apply(model, amount, source, attacker, impact, impactOrigin, firingUnit)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return 0
	end
	if not Registry.isEnemyModel(model) then
		return 0
	end
	-- The Bradley's armor stops infantry rifles (including snipers) and infantry-operated HMGs.
	if model:GetAttribute("VehicleType") == "Bradley" and (source == "InfantryAK74" or source == "HMG") then
		if firingUnit then armorStruck:Fire(model, firingUnit) end
		return 0
	end
	-- Test bots with attribute Invincible = true take no damage (owner's test switch)
	if model:GetAttribute("Invincible") then
		return 0
	end
	-- Engineer damage upgrade (owner 2026-12-12): the firing unit carries UpgradeDamageMult (1 = none)
	if typeof(firingUnit) == "Instance" then
		local mult = firingUnit:GetAttribute("UpgradeDamageMult")
		if type(mult) == "number" and mult > 0 then amount *= mult end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return 0
	end
	local before = humanoid.Health
	local tankInfantryHit = impactOrigin and not TankImpact.isArmor(model)
	local blast = tankInfantryHit and TankImpact.blastDirection(model, impact, impactOrigin)
	local canRagdoll = blast and model:FindFirstChild("Torso") and model.Archivable
	if tankInfantryHit then amount = tankInfantryDamage(humanoid) end
	local breaking = humanoid.BreakJointsOnDeath
	if canRagdoll and amount >= before then humanoid.BreakJointsOnDeath = false end
	humanoid:TakeDamage(amount)
	if canRagdoll and humanoid.Health > 0 then humanoid.BreakJointsOnDeath = breaking end
	local applied = before - humanoid.Health
	if applied > 0 then
		if tankInfantryHit then markTankInfantryHit(model, humanoid, impactOrigin) end
		if model:GetAttribute("VehicleType") == "Bradley" then
			VehicleCondition.hit(model, humanoid.Health, humanoid.MaxHealth, impactOrigin)
		end
		dealt:Fire(model, applied, source, attacker)
		if humanoid.Health <= 0 then
			killed:Fire(model, source, attacker)
			if canRagdoll then
				task.defer(function()
					if model.Parent then Ragdoll.start({Model = model}, blast) end
				end)
			end

		end
	end
	return applied
end

-- Area damage. opts:
--   Mode   = "XZ" (default) | "3D"
--   Amount = number (flat) OR Falloff = function(distance, radius) -> amount
--   Source = string (e.g. "Bomber", "AC130Heavy")
--   Player = the attacking Player (optional, gets the kill money)
--   Unit   = the firing unit model (optional; its UpgradeDamageMult attribute scales the damage)
-- Each enemy is damaged at most once per call. Returns array of { Model, Distance, Applied }.
function Damage.radial(center, radius, opts)
	local hits = {}
	for _, e in ipairs(Registry.inRadius(center, radius, opts.Mode or "XZ")) do
		local amount = opts.Falloff and opts.Falloff(e.Distance, radius) or opts.Amount
		local applied = Damage.apply(e.Model, amount, opts.Source, opts.Player, center, opts.ImpactOrigin, opts.Unit)
		table.insert(hits, { Model = e.Model, Distance = e.Distance, Applied = applied })
	end
	return hits
end

-- Linear falloff used by the bomber: max * (1 - d / r), clamped to [0, max].
function Damage.linearFalloff(maxDamage)
	return function(distance, radius)
		return math.clamp(maxDamage * (1 - distance / radius), 0, maxDamage)
	end
end

-- [Enemy -> our units] Enemy weapons hurt the players' infantry (Workspace.CommandInfantry) through here.
-- Fires UnitHit (model, amount, source, impact). Returns the damage applied.
local unitHit = Instance.new("BindableEvent")
Damage.UnitHit = unitHit.Event
function Damage.applyToUnit(model, amount, source, impact, impactOrigin)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return 0
	end
	local folder = workspace:FindFirstChild("CommandInfantry")
	if not model or not folder or not model:IsDescendantOf(folder) then
		return 0
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return 0
	end
	local before = humanoid.Health
	if impactOrigin then amount = tankInfantryDamage(humanoid) end
	humanoid:TakeDamage(amount)
	local applied = before - humanoid.Health
	if applied > 0 then
		if impactOrigin then markTankInfantryHit(model, humanoid, impactOrigin) end
		unitHit:Fire(model, applied, source, impact, impactOrigin)
	end
	return applied
end

-- Enemy vehicles can damage player command armor without treating it as a registered enemy.
local tankHealth = { T72 = 520, BMP = 320, BM21 = 260 }

function Damage.applyToTank(model, amount, impactOrigin)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then return 0 end
	local tanks = workspace:FindFirstChild("CommandTanks")
	if not tanks or not model or model.Parent ~= tanks or not model:GetAttribute("CommandTank")
		or not model:GetAttribute("OwnerUserId") or model:GetAttribute("Invincible") then return 0 end

	local maximum = tankHealth[model:GetAttribute("VehicleType") or "BMP"] or tankHealth.BMP
	local previous = model:GetAttribute("TankHealth") or maximum
	if model:GetAttribute("Wrecked") or previous <= 0 then return 0 end
	local health = math.max(0, previous - amount)
	VehicleCondition.hit(model, health, maximum, impactOrigin)
	return previous - health
end

return Damage
