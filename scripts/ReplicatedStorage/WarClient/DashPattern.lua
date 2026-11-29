-- WarClient.DashPattern (client, OWNER): dashed ground lines. Vision cones are dashed; weapon ranges stay solid.
--   phase = DashPattern.each(a, b, phase, draw) -- calls draw(p, q) for each dash between a and b.
--   Pass the returned phase to the next segment so a curved line (arc) keeps one even dash rhythm.
local M = { Dash = 3, Gap = 2.5 } -- studs

function M.each(a, b, phase, draw)
	local len = (b - a).Magnitude
	if len < 1e-3 then return phase end
	local dir = (b - a) / len
	local period = M.Dash + M.Gap
	phase = phase % period
	local t = 0
	while t < len - 1e-4 do
		local inDash = phase < M.Dash - 1e-6
		local left = (inDash and M.Dash or period) - phase
		local step = math.min(left, len - t)
		if inDash then draw(a + dir * t, a + dir * (t + step)) end
		t += step
		phase = (phase + step) % period
	end
	return phase
end

return M
