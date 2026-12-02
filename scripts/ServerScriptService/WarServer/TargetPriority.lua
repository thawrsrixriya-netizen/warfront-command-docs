-- WarServer.TargetPriority (server, OWNER, 2026-12-02): one target rule for every unit.
--   1. Enemies INSIDE the centre base (Workspace.MatchPoints.CenterBase footprint) come first, then the nearest.
--   2. Keep the current target (no switching every frame = no hesitation) while it is alive, in range and the
--      shot is clear, even if it walked out of our sight cones; drop it only for an enemy inside the base.
--   3. A new target must be seen by our team now, or have been seen in the last MemorySeconds (enemies that just
--      walked past a unit's sight cone are still shot at).
--   TargetPriority.choose(currentModel, fromPos, entries, canShoot(entry), canKeep(entry)) -> entry | nil
--     entries = EnemyRegistry.all(false) entries ({Model, Position}); canShoot / canKeep do the unit's own
--     range / arc / line-of-fire checks (canShoot should also check TargetPriority.known(model)).
local RunService = game:GetService("RunService")
local Registry = require(game.ReplicatedStorage.WarShared.EnemyRegistry)
local Vision = require(script.Parent.VisionService)
local M = {}
M.MemorySeconds = 5

local lastSeen = setmetatable({}, { __mode = "k" })
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.2 then return end
	acc = 0
	local now = os.clock()
	for _, e in ipairs(Registry.all(false)) do
		if Vision.isVisible(e.Model, "Player") then lastSeen[e.Model] = now end
	end
end)

function M.known(model)
	if Vision.isVisible(model, "Player") then return true end
	local t = lastSeen[model]
	return t ~= nil and os.clock() - t <= M.MemorySeconds
end

function M.inBase(pos)
	local points = workspace:FindFirstChild("MatchPoints")
	local base = points and points:FindFirstChild("CenterBase")
	if not (base and base:IsA("BasePart")) then return false end
	local p = base.CFrame:PointToObjectSpace(pos)
	return math.abs(p.X) <= base.Size.X / 2 and math.abs(p.Z) <= base.Size.Z / 2
end

local function flat(a, b)
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

function M.choose(currentModel, from, entries, canShoot, canKeep)
	local ranked, current = {}, nil
	for _, e in ipairs(entries) do
		if e.Model == currentModel then current = e end
		table.insert(ranked, { E = e, Base = M.inBase(e.Position), D = flat(e.Position, from) })
	end
	table.sort(ranked, function(a, b)
		if a.Base ~= b.Base then return a.Base end
		return a.D < b.D
	end)
	if current and canKeep(current) then
		if M.inBase(current.Position) then return current end
		for _, r in ipairs(ranked) do
			if not r.Base then break end
			if r.E ~= current and canShoot(r.E) then return r.E end
		end
		return current
	end
	for _, r in ipairs(ranked) do
		if canShoot(r.E) then return r.E end
	end
	return nil
end

return M
