-- StarterPlayerScripts.BotTestButtons (OWNER, admins only, 2026-12-03): test buttons above "SHOOT DOWN (TEST)".
-- Press a button, then click the ground to place that bot (keep clicking to place more); X / Esc / right click or
-- the same button again stops. Server: BotTestServer.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local EconomyConfig = require(RS:WaitForChild("EconomyConfig"))
local player = Players.LocalPlayer
if not EconomyConfig.Admins[player.UserId] then return end
local Client = RS:WaitForChild("WarClient")
local InputMode = require(Client:WaitForChild("InputMode"))
local Aim = require(Client:WaitForChild("Aim"))
local remote = RS:WaitForChild("Remotes"):WaitForChild("BotTest")
local MODE = "BotTestPlace"

local gui = Instance.new("ScreenGui")
gui.Name = "BotTest"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local ON, OFF = Color3.fromRGB(176, 154, 96), Color3.fromRGB(30, 34, 42)
local buttons = {}
local current = nil

local function setCurrent(kind)
	current = kind
	for k, b in pairs(buttons) do
		b.BackgroundColor3 = (k == kind) and ON or OFF
	end
end

local list = {
	{ "Normal", "BOT: NORMAL" },
	{ "Invincible", "BOT: INVINCIBLE" },
	{ "Shooter", "BOT: SHOOTER" },
	{ "ShooterInvincible", "BOT: SHOOTER INVINCIBLE" },
}
for i, def in ipairs(list) do
	local b = Instance.new("TextButton")
	b.Name = def[1]
	b.AnchorPoint = Vector2.new(0, 1)
	-- the SHOOT DOWN (TEST) button sits at y = -108 (32 tall); stack upwards above it
	b.Position = UDim2.new(0, 16, 1, -108 - 36 * (#list - i + 1))
	b.Size = UDim2.fromOffset(200, 32)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 12
	b.TextColor3 = Color3.new(1, 1, 1)
	b.BackgroundColor3 = OFF
	b.Text = def[2]
	b.Parent = gui
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromRGB(70, 78, 92)
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = b
	buttons[def[1]] = b
	b.Activated:Connect(function()
		InputMode.blockClicks(0.25)
		if current == def[1] then
			InputMode.exit(MODE)
			return
		end
		InputMode.enter(MODE, function() setCurrent(nil) end)
		setCurrent(def[1])
	end)
end

-- CLEAR: removes every test bot (top of the stack)
do
	local b = Instance.new("TextButton")
	b.Name = "ClearBots"
	b.AnchorPoint = Vector2.new(0, 1)
	b.Position = UDim2.new(0, 16, 1, -108 - 36 * (#list + 1))
	b.Size = UDim2.fromOffset(200, 32)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 12
	b.TextColor3 = Color3.new(1, 1, 1)
	b.BackgroundColor3 = Color3.fromRGB(150, 45, 40)
	b.Text = "CLEAR ALL TEST BOTS"
	b.Parent = gui
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	b.Activated:Connect(function()
		InputMode.blockClicks(0.25)
		remote:FireServer("Clear")
	end)
end

-- hidden while the lobby is open
local function updateVisible() gui.Enabled = player:GetAttribute("InLobby") ~= true end
updateVisible()
player:GetAttributeChangedSignal("InLobby"):Connect(updateVisible)

UIS.InputBegan:Connect(function(input, processed)
	if InputMode.get() ~= MODE or InputMode.isTyping() then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 and not processed then
		if InputMode.clicksBlocked() then return end
		local pos = Aim.groundHit()
		if pos and current then remote:FireServer("Spawn", current, pos) end
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.X or input.KeyCode == Enum.KeyCode.Escape then
		InputMode.exit(MODE)
	end
end)
