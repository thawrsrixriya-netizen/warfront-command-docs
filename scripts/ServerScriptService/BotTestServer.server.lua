-- ServerScriptService.BotTestServer (OWNER, admins only, 2026-12-03): spawns test enemies for the BOT test buttons
-- (StarterPlayerScripts.BotTestButtons). Remotes.BotTest:FireServer("Spawn", kind, position)
--   kind: "Normal" (stands still), "Invincible" (stands still, takes no damage),
--         "Shooter" (static rifleman that shoots our infantry, EnemyShooterServer), "ShooterInvincible".
-- Bots go to Workspace.TestBots, face the player who spawned them, and vanish 3 s after dying.
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local EconomyConfig = require(RS:WaitForChild("EconomyConfig"))
local U = require(RS.WarShared.WarUtil)
local template = game.ServerStorage:WaitForChild("BotTestTemplate")

local remote = RS.Remotes:FindFirstChild("BotTest")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "BotTest"
	remote.Parent = RS.Remotes
end
local folder = U.folder("TestBots")
local KINDS = { Normal = true, Invincible = true, Shooter = true, ShooterInvincible = true }
local last = {}
local count = 0

remote.OnServerEvent:Connect(function(player, action, kind, pos)
	if not EconomyConfig.Admins[player.UserId] then return end
	if action == "Clear" then
		folder:ClearAllChildren()
		return
	end
	if action ~= "Spawn" or not KINDS[kind] or not U.isFiniteVector(pos) then return end
	if os.clock() - (last[player] or 0) < 0.15 or #folder:GetChildren() >= 60 then return end
	last[player] = os.clock()
	local ray = workspace:Raycast(pos + Vector3.new(0, 60, 0), Vector3.new(0, -200, 0), U.groundParams())
	if not ray then return end
	count += 1
	local m = template:Clone()
	m.Name = kind .. "Bot_" .. count
	local char = player.Character
	local look = char and char:GetPivot().Position or ray.Position + Vector3.new(0, 0, -1)
	local base = CFrame.new(ray.Position + Vector3.new(0, 3, 0))
	local flat = Vector3.new(look.X, base.Y, look.Z)
	if (flat - base.Position).Magnitude > 0.1 then base = CFrame.lookAt(base.Position, flat) end
	m:PivotTo(base)
	for _, d in ipairs(m:GetDescendants()) do if d:IsA("BasePart") then d.Anchored = true end end
	m:SetAttribute("UnitType", "Soldier")
	m:SetAttribute("TestBot", kind)
	if kind == "Invincible" or kind == "ShooterInvincible" then m:SetAttribute("Invincible", true) end
	CS:AddTag(m, "Enemy")
	m.Parent = folder
	if kind == "Shooter" or kind == "ShooterInvincible" then
		CS:AddTag(m, "EnemyShooter") -- EnemyShooterServer takes over (health, shooting, removal)
	else
		local h = m:FindFirstChildOfClass("Humanoid")
		if h then
			h.Died:Once(function() task.delay(3, function() if m.Parent then m:Destroy() end end) end)
		end
	end
end)
