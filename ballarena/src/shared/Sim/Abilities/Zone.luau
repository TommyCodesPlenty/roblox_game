local Z = {}
function Z.Init(_, _, def)
	return { def = def, pending = nil, nextTick = def.tick, zones = {} }
end
function Z.Wall(sim, b, s, wall, x, y)
	local p = s.pending
	if
		p
		and (
			(p.wall == "left" and wall == "right")
			or (p.wall == "right" and wall == "left")
			or (p.wall == "top" and wall == "bottom")
			or (p.wall == "bottom" and wall == "top")
		)
	then
		local d = s.def
		local cx, cy = (p.x + x) / 2, (p.y + y) / 2
		local w, h = math.max(d.minThickness, math.abs(p.x - x)), math.max(d.minThickness, math.abs(p.y - y))
		w = math.min(w, d.maxWidth or sim.halfW * 2)
		h = math.min(h, d.maxHeight or sim.halfH * 2)
		cx = math.clamp(cx, -sim.halfW + w / 2, sim.halfW - w / 2)
		cy = math.clamp(cy, -sim.halfH + h / 2, sim.halfH - h / 2)
		table.insert(s.zones, {
			x1 = cx - w / 2,
			y1 = cy - h / 2,
			x2 = cx + w / 2,
			y2 = cy + h / 2,
			expires = sim.time + d.duration,
		})
	end
	s.pending = { wall = wall, x = x, y = y }
end
function Z.Step(sim, b, s, dt, damage)
	for i = #s.zones, 1, -1 do
		if sim.time >= s.zones[i].expires then
			table.remove(s.zones, i)
		end
	end
	while sim.time >= s.nextTick - 1e-9 do
		local t = sim:Opponent(b.side)
		local count = 0
		for _, z in s.zones do
			if t.x >= z.x1 and t.x <= z.x2 and t.y >= z.y1 and t.y <= z.y2 then
				count += 1
			end
		end
		local amount = count * s.def.dps * s.def.tick
		if amount > 0 then
			sim:QueueDamage(damage, t.side, amount, "zone", t.x, t.y)
		end
		s.nextTick += s.def.tick
	end
end
function Z.Snapshot(_, _, s)
	return { pending = s.pending, zones = s.zones }
end
return Z
