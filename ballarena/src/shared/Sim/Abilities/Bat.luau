local B = {}
local function geometry(b, s, time)
	local angle = s.aim + math.sin(time * 2 * math.pi / s.def.cycle) * math.rad(s.def.arc) / 2
	local px, py = b.x + math.cos(s.aim) * s.def.pivotOffset, b.y + math.sin(s.aim) * s.def.pivotOffset
	return { px, py, px + math.cos(angle) * s.def.length, py + math.sin(angle) * s.def.length }
end
local function dist(x, y, g)
	local dx, dy = g[3] - g[1], g[4] - g[2]
	local u = math.clamp(((x - g[1]) * dx + (y - g[2]) * dy) / (dx * dx + dy * dy), 0, 1)
	return math.sqrt((x - g[1] - u * dx) ^ 2 + (y - g[2] - u * dy) ^ 2)
end
function B.Init(sim, b, def)
	local t = sim:Opponent(b.side)
	return { def = def, aim = math.atan2(t.y - b.y, t.x - b.x), nextHit = 0 }
end
function B.Step() end
function B.AfterMove(sim, b, s, dt, damage, previous, time)
	local target = sim:Opponent(b.side)
	local old = s.geom or geometry(b, s, time - dt)
	local wanted = math.atan2(target.y - b.y, target.x - b.x)
	local diff = (wanted - s.aim + math.pi) % (2 * math.pi) - math.pi
	s.aim += math.clamp(diff, -s.def.turnSpeed * dt, s.def.turnSpeed * dt)
	local g = geometry(b, s, time)
	s.geom = g
	if sim.time < s.nextHit then
		return
	end
	local tx, ty = previous[target.side][1], previous[target.side][2]
	-- Sweep the moving capsule and moving target. Sample spacing <= .12 stud;
	-- radius inflation by that bound conservatively covers the continuous path.
	local travel = math.max(
		math.sqrt((g[1] - old[1]) ^ 2 + (g[2] - old[2]) ^ 2),
		math.sqrt((g[3] - old[3]) ^ 2 + (g[4] - old[4]) ^ 2)
	) + math.sqrt((target.x - tx) ^ 2 + (target.y - ty) ^ 2)
	local n = math.max(1, math.ceil(travel / 0.12))
	for i = 0, n do
		local u = i / n
		local f = {}
		for k = 1, 4 do
			f[k] = old[k] + (g[k] - old[k]) * u
		end
		if
			dist(tx + (target.x - tx) * u, ty + (target.y - ty) * u, f)
			<= target.radius + s.def.radius + 0.12
		then
			sim:QueueDamage(damage, target.side, s.def.damage, "bat", target.x, target.y)
			s.nextHit = sim.time + s.def.cooldown
			break
		end
	end
end
function B.Snapshot(sim, b, s)
	return s.geom or geometry(b, s, sim.time)
end
return B
