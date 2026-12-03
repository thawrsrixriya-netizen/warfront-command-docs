-- PlayScreen (client, owner): the lobby's PLAY window in "tactical HUD" style (2026-12-03): dark navy, cyan
-- topographic contour lines over the country map (LobbyMapConfig), orange for the selected place and warnings.
-- Layout: top bar (MAP title, BACK). Left column: globe, radar and signal bars (decoration) + a live cursor readout
-- (grid square, elevation, land/sea). Centre: the map - land, contour lines (height = LobbyMapConfig.Mountains +
-- noise), sea depth lines, grid, rivers, roads, battlefield markers. Right column: TARGET AREA panel (name, status,
-- picture, info, 4-slot weather forecast) + NEXT. Click a marker -> orange line from the marker to the panel; NEXT
-- lights up for playable places. Animation: lines draw in when the screen opens, a scan line sweeps the map, and the
-- map + columns drift with the mouse.
-- API: local screen = PlayScreen.new(parentGui, onBack, onNext); screen.Open(); screen.Close(); screen.Selected()
-- onNext(location) runs when NEXT is pressed with a playable place selected.
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Map = require(ReplicatedStorage:WaitForChild("LobbyMapConfig"))

local rgb = Color3.fromRGB
local C = {
	Bg = rgb(6, 15, 23), BgB = rgb(10, 24, 35),
	Sea = rgb(8, 20, 30), Land = rgb(12, 33, 46),
	Contour = rgb(58, 176, 198), Coast = rgb(130, 230, 244), Depth = rgb(38, 104, 124),
	Grid = rgb(54, 136, 156), River = rgb(70, 140, 214), Road = rgb(110, 184, 200),
	Cyan = rgb(98, 216, 234), CyanDim = rgb(44, 108, 126),
	Orange = rgb(244, 112, 56), OrangeDim = rgb(140, 66, 38),
	Panel = rgb(8, 21, 31), PanelHi = rgb(15, 35, 49),
	Text = rgb(222, 244, 248), Muted = rgb(100, 138, 148), Ok = rgb(110, 230, 150),
}
local MONO = Enum.Font.Code
local LEFT, RIGHT, TOP, BOTTOM = 300, 400, 92, 78

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function tween(o, t, props, style)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
local function round(p)
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, p)
end
-- L-shaped corner marks around a frame
local function brackets(p, color, len, thick, out)
	out = out or 0
	for _, c in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
		local ax, ay = c[1], c[2]
		local px, py = ax == 0 and -out or out, ay == 0 and -out or out
		new("Frame", { AnchorPoint = Vector2.new(ax, ay), Position = UDim2.new(ax, px, ay, py), Size = UDim2.fromOffset(len, thick), BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 6 }, p)
		new("Frame", { AnchorPoint = Vector2.new(ax, ay), Position = UDim2.new(ax, px, ay, py), Size = UDim2.fromOffset(thick, len), BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 6 }, p)
	end
end
-- orange diagonal hatching inside a box
local function hatch(parent, props, color, transparency)
	props.BackgroundColor3 = props.BackgroundColor3 or color
	props.BackgroundTransparency = props.BackgroundTransparency or 0.85
	props.BorderSizePixel = 0
	props.ClipsDescendants = true
	local box = new("Frame", props, parent)
	for i = -4, 40 do
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, i * 9, 0.5, 0), Size = UDim2.new(0, 3, 4, 0), Rotation = 40, BackgroundColor3 = color, BackgroundTransparency = transparency or 0.1, BorderSizePixel = 0 }, box)
	end
	return box
end
-- one straight pixel line (a rotated thin Frame)
local function seg(parent, x1, y1, x2, y2, color, thick, transp)
	local dx, dy = x2 - x1, y2 - y1
	return new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2), Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + 1, thick), Rotation = math.deg(math.atan2(dy, dx)), BackgroundColor3 = color, BackgroundTransparency = transp, BorderSizePixel = 0 }, parent)
end
local function label(parent, props)
	props.BackgroundTransparency = 1
	props.Font = props.Font or MONO
	props.TextColor3 = props.TextColor3 or C.Cyan
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	return new("TextLabel", props, parent)
end
local function header(parent, y, text)
	label(parent, { Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 14), TextSize = 12, TextColor3 = C.Cyan, Text = text })
	new("Frame", { Position = UDim2.fromOffset(0, y + 16), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.CyanDim, BorderSizePixel = 0 }, parent)
	new("Frame", { Position = UDim2.fromOffset(0, y + 15), Size = UDim2.fromOffset(24, 3), BackgroundColor3 = C.Orange, BorderSizePixel = 0 }, parent)
end

---------------------------------------------------------------- height field (contour lines)
-- h > 0 on land (rises toward LobbyMapConfig.Mountains, plus noise), h < 0 in the sea (= -distance to the coast),
-- h = 0 exactly on the coastline. Sampled on a grid of ~13 px cells; marching squares turns it into lines.
local POLYS = { Map.Land }
for _, isl in ipairs(Map.Islands) do
	table.insert(POLYS, isl)
