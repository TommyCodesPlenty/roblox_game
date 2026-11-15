--[[
	CombatSim: the 2D fight between two balls, run by the server at a fixed step.

	Pure Luau with no Roblox APIs, so the same code runs every arena and can be tested
	outside Studio. Everything is in arena-local X/Y; the arena's origin turns it into
	world space only for drawing.

	Rules it enforces:
	  * No gravity. Both balls move at the same speed (rising slowly over the round, see
	    Config.Combat.SpeedRampPerSecond) and bounce off the 4 walls and each other.
	  * Walls never deal damage.
	  * Impact damage happens once per collision encounter: the balls must separate (and a
	    short per-pair cooldown must pass) before they can hit again.
	  * Both balls deal their impact damage in the same step (Default vs Heavy hurts both).
	  * All damage in a step is applied before anyone is checked for defeat, so a
	    simultaneous knockout is a draw.
	  * Moves are split into small substeps and projectiles use swept tests, so fast
	    objects cannot pass through each other or the walls.

	Usage:
		local sim = CombatSim.new({
			combat = Config.Combat, abilities = AbilityRegistry,
			balls = { { def = BallDefs.Default, dirX = 1, dirY = 0 }, { def = ..., dirX = -1, dirY = 0 } },
		})
		sim:Step(Config.Combat.FixedStep) -- call repeatedly
		if sim.finished then print(sim.outcome) end -- 1, 2 or "draw"
]]

export type Ball = {
	side: number,
	def: any,
	x: number,
	y: number,
	vx: number,
	vy: number,
	radius: number,
	health: number,
	maxHealth: number,
	abilityState: any,
}

export type Projectile = {
	id: number,
	owner: number,
	x: number,
	y: number,
	vx: number,
	vy: number,
	radius: number,
	damage: number,
	age: number,
	lifetime: number,
}

local CombatSim = {}
CombatSim.__index = CombatSim

local function normalize(x: number, y: number): (number, number)
	local m = math.sqrt(x * x + y * y)
	if m < 1e-9 or m ~= m then
		return 1, 0
	end
	return x / m, y / m
end
CombatSim.Normalize = normalize

function CombatSim.new(params)
	local combat = params.combat
	local self = setmetatable({}, CombatSim)
	self.combat = combat
	self.abilities = params.abilities or {}
	self.time = 0
	self.rng = params.rng or Random.new()
	self.halfW = combat.FieldWidth / 2
	self.halfH = combat.FieldHeight / 2
	self.speed = combat.BallSpeed
	self.finished = false
	self.outcome = nil -- 1, 2 or "draw"
	self.nextProjectileId = 0
	self.projectiles = {} :: { Projectile }
	self.events = {} -- hits/shots since the last DrainEvents() (for client effects)
	self.pair = { touching = false, cooldownUntil = -math.huge }

	self.balls = {} :: { Ball }
	for side = 1, 2 do
		local entry = params.balls[side]
		local def = entry.def
		local start = combat.StartPositions[side]
		local dx, dy = normalize(entry.dirX, entry.dirY)
		local ball: Ball = {
			side = side,
			def = def,
			x = start.x,
			y = start.y,
			vx = dx * self.speed,
			vy = dy * self.speed,
			radius = combat.BallRadius,
			health = def.maxHealth,
			maxHealth = def.maxHealth,
			abilityState = nil,
		}
		self.balls[side] = ball
	end
	for side = 1, 2 do
		local ball = self.balls[side]
		local ability = ball.def.ability
		if ability then
			local module = self.abilities[ability.type]
			if module then
				ball.abilityState = module.Init(self, ball, ability)
			else
				warn(`[CombatSim] no ability module for type "{ability.type}"`)
			end
		end
	end
	return self
end

function CombatSim:Opponent(side: number): Ball
	return self.balls[3 - side]
end

function CombatSim:QueueDamage(pending, side, amount, source, x, y)
	if amount <= 0 then
		return
	end
	pending[side] += amount
	table.insert(self.events, { kind = "hit", source = source, side = side, damage = amount, x = x, y = y })
