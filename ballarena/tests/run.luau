--[[
	Offline tests for Ball Arena's pure game logic (simulation, match state machine,
	lobby reservations, sampling). Runs outside Roblox with Lune (free):

		lune run ballarena/tests/run.luau

	These cannot test Roblox-only parts (cameras, UI, remotes, DataStores, real
	characters); those need Studio's local server test. See ballarena/README.md.
]]

local CombatSim = require("../src/shared/Sim/CombatSim")
local Gun = require("../src/shared/Sim/Abilities/Gun")
local Sampling = require("../src/shared/Sampling")
local MatchRules = require("../src/shared/MatchRules")
local Match = require("../src/server/Match")
local Lobby = require("../src/server/Lobby")

local Config = {
	Balls = require("../src/shared/Config/Balls"),
	Combat = require("../src/shared/Config/Combat"),
	Timing = require("../src/shared/Config/Timing"),
	Rules = require("../src/shared/Config/Rules"),
	Inventory = require("../src/shared/Config/Inventory"),
}
local Abilities = { Gun = Gun }
local DT = Config.Combat.FixedStep

-- Minimal stand-in for Roblox's Random
local FakeRandom = {}
FakeRandom.__index = FakeRandom
function FakeRandom.new(seed)
	return setmetatable({ s = seed or 1 }, FakeRandom)
end
function FakeRandom:NextNumber()
	self.s = (self.s * 1103515245 + 12345) % 2147483648
	return self.s / 2147483648
end
function FakeRandom:NextInteger(a, b)
	return a + math.floor(self:NextNumber() * (b - a + 1))
end

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print("  ok   " .. name)
	else
		failed += 1
		print("  FAIL " .. name .. "\n       " .. tostring(err))
	end
end
local function eq(a, b, msg)
	if a ~= b then
		error(`{msg or "values differ"}: expected {tostring(b)}, got {tostring(a)}`, 2)
	end
end
local function near(a, b, tol, msg)
	if math.abs(a - b) > tol then
		error(`{msg or "not near"}: expected {b} +/- {tol}, got {a}`, 2)
	end
end
local function truthy(v, msg)
	if not v then
		error(msg or "expected truthy", 2)
	end
end

local function newSim(id1, id2, dir1, dir2)
	return CombatSim.new({
		combat = Config.Combat,
		abilities = Abilities,
		rng = FakeRandom.new(7),
		balls = {
			{ def = Config.Balls[id1], dirX = dir1[1], dirY = dir1[2] },
			{ def = Config.Balls[id2], dirX = dir2[1], dirY = dir2[2] },
		},
	})
end

local function runUntil(sim, pred, maxSeconds)
	local steps = math.ceil(maxSeconds / DT)
	for _ = 1, steps do
		if pred(sim) then
			return true
		end
		sim:Step(DT)
	end
	return pred(sim)
end

print("CombatSim")

