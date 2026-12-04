-- LobbyModelsServer (server, owner): copies the unit templates into ReplicatedStorage.LobbyModels at server start, so
-- the lobby SQUAD screen (client) can show them as 3D models in its ViewportFrames. Display copies only: scripts and
-- sounds removed, every part anchored. The templates themselves (ServerStorage, the friend's) are not changed.
-- Map: lobby item Id (LobbyItemsConfig) -> template name in ServerStorage. Add a line when a unit gets a lobby card.
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MAP = {
	BMP = "CommandTankTemplate",
	Infantry = "CommandInfantryTemplate",
	T72 = "CommandT72Template",
	BM21 = "CommandBM21Template",
}

local folder = ReplicatedStorage:FindFirstChild("LobbyModels") or Instance.new("Folder")
folder.Name = "LobbyModels"
for id, templateName in pairs(MAP) do
	local template = ServerStorage:FindFirstChild(templateName)
	if template and not folder:FindFirstChild(id) then
		local copy = template:Clone()
		copy.Name = id
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
		copy.Parent = folder
	elseif not template then
		warn("[LobbyModelsServer] template missing: " .. templateName)
	end
end
folder.Parent = ReplicatedStorage