end
function CombatSim:Impact(ball)
	local a = ball.def.ability
	return if a and a.type == "Verity" then a.phases[ball.abilityState.phase] else ball.def.impactDamage
end
-- Impact damage for the collision that just happened: a ball that drove straight into
-- the other hits harder than one that was caught from the side.
function CombatSim:_impactNow(ball)
	local glance = self.combat.ImpactGlance
	local direct = self.combat.ImpactDirect
	local base = self:Impact(ball)
	if not glance or not direct or not self.facing then
		return base
	end
	return base * (glance + (direct - glance) * self.facing[ball.side])
end
--[[
	Used by shooting abilities: the direction to fire in so that a straight shot meets
	the target where it is GOING to be, not where it is now. It follows the target's
	current direction, including bounces off the walls. The shot still flies straight
	(no homing), so a bump between the balls or a late turn can make it miss.
	`lead` scales the prediction: 1 = full, 0 = aim at where the target is now
	(default: Config.Combat.ShotLead).
]]
function CombatSim:AimAt(fromX: number, fromY: number, target: Ball, shotSpeed: number, lead: number?)
	local amount = lead or self.combat.ShotLead or 1
	local limitX, limitY = self.halfW - target.radius, self.halfH - target.radius
	-- Reflects a coordinate back into the field, like a ball bouncing between two walls
	local function fold(value: number, limit: number): number
		if limit <= 0 then
			return 0
		end
		local span = limit * 4
		local v = (value + limit) % span
		if v > limit * 2 then
			v = span - v
		end
		return v - limit
	end
	local px, py = target.x, target.y
	local t = math.sqrt((px - fromX) ^ 2 + (py - fromY) ^ 2) / shotSpeed
	for _ = 1, 4 do
		px = fold(target.x + target.vx * t * amount, limitX)
		py = fold(target.y + target.vy * t * amount, limitY)
		t = math.sqrt((px - fromX) ^ 2 + (py - fromY) ^ 2) / shotSpeed
	end
	return normalize(px - fromX, py - fromY)
end

-- Used by abilities: spawns a projectile that flies in a straight line.
function CombatSim:SpawnProjectile(owner: number, x: number, y: number, dirX: number, dirY: number, opts)
	local dx, dy = normalize(dirX, dirY)
	self.nextProjectileId += 1
	local p: Projectile = {
		id = self.nextProjectileId,
		owner = owner,
		x = x,
		y = y,
		vx = dx * opts.speed,
		vy = dy * opts.speed,
		radius = opts.radius,
		damage = opts.damage,
		age = 0,
		lifetime = opts.lifetime,
		text = opts.text,
		critical = opts.critical,
		bounces = opts.bounces or 0,
	}
	table.insert(self.projectiles, p)
	table.insert(self.events, { kind = "shot", side = owner, id = p.id, x = x, y = y })
	return p
end

-- Keeps a ball inside the field and reflects it off any wall it touches.
function CombatSim:_bounceWalls(ball: Ball)
	local r = ball.radius
	local wall, x, y
	if ball.x < -self.halfW + r and ball.vx < 0 then
		wall = "left"
		x = -self.halfW
		y = ball.y
	elseif ball.x > self.halfW - r and ball.vx > 0 then
		wall = "right"
		x = self.halfW
		y = ball.y
	elseif ball.y < -self.halfH + r and ball.vy < 0 then
		wall = "bottom"
		x = ball.x
		y = -self.halfH
	elseif ball.y > self.halfH - r and ball.vy > 0 then
		wall = "top"
		x = ball.x
		y = self.halfH
	end
	if wall then
		local a = ball.def.ability
		local m = a and self.abilities[a.type]
		if m and m.Wall then
			m.Wall(
				self,
				ball,
				ball.abilityState,
				wall,
				math.clamp(x, -self.halfW, self.halfW),
				math.clamp(y, -self.halfH, self.halfH)
			)
		end
	end
	local minX, maxX = -self.halfW + r, self.halfW - r
	local minY, maxY = -self.halfH + r, self.halfH - r
	if ball.x < minX then
		ball.x = minX + (minX - ball.x)
		ball.vx = math.abs(ball.vx)
	elseif ball.x > maxX then
		ball.x = maxX - (ball.x - maxX)
		ball.vx = -math.abs(ball.vx)
	end
	if ball.y < minY then
		ball.y = minY + (minY - ball.y)
		ball.vy = math.abs(ball.vy)
	elseif ball.y > maxY then
		ball.y = maxY - (ball.y - maxY)
		ball.vy = -math.abs(ball.vy)
	end
	-- Safety clamp in case a reflection overshot the far side
	ball.x = math.clamp(ball.x, minX, maxX)
	ball.y = math.clamp(ball.y, minY, maxY)
