-- ReplicatedStorage.WarShared.DefensePlacementCheck  (ModuleScript, OWNER; client + server)
-- One rule for where a defence may stand, used by the placing preview and by the server.
--   fit(position, yaw, size, exclude) -> CFrame (standing on the ground) | nil, reason
local M = {}

function M.fit(position, yaw, size, exclude)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(position + Vector3.new(0, 8, 0), Vector3.new(0, -20, 0), params)
	if not hit or hit.Normal.Y < 0.85 then
		return nil, "Choose flat ground"
	end
	if hit.Instance:GetAttribute("SandbagWall") then
		return nil, "Something is in the way"
	end
	local cf = CFrame.new(hit.Position + Vector3.new(0, size.Y / 2, 0)) * CFrame.Angles(0, yaw, 0)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local list = table.clone(exclude)
	table.insert(list, hit.Instance)
	op.FilterDescendantsInstances = list
	op.RespectCanCollide = true
	local box = Vector3.new(size.X * 0.9, math.max(size.Y - 0.5, 0.5), size.Z * 0.9)
	if #workspace:GetPartBoundsInBox(cf * CFrame.new(0, 0.35, 0), box, op) > 0 then
		return nil, "Something is in the way"
	end
	return cf
end

return M
