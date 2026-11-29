-- ServerScriptService.WarServer.SandbagService  (ModuleScript, OWNER)
-- Makes the map's sandbags (BaseParts named DefenseConfig.Sandbag.PartName) into walls with health.
-- Bags that touch each other form one wall. A wall shows a health bar once damaged and falls apart at 0.
-- Cover rule: a shot is blocked when its line passes a bag of a wall and the target is at most
-- CoverDistance behind that bag. The bags themselves are low, so this rule replaces a height check.
--   SandbagService.init()
--   SandbagService.coverBetween(fromPos, targetPos) -> wall, hitPosition | nil
--   SandbagService.damage(wall, amount)
--   SandbagService.Broken  (event: wallId)
local Debris = game:GetService("Debris")
local C = require(game.ReplicatedStorage.DefenseConfig).Sandbag

local S = {}
local walls = {}
local folder
local broken = Instance.new("BindableEvent")
S.Broken = broken.Event

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

local function makeMarker(w)
	local p = Instance.new("Part")
	p.Name = "SandbagWall" .. w.Id
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency, p.Size = 1, Vector3.one * 0.2
	p.Position = w.Top + Vector3.new(0, 1.6, 0)
	p:SetAttribute("Health", w.Health)
	p:SetAttribute("MaxHealth", w.Max)
	p:SetAttribute("Bags", #w.Bags)
	local g = Instance.new("BillboardGui")
	g.Name = "Health" g.Size = UDim2.fromOffset(46, 6) g.AlwaysOnTop = true g.MaxDistance = 180 g.Enabled = false
	g.Parent = p
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1) bg.BackgroundColor3 = Color3.fromRGB(22, 22, 22) bg.BorderSizePixel = 0 bg.Parent = g
	local stroke = Instance.new("UIStroke") stroke.Color = Color3.new(0, 0, 0) stroke.Thickness = 1 stroke.Parent = bg
	local fill = Instance.new("Frame")
	fill.Name = "Fill" fill.Size = UDim2.fromScale(1, 1) fill.BackgroundColor3 = Color3.fromRGB(214, 180, 110)
	fill.BorderSizePixel = 0 fill.Parent = bg
	p.Parent = folder
	w.Marker, w.Gui, w.Fill = p, g, fill
end

function S.init()
	if folder then return end
	folder = workspace:FindFirstChild("Defenses") or Instance.new("Folder")
	folder.Name = "Defenses"
	folder.Parent = workspace
	local bags = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == C.PartName then table.insert(bags, d) end
	end
	local parent = {}
	local function find(i)
		while parent[i] ~= i do parent[i] = parent[parent[i]] i = parent[i] end
		return i
	end
	for i = 1, #bags do parent[i] = i end
	for i = 1, #bags do
		local a = bags[i].Position
		for j = i + 1, #bags do
			if (a - bags[j].Position).Magnitude <= C.LinkDistance then parent[find(i)] = find(j) end
		end
	end
	local groups = {}
	for i = 1, #bags do
		local r = find(i)
		groups[r] = groups[r] or {}
		table.insert(groups[r], bags[i])
	end
	for _, list in pairs(groups) do
		local sum, top = Vector3.zero, -math.huge
		for _, b in ipairs(list) do sum += b.Position top = math.max(top, b.Position.Y) end
		local center = sum / #list
		local radius = 0
		for _, b in ipairs(list) do radius = math.max(radius, flat(b.Position - center).Magnitude) end
		local hp = math.max(C.MinHealth, #list * C.HealthPerBag)
		local w = { Id = #walls + 1, Bags = list, Center = center, Radius = radius + 1,
			Top = Vector3.new(center.X, top, center.Z), Health = hp, Max = hp }
		table.insert(walls, w)
		for _, b in ipairs(list) do b:SetAttribute("SandbagWall", w.Id) end
		makeMarker(w)
	end
end

function S.walls() return walls end

function S.coverBetween(from, to)
	local s = flat(to - from)
	local L2 = s:Dot(s)
	if L2 < 1 then return nil end
	local L = math.sqrt(L2)
	local best, bestT, bestBag = nil, -1, nil
	for _, w in ipairs(walls) do
		if not w.Broken then
			local rc = flat(w.Center - from)
			local tc = math.clamp(rc:Dot(s) / L2, 0, 1)
			if (rc - s * tc).Magnitude <= w.Radius + C.BagHitRadius and (1 - tc) * L <= C.CoverDistance + w.Radius then
				for _, b in ipairs(w.Bags) do
					if b.Parent then
						local rel = flat(b.Position - from)
						local t = rel:Dot(s) / L2
						if t > 0 and t < 1 and t > bestT then
							local behind = (1 - t) * L
							if behind <= C.CoverDistance and behind >= 0.2
								and (rel - s * t).Magnitude <= C.BagHitRadius
								and math.abs(b.Position.Y - to.Y) <= C.CoverHeight then
								best, bestT, bestBag = w, t, b
							end
						end
					end
				end
			end
		end
	end
	if best then return best, bestBag.Position end
	return nil
end

function S.breakWall(w)
	if w.Broken then return end
	w.Broken = true
	if w.Marker then w.Marker:Destroy() end
	local rng = Random.new()
	for _, b in ipairs(w.Bags) do
		if b.Parent then
			b.Anchored = false
			b.CanCollide = true
			b.CanQuery = false
			b.AssemblyLinearVelocity = Vector3.new(rng:NextNumber(-6, 6), rng:NextNumber(6, 12), rng:NextNumber(-6, 6))
			Debris:AddItem(b, C.BreakCleanup)
		end
	end
	broken:Fire(w.Id)
end

function S.damage(w, amount)
	if not w or w.Broken or type(amount) ~= "number" or amount ~= amount or amount <= 0 then return end
	w.Health = math.max(0, w.Health - amount)
	w.Marker:SetAttribute("Health", w.Health)
	w.Fill.Size = UDim2.fromScale(w.Health / w.Max, 1)
	w.Gui.Enabled = w.Health < w.Max
	if w.Health <= 0 then S.breakWall(w) end
end

return S