end

-- Resolves overlap between the two balls. Returns true if they are in contact.
function CombatSim:_collideBalls(): boolean
	local a, b = self.balls[1], self.balls[2]
	local dx, dy = b.x - a.x, b.y - a.y
	local dist = math.sqrt(dx * dx + dy * dy)
	local minDist = a.radius + b.radius
	if dist >= minDist then
		return false
	end
	local nx, ny
	if dist < 1e-6 then
		nx, ny = 1, 0 -- exactly on top of each other: push apart horizontally
	else
		nx, ny = dx / dist, dy / dist
	end
	-- Separate so they just touch (equal mass: each moves half)
	local overlap = minDist - dist
	a.x -= nx * overlap / 2
	a.y -= ny * overlap / 2
	b.x += nx * overlap / 2
	b.y += ny * overlap / 2

	-- Elastic bounce between equal masses: swap the velocity components along the normal,
	-- but only if they are moving towards each other.
	-- How squarely each ball was driving into the other (1 = straight at it, 0 = it
	-- was moving sideways or away and got hit). Used for the impact damage.
	local speedA = math.sqrt(a.vx * a.vx + a.vy * a.vy)
	local speedB = math.sqrt(b.vx * b.vx + b.vy * b.vy)
	self.facing = {
		if speedA > 1e-6 then math.max(0, (a.vx * nx + a.vy * ny) / speedA) else 0,
		if speedB > 1e-6 then math.max(0, -(b.vx * nx + b.vy * ny) / speedB) else 0,
	}
	local relative = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny
	if relative < 0 then
		local aN = a.vx * nx + a.vy * ny
		local bN = b.vx * nx + b.vy * ny
		a.vx += (bN - aN) * nx
		a.vy += (bN - aN) * ny
		b.vx += (aN - bN) * nx
		b.vy += (aN - bN) * ny
	end
	-- Constant speed: keep the new direction, restore the speed.
	for _, ball in { a, b } do
		local ux, uy = ball.vx, ball.vy
		if ux * ux + uy * uy < 1e-9 then
			-- Head-on swap of opposite velocities can't zero out, but be safe
			ux, uy = (ball == a) and -nx or nx, (ball == a) and -ny or ny
		end
		local mx, my = normalize(ux, uy)
		ball.vx, ball.vy = mx * self.speed, my * self.speed
	end
	-- Walls might push them back together next substep; that's fine (still one encounter).
	self:_bounceWalls(a)
	self:_bounceWalls(b)
	return true
end

-- Swept circle test: does a point moving from (x0,y0) by (mx,my) pass within `r` of (cx,cy)?
-- Returns the fraction t in [0,1] of first contact, or nil.
local function sweepHit(x0, y0, mx, my, cx, cy, r): number?
	local fx, fy = x0 - cx, y0 - cy
	local c = fx * fx + fy * fy - r * r
	if c <= 0 then
		return 0 -- already overlapping
	end
	local a = mx * mx + my * my
	if a < 1e-12 then
		return nil
	end
	local b = 2 * (fx * mx + fy * my)
	local disc = b * b - 4 * a * c
	if disc < 0 then
		return nil
	end
	local t = (-b - math.sqrt(disc)) / (2 * a)
	if t >= 0 and t <= 1 then
		return t
	end
	return nil
end
CombatSim.SweepHit = sweepHit

