-- ServerScriptService.DefenseServer  (Script, OWNER)
-- Starts the defense systems: sandbag walls with health (WarServer.SandbagService), and placing / removing
-- defences bought in the SHOP through Remotes.DefenseCommand:
--   FireServer("Place", "Sandbags", cframe)  -- money (EconomyConfig.Defenses) is taken here
--   FireServer("Remove", wallId)             -- only your own placed walls; nothing is paid back
-- Placed walls go to Workspace.PlacedDefenses with attributes OwnerUserId and Placed (= kind).
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local WarServer = script.Parent.WarServer
local Sandbags = require(WarServer.SandbagService)
local HMG = require(WarServer.HMGService) -- heavy MG nests (owner 2026-12-03)
local Economy = require(WarServer.Economy)
local Check = require(RS.WarShared.DefensePlacementCheck)
local Placeable = require(RS.DefenseConfig).Placeable
local Prices = require(RS.EconomyConfig).Defenses or {}
local Templates = RS:WaitForChild("DefenseTemplates")
local remote = RS:WaitForChild("Remotes"):WaitForChild("DefenseCommand")
Sandbags.init()

local folder = workspace:FindFirstChild("PlacedDefenses") or Instance.new("Folder")
folder.Name = "PlacedDefenses"
folder.Parent = workspace
local last = {}

local function exclude()
	local list = {}
	for _, n in ipairs({ "ClientFX", "WarFX", "Defenses" }) do
		local f = workspace:FindFirstChild(n)
		if f then table.insert(list, f) end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(list, p.Character) end
	end
	return list
end

local function finite(v)
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z and math.abs(v.X) < 1e5 and math.abs(v.Y) < 1e5 and math.abs(v.Z) < 1e5
end

local function ownedCount(player, kind) -- per kind (Sandbags / HMG)
	local n = 0
	for _, p in ipairs(folder:GetChildren()) do
		local w = Sandbags.get(p:GetAttribute("SandbagWall") or 0)
		if p:GetAttribute("OwnerUserId") == player.UserId and p:GetAttribute("Placed") == kind and w and not w.Broken then n += 1 end
	end
	return n
end

remote.OnServerEvent:Connect(function(player, action, a, b)
	if action == "Man" or action == "Unman" or action == "Swivel" then -- heavy MG orders (own throttling)
		HMG.command(player, action, a, b)
		return
	end
	if os.clock() - (last[player] or 0) < 0.25 then return end
	last[player] = os.clock()
	if action == "Place" then
		local def, price = Placeable[a], Prices[a]
		if not def or not price or typeof(b) ~= "CFrame" or not finite(b.Position) then return end
		local template = Templates:FindFirstChild(def.Template)
		if not template then return end
		if ownedCount(player, a) >= def.MaxPerPlayer then
			Economy.tell(player, string.format("Limit reached (%d %s)", def.MaxPerPlayer, def.Name))
			return
		end
		Economy.setup(player)
		if (player:GetAttribute("Money") or 0) < price.Cost then
			Economy.tell(player, string.format("Not enough money ($%d)", price.Cost))
			return
		end
		local look = b.LookVector
		local cf, why = Check.fit(b.Position, math.atan2(-look.X, -look.Z), template:IsA("Model") and template.PrimaryPart.Size or template.Size, exclude())
		if not cf then
			Economy.tell(player, why)
			return
		end
		local placed = template:Clone()
		placed:SetAttribute("OwnerUserId", player.UserId)
		placed:SetAttribute("Placed", a)
		local wallPart = placed
		if placed:IsA("Model") then -- e.g. HMG: Model with a sandbag "Wall" part that carries the health
			placed:PivotTo(cf)
			wallPart = placed:FindFirstChild("Wall")
			wallPart:SetAttribute("OwnerUserId", player.UserId)
			wallPart:SetAttribute("Placed", a)
		else
			placed.CFrame = cf
			placed.Anchored = true
		end
		placed.Parent = folder
		Sandbags.addMeshWall(wallPart, def.Health)
		if placed:IsA("Model") then
			placed:SetAttribute("SandbagWall", wallPart:GetAttribute("SandbagWall"))
			if a == "HMG" then HMG.added(placed, player) end
		end
		Economy.add(player, -price.Cost)
	elseif action == "Remove" then
		if type(a) ~= "number" then return end
		local w = Sandbags.get(a)
		if not w or w.Broken or not w.Mesh or not w.Mesh:IsDescendantOf(folder) then return end
		if w.Mesh:GetAttribute("OwnerUserId") ~= player.UserId then
			Economy.tell(player, "You can only remove your own sandbags")
			return
		end
		local model = w.Mesh.Parent
		if model and model:IsA("Model") and model.Parent == folder then HMG.removed(model) end
		Sandbags.removeWall(w)
		if model and model:IsA("Model") and model.Parent == folder then model:Destroy() end
	end
end)

Players.PlayerRemoving:Connect(function(p) last[p] = nil end)
