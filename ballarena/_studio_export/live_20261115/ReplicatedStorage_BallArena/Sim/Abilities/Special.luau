local Special = {}
function Special.Init(_, _, def)
	return {def = def, phase = 1, zones = {}, nextTick = 0, nextHit = 0, angle = 0}
end
function Special.Wall(sim, ball, state, wall, x, y)
	if state.def.type ~= "Zone" then return end
	local previous = state.pending
	local opposite = {left = "right", right = "left", top = "bottom", bottom = "top"}
	if previous and opposite[previous.wall] == wall then
		local half = state.def.minThickness / 2
		table.insert(state.zones, {
			x1 = math.max(-sim.halfW, math.min(x, previous.x) - half),
			x2 = math.min(sim.halfW, math.max(x, previous.x) + half),
			y1 = math.max(-sim.halfH, math.min(y, previous.y) - half),
			y2 = math.min(sim.halfH, math.max(y, previous.y) + half),
			expires = sim.time + state.def.duration,
		})
		state.pending = nil
	else
		state.pending = {wall = wall, x = x, y = y}
	end
end
function Special.Step(sim, ball, state, dt, pending)
	local def = state.def
	if def.type == "Zone" then
		for i = #state.zones, 1, -1 do
			if state.zones[i].expires <= sim.time then table.remove(state.zones, i) end
		end
		if sim.time < state.nextTick then return end
		state.nextTick = sim.time + def.tick
		local target = sim:Opponent(ball.side)
		for _, zone in state.zones do
			local x = math.clamp(target.x, zone.x1, zone.x2)
			local y = math.clamp(target.y, zone.y1, zone.y2)
			if (target.x-x)^2 + (target.y-y)^2 <= target.radius^2 then
				sim:QueueDamage(pending, target.side, def.dps * def.tick, "zone", target.x, target.y)
			end
		end
	elseif def.type == "Bat" then
		local target = sim:Opponent(ball.side)
		local aim = math.atan2(target.y-ball.y, target.x-ball.x)
		local difference = math.atan2(math.sin(aim-state.angle), math.cos(aim-state.angle))
		state.angle += math.clamp(difference, -def.turnSpeed * dt, def.turnSpeed * dt)
		local angle = state.angle + math.sin(sim.time / def.cycle * math.pi * 2) * math.rad(def.arc) / 2
		local dx, dy = math.cos(angle), math.sin(angle)
		local x, y = ball.x + dx * def.pivotOffset, ball.y + dy * def.pivotOffset
		state.bat = {x, y, x + dx * def.length, y + dy * def.length}
		local t = math.clamp(((target.x-x)*dx+(target.y-y)*dy) / def.length, 0, 1)
		if (target.x-x-dx*def.length*t)^2+(target.y-y-dy*def.length*t)^2 <= (target.radius+def.radius)^2 and sim.time >= state.nextHit then
			sim:QueueDamage(pending, target.side, def.damage, "bat", target.x, target.y)
			state.nextHit = sim.time + def.cooldown
		end
	end
end
function Special.Damaged(sim, _, state)
	if state.def.type == "Verity" and state.phase < #state.def.phases and sim.rng:NextNumber() < state.def.chance then
		state.phase += 1
	end
end
function Special.Snapshot(_, _, state)
	if state.def.type == "Verity" then return state.phase end
	if state.def.type == "Bat" then return state.bat end
	return {zones = state.zones, pending = state.pending}
end
return Special