function CombatSim:_stepProjectiles(dt, pending)
	local survivors = {}
	for _, p in self.projectiles do
		local remaining = math.min(dt, p.lifetime - p.age)
		local alive = remaining > 0
		local elapsed = 0
		for _ = 1, 4 do
			if not alive or remaining <= 1e-9 then
				break
			end
			local w, h = self.halfW - p.radius, self.halfH - p.radius
			local tx = if p.vx > 0 then (w - p.x) / p.vx elseif p.vx < 0 then (-w - p.x) / p.vx else math.huge
			local ty = if p.vy > 0 then (h - p.y) / p.vy elseif p.vy < 0 then (-h - p.y) / p.vy else math.huge
			local wallTime = math.max(0, math.min(tx, ty))
			local span = math.min(remaining, wallTime)
			local target = self.balls[3 - p.owner]
			-- Relative sweep against the target's start/end positions for this fixed step.
			local ox, oy = target.oldX or target.x, target.oldY or target.y
			local tvx, tvy = (target.x - ox) / dt, (target.y - oy) / dt
			local cx, cy = ox + tvx * elapsed, oy + tvy * elapsed
			local hit =
				sweepHit(p.x, p.y, (p.vx - tvx) * span, (p.vy - tvy) * span, cx, cy, target.radius + p.radius)
			if hit then
				self:QueueDamage(
					pending,
					target.side,
					p.damage,
					"projectile",
					p.x + p.vx * span * hit,
					p.y + p.vy * span * hit
				)
				alive = false
				break
			end
			p.x += p.vx * span
			p.y += p.vy * span
			p.age += span
			elapsed += span
			remaining -= span
			if wallTime <= span + 1e-9 then
				if (p.bounces or 0) <= 0 then
					alive = false
					break
				end
				p.bounces -= 1
				if math.abs(tx - wallTime) < 1e-8 then
					p.vx = -p.vx
				end
				if math.abs(ty - wallTime) < 1e-8 then
					p.vy = -p.vy
				end
				p.x = math.clamp(p.x, -w, w)
				p.y = math.clamp(p.y, -h, h)
			end
		end
		if alive and p.age < p.lifetime - 1e-9 then
			table.insert(survivors, p)
		end
	end
	self.projectiles = survivors
end

