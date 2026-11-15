--[[
	Gun ability: every `interval` seconds (first shot after `firstShotDelay`), fire one
	projectile in a straight line at where the opponent is heading (see CombatSim:AimAt).
	No homing: once fired, a shot never turns. `lead` (0 to 1, default 1) is how much of
	the opponent's movement the gun allows for.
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
		local dx, dy = sim:AimAt(ball.x, ball.y, target, def.projectileSpeed, def.lead)
		local critical = def.criticalChance and sim.rng:NextNumber() < def.criticalChance
		local radius = if critical then def.criticalRadius else def.projectileRadius
		local damage = if critical then def.criticalDamage else def.damage
		local text = def.projectileTexts and def.projectileTexts[state.shots % #def.projectileTexts + 1]
		if critical then
			text = def.criticalText
		end
		local spawnDist = ball.radius + radius + 0.05
		local count = def.projectileCount or 1
		local spread = math.rad(def.spreadDegrees or 0)
		for i = 1, count do
			local angle = if count == 1 then 0 else spread * ((i - 1) / (count - 1) - 0.5)
			local cos, sin = math.cos(angle), math.sin(angle)
			local x, y = dx * cos - dy * sin, dx * sin + dy * cos
			sim:SpawnProjectile(ball.side, ball.x + x * spawnDist, ball.y + y * spawnDist, x, y, {
				speed = def.projectileSpeed,
				radius = radius,
				damage = damage,
				text = text,
				critical = critical == true,
				bounces = def.projectileBounces or 0,
				lifetime = def.projectileLifetime,
			})
		end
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
