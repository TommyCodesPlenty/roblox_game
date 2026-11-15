local Gun = {}
function Gun.Init(_, _, def)
	return {def = def, nextShotAt = def.firstShotDelay or def.interval, shots = 0}
end
function Gun.Step(sim, ball, state)
	local def = state.def
	while sim.time >= state.nextShotAt do
		local target = sim:Opponent(ball.side)
		local dx, dy = target.x - ball.x, target.y - ball.y
		local length = math.sqrt(dx * dx + dy * dy)
		if length < 1e-6 then dx, dy, length = 1, 0, 1 end
		dx, dy = dx / length, dy / length
		local critical = def.criticalChance and sim.rng:NextNumber() < def.criticalChance
		local radius = if critical then def.criticalRadius else def.projectileRadius
		local damage = if critical then def.criticalDamage else def.damage
		local text = def.projectileTexts and def.projectileTexts[state.shots % #def.projectileTexts + 1]
		if critical then text = def.criticalText end
		local count = def.projectileCount or 1
		for i = 1, count do
			local angle = if count == 1 then 0 else math.rad(def.spreadDegrees or 0) * ((i - 1) / (count - 1) - .5)
			local x, y = dx * math.cos(angle) - dy * math.sin(angle), dx * math.sin(angle) + dy * math.cos(angle)
			local distance = ball.radius + radius + .05
			sim:SpawnProjectile(ball.side, ball.x + x * distance, ball.y + y * distance, x, y, {
				radius = radius, damage = damage, speed = def.projectileSpeed, lifetime = def.projectileLifetime,
				bounces = if def.type == "CR6" then 1 else def.projectileBounces or 0,
				text = text, critical = critical, kind = if def.type == "CR6" then "football" else nil,
			})
		end
		state.shots += 1
		state.nextShotAt += def.interval
	end
end
function Gun.Snapshot(sim, _, state)
	return math.max(0, state.nextShotAt - sim.time)
end
return Gun
