--[[
	Gun ability: every `interval` seconds (first shot after `firstShotDelay`), fire one
	projectile in a straight line at the opponent's CURRENT position. No homing.
	Projectiles vanish on a hit, on touching a wall, or after `projectileLifetime`.

	Ability module contract (any new ability follows the same shape):
		Init(sim, ball, def) -> state         called once when the round's sim is created
		Step(sim, ball, state, dt, pendingDamage)  called every fixed step before movement
		Snapshot(sim, ball, state) -> any     optional extra data sent to clients for effects
]]

local Gun = {}

function Gun.Init(_sim, _ball, def)
	return {
		def = def,
		nextShotAt = def.firstShotDelay,
		lastShotAt = -math.huge,
		shots = 0,
	}
end

function Gun.Step(sim, ball, state, _dt, _pendingDamage)
	local def = state.def
	-- `while` so a long server hitch can't silently skip a shot
	while sim.time >= state.nextShotAt - 1e-9 do
		local target = sim:Opponent(ball.side)
		local dx, dy = target.x - ball.x, target.y - ball.y
		local m = math.sqrt(dx * dx + dy * dy)
		if m < 1e-6 then
			dx, dy, m = 1, 0, 1
		end
		dx, dy = dx / m, dy / m
		-- Spawn just outside the ball's surface, at the gun's muzzle
		local spawnDist = ball.radius + def.projectileRadius + 0.05
		sim:SpawnProjectile(ball.side, ball.x + dx * spawnDist, ball.y + dy * spawnDist, dx, dy, {
			speed = def.projectileSpeed,
			radius = def.projectileRadius,
			damage = def.damage,
			lifetime = def.projectileLifetime,
		})
		state.shots += 1
		state.lastShotAt = state.nextShotAt
		state.nextShotAt += def.interval
	end
end

-- Sent to clients: seconds until the next shot (drives the reload animation).
function Gun.Snapshot(sim, _ball, state)
	return math.max(0, state.nextShotAt - sim.time)
end

return Gun
