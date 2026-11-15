local C = {}
function C.Init(_, _, def)
	return { def = def, nextShotAt = def.interval, lastShotAt = -100 }
end
function C.Step(sim, b, s)
	if sim.time < s.nextShotAt - 1e-9 then
		return
	end
	local t = sim:Opponent(b.side)
	local dx, dy = sim:AimAt(b.x, b.y, t, s.def.projectileSpeed, s.def.lead)
	local p = sim:SpawnProjectile(b.side, b.x, b.y, dx, dy, {
		speed = s.def.projectileSpeed,
		radius = s.def.projectileRadius,
		damage = s.def.damage,
		lifetime = s.def.projectileLifetime,
	})
	p.bounces = 1
	p.kind = "football"
	s.lastShotAt = sim.time
	s.nextShotAt += s.def.interval
end
function C.Snapshot(sim, _, s)
	return { kick = math.max(0, 1 - (sim.time - s.lastShotAt) / 0.25) }
end
return C