end
local function heightAt(x, y, asp)
	local inside, best = false, math.huge
	for _, poly in ipairs(POLYS) do
		local n, inP = #poly, false
		for k = 1, n do
			local a, b = poly[k], poly[k % n + 1]
			if (a[2] > y) ~= (b[2] > y) and x < a[1] + (y - a[2]) / (b[2] - a[2]) * (b[1] - a[1]) then
				inP = not inP
			end
			local ax, ay, dx, dy = a[1] * asp, a[2], (b[1] - a[1]) * asp, b[2] - a[2]
			local px, py = x * asp, y
			local t = math.clamp(((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy), 0, 1)
			local ex, ey = ax + dx * t - px, ay + dy * t - py
			local d = ex * ex + ey * ey
			if d < best then
				best = d
			end
		end
		if inP then
			inside = true
		end
	end
	local dist = math.sqrt(best)
	if not inside then
		return -dist
	end
	local h = 0.2 + 0.17 * math.noise(x * 5, y * 5, 0.37) + 0.08 * math.noise(x * 13, y * 13, 1.71)
	for _, mt in ipairs(Map.Mountains) do
		local ddx, ddy = (x - mt[1]) * asp, y - mt[2]
		h += (0.55 + mt[3] * 4) * math.exp(-(ddx * ddx + ddy * ddy) / (mt[3] * mt[3]))
	end
	local m = math.clamp(dist / 0.07, 0, 1)
	m = m * m * (3 - 2 * m)
	return dist * 0.8 + math.max(h, 0.02) * m
end

-- marching squares for one level; emit(x1, y1, x2, y2) in pixels
local function contour(field, nx, ny, sx, sy, level, emit)
	for j = 0, ny - 1 do
		local r0, r1 = field[j], field[j + 1]
		for i = 0, nx - 1 do
			local a, b, c, d = r0[i], r0[i + 1], r1[i + 1], r1[i] -- top-left, top-right, bottom-right, bottom-left
			local idx = (a > level and 8 or 0) + (b > level and 4 or 0) + (c > level and 2 or 0) + (d > level and 1 or 0)
			if idx ~= 0 and idx ~= 15 then
				local x0, y0 = i * sx, j * sy
				local tx, ty = x0 + (level - a) / (b - a) * sx, y0
				local rx, ry = x0 + sx, y0 + (level - b) / (c - b) * sy
				local bx, by = x0 + (level - d) / (c - d) * sx, y0 + sy
				local lx, ly = x0, y0 + (level - a) / (d - a) * sy
				if idx == 1 or idx == 14 then
					emit(lx, ly, bx, by)
				elseif idx == 2 or idx == 13 then
					emit(bx, by, rx, ry)
				elseif idx == 3 or idx == 12 then
					emit(lx, ly, rx, ry)
				elseif idx == 4 or idx == 11 then
					emit(tx, ty, rx, ry)
				elseif idx == 6 or idx == 9 then
					emit(tx, ty, bx, by)
				elseif idx == 7 or idx == 8 then
					emit(lx, ly, tx, ty)
				else -- saddles 5 / 10: decide with the cell centre
					local high = (a + b + c + d) / 4 > level
					if (idx == 5) == high then
						emit(lx, ly, tx, ty)
						emit(bx, by, rx, ry)
					else
						emit(tx, ty, rx, ry)
						emit(lx, ly, bx, by)
					end
				end
			end
		end
	end
end

local PlayScreen = {}

function PlayScreen.new(parentGui, onBack, onNext)
	local root = new("Frame", { Name = "PlayScreen", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false, ZIndex = 2 }, parentGui)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.BgB, C.Bg) }, root)

	------------------------------------------------------------ top bar: title + BACK
	local top = new("Frame", { Name = "TopBar", Size = UDim2.new(1, 0, 0, TOP), BackgroundTransparency = 1 }, root)
	label(top, { Name = "Title", Position = UDim2.fromOffset(24, 16), Size = UDim2.fromOffset(200, 40), Font = Enum.Font.GothamBlack, TextSize = 36, TextColor3 = C.Text, Text = Map.Title })
	label(top, { Name = "Sub", Position = UDim2.fromOffset(126, 22), Size = UDim2.fromOffset(500, 14), TextSize = 13, Text = "OPERATIONS MAP  //  THEATER: " .. string.gsub(Map.Country, " ", "") })
	label(top, { Name = "Sub2", Position = UDim2.fromOffset(126, 38), Size = UDim2.fromOffset(500, 14), TextSize = 12, TextColor3 = C.Muted, Text = "SELECT A BATTLEFIELD TO DEPLOY" })
	hatch(top, { Name = "Hatch", Position = UDim2.fromOffset(460, 30), Size = UDim2.fromOffset(120, 12) }, C.Orange, 0.15)
	new("Frame", { Name = "Rule", Position = UDim2.new(0, 24, 0, TOP - 14), Size = UDim2.new(1, -48, 0, 1), BackgroundColor3 = C.CyanDim, BorderSizePixel = 0 }, top)
	new("Frame", { Name = "RuleAccent", Position = UDim2.new(0, 24, 0, TOP - 15), Size = UDim2.fromOffset(90, 3), BackgroundColor3 = C.Cyan, BorderSizePixel = 0 }, top)
	local back = new("TextButton", { Name = "Back", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -24, 0, 18), Size = UDim2.fromOffset(150, 44), BackgroundColor3 = C.Panel, BorderSizePixel = 0, Font = Enum.Font.GothamBlack, TextSize = 20, TextColor3 = C.Text, Text = "BACK", AutoButtonColor = false, ZIndex = 5 }, root)
	local backStroke = new("UIStroke", { Color = C.Cyan, Thickness = 1, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, back)
	brackets(back, C.Cyan, 8, 2, 3)
	back.MouseEnter:Connect(function()
		tween(back, 0.12, { BackgroundColor3 = C.PanelHi })
		tween(backStroke, 0.12, { Transparency = 0, Thickness = 2 })
	end)
	back.MouseLeave:Connect(function()
		tween(back, 0.12, { BackgroundColor3 = C.Panel })
		tween(backStroke, 0.12, { Transparency = 0.3, Thickness = 1 })
	end)

	------------------------------------------------------------ the map viewport (centre)
	local view = new("TextButton", { Name = "Map", Text = "", AutoButtonColor = false, Position = UDim2.new(0, LEFT, 0, TOP), Size = UDim2.new(1, -(LEFT + RIGHT), 1, -(TOP + BOTTOM)), BackgroundColor3 = C.Sea, BorderSizePixel = 0, ClipsDescendants = true }, root)
	local world = new("Frame", { Name = "World", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1 }, view)
	-- land fill: scanline rows of a polygon (UI has no polygons), in scale
	local landLayer = new("Frame", { Name = "Land", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1 }, world)
	local ROWS = 300
	local function fillPolygon(poly)
		for r = 0, ROWS - 1 do
			local y = (r + 0.5) / ROWS
			local xs = {}
			for i = 1, #poly do
				local a, b = poly[i], poly[i % #poly + 1]
				if (a[2] <= y and b[2] > y) or (b[2] <= y and a[2] > y) then
					table.insert(xs, a[1] + (y - a[2]) / (b[2] - a[2]) * (b[1] - a[1]))
				end
			end
			table.sort(xs)
			for k = 1, #xs - 1, 2 do
				new("Frame", { Position = UDim2.fromScale(xs[k], r / ROWS), Size = UDim2.new(xs[k + 1] - xs[k], 0, 1 / ROWS, 1), BackgroundColor3 = C.Land, BorderSizePixel = 0 }, landLayer)
			end
		end
	end
	for _, poly in ipairs(POLYS) do
		fillPolygon(poly)
	end
	local contourLayer = new("Frame", { Name = "Contours", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, world)
	-- grid every 10 % with small + marks
	local grid = new("Frame", { Name = "Grid", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3 }, world)
	for i = 1, 9 do
		new("Frame", { Position = UDim2.fromScale(i / 10, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = C.Grid, BackgroundTransparency = 0.86, BorderSizePixel = 0 }, grid)
		new("Frame", { Position = UDim2.fromScale(0, i / 10), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.Grid, BackgroundTransparency = 0.86, BorderSizePixel = 0 }, grid)
		for j = 1, 9 do
			local p = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(i / 10, j / 10), Size = UDim2.fromOffset(9, 9), BackgroundTransparency = 1 }, grid)
			new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.Cyan, BackgroundTransparency = 0.35, BorderSizePixel = 0 }, p)
			new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = C.Cyan, BackgroundTransparency = 0.35, BorderSizePixel = 0 }, p)
		end
	end
	local lines = new("Frame", { Name = "Lines", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 4 }, world)
	label(world, { Name = "Country", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.30, 0.40), Size = UDim2.fromScale(0.42, 0.07), Font = Enum.Font.GothamBlack, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Cyan, TextTransparency = 0.82, Text = Map.Country, ZIndex = 5 })
	label(world, { Name = "Sea", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.84, 0.45), Size = UDim2.fromScale(0.28, 0.04), Font = Enum.Font.GothamBold, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Cyan, TextTransparency = 0.78, Text = Map.SeaName, ZIndex = 5 })

	-- scan line, cursor cross-hair and a soft vignette (on the viewport, not drifting)
	local scan = new("Frame", { Name = "Scan", AnchorPoint = Vector2.new(1, 0), Size = UDim2.new(0, 160, 1, 0), BackgroundColor3 = C.Cyan, BorderSizePixel = 0, ZIndex = 7 }, view)
	new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.85, 0.9), NumberSequenceKeypoint.new(1, 0.75) }) }, scan)
	new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 2, 1, 0), BackgroundColor3 = C.Coast, BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 7 }, scan)
	local crossX = new("Frame", { Name = "CrossX", Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.Cyan, BackgroundTransparency = 0.6, BorderSizePixel = 0, Visible = false, ZIndex = 8 }, view)
	local crossY = new("Frame", { Name = "CrossY", Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = C.Cyan, BackgroundTransparency = 0.6, BorderSizePixel = 0, Visible = false, ZIndex = 8 }, view)
	local vig = new("Frame", { Name = "Vignette", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 9 }, view)
	new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.12, 1), NumberSequenceKeypoint.new(0.88, 1), NumberSequenceKeypoint.new(1, 0.45) }) }, vig)

	-- frame around the map (outside the clip): thin edge, corner marks, coordinates
	local frameBox = new("Frame", { Name = "MapFrame", Position = view.Position, Size = view.Size, BackgroundTransparency = 1, ZIndex = 5 }, root)
	new("UIStroke", { Color = C.Cyan, Transparency = 0.6, Thickness = 1 }, frameBox)
	brackets(frameBox, C.Cyan, 18, 2, 4)
	for i = 1, 9 do
		label(frameBox, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(i / 10, 0, 1, 6), Size = UDim2.fromOffset(30, 12), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Muted, Text = string.format("%02d", i * 10) })
		label(frameBox, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0, -8, i / 10, 0), Size = UDim2.fromOffset(20, 12), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = C.Muted, Text = string.char(64 + i) })
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(i / 10, 0, 1, 0), Size = UDim2.fromOffset(1, 5), BackgroundColor3 = C.Cyan, BorderSizePixel = 0 }, frameBox)
		new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0, 0, i / 10, 0), Size = UDim2.fromOffset(5, 1), BackgroundColor3 = C.Cyan, BorderSizePixel = 0 }, frameBox)
	end
	hatch(frameBox, { Name = "HatchTL", Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 0.7 }, C.Orange, 0.2)

	-- bottom bar under the map
	local bottom = new("Frame", { Name = "BottomBar", Position = UDim2.new(0, LEFT, 1, -BOTTOM + 30), Size = UDim2.new(1, -(LEFT + RIGHT), 0, 30), BackgroundTransparency = 1 }, root)
	hatch(bottom, { Position = UDim2.fromOffset(0, 8), Size = UDim2.fromOffset(150, 10) }, C.Orange, 0.15)
	hatch(bottom, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 8), Size = UDim2.fromOffset(150, 10) }, C.Orange, 0.15)
	local bottomText = label(bottom, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 5), Size = UDim2.new(1, -340, 0, 16), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Text = "> SELECT A BATTLEFIELD" })

	------------------------------------------------------------ contour building (pixel lines; rebuilt on resize)
	local field, nx, ny, sx, sy
	local levelFrames = {} -- in draw order
	local buildToken = 0
	local built = false
	local SEA_LEVELS = { -0.11, -0.065, -0.03 }
	local function buildContours(animated)
		buildToken += 1
		local token = buildToken
		built = false
		contourLayer:ClearAllChildren()
		table.clear(levelFrames)
		local size = world.AbsoluteSize
		local W, H = size.X, size.Y
		if W < 50 or H < 50 then
			return
		end
		local cell = 13
		nx, ny = math.max(20, math.floor(W / cell)), math.max(12, math.floor(H / cell))
		sx, sy = W / nx, H / ny
		local asp = W / H
		field = {}
		for j = 0, ny do
			local row = {}
			for i = 0, nx do
				row[i] = heightAt(i / nx, j / ny, asp)
			end
			field[j] = row
			if j % 12 == 0 then
				task.wait()
				if token ~= buildToken then
					return
				end
			end
		end
		local levels = {}
		for _, l in ipairs(SEA_LEVELS) do
			table.insert(levels, { l, C.Depth, 1, 0.55 })
		end
		table.insert(levels, { 0, C.Coast, 2, 0 })
		local n = 0
		for l = 0.09, 2.2, 0.085 do
			n += 1
			local index = n % 4 == 0
			table.insert(levels, { l, C.Contour, index and 2 or 1, index and 0.25 or 0.55 })
		end
		for _, lv in ipairs(levels) do
			local f = new("Frame", { Name = "Level", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, contourLayer)
			contour(field, nx, ny, sx, sy, lv[1], function(x1, y1, x2, y2)
				seg(f, x1, y1, x2, y2, lv[2], lv[3], lv[4])
			end)
			table.insert(levelFrames, f)
			if animated then
				task.wait(0.03)
				if token ~= buildToken then
					return
				end
			end
		end
		built = true
	end
	-- reveal the existing contour levels one by one (draw-in on open)
	local function revealContours()
		if not built then
			return
		end
		for _, f in ipairs(levelFrames) do
			f.Visible = false
		end
		task.spawn(function()
			for _, f in ipairs(levelFrames) do
				if f.Parent then
					f.Visible = true
				end
				task.wait(0.04)
			end
		end)
	end

	-- rivers + roads (pixel lines)
	local byId = {}
	for _, loc in ipairs(Map.Locations) do
		byId[loc.Id] = loc
	end
	local function drawLines()
		lines:ClearAllChildren()
		local s = world.AbsoluteSize
		for _, river in ipairs(Map.Rivers) do
			for i = 1, #river - 1 do
				seg(lines, river[i][1] * s.X, river[i][2] * s.Y, river[i + 1][1] * s.X, river[i + 1][2] * s.Y, C.River, 2, 0.15)
			end
		end
		for _, road in ipairs(Map.Roads) do
			local a, b = byId[road[1]], byId[road[2]]
			if a and b then
				local ax, ay, bx, by = a.Pos[1] * s.X, a.Pos[2] * s.Y, b.Pos[1] * s.X, b.Pos[2] * s.Y
				local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
				local t = 0
				while t < len do
					local t2 = math.min(t + 7, len)
					seg(lines, ax + (bx - ax) * t / len, ay + (by - ay) * t / len, ax + (bx - ax) * t2 / len, ay + (by - ay) * t2 / len, C.Road, 1, 0.35)
					t += 12
				end
			end
		end
	end

	------------------------------------------------------------ markers
	local markers = new("Frame", { Name = "Markers", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 6 }, world)
	local selected
	local select -- forward
	local markerFrames = {}
	for _, loc in ipairs(Map.Locations) do
		local holder = new("TextButton", { Name = loc.Id, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(loc.Pos[1], -13, loc.Pos[2], 0), Size = UDim2.fromOffset(230, 34), BackgroundTransparency = 1, ZIndex = 6 }, markers)
		local box = new("Frame", { Name = "Box", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(13, 17), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = C.Sea, BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 6 }, holder)
		local stroke = new("UIStroke", { Color = loc.Playable and C.Cyan or C.Muted, Thickness = 2 }, box)
		local dot = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4, 4), BackgroundColor3 = loc.Playable and C.Cyan or C.Muted, BorderSizePixel = 0, ZIndex = 6 }, box)
		local ring = new("Frame", { Name = "Ring", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(13, 17), Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 1, Visible = false, ZIndex = 6 }, holder)
		new("UIStroke", { Color = C.Orange, Thickness = 1, Transparency = 0.2 }, ring)
		local name = label(holder, { Name = "Label", Position = UDim2.fromOffset(32, 4), Size = UDim2.new(1, -32, 0, 18), Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = loc.Playable and C.Text or C.Muted, TextStrokeTransparency = 0.5, Text = string.upper(loc.Name), ZIndex = 6 })
		label(holder, { Name = "Tag", Position = UDim2.fromOffset(32, 21), Size = UDim2.new(1, -32, 0, 12), TextSize = 11, TextColor3 = loc.Playable and C.Ok or C.OrangeDim, Text = loc.Playable and "[ AVAILABLE ]" or "[ LOCKED ]", ZIndex = 6 })
		markerFrames[loc.Id] = { Holder = holder, Box = box, Stroke = stroke, Dot = dot, Ring = ring, Label = name, Loc = loc }
		holder.MouseEnter:Connect(function()
			if selected ~= loc then
				stroke.Color = C.Text
			end
		end)
		holder.MouseLeave:Connect(function()
			if selected ~= loc then
				stroke.Color = loc.Playable and C.Cyan or C.Muted
			end
		end)
		holder.Activated:Connect(function()
			select(loc)
		end)
	end

	------------------------------------------------------------ left column: globe, radar, signal, cursor readout
	local left = new("Frame", { Name = "LeftColumn", Position = UDim2.new(0, 24, 0, TOP), Size = UDim2.new(0, LEFT - 64, 1, -(TOP + BOTTOM)), BackgroundTransparency = 1 }, root)
	header(left, 0, "THEATER")
	local globe = new("Frame", { Name = "Globe", Position = UDim2.fromOffset(0, 28), Size = UDim2.fromOffset(110, 110), BackgroundColor3 = C.Panel, BorderSizePixel = 0 }, left)
	round(globe)
	new("UIStroke", { Color = C.Cyan, Thickness = 1.5, Transparency = 0.1 }, globe)
	local meridians = {}
	for k = 1, 3 do
		local m = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 1), BackgroundTransparency = 1 }, globe)
		round(m)
		new("UIStroke", { Color = C.Cyan, Thickness = 1, Transparency = 0.45 }, m)
		meridians[k] = m
	end
	for _, yy in ipairs({ 0.3, 0.5, 0.7 }) do
		local w = yy == 0.5 and 1 or 0.92
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, yy), Size = UDim2.new(w, 0, 0, 1), BackgroundColor3 = C.Cyan, BackgroundTransparency = 0.55, BorderSizePixel = 0 }, globe)
	end
	local globeDot = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.62, 0.36), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = C.Orange, BorderSizePixel = 0 }, globe)
	round(globeDot)
	label(left, { Position = UDim2.fromOffset(124, 40), Size = UDim2.fromOffset(120, 14), TextSize = 12, TextColor3 = C.Muted, Text = "REGION" })
	label(left, { Position = UDim2.fromOffset(124, 56), Size = UDim2.fromOffset(120, 18), Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = C.Text, Text = string.gsub(Map.Country, " ", "") })
	label(left, { Position = UDim2.fromOffset(124, 82), Size = UDim2.fromOffset(120, 14), TextSize = 12, TextColor3 = C.Muted, Text = "BATTLEFIELDS" })
	local playable = 0
	for _, loc in ipairs(Map.Locations) do
		if loc.Playable then
			playable += 1
		end
	end
	label(left, { Position = UDim2.fromOffset(124, 98), Size = UDim2.fromOffset(120, 18), Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = C.Text, Text = string.format("%d / %d OPEN", playable, #Map.Locations) })

	header(left, 156, "SECTOR SCAN")
	local radar = new("Frame", { Name = "Radar", Position = UDim2.fromOffset(0, 184), Size = UDim2.fromOffset(130, 130), BackgroundColor3 = C.Panel, BorderSizePixel = 0, ClipsDescendants = true }, left)
	round(radar)
	new("UIStroke", { Color = C.Cyan, Thickness = 1.5, Transparency = 0.1 }, radar)
	for _, s in ipairs({ 0.66, 0.33 }) do
		local r = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(s, s), BackgroundTransparency = 1 }, radar)
		round(r)
		new("UIStroke", { Color = C.Cyan, Thickness = 1, Transparency = 0.6 }, r)
	end
	new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.Cyan, BackgroundTransparency = 0.7, BorderSizePixel = 0 }, radar)
	new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = C.Cyan, BackgroundTransparency = 0.7, BorderSizePixel = 0 }, radar)
	local sweep = new("Frame", { Name = "Sweep", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = C.Cyan, BorderSizePixel = 0 }, radar)
	new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 1), NumberSequenceKeypoint.new(0.501, 0.6), NumberSequenceKeypoint.new(1, 0) }) }, sweep)
	-- blips = the battlefields, placed like on the map
	local blips = {}
	for _, loc in ipairs(Map.Locations) do
		local b = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.12 + loc.Pos[1] * 0.9, 0.08 + loc.Pos[2] * 0.85), Size = UDim2.fromOffset(5, 5), BackgroundColor3 = loc.Playable and C.Orange or C.Cyan, BackgroundTransparency = 0.6, BorderSizePixel = 0 }, radar)
		round(b)
		table.insert(blips, b)
	end
	label(left, { Position = UDim2.fromOffset(142, 196), Size = UDim2.fromOffset(110, 14), TextSize = 12, TextColor3 = C.Muted, Text = "SWEEP" })
	local sweepText = label(left, { Position = UDim2.fromOffset(142, 212), Size = UDim2.fromOffset(110, 18), Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = C.Text, Text = "000\u{00B0}" })
	label(left, { Position = UDim2.fromOffset(142, 238), Size = UDim2.fromOffset(110, 14), TextSize = 12, TextColor3 = C.Muted, Text = "CONTACTS" })
	label(left, { Position = UDim2.fromOffset(142, 254), Size = UDim2.fromOffset(110, 18), Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = C.Text, Text = tostring(#Map.Locations) })

	header(left, 330, "SIGNAL")
	local barsBox = new("Frame", { Name = "Signal", Position = UDim2.fromOffset(0, 356), Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1 }, left)
	local bars = {}
	for i = 1, 16 do
		bars[i] = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new((i - 1) / 16, 0, 1, 0), Size = UDim2.new(1 / 16, -3, 0.5, 0), BackgroundColor3 = i % 5 == 0 and C.Orange or C.Cyan, BackgroundTransparency = 0.25, BorderSizePixel = 0 }, barsBox)
	end

	header(left, 412, "CURSOR")
	local readGrid = label(left, { Position = UDim2.fromOffset(0, 438), Size = UDim2.new(1, 0, 0, 16), TextSize = 14, TextColor3 = C.Text, Text = "GRID     --" })
	local readElev = label(left, { Position = UDim2.fromOffset(0, 456), Size = UDim2.new(1, 0, 0, 16), TextSize = 14, TextColor3 = C.Text, Text = "ELEV     --" })
	local readType = label(left, { Position = UDim2.fromOffset(0, 474), Size = UDim2.new(1, 0, 0, 16), TextSize = 14, TextColor3 = C.Text, Text = "TERRAIN  --" })

	------------------------------------------------------------ right column: TARGET AREA panel + NEXT
	local right = new("Frame", { Name = "RightColumn", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -24, 0, TOP), Size = UDim2.new(0, RIGHT - 64, 1, -(TOP + BOTTOM) + 30), BackgroundTransparency = 1 }, root)
	local panel = new("Frame", { Name = "Panel", Size = UDim2.new(1, 0, 1, -122), BackgroundColor3 = C.Panel, BackgroundTransparency = 0.05, BorderSizePixel = 0, ClipsDescendants = true }, right)
	new("UIStroke", { Color = C.Cyan, Thickness = 1, Transparency = 0.45 }, panel)
	local pHead = new("Frame", { Name = "Head", Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.PanelHi, BorderSizePixel = 0 }, panel)
	hatch(pHead, { Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(36, 30), BackgroundTransparency = 0.6 }, C.Orange, 0.2)
	label(pHead, { Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -56, 1, 0), TextSize = 13, Text = "TARGET AREA" })
	local pCode = label(pHead, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.fromOffset(120, 30), TextSize = 12, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Right, Text = "--" })
	local pBody = new("Frame", { Name = "Body", Position = UDim2.fromOffset(14, 40), Size = UDim2.new(1, -28, 1, -50), BackgroundTransparency = 1 }, panel)
	local pName = label(pBody, { Name = "Name", Size = UDim2.new(1, 0, 0, 28), Font = Enum.Font.GothamBlack, TextSize = 24, TextColor3 = C.Text, TextTruncate = Enum.TextTruncate.AtEnd })
	local chip = new("Frame", { Name = "Status", Position = UDim2.fromOffset(0, 32), Size = UDim2.fromOffset(170, 20), BackgroundColor3 = C.Ok, BackgroundTransparency = 0.8, BorderSizePixel = 0 }, pBody)
	local chipStroke = new("UIStroke", { Color = C.Ok, Thickness = 1 }, chip)
	local chipText = label(chip, { Size = UDim2.fromScale(1, 1), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Ok, Text = "" })
	local picture = new("ImageLabel", { Name = "Picture", Position = UDim2.fromOffset(0, 62), Size = UDim2.new(1, 0, 0, 150), BackgroundColor3 = C.Bg, BorderSizePixel = 0, Image = "", ScaleType = Enum.ScaleType.Crop }, pBody)
	new("UIStroke", { Color = C.CyanDim, Thickness = 1 }, picture)
	brackets(picture, C.Cyan, 12, 2, 0)
	local noPic = label(picture, { Size = UDim2.fromScale(1, 1), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Muted, Text = "[ NO IMAGE ]" })
	local pInfo = label(pBody, { Name = "Info", Position = UDim2.fromOffset(0, 220), Size = UDim2.new(1, 0, 0, 46), Font = Enum.Font.Gotham, TextSize = 13, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Muted })
	header(pBody, 272, "WEATHER FORECAST")
	local slots = {}
	for i, w in ipairs(Map.WeatherSlots) do
		local slot = new("Frame", { Name = w.Key, Position = UDim2.new((i - 1) / 4, i == 1 and 0 or 3, 0, 298), Size = UDim2.new(0.25, -4, 0, 70), BackgroundColor3 = C.PanelHi, BorderSizePixel = 0 }, pBody)
		local st = new("UIStroke", { Color = C.Cyan, Thickness = 1, Transparency = 0.5 }, slot)
		local icon = label(slot, { Name = "Icon", Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 34), Font = Enum.Font.GothamBold, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Text, Text = w.Icon })
		local lbl = label(slot, { Name = "Label", Position = UDim2.new(0, 0, 1, -24), Size = UDim2.new(1, 0, 0, 18), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Text, Text = w.Label })
		slots[w.Key] = { Frame = slot, Stroke = st, Icon = icon, Label = lbl }
	end
	local empty = label(panel, { Name = "Empty", Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 1, -30), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Muted, Text = "NO AREA SELECTED\n\nCLICK A MARKER ON THE MAP" })

	local nextBtn = new("TextButton", { Name = "Next", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 104), BackgroundColor3 = C.Panel, BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = 5 }, right)
	local nextStroke = new("UIStroke", { Color = C.Cyan, Thickness = 1, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, nextBtn)
	brackets(nextBtn, C.Cyan, 12, 2, 4)
	local nextScale = new("UIScale", {}, nextBtn)
	local nextText = label(nextBtn, { Name = "Label", Size = UDim2.new(1, 0, 1, -18), Font = Enum.Font.GothamBlack, TextSize = 40, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Muted, Text = "NEXT  \u{00BB}", ZIndex = 5 })
	local nextHint = label(nextBtn, { Name = "Hint", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, 0, 0, 14), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Muted, Text = "SELECT A BATTLEFIELD", ZIndex = 5 })
	local function setNext(enabled)
		nextBtn:SetAttribute("Enabled", enabled)
		nextBtn.BackgroundColor3 = enabled and C.Orange or C.Panel
		nextText.TextColor3 = enabled and C.Bg or C.Muted
		nextStroke.Color = enabled and C.Orange or C.Cyan
		nextStroke.Transparency = enabled and 0 or 0.6
		nextHint.TextColor3 = enabled and C.Bg or C.Muted
		nextHint.Text = enabled and "DEPLOY TO SQUAD SETUP" or (selected and "LOCKED - COMING SOON" or "SELECT A BATTLEFIELD")
		bottomText.Text = enabled and ("> TARGET LOCKED: " .. string.upper(selected.Name)) or (selected and "> AREA LOCKED - COMING SOON" or "> SELECT A BATTLEFIELD")
		bottomText.TextColor3 = enabled and C.Orange or C.Cyan
	end
	nextBtn.MouseEnter:Connect(function()
		tween(nextScale, 0.14, { Scale = nextBtn:GetAttribute("Enabled") and 1.04 or 1 })
	end)
	nextBtn.MouseLeave:Connect(function()
		tween(nextScale, 0.14, { Scale = 1 })
	end)
	nextBtn.Activated:Connect(function()
		if nextBtn:GetAttribute("Enabled") and selected and onNext then
			onNext(selected)
		end
	end)

	-- orange line from the selected marker to the panel
	local link = new("Frame", { Name = "Link", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.Orange, BorderSizePixel = 0, Visible = false, ZIndex = 6 }, root)
	local linkEnd = new("Frame", { Name = "LinkEnd", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = C.Orange, BorderSizePixel = 0, Visible = false, ZIndex = 6 }, root)
	local function placeLink()
		if not selected or not root.Visible then
			link.Visible, linkEnd.Visible = false, false
			return
		end
		local mf = markerFrames[selected.Id]
		local a = mf.Box.AbsolutePosition + mf.Box.AbsoluteSize / 2 - root.AbsolutePosition
		local b = Vector2.new(panel.AbsolutePosition.X - root.AbsolutePosition.X, panel.AbsolutePosition.Y - root.AbsolutePosition.Y + 15)
		local d = b - a
		link.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
		link.Size = UDim2.fromOffset(d.Magnitude, 2)
		link.Rotation = math.deg(math.atan2(d.Y, d.X))
		linkEnd.Position = UDim2.fromOffset(b.X, b.Y)
		link.Visible, linkEnd.Visible = true, true
	end

	------------------------------------------------------------ selection
	function select(loc)
		selected = loc
		for id, mf in pairs(markerFrames) do
			local on = loc and id == loc.Id
			local base = mf.Loc.Playable and C.Cyan or C.Muted
			mf.Stroke.Color = on and C.Orange or base
			mf.Dot.BackgroundColor3 = on and C.Orange or base
			mf.Box.Size = on and UDim2.fromOffset(20, 20) or UDim2.fromOffset(16, 16)
			mf.Ring.Visible = on
			mf.Label.TextColor3 = on and C.Orange or (mf.Loc.Playable and C.Text or C.Muted)
		end
		empty.Visible = loc == nil
		pBody.Visible = loc ~= nil
		if loc then
			pName.Text = string.upper(loc.Name)
			pCode.Text = string.format("%s-%02d", string.char(65 + math.clamp(math.floor(loc.Pos[2] * 10), 0, 9)), math.floor(loc.Pos[1] * 100))
			local col = loc.Playable and C.Ok or C.Orange
			chipText.Text = loc.Playable and "AVAILABLE" or "LOCKED - COMING SOON"
			chipText.TextColor3, chipStroke.Color, chip.BackgroundColor3 = col, col, col
			picture.Image = loc.Image or ""
			noPic.Visible = (loc.Image or "") == ""
			pInfo.Text = loc.Info or "No intel yet."
			for _, w in ipairs(Map.WeatherSlots) do
				local s = slots[w.Key]
				local yes = loc.Weather and loc.Weather[w.Key] == true
				s.Frame.BackgroundTransparency = yes and 0 or 0.7
				s.Icon.TextTransparency = yes and 0 or 0.75
				s.Label.TextTransparency = yes and 0 or 0.6
				s.Stroke.Transparency = yes and 0.2 or 0.85
				s.Stroke.Color = yes and C.Cyan or C.CyanDim
			end
		end
		setNext(loc ~= nil and loc.Playable == true)
	end

	view.Activated:Connect(function()
		select(nil) -- click empty map = clear selection
	end)
	back.Activated:Connect(function()
		if onBack then
			onBack()
		end
	end)
	local resizeToken = 0
	world:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		resizeToken += 1
		local t = resizeToken
		task.delay(0.3, function()
			if t == resizeToken and root.Visible then
				drawLines()
				task.spawn(buildContours, false)
			end
		end)
	end)

	------------------------------------------------------------ per-frame animation (only while open)
	local LEFT_POS, RIGHT_POS = left.Position, right.Position
	local mx, my = 0, 0
	local conn
	local openedAt = 0
	local function step(dt)
		local t = os.clock()
		local vp = workspace.CurrentCamera.ViewportSize
		local m = UserInputService:GetMouseLocation()
		local inset = root.AbsolutePosition
		local tx = math.clamp(m.X / math.max(vp.X, 1) * 2 - 1, -1, 1)
		local ty = math.clamp(m.Y / math.max(vp.Y, 1) * 2 - 1, -1, 1)
		local a = 1 - math.exp(-dt * 4)
		mx += (tx - mx) * a
		my += (ty - my) * a
		-- drift: the map more, the columns less (columns slide in for the first 0.4 s)
		world.Position = UDim2.fromOffset(-mx * 12, -my * 8)
		local intro = math.clamp((t - openedAt) / 0.4, 0, 1)
		intro = 1 - (1 - intro) ^ 3
		left.Position = LEFT_POS + UDim2.fromOffset(-mx * 4 - (1 - intro) * 80, -my * 3)
		right.Position = RIGHT_POS + UDim2.fromOffset(-mx * 4 + (1 - intro) * 80, -my * 3)
		-- scan line: left -> right every 6 s
		local s = ((t - openedAt) % 6) / 6
		scan.Position = UDim2.new(s * 1.25, 0, 0, 0)
		-- globe turns, radar sweeps, signal bars move
		for k, mer in ipairs(meridians) do
			mer.Size = UDim2.fromScale(math.abs(math.cos(t * 0.6 + k * math.pi / 3)), 1)
		end
		globeDot.Position = UDim2.fromScale(0.5 + 0.3 * math.sin(t * 0.6 + 0.9), 0.36)
		globeDot.Visible = math.cos(t * 0.6 + 0.9) > 0
		local ang = (t * 70) % 360
		sweep.Rotation = ang
		sweepText.Text = string.format("%03d\u{00B0}", math.floor(ang))
		for i, b in ipairs(blips) do
			local p = b.Position
			local bAng = math.deg(math.atan2(p.Y.Scale - 0.5, p.X.Scale - 0.5)) % 360
			local diff = (ang - bAng) % 360
			b.BackgroundTransparency = 0.1 + math.clamp(diff / 200, 0, 0.8)
		end
		for i, bar in ipairs(bars) do
			bar.Size = UDim2.new(1 / 16, -3, 0.25 + 0.7 * math.abs(math.noise(i * 0.37, t * 0.9)) * 1.6, 0)
		end
		-- selected marker ring pulses
		if selected then
			local r = markerFrames[selected.Id].Ring
			local p = (t * 1.2) % 1
			r.Size = UDim2.fromOffset(22 + p * 22, 22 + p * 22)
			r.UIStroke.Transparency = p
		end
		-- cursor readout + cross-hair
		local vpos, vsize = view.AbsolutePosition, view.AbsoluteSize
		local lx, ly = m.X - inset.X - (vpos.X - inset.X), m.Y - inset.Y - (vpos.Y - inset.Y)
		local inside = lx >= 0 and ly >= 0 and lx <= vsize.X and ly <= vsize.Y
		crossX.Visible, crossY.Visible = inside, inside
		if inside then
			crossX.Position = UDim2.fromOffset(0, ly)
			crossY.Position = UDim2.fromOffset(lx, 0)
			local wx = (lx - world.Position.X.Offset) / math.max(world.AbsoluteSize.X, 1)
			local wy = (ly - world.Position.Y.Offset) / math.max(world.AbsoluteSize.Y, 1)
			readGrid.Text = string.format("GRID     %s-%02d", string.char(65 + math.clamp(math.floor(wy * 10), 0, 9)), math.clamp(math.floor(wx * 100), 0, 99))
			if field and nx then
				local i = math.clamp(math.floor(wx * nx + 0.5), 0, nx)
				local j = math.clamp(math.floor(wy * ny + 0.5), 0, ny)
				local h = field[j] and field[j][i] or 0
				readElev.Text = h > 0 and string.format("ELEV     %d M", math.floor(h * 650)) or "ELEV     0 M"
				readType.Text = h > 0 and "TERRAIN  LAND" or "TERRAIN  SEA"
			end
		else
			readGrid.Text, readElev.Text, readType.Text = "GRID     --", "ELEV     --", "TERRAIN  --"
		end
		placeLink()
	end

	local screen = {}
	function screen.Open()
		root.Visible = true
		openedAt = os.clock()
		if conn then
			conn:Disconnect()
		end
		conn = RunService.RenderStepped:Connect(step)
		-- draw-in: grid + lines appear, contour levels appear one by one
		grid.Visible = false
		task.delay(0.15, function()
			grid.Visible = true
		end)
		task.defer(function()
			drawLines()
			select(selected)
			if not built and not field then
				buildContours(true)
			else
				revealContours()
			end
		end)
	end
	function screen.Close()
		root.Visible = false
		if conn then
			conn:Disconnect()
			conn = nil
		end
		link.Visible, linkEnd.Visible = false, false
	end
	function screen.Selected()
		return selected
	end
	select(nil)
	return screen
end

return PlayScreen