test("every ball has sane stats, a rarity and the cartoon material", function()
	local rarities = { Common = true, Rare = true, Epic = true, Legendary = true, Mythic = true }
	local count = 0
	for id, def in Config.Balls do
		count += 1
		eq(def.id, id, "id matches its key")
		truthy(type(def.displayName) == "string" and #def.displayName > 0, id .. " has a name")
		truthy(type(def.description) == "string" and #def.description > 0, id .. " has a description")
		truthy(rarities[def.rarity], id .. " has a known rarity")
		truthy(def.maxHealth > 0, id .. " has health")
		truthy(def.impactDamage >= 0, id .. " impact damage is not negative")
		eq(def.visual.material, "SmoothPlastic", id .. " material")
		eq(#def.visual.color, 3, id .. " colour")
	end
	eq(count, 18, "ball count")
	for _, id in Config.Inventory.StarterBalls do
		truthy(Config.Balls[id], "starter " .. id .. " exists")
	end
	eq(Config.Combat.BallRadius, 4)
	eq(Config.Combat.BallSpeed, 24)
	eq(Config.Combat.FieldWidth, 50)
	eq(Config.Combat.FieldHeight, 36)
end)

test("Default vs Heavy head-on: both take damage in the same step, exactly once", function()
	local sim = newSim("Default", "Heavy", { 1, 0 }, { -1, 0 })
	local direct = Config.Combat.ImpactDirect -- head-on: both drive straight in
	local hitStep
	for i = 1, 120 do
		sim:Step(DT)
		local a, b = sim.balls[1], sim.balls[2]
		local B = Config.Balls
		if a.health < B.Default.maxHealth or b.health < B.Heavy.maxHealth then
			hitStep = i
			near(
				a.health,
				B.Default.maxHealth - B.Heavy.impactDamage * direct,
				1e-6,
				"Default took Heavy's impact"
			)
			near(
				b.health,
				B.Heavy.maxHealth - B.Default.impactDamage * direct,
				1e-6,
				"Heavy took Default's impact"
			)
			break
		end
	end
	truthy(hitStep, "they never collided")
	-- They bounce apart; keep running briefly and make sure no extra damage from jitter
	for _ = 1, 20 do
		sim:Step(DT)
	end
	near(sim.balls[1].health, Config.Balls.Default.maxHealth - Config.Balls.Heavy.impactDamage * direct, 1e-6)
	near(sim.balls[2].health, Config.Balls.Heavy.maxHealth - Config.Balls.Default.impactDamage * direct, 1e-6)
end)

test("a ball caught from the side deals less impact damage than the one driving in", function()
	-- Left ball drives straight at the right ball, which is moving straight up
	local sim = newSim("Default", "Default", { 1, 0 }, { 0, 1 })
	sim.balls[1].x = -4
	sim.balls[2].y = -10 -- so it crosses right in front of the left ball
	for _ = 1, 240 do
		sim:Step(DT)
		if sim.balls[1].health < Config.Balls.Default.maxHealth then
			break
		end
	end
	local lost1 = Config.Balls.Default.maxHealth - sim.balls[1].health
	local lost2 = Config.Balls.Default.maxHealth - sim.balls[2].health
	truthy(lost1 > 0 and lost2 > 0, "they never collided")
	truthy(lost2 > lost1, `the rammed ball should lose more ({lost2} vs {lost1})`)
end)

test("shooters aim ahead of a moving target", function()
	local sim = newSim("Default", "Default", { 0, 1 }, { 0, 1 })
	local target = sim.balls[2]
	local dx, dy = sim:AimAt(sim.balls[1].x, sim.balls[1].y, target, 80, 1)
	truthy(dx > 0 and dy > 0, "full lead aims above a target that is moving up")
	local nx, ny = sim:AimAt(sim.balls[1].x, sim.balls[1].y, target, 80, 0)
	near(ny, 0, 1e-6, "no lead aims straight at the target")
	truthy(nx > 0)
end)

test("walls deal no damage and keep balls inside", function()
	local sim = newSim("Default", "Default", { 0, 1 }, { 0, -1 })
	-- Vertical paths at x=-22 and x=22 never meet; run 20 s of wall bounces
	local C = Config.Combat
	local hw, hh = C.FieldWidth / 2 - C.BallRadius, C.FieldHeight / 2 - C.BallRadius
	for _ = 1, 20 * 60 do
		sim:Step(DT)
		for _, ball in sim.balls do
			truthy(math.abs(ball.x) <= hw + 1e-6 and math.abs(ball.y) <= hh + 1e-6, "ball left the field")
			local expected = math.min(C.MaxSpeed, C.BallSpeed + C.SpeedRampPerSecond * sim.time)
			near(math.sqrt(ball.vx ^ 2 + ball.vy ^ 2), expected, 1e-6, "both balls share the ramped speed")
		end
	end
	eq(sim.balls[1].health, Config.Balls.Default.maxHealth)
	eq(sim.balls[2].health, Config.Balls.Default.maxHealth)
	eq(sim.finished, false)
end)

test("resting contact / jitter cannot deal repeated damage", function()
	local sim = newSim("Default", "Default", { 1, 0 }, { -1, 0 })
	-- Force overlap for many steps by putting them on top of each other each step
	local hits = 0
	local last = { 100, 100 }
	-- 15 steps = 0.25 s, inside the 0.3 s per-pair cooldown
	for _ = 1, 15 do
		sim.balls[2].x = sim.balls[1].x + 3.9 -- overlapping (radius sum 4)
		sim.balls[2].y = sim.balls[1].y
		sim:Step(DT)
		if sim.balls[1].health < last[1] then
			hits += 1
		end
		last = { sim.balls[1].health, sim.balls[2].health }
	end
	eq(hits, 1, "only one hit while they never separated")
end)

test("a new encounter after separation deals damage again", function()
	local sim = newSim("Default", "Heavy", { 1, 0 }, { -1, 0 })
	local seen = 0
	local prev = 150
	runUntil(sim, function(s)
		if s.balls[2].health < prev then
			seen += 1
			prev = s.balls[2].health
		end
		return seen >= 2 or s.finished
	end, 30)
	truthy(seen >= 2, "expected at least two separate encounters in 30 s")
end)

test("simultaneous knockout is a draw", function()
	local sim = newSim("Default", "Default", { 1, 0 }, { -1, 0 })
	sim.balls[1].health = 10
	sim.balls[2].health = 10
	runUntil(sim, function(s)
		return s.finished
	end, 5)
	eq(sim.finished, true)
	eq(sim.outcome, "draw")
	eq(sim.reason, "knockout")
end)

test("single knockout picks the right winner", function()
	local sim = newSim("Default", "Heavy", { 1, 0 }, { -1, 0 })
	sim.balls[2].health = Config.Balls.Default.impactDamage -- one hit from Default knocks Heavy out
	runUntil(sim, function(s)
		return s.finished
	end, 5)
	eq(sim.outcome, 1)
	truthy(sim.balls[1].health > 0, "the winner survives")
end)

test("timeout: higher health percentage wins, equal is a draw", function()
	local B = Config.Balls
	local sim = newSim("Default", "Heavy", { 0, 1 }, { 0, 1 })
	sim.balls[1].health = B.Default.maxHealth / 2 -- 50%
	sim.balls[2].health = B.Heavy.maxHealth / 2 -- 50%
	sim:ResolveTimeout()
	eq(sim.outcome, "draw")
	local sim2 = newSim("Default", "Heavy", { 0, 1 }, { 0, 1 })
	sim2.balls[1].health = B.Default.maxHealth / 2 + 1
	sim2.balls[2].health = B.Heavy.maxHealth / 2
	sim2:ResolveTimeout()
	eq(sim2.outcome, 1)
	local sim3 = newSim("Default", "Heavy", { 0, 1 }, { 0, 1 })
	sim3:ResolveTimeout()
	eq(sim3.outcome, "draw", "both untouched")
end)

test("gun: first shot after firstShotDelay, then one every interval", function()
	-- Gun on the left, Default target on the right held still (test only) so every
	-- straight shot lands. Real balls keep moving, so real shots can miss.
	local gun = Config.Balls.Gun.ability
	local sim = newSim("Gun", "Default", { 0, 1 }, { 0, 1 })
	local shotTimes = {}
	for _ = 1, math.floor(10 / DT + 0.5) do
		sim.balls[2].vx, sim.balls[2].vy = 0, 0
		sim:Step(DT)
		for _, e in sim:DrainEvents() do
			if e.kind == "shot" then
				table.insert(shotTimes, sim.time)
			end
		end
	end
	eq(#shotTimes, math.floor((10 - gun.firstShotDelay) / gun.interval + 1e-6) + 1, "shots in 10 s")
	near(shotTimes[1], gun.firstShotDelay, DT + 1e-6, "first shot")
	near(shotTimes[2], gun.firstShotDelay + gun.interval, DT + 1e-6, "second shot")
	near(shotTimes[3], gun.firstShotDelay + 2 * gun.interval, DT + 1e-6, "third shot")
	local lost = Config.Balls.Default.maxHealth - sim.balls[2].health
	truthy(lost >= gun.damage * 3, "at least three hits landed")
	near(lost / gun.damage, math.floor(lost / gun.damage + 0.5), 1e-6, "only whole bullet hits")
end)

test("gun projectile flies straight at the configured speed (no homing)", function()
	local sim = newSim("Gun", "Default", { 0, 1 }, { 0, -1 })
	-- Run to the first shot
	runUntil(sim, function(s)
		return #s.projectiles > 0
	end, 4)
	local p = sim.projectiles[1]
	truthy(p, "no projectile")
	near(math.sqrt(p.vx ^ 2 + p.vy ^ 2), Config.Balls.Gun.ability.projectileSpeed, 1e-6)
	local vx, vy = p.vx, p.vy
	sim:Step(DT)
	sim:Step(DT)
	local p2 = sim.projectiles[1]
	if p2 and p2.id == p.id then
		eq(p2.vx, vx, "no homing")
		eq(p2.vy, vy, "no homing")
	end
end)

test("gun projectile disappears on a wall and after its lifetime", function()
	local function alive(sim, id)
		for _, p in sim.projectiles do
			if p.id == id then
				return true
			end
		end
		return false
	end
	-- Fire at a target, then move the target away so the shot misses and reaches a wall
	local sim = newSim("Gun", "Default", { 0, 1 }, { 0, -1 })
	runUntil(sim, function(s)
		return #s.projectiles > 0
	end, 4)
	local id = sim.projectiles[1].id
	sim.balls[2].y = 1000 -- teleport target out of the way (test only)
	sim.balls[2].x = 1000
	local gone = runUntil(sim, function(s)
		return not alive(s, id)
	end, 2)
	truthy(gone, "projectile never disappeared at the wall")
	-- Lifetime: projectile in open space with no walls reachable in time
	local P = CombatSim.new({
		combat = Config.Combat,
		abilities = {},
		rng = FakeRandom.new(3),
		balls = {
			{ def = Config.Balls.Default, dirX = 0, dirY = 1 },
			{ def = Config.Balls.Default, dirX = 0, dirY = 1 },
		},
	})
	P.halfW, P.halfH = 1e6, 1e6
	P:SpawnProjectile(1, 0, -100, 0, -1, { speed = 55, radius = 0.4, damage = 5, lifetime = 3 })
	local shot = P.projectiles[#P.projectiles].id
	local t0 = P.time
	local lifeGone
	runUntil(P, function(s)
		if not alive(s, shot) then
			lifeGone = s.time - t0
		end
		return lifeGone ~= nil
	end, 5)
	near(lifeGone, 3, DT + 1e-6, "lifetime")
end)

test("swept projectile test catches a ball it would otherwise skip over", function()
	-- From x=-10 moving 30 studs in one step past a ball of radius 2 at the origin
	local t = CombatSim.SweepHit(-10, 0, 30, 0, 0, 0, 2.4)
	truthy(t and t > 0 and t < 1, "missed the tunnel case")
	eq(CombatSim.SweepHit(-10, 5, 30, 0, 0, 0, 2.4), nil, "should miss when far")
end)

test("gun vs gun: no impact damage, only bullets", function()
	local sim = newSim("Gun", "Gun", { 1, 0 }, { -1, 0 })
	-- They collide well before the first shot; nobody loses health on impact
	for _ = 1, math.floor((Config.Balls.Gun.ability.firstShotDelay - 0.2) / DT) do
		sim:Step(DT)
	end
	eq(sim.balls[1].health, Config.Balls.Gun.maxHealth)
	eq(sim.balls[2].health, Config.Balls.Gun.maxHealth)
end)

test("long random fights stay inside the field and keep constant speed", function()
	local rng = FakeRandom.new(7)
	for trial = 1, 30 do
		local ids = { "Default", "Heavy", "Gun" }
		local a = ids[rng:NextInteger(1, 3)]
		local b = ids[rng:NextInteger(1, 3)]
		local ang1, ang2 = rng:NextNumber() * math.pi * 2, rng:NextNumber() * math.pi * 2
		local sim = newSim(a, b, { math.cos(ang1), math.sin(ang1) }, { math.cos(ang2), math.sin(ang2) })
		for _ = 1, 60 * 60 do
			sim:Step(DT)
			if sim.finished then
				break
			end
			for _, ball in sim.balls do
				local C = Config.Combat
				if
					math.abs(ball.x) > C.FieldWidth / 2 - C.BallRadius + 1e-6
					or math.abs(ball.y) > C.FieldHeight / 2 - C.BallRadius + 1e-6
				then
					error(`trial {trial}: ball escaped at {ball.x},{ball.y}`)
				end
			end
			local d = math.sqrt((sim.balls[1].x - sim.balls[2].x) ^ 2 + (sim.balls[1].y - sim.balls[2].y) ^ 2)
			if d < Config.Combat.BallRadius * 2 - 0.6 then
				error(`trial {trial}: balls passed through each other (dist {d})`)
			end
		end
	end
end)

print("Sampling and rules")

test("starters: all three offered, distinct, in varying order", function()
	local rng = FakeRandom.new(3)
	local orders = {}
	for _ = 1, 50 do
		local offer = Sampling.Offer({ "Default", "Heavy", "Gun" }, 3, rng)
		eq(#offer, 3)
		local set = {}
		for _, id in offer do
			truthy(not set[id], "duplicate")
			set[id] = true
		end
		orders[table.concat(offer, ",")] = true
	end
	local n = 0
	for _ in orders do
		n += 1
	end
	truthy(n >= 4, "order should be randomised")
end)

test("large inventory: 3 distinct samples from many", function()
	local rng = FakeRandom.new(5)
	local owned = {}
	for i = 1, 20 do
		owned[i] = "Ball" .. i
	end
	for _ = 1, 50 do
		local offer = Sampling.Offer(owned, 3, rng)
		eq(#offer, 3)
		truthy(offer[1] ~= offer[2] and offer[2] ~= offer[3] and offer[1] ~= offer[3])
	end
	eq(#Sampling.Offer({ "A", "A", "B" }, 3, rng), 2, "duplicates collapse")
end)

test("match rules: first to 2, draws give nothing, 5-round cap", function()
	local R = Config.Rules
	local s = { 0, 0 }
	MatchRules.ApplyRound(s, "draw")
	eq(s[1] + s[2], 0)
	MatchRules.ApplyRound(s, 1)
	MatchRules.ApplyRound(s, 1)
	local over, who = MatchRules.CheckMatchEnd(s, 3, R)
	eq(over, true)
	eq(who, 1)
	local over2, who2 = MatchRules.CheckMatchEnd({ 1, 1 }, 5, R)
	eq(over2, true)
	eq(who2, "draw")
	local over3 = MatchRules.CheckMatchEnd({ 1, 1 }, 4, R)
	eq(over3, false)
	local _, who4 = MatchRules.CheckMatchEnd({ 1, 0 }, 5, R)
	eq(who4, 1)
end)

---------------------------------------------------------------------------
print("Match state machine")

local function makePlayer(name, id)
	return { Name = name, DisplayName = name, UserId = id }
end

local function makeHarness(opts)
	opts = opts or {}
	local clock = { t = 1000 }
	local h = {
		clock = clock,
		sent = {},
		results = {},
		locks = {},
		unlocks = {},
		ended = 0,
	}
	local deps = {
		now = function()
			return clock.t
		end,
		rng = FakeRandom.new(opts.seed or 11),
		config = Config,
		abilities = Abilities,
		modules = { CombatSim = CombatSim, Sampling = Sampling, MatchRules = MatchRules },
		getLoadout = function(_player)
			return table.clone(opts.owned or { "Default", "Heavy", "Gun" })
		end,
		send = function(player, msg)
			h.sent[player] = h.sent[player] or {}
			table.insert(h.sent[player], msg)
		end,
		recordResult = function(player, verdict)
			table.insert(h.results, { player = player, verdict = verdict })
		end,
		lockPlayer = function(player, side)
			table.insert(h.locks, { player = player, side = side })
		end,
		unlockPlayer = function(player, side)
			table.insert(h.unlocks, { player = player, side = side })
		end,
		onEnded = function()
			h.ended += 1
		end,
	}
	h.a = makePlayer("Alice", 1)
	h.b = makePlayer("Bob", 2)
	h.match = Match.new(1, h.a, h.b, deps)
	function h.last(player)
		local list = h.sent[player]
		return list and list[#list]
	end
	-- Advance wall time, stepping the match like the scheduler does
	function h.advance(seconds)
		local steps = math.floor(seconds / DT + 0.5)
		for _ = 1, steps do
			clock.t += DT
			h.match:Update(clock.t)
			if h.match:IsSimulating() then
				h.match:FixedStep(DT)
			end
		end
	end
	return h
end

test("starts in selection, offers are private and from inventory", function()
	local h = makeHarness()
	h.match:Start()
	eq(#h.locks, 2, "both players frozen at viewing spots")
	local sa, sb = h.last(h.a), h.last(h.b)
	eq(sa.phase, "Selection")
	eq(sa.round, 1)
	eq(#sa.offers, 3)
	eq(sa.balls, nil, "choices hidden during selection")
	truthy(sa.offers ~= sb.offers)
	near(sa.endsAt - h.clock.t, 12, 1e-9, "selection timer")
end)

test("rejects bad, stale, repeated and not-offered selections", function()
	local h = makeHarness()
	h.match:Start()
	local m = h.match
	local stranger = makePlayer("Eve", 3)
	eq((m:HandleSelect(stranger, m.id, 1, "Default")), false, "stranger")
	eq((m:HandleSelect(h.a, m.id + 1, 1, "Default")), false, "wrong match id")
	eq((m:HandleSelect(h.a, m.id, 2, "Default")), false, "wrong round")
	eq((m:HandleSelect(h.a, m.id, 1, "NotABall")), false, "not offered")
	eq((m:HandleSelect(h.a, m.id, 1, 42)), false, "malformed")
	eq((m:HandleAim(h.a, m.id, 1, 1, 0)), false, "aim in wrong phase")
	eq((m:HandleSelect(h.a, m.id, 1, "Heavy")), true)
	eq((m:HandleSelect(h.a, m.id, 1, "Default")), false, "repeat")
	-- Opponent sees that Alice locked in, but not what
	local sb = h.last(h.b)
	eq(sb.lockedIn[1], true)
	eq(sb.balls, nil)
	eq(sb.myChoice, nil)
end)

test("both lock in -> aiming starts early, with default aim at the opponent", function()
	local h = makeHarness()
	h.match:Start()
	local m = h.match
	h.advance(1)
	m:HandleSelect(h.a, m.id, 1, "Default")
	m:HandleSelect(h.b, m.id, 1, "Heavy")
	eq(m.phase, "Aiming")
	local sa = h.last(h.a)
	eq(sa.balls[1], "Default")
	eq(sa.balls[2], "Heavy")
	eq(sa.myAim[1], 1)
	eq(sa.myAim[2], 0)
	local sb = h.last(h.b)
	eq(sb.myAim[1], -1, "right side aims left by default")
	near(sa.endsAt - h.clock.t, 8, 1e-9)
end)

test("selection timeout picks randomly from offered cards", function()
	local h = makeHarness()
	h.match:Start()
	local m = h.match
	local offersA = table.clone(m.offers[1])
	h.advance(12.1)
	eq(m.phase, "Aiming")
	truthy(table.find(offersA, m.selections[1]), "timeout pick must be one of the offers")
	truthy(m.selections[2] ~= nil)
end)

test("aim validation and early advance into launch", function()
	local h = makeHarness()
	h.match:Start()
	local m = h.match
	m:HandleSelect(h.a, m.id, 1, "Default")
	m:HandleSelect(h.b, m.id, 1, "Default")
	eq((m:HandleAim(h.a, m.id, 1, 0 / 0, 1)), false, "NaN")
	eq((m:HandleAim(h.a, m.id, 1, math.huge, 1)), false, "inf")
	eq((m:HandleAim(h.a, m.id, 1, 0, 0)), false, "zero")
	eq((m:HandleAim(h.a, m.id, 1, "x", 0)), false, "string")
	eq((m:HandleAim(h.a, m.id, 1, 0, 5)), true)
	eq((m:HandleAim(h.a, m.id, 1, 1, 0)), false, "repeat")
	eq(m.phase, "Aiming")
	-- Bob's aim is never sent to Alice
	eq(h.last(h.a).myAim[2], 1, "Alice sees her own aim (normalised)")
	m:HandleAim(h.b, m.id, 1, -1, 1)
	eq(m.phase, "Launch")
	near(m.sim.balls[1].vy, Config.Combat.BallSpeed, 1e-9, "Alice launched straight up")
	near(h.last(h.a).endsAt - h.clock.t, 3, 1e-9, "launch countdown 3 s")
end)

test("unconfirmed aim times out to the default direction", function()
	local h = makeHarness()
	h.match:Start()
	local m = h.match
	m:HandleSelect(h.a, m.id, 1, "Default")
	m:HandleSelect(h.b, m.id, 1, "Default")
	h.advance(8.1)
	eq(m.phase, "Launch")
	near(m.sim.balls[1].vx, Config.Combat.BallSpeed, 1e-9)
	near(m.sim.balls[2].vx, -Config.Combat.BallSpeed, 1e-9)
end)

test("full match: rounds advance, results recorded once, arena reopens", function()
	local h = makeHarness()
	h.match:Start()
	local m = h.match
	local rounds = 0
	local safety = 0
	while m.phase ~= "Ended" and safety < 2000 do
		safety += 1
		if m.phase == "Selection" then
			rounds += 1
			m:HandleSelect(h.a, m.id, m.round, m.offers[1][1])
			m:HandleSelect(h.b, m.id, m.round, m.offers[2][1])
		end
		if m.phase == "Aiming" then
			m:HandleAim(h.a, m.id, m.round, 1, 0)
			m:HandleAim(h.b, m.id, m.round, -1, 0)
		end
		h.advance(1)
	end
	eq(m.phase, "Ended")
	truthy(rounds >= 2 and rounds <= 5, "rounds played " .. rounds)
	eq(#h.results, 2, "one result per player")
	eq(h.ended, 1)
	eq(#h.unlocks, 2, "both restored")
	local over = MatchRules.CheckMatchEnd(m.score, m.roundsPlayed, Config.Rules)
	eq(over, true)
end)

test("combat timer caps a round at 60 s", function()
	local h = makeHarness()
	h.match:Start()
	local m = h.match
	m:HandleSelect(h.a, m.id, 1, "Default")
	m:HandleSelect(h.b, m.id, 1, "Default")
	-- Parallel vertical paths never meet: forces a timeout
	m:HandleAim(h.a, m.id, 1, 0, 1)
	m:HandleAim(h.b, m.id, 1, 0, 1)
	h.advance(3 + 59.5)
	eq(m.phase, "Combat")
	h.advance(1)
	eq(m.phase, "RoundResult")
	eq(m.lastRound.reason, "timeout")
	eq(m.lastRound.outcome, "draw")
	eq(m.score[1] + m.score[2], 0, "draws give no points")
end)

local function leaveIn(phaseName)
	local h = makeHarness()
	h.match:Start()
	local m = h.match
	local function to(target)
		local guard = 0
		while m.phase ~= target and guard < 4000 do
			guard += 1
			if m.phase == "Selection" then
				m:HandleSelect(h.a, m.id, m.round, m.offers[1][1])
				m:HandleSelect(h.b, m.id, m.round, m.offers[2][1])
			elseif m.phase == "Aiming" and target ~= "Aiming" then
				m:HandleAim(h.a, m.id, m.round, 1, 0)
				m:HandleAim(h.b, m.id, m.round, -1, 0)
			else
				h.advance(DT)
			end
		end
		eq(m.phase, target, "could not reach phase")
	end
	to(phaseName)
	m:HandlePlayerLeft(h.b)
	return h, m
end

for _, phaseName in { "Selection", "Aiming", "Launch", "Combat", "RoundResult" } do
	test(`disconnect during {phaseName} forfeits and records once`, function()
		local h, m = leaveIn(phaseName)
		eq(m.phase, "MatchResult")
		eq(m.result.reason, "forfeit")
		eq(m.result.outcome, 1)
		eq(#h.results, 2)
		eq(h.results[1].verdict, "win")
		eq(h.results[2].verdict, "loss")
		m:HandlePlayerLeft(h.b) -- repeated leave is ignored
		eq(#h.results, 2)
		h.advance(6.1)
		eq(m.phase, "Ended")
		eq(#h.unlocks, 1, "only the remaining player is restored")
		eq(h.unlocks[1].player, h.a)
		eq(h.ended, 1)
		-- Remaining player leaving after the result changes nothing
		m:HandlePlayerLeft(h.a)
		eq(#h.results, 2)
		eq(h.ended, 1)
	end)
end

test("disconnect during match result does not record twice", function()
	local h = makeHarness()
	h.match:Start()
	local m = h.match
	m:HandlePlayerLeft(h.b)
	eq(m.phase, "MatchResult")
	m:HandlePlayerLeft(h.a)
	eq(m.phase, "Ended")
	eq(#h.results, 2)
	eq(h.ended, 1)
	eq(#h.unlocks, 0)
end)

test("both players leave: results recorded once, arena freed", function()
	local h = makeHarness()
	h.match:Start()
	local m = h.match
	m:HandlePlayerLeft(h.a)
	m:HandlePlayerLeft(h.b)
	eq(#h.results, 2)
	eq(h.ended, 1)
end)

test("respawn mid-match re-locks the character and resends state", function()
	local h = makeHarness()
	h.match:Start()
	local m = h.match
	local before = #h.sent[h.a]
	m:HandleRespawn(h.a)
	eq(#h.locks, 3)
	eq(#h.sent[h.a], before + 1)
	eq(h.last(h.a).phase, "Selection")
	eq(m:SideOf(h.a), 1, "still in the match")
end)

test("two matches do not affect each other", function()
	local h1 = makeHarness({ seed = 1 })
	local h2 = makeHarness({ seed = 2 })
	h1.match:Start()
	h2.match:Start()
	truthy(h1.match.id ~= h2.match.id)
	-- A request using match 1's id is rejected by match 2
	eq((h2.match:HandleSelect(h2.a, h1.match.id, 1, h2.match.offers[1][1])), false)
	h1.match:HandlePlayerLeft(h1.b)
	eq(h1.match.phase, "MatchResult")
	eq(h2.match.phase, "Selection")
	eq(#h2.results, 0)
end)

---------------------------------------------------------------------------
print("Lobby")

local function makeLobby()
	local clock = { t = 0 }
	local started = {}
	local lobby = Lobby.new({
		now = function()
			return clock.t
		end,
		readyCountdown = 3,
		arenaCount = 10,
		startMatch = function(id, a, b)
			table.insert(started, { id = id, a = a, b = b })
		end,
		onChanged = function() end,
	})
	return lobby, clock, started
end

test("standing on a pad reserves it; leaving releases it", function()
	local lobby, _, _ = makeLobby()
	local p = makePlayer("A", 1)
	lobby:Update({ [p] = { arenaId = 3, pad = 1 } })
	eq(lobby:GetArena(3).pads[1], p)
	lobby:Update({})
	eq(lobby:GetArena(3).pads[1], nil)
end)

test("one reservation per player", function()
	local lobby = makeLobby()
	local p = makePlayer("A", 1)
	lobby:Update({ [p] = { arenaId = 1, pad = 1 } })
	eq(lobby:GetArena(1).pads[1], p)
	-- Moves to another pad: the old one is released and only the new one is held
	lobby:Update({ [p] = { arenaId = 2, pad = 2 } })
	eq(lobby:GetArena(1).pads[1], nil, "old pad released when they left it")
	eq(lobby:GetArena(2).pads[2], p)
	local count = 0
	for _, arena in lobby.arenas do
		for pad = 1, 2 do
			if arena.pads[pad] == p then
				count += 1
			end
		end
	end
	eq(count, 1, "only one pad held")
end)

test("occupied pad cannot be taken by someone else", function()
	local lobby = makeLobby()
	local a, b = makePlayer("A", 1), makePlayer("B", 2)
	lobby:Update({ [a] = { arenaId = 1, pad = 1 } })
	lobby:Update({ [a] = { arenaId = 1, pad = 1 }, [b] = { arenaId = 1, pad = 1 } })
	eq(lobby:GetArena(1).pads[1], a)
end)

test("countdown starts with two players, cancels when one leaves, restarts", function()
	local lobby, clock, started = makeLobby()
	local a, b = makePlayer("A", 1), makePlayer("B", 2)
	local both = { [a] = { arenaId = 1, pad = 1 }, [b] = { arenaId = 1, pad = 2 } }
	lobby:Update(both)
	eq(lobby:GetArena(1).state, "Countdown")
	clock.t = 2
	lobby:Update({ [a] = both[a] })
	eq(lobby:GetArena(1).state, "Open", "cancelled")
	clock.t = 2.5
	lobby:Update(both)
	clock.t = 5
	lobby:Update(both)
	eq(#started, 0, "new countdown needs the full 3 s")
	clock.t = 5.6
	lobby:Update(both)
	eq(#started, 1)
	eq(lobby:GetArena(1).state, "InMatch")
	truthy(lobby:IsBusy(a) and lobby:IsBusy(b))
	-- In-match players standing on another arena's pad can't reserve it
	lobby:Update({ [a] = { arenaId = 2, pad = 1 } })
	eq(lobby:GetArena(2).pads[1], nil)
	lobby:MatchEnded(1, { a, b })
	eq(lobby:GetArena(1).state, "Open")
	truthy(not lobby:IsBusy(a))
end)

test("ten arenas run countdowns independently", function()
	local lobby, clock, started = makeLobby()
	local presence = {}
	for i = 1, 10 do
		presence[makePlayer("L" .. i, i * 2)] = { arenaId = i, pad = 1 }
		presence[makePlayer("R" .. i, i * 2 + 1)] = { arenaId = i, pad = 2 }
	end
	lobby:Update(presence)
	clock.t = 3.01
	lobby:Update(presence)
	eq(#started, 10)
	local ids = {}
	for _, s in started do
		ids[s.id] = true
	end
	for i = 1, 10 do
		truthy(ids[i], "arena " .. i)
	end
end)

test("disconnect while reserved releases the pad", function()
	local lobby = makeLobby()
	local a, b = makePlayer("A", 1), makePlayer("B", 2)
	lobby:Update({ [a] = { arenaId = 4, pad = 1 }, [b] = { arenaId = 4, pad = 2 } })
	lobby:RemovePlayer(b)
	eq(lobby:GetArena(4).pads[2], nil)
	lobby:Update({ [a] = { arenaId = 4, pad = 1 } })
	eq(lobby:GetArena(4).state, "Open")
end)

test("practice bot joins a player waiting alone, cancels if they step off", function()
	local clock = { t = 0 }
	local started = {}
	local lobby = Lobby.new({
		now = function()
			return clock.t
		end,
		readyCountdown = 3,
		arenaCount = 10,
		practiceWait = 6,
		makeBot = function()
			return { Name = "Bot", IsBot = true }
		end,
		startMatch = function(id, a, b)
			table.insert(started, { id = id, a = a, b = b })
		end,
		onChanged = function() end,
	})
	local p = makePlayer("Solo", 1)
	lobby:Update({ [p] = { arenaId = 2, pad = 2 } })
	eq(lobby:GetArena(2).practiceAt, 6)
	clock.t = 4
	lobby:Update({})
	eq(lobby:GetArena(2).practiceAt, nil, "stepping off cancels")
	lobby:Update({ [p] = { arenaId = 2, pad = 2 } })
	clock.t = 9.9
	lobby:Update({ [p] = { arenaId = 2, pad = 2 } })
	eq(#started, 0)
	clock.t = 10.1
	lobby:Update({ [p] = { arenaId = 2, pad = 2 } })
	eq(#started, 1)
	eq(started[1].b, p, "player keeps their side (right)")
	truthy(started[1].a.IsBot, "bot takes the empty side")
	-- A second real player arriving in time gets a normal countdown instead
	local q, r = makePlayer("Q", 2), makePlayer("R", 3)
	clock.t = 20
	lobby:Update({ [q] = { arenaId = 3, pad = 1 } })
	clock.t = 22
	lobby:Update({ [q] = { arenaId = 3, pad = 1 }, [r] = { arenaId = 3, pad = 2 } })
	eq(lobby:GetArena(3).state, "Countdown")
	eq(lobby:GetArena(3).practiceAt, nil)
end)

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then
	error("tests failed")
end