-- Advances the fight by dt seconds (call with Config.Combat.FixedStep).
function CombatSim:Step(dt: number)
	if self.finished then
		return
	end
	self.time += dt
	local pendingDamage = { 0, 0 }
	local eventStart = #self.events
	for _, b in self.balls do
		b.oldX = b.x
		b.oldY = b.y
	end

	-- 1. Abilities (gun timers etc.)
	for side = 1, 2 do
		local ball = self.balls[side]
		local ability = ball.def.ability
		if ability and ball.abilityState then
			local module = self.abilities[ability.type]
			if module and module.Step then
				module.Step(self, ball, ball.abilityState, dt, pendingDamage)
			end
		end
	end

	-- 2. Speed ramps up over the round (same for both balls); keep directions.
	local combat = self.combat
	if combat.SpeedRampPerSecond and combat.SpeedRampPerSecond > 0 then
		local newSpeed =
			math.min(combat.MaxSpeed or math.huge, combat.BallSpeed + combat.SpeedRampPerSecond * self.time)
		if newSpeed ~= self.speed then
			for _, ball in self.balls do
				local mx, my = normalize(ball.vx, ball.vy)
				ball.vx, ball.vy = mx * newSpeed, my * newSpeed
			end
			self.speed = newSpeed
		end
	end

	-- 3. Move balls in substeps; check walls and ball-ball contact in each.
	local maxMove = self.speed * dt
	local substeps = math.max(1, math.ceil(maxMove / self.combat.MaxMovePerSubstep))
	local subDt = dt / substeps
	local pair = self.pair
	local a, b = self.balls[1], self.balls[2]
	for sub = 1, substeps do
		local previous = { { a.x, a.y }, { b.x, b.y } }
		for _, ball in self.balls do
			ball.x += ball.vx * subDt
			ball.y += ball.vy * subDt
			self:_bounceWalls(ball)
		end
		local contact = self:_collideBalls()
		if contact then
			if not pair.touching and self.time >= pair.cooldownUntil then
				-- New encounter: both deal their impact damage this step
				local impactA, impactB = self:_impactNow(a), self:_impactNow(b)
				pendingDamage[2] += impactA
				pendingDamage[1] += impactB
				pair.cooldownUntil = self.time + self.combat.HitCooldown
				local hx, hy = (a.x + b.x) / 2, (a.y + b.y) / 2
				if self:Impact(a) > 0 then
					table.insert(self.events, {
						kind = "hit",
						source = "impact",
						side = 2,
						damage = impactA,
						x = hx,
						y = hy,
					})
				end
				if self:Impact(b) > 0 then
					table.insert(self.events, {
						kind = "hit",
						source = "impact",
						side = 1,
						damage = impactB,
						x = hx,
						y = hy,
					})
				end
				if self:Impact(a) == 0 and self:Impact(b) == 0 then
					table.insert(self.events, { kind = "bump", x = hx, y = hy })
				end
			end
			pair.touching = true
		else
			local dx, dy = b.x - a.x, b.y - a.y
			local gap = math.sqrt(dx * dx + dy * dy) - (a.radius + b.radius)
			if gap > self.combat.SeparationGap then
				pair.touching = false
			end
		end

		for _, ball in self.balls do
			local def = ball.def.ability
			local m = def and self.abilities[def.type]
			if m and m.AfterMove then
				m.AfterMove(
					self,
					ball,
					ball.abilityState,
					subDt,
					pendingDamage,
					previous,
					self.time - dt + sub * subDt
				)
			end
		end
	end

	-- 4. Projectiles (swept, so they can't skip through a ball)
	self:_stepProjectiles(dt, pendingDamage)

	-- 5. Apply all damage from this step, THEN check for knockouts.
	for side = 1, 2 do
		local ball = self.balls[side]
		ball.health = math.max(0, ball.health - pendingDamage[side])
	end

	-- Roll per positive incoming event only after all damage and attacks in this step.
	for i = eventStart + 1, #self.events do
		local e = self.events[i]
		if e.kind == "hit" and e.damage > 0 then
			local ball = self.balls[e.side]
			local def = ball.def.ability
			local m = def and self.abilities[def.type]
			if m and m.Damaged then
				m.Damaged(self, ball, ball.abilityState)
			end
		end
	end
	local aDown, bDown = a.health <= 0, b.health <= 0
	if aDown and bDown then
		self.finished, self.outcome, self.reason = true, "draw", "knockout"
	elseif aDown then
		self.finished, self.outcome, self.reason = true, 2, "knockout"
	elseif bDown then
		self.finished, self.outcome, self.reason = true, 1, "knockout"
	end
end

-- Ends the round on time: higher remaining health percentage wins, equal is a draw.
function CombatSim:ResolveTimeout()
	if self.finished then
		return
	end
	local a, b = self.balls[1], self.balls[2]
	-- Compare as integers-ish to avoid float noise (e.g. 2/3 vs 100/150)
	local pa = math.floor(a.health / a.maxHealth * 1e6 + 0.5)
	local pb = math.floor(b.health / b.maxHealth * 1e6 + 0.5)
	self.finished = true
	self.reason = "timeout"
	if pa > pb then
		self.outcome = 1
	elseif pb > pa then
		self.outcome = 2
	else
		self.outcome = "draw"
	end
end

function CombatSim:DrainEvents()
	local events = self.events
	self.events = {}
	return events
end

-- Compact state for replication to the two players.
function CombatSim:Snapshot()
	local balls = {}
	for side = 1, 2 do
		local ball = self.balls[side]
		local entry = { ball.x, ball.y, ball.health }
		local ability = ball.def.ability
		if ability and ball.abilityState then
			local module = self.abilities[ability.type]
			if module and module.Snapshot then
				entry[4] = module.Snapshot(self, ball, ball.abilityState)
			end
		end
		balls[side] = entry
	end
	local projectiles = {}
	for i, p in self.projectiles do
		projectiles[i] = { p.id, p.x, p.y, p.owner, p.kind, p.radius, p.text, p.critical }
	end
	return { t = self.time, b = balls, p = projectiles }
end

return CombatSim
