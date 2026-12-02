-- StarterPlayerScripts.HuntControls (client, OWNER, 2026-12-02)
-- Adds "H  Hunt" to the BMP / T-72 and INFANTRY command menus (left column). Toggles HUNT mode for the selected
-- units (server: WarServer.HuntService). Key H does the same while one of those menus is open.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local Panel = require(RS:WaitForChild("WarClient"):WaitForChild("UnitCommandPanel"))
local InputMode = require(RS.WarClient:WaitForChild("InputMode"))
local remote = RS:WaitForChild("Remotes"):WaitForChild("HuntCommand")
local SAND = Color3.fromRGB(214, 192, 130)

local function slotsOf(attr)
	local set = {}
	for n in tostring(player:GetAttribute(attr) or ""):gmatch("%d+") do set[tonumber(n)] = true end
	return set
end

local function selected()
	local list = {}
	local tanks = workspace:FindFirstChild("CommandTanks")
	local tankSlots = slotsOf("BMPVisionSelectedSlots")
	if tanks then
		for _, m in ipairs(tanks:GetChildren()) do
			if m:GetAttribute("OwnerUserId") == player.UserId and tankSlots[m:GetAttribute("TankSlot")] and m:GetAttribute("VehicleType") ~= "BM21" then
				table.insert(list, m)
			end
		end
	end
	local inf = workspace:FindFirstChild("CommandInfantry")
	local infSlots = slotsOf("InfantrySelectedSlots")
	if inf then
		local seen = {}
		for _, m in ipairs(inf:GetChildren()) do
			local slot = m:GetAttribute("InfantrySlot")
			if m:GetAttribute("OwnerUserId") == player.UserId and infSlots[slot] and not seen[slot] then
				seen[slot] = true
				table.insert(list, m) -- one soldier per squad; the server sets the whole squad
			end
		end
	end
	return list
end

local function allHunting(list)
	if #list == 0 then return false end
	for _, m in ipairs(list) do
		if not m:GetAttribute("Hunting") then return false end
	end
	return true
end

local function toggle()
	local list = selected()
	if #list == 0 then return end
	remote:FireServer("Set", list, not allHunting(list))
end

local buttons = {}
local function hook(menu)
	if buttons[menu] then return end
	local b = Panel.addButton(menu, "H  Hunt", function()
		InputMode.blockClicks(0.25)
		toggle()
	end, 5000)
	b.Name = "Hunt"
	buttons[menu] = b
end

local function scan()
	local gui = player.PlayerGui:FindFirstChild("UnitCommandPanel")
	if not gui then return end
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("Frame") and (d.Name == "BMPCommands" or d.Name == "InfantryCommands") then hook(d) end
	end
end
task.spawn(function()
	while true do
		scan()
		task.wait(1)
	end
end)

RunService.RenderStepped:Connect(function()
	local list
	for menu, b in pairs(buttons) do
		if menu.Visible then
			list = list or selected()
			local on = allHunting(list)
			b.Text = on and "H  Hunt: ON" or "H  Hunt"
			b.TextColor3 = on and SAND or Color3.fromRGB(236, 239, 244)
			local stroke = b:FindFirstChildOfClass("UIStroke")
			if stroke then stroke.Color = on and SAND or Color3.fromRGB(70, 78, 92) end
		end
	end
end)

UIS.InputBegan:Connect(function(input, processed)
	if processed or InputMode.isTyping() or input.KeyCode ~= Enum.KeyCode.H then return end
	for menu in pairs(buttons) do
		if menu.Visible then toggle() return end
	end
end)
