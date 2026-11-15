local T = {}
local Shared = game.ReplicatedStorage.BallArena
local Config = require(Shared.Config)
local Sim = require(Shared.Sim.CombatSim)
local Ab = require(Shared.Sim.Abilities)
local function eq(a, b, msg)
	assert(a == b, (msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a))
end
local function near(a, b, msg)
	assert(math.abs(a - b) < 1e-6, msg or (tostring(a) .. " != " .. tostring(b)))
end
local function sim(a, b)
	return Sim.new({
		combat = Config.Combat,
		abilities = Ab,
		rng = Random.new(42),
		balls = {
			{ def = Config.Balls[a], dirX = 1, dirY = 0.3 },
			{ def = Config.Balls[b], dirX = -1, dirY = 0.2 },
		},
	})
end
function T.Run()
	local results = {}
	local function test(name, fn)
		local ok, err = pcall(fn)
		table.insert(results, { name = name, passed = ok, error = if ok then nil else tostring(err) })
	end
	test("Verity delayed phase, cap, zero damage and reset", function()
		local s = sim("Verity", "Default")
		local a, b = s.balls[1], s.balls[2]
		local rolls = 0
		s.rng = {
			NextNumber = function()
				rolls += 1
				return 0.1
			end,
		}
		a.x = -3.9
		b.x = 3.9
		a.y = 0
		b.y = 0
		-- Head-on, so both deal their full straight-on impact (Combat.ImpactDirect)
		a.vx = 1
		a.vy = 0
		b.vx = -1
		b.vy = 0
		s:Step(1 / 60)
		eq(a.abilityState.phase, 2)
		near(
			b.health,
			Config.Balls.Default.maxHealth
				- Config.Balls.Verity.ability.phases[1] * (Config.Combat.ImpactDirect or 1)
		)
		eq(rolls, 1)
		Ab.Verity.Damaged(s, a, a.abilityState)
		eq(a.abilityState.phase, 3)
		Ab.Verity.Damaged(s, a, a.abilityState)
		eq(a.abilityState.phase, 3)
		eq(rolls, 2)
		local fresh = sim("Verity", "Gun")
		fresh.rng = {
			NextNumber = function()
				error("zero damage must not roll")
			end,
		}
		fresh:Step(1 / 60)
		eq(fresh.balls[1].abilityState.phase, 1)
	end)
	test("Verity seeded probability", function()
		local r = Random.new(90210)
		local expected = Random.new(90210)
		local s = sim("Verity", "Gun")
		s.rng = r
		local total = 0
		for i = 1, 10000 do
			local state = { phase = 1, def = Config.Balls.Verity.ability }
			local want = expected:NextNumber() < state.def.chance
			Ab.Verity.Damaged(s, s.balls[1], state)
			eq(state.phase, want and 2 or 1)
			if state.phase == 2 then
				total += 1
			end
		end
		assert(math.abs(total / 10000 - Config.Balls.Verity.ability.chance) < 0.025)
	end)
	test("Zone pairing, adjacent replacement, stack, clamp, expiry and corner", function()
		local s = sim("Zone", "Gun")
		local b = s.balls[1]
		local st = b.abilityState
		Ab.Zone.Wall(s, b, st, "left", -25, 0)
		Ab.Zone.Wall(s, b, st, "top", 5, 18)
		eq(#st.zones, 0)
		Ab.Zone.Wall(s, b, st, "bottom", 5, -18)
		eq(#st.zones, 1)
		near(st.zones[1].x2 - st.zones[1].x1, 2)
		Ab.Zone.Wall(s, b, st, "top", 5, 18)
		eq(#st.zones, 2)
		s.balls[2].x = 5
		s.balls[2].y = 0
		s.time = 0.25
		local pending = { 0, 0 }
		Ab.Zone.Step(s, b, st, 0.25, pending)
		near(pending[2], st.def.dps * 0.25 * 2)
		eq(pending[1], 0)
		eq(#s.events, 1)
		s.time = st.def.duration + 0.01
		Ab.Zone.Step(s, b, st, 0.25, { 0, 0 })
		eq(#st.zones, 0)
		local c = sim("Zone", "Gun")
		local cb = c.balls[1]
		cb.x = 22
		cb.y = 15
		cb.vx = 10
		cb.vy = 10
		c:_bounceWalls(cb)
		eq(cb.abilityState.pending.wall, "right")
		assert(cb.vx < 0 and cb.vy < 0)
	end)
	test("Football bounce, corner, second wall, lifetime, swept hit and owner immunity", function()
		local s = sim("CR6", "Default")
		s.balls[2].x = 0
		s.balls[2].y = -12
		local p = s:SpawnProjectile(1, 24, 0, 1, 0, { speed = 65, radius = 0.6, damage = 17, lifetime = 6 })
		p.bounces = 1
		s:_stepProjectiles(0.02, { 0, 0 })
		eq(#s.projectiles, 1)
		eq(p.bounces, 0)
		assert(p.vx < 0)
		s:_stepProjectiles(1, { 0, 0 })
		eq(#s.projectiles, 0)
		p = s:SpawnProjectile(1, 24, 17, 1, 1, { speed = 65, radius = 0.6, damage = 17, lifetime = 6 })
		p.bounces = 1
		s:_stepProjectiles(0.02, { 0, 0 })
		eq(p.bounces, 0)
		assert(p.vx < 0 and p.vy < 0)
		s.projectiles = {}
		p = s:SpawnProjectile(1, -20, -12, 1, 0, { speed = 2000, radius = 0.6, damage = 17, lifetime = 6 })
		local damage = { 0, 0 }
		s:_stepProjectiles(0.02, damage)
		eq(damage[1], 0)
		eq(damage[2], 17)
		eq(#s.projectiles, 0)
		s:_stepProjectiles(0.02, damage)
		eq(damage[2], 17)
		p = s:SpawnProjectile(1, 0, 10, 1, 0, { speed = 1, radius = 0.6, damage = 17, lifetime = 0.01 })
		s:_stepProjectiles(0.02, { 0, 0 })
		eq(#s.projectiles, 0)
	end)
	test("CR6 first kick after full interval", function()
		local s = sim("CR6", "Default")
		local b = s.balls[1]
		s.time = b.def.ability.interval - 0.001
		Ab.CR6.Step(s, b, b.abilityState)
		eq(#s.projectiles, 0)
		s.time = b.def.ability.interval
		Ab.CR6.Step(s, b, b.abilityState)
		eq(#s.projectiles, 1)
	end)
	test("Bat swept geometry, cooldown and zero body damage", function()
		local s = sim("Tung", "Default")
		local b, t = s.balls[1], s.balls[2]
		eq(s:Impact(b), 0)
		b.x = 0
		b.y = 0
		t.x = 7
		t.y = 0
		local st = b.abilityState
		st.aim = 0
		st.geom = { 3, 0, 9, 0 }
		local pending = { 0, 0 }
		Ab.Bat.AfterMove(s, b, st, 0.01, pending, { { 0, 0 }, { 7, 0 } }, 0.01)
		eq(pending[2], st.def.damage)
		Ab.Bat.AfterMove(s, b, st, 0.01, pending, { { 0, 0 }, { 7, 0 } }, 0.02)
		eq(pending[2], st.def.damage)
		s.time = st.def.cooldown + 0.01
		Ab.Bat.AfterMove(s, b, st, 0.01, pending, { { 0, 0 }, { 7, 0 } }, 0.03)
		eq(pending[2], 2 * st.def.damage)
		local fresh = sim("Tung", "Default")
		eq(fresh.balls[1].abilityState.nextHit, 0)
	end)
	test("Simultaneous knockout and independent arenas", function()
		local s = sim("Default", "Default")
		s.balls[1].health = 1
		s.balls[2].health = 1
		s.balls[1].x = -3.9
		s.balls[2].x = 3.9
		s.balls[1].y = 0
		s.balls[2].y = 0
		s:Step(1 / 60)
		eq(s.outcome, "draw")
		local a = sim("Zone", "CR6")
		local b = sim("Zone", "CR6")
		local c = sim("Zone", "CR6")
		for i = 1, 600 do
			a:Step(1 / 60)
			b:Step(1 / 60)
			c:Step(1 / 60)
		end
		near(a.balls[1].health, c.balls[1].health)
		near(a.balls[2].x, c.balls[2].x)
		assert(a.balls[1].abilityState.zones ~= b.balls[1].abilityState.zones)
	end)
	test("Free claim persistence, duplicate, reload, invalid id, load failure", function()
		local D = require(script.Parent.DataServiceMock)
		local M = require(script.Parent.MockStore)
		D.Init(Config)
		local attrs = {}
		local p = {
			UserId = 9001,
			Name = "IsolatedTest",
			Parent = true,
			SetAttribute = function(_, k, v)
				attrs[k] = v
			end,
		}
		D.Load(p)
		local ok = D.ClaimFree(p, "Verity")
		eq(ok, true)
		eq(M.records.u_9001.ballCounts.Verity, 1)
		eq(D.ClaimFree(p, "Verity"), false)
		eq(D.ClaimFree(p, "Invalid"), false)
		eq(M.records.u_9001.ballCounts.Verity, 1)
		D.Release(p)
		D.Load(p)
		assert(table.find(D.GetOwnedBalls(p), "Verity"))
		D.Release(p)
		M.fail = true
		D.Load(p)
		eq(attrs.SaveMode, "Temporary")
		eq(D.ClaimFree(p, "Zone"), false)
		D.Release(p)
		M.fail = false
	end)
	test("Inventory-based three offers and original match flow", function()
		local Match = require(game.ServerScriptService.BallArena.Match)
		local a = { UserId = -1, Name = "A" }
		local b = { UserId = -2, Name = "B" }
		local now = 0
		local deps = {
			config = Config,
			abilities = Ab,
			modules = {
				CombatSim = Sim,
				Sampling = require(Shared.Sampling),
				MatchRules = require(Shared.MatchRules),
			},
			rng = Random.new(4),
			now = function()
				return now
			end,
			getLoadout = function()
				return { "Default", "Heavy", "Gun" }
			end,
			send = function() end,
			lockPlayer = function() end,
			unlockPlayer = function() end,
			recordResult = function() end,
			onEnded = function() end,
		}
		local m = Match.new(1, a, b, deps)
		m:Start()
		eq(m.phase, "Selection")
		eq(#m.offers[1], 3)
		assert(not table.find(m.offers[1], "Verity"))
		assert(m:HandleSelect(a, m.id, 1, m.offers[1][1]))
		assert(m:HandleSelect(b, m.id, 1, m.offers[2][1]))
		eq(m.phase, "Aiming")
		m:HandleAim(a, m.id, 1, 1, 0.3)
		m:HandleAim(b, m.id, 1, -1, 0.2)
		eq(m.phase, "Launch")
		now = 100
		m:Update(now)
		eq(m.phase, "Combat")
		for i = 1, 3600 do
			m:FixedStep(1 / 60)
			if m.phase ~= "Combat" then
				break
			end
		end
		eq(m.phase, "RoundResult")
		m:End()
		eq(m.sim, nil)
	end)
	return results
end
return T
