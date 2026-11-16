--[[
	Offline tests for the kit's pure modules. Runs outside Roblox with Lune (free):
		lune run tests/run.luau        (from the starter-kit folder)
]]
local Bag = require("../src/shared/Kit/Bag")
local Daily = require("../src/shared/Kit/Daily")
local Rarity = require("../src/shared/Kit/Rarity")
local RateLimit = require("../src/shared/Kit/RateLimit")
local Sampling = require("../src/shared/Kit/Sampling")
local Score = require("../src/shared/Kit/Score")
local Shop = require("../src/shared/Kit/Shop")

local passed, failed = 0, 0
local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print(`FAIL {name}: {err}`)
	end
end
local function eq(a, b, msg: string?)
	if a ~= b then
		error(`{msg or "expected equal"}: {tostring(a)} ~= {tostring(b)}`, 2)
	end
end

-- Small seeded generator standing in for Roblox's Random
local function rng(seed: number)
	local s = seed
	local r = {}
	function r:NextNumber()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
	function r:NextInteger(lo: number, hi: number)
		return lo + math.floor(self:NextNumber() * (hi - lo + 1))
	end
	return r
end

local tiers = { Common = { weight = 90 }, Rare = { weight = 9 }, Mythic = { weight = 1 } }
local items = {
	A = { rarity = "Common" },
	B = { rarity = "Common" },
	R = { rarity = "Rare" },
	M = { rarity = "Mythic" },
}

test("Rarity: tier weight is split between its items", function()
	local odds = Rarity.Odds(Rarity.FromTiers(items, tiers))
	eq(odds.A, 0.45)
	eq(math.floor(odds.M * 1000 + 0.5), 10)
end)

test("Rarity: luck boosts only rare entries", function()
	local entries = Rarity.FromTiers(items, tiers)
	local normal, lucky = Rarity.Odds(entries), Rarity.Odds(entries, 3)
	assert(lucky.M > normal.M * 2.4, "mythic should be ~2.5x (rare is boosted too)")
	assert(lucky.A < normal.A, "commons get relatively rarer")
end)

test("Rarity: rolls follow the odds", function()
	local entries = Rarity.FromTiers(items, tiers)
	local r, counts = rng(7), {}
	for _ = 1, 20000 do
		local id = Rarity.Roll(entries, r) :: string
		counts[id] = (counts[id] or 0) + 1
	end
	assert(math.abs(counts.A / 20000 - 0.45) < 0.02, `A {counts.A}`)
	assert(counts.M and counts.M > 100 and counts.M < 320, `M {counts.M}`)
	eq(Rarity.OneIn(0.004), "1 in 250")
end)

test("Daily: each goal pays once per day", function()
	local daily = Daily.new({
		{ field = "played", target = 1, reward = 50, text = "" },
		{ field = "played", target = 3, reward = 100, text = "" },
		{ field = "won", target = 1, reward = 70, text = "" },
	})
	local p, coins = daily:Advance(nil, { played = 1 })
	eq(coins, 50)
	p, coins = daily:Advance(p, { played = 1 })
	eq(coins, 0)
	p, coins = daily:Advance(p, { played = 5, won = 1 })
	eq(coins, 170)
	eq(p.played, 7)
	eq(daily:Key(86400 * 3 + 5), "3")
	eq(daily:Status(p)[2].done, true)
end)

test("Bag: validate, fill, change", function()
	local known = { A = {}, B = {}, C = {}, D = {} }
	local owned = { A = 1, B = 2, C = 1 }
	local slots = Bag.Validate({ "A", "A", "Z" }, owned, known, 3)
	eq(slots[1], "A")
	eq(slots[2], "")
	eq(slots[3], "")
	local filled = Bag.Fill(slots, owned, known, 3, { "C" })
	eq(Bag.Count(filled), 3)
	eq(filled[2], "C")
	local changed, why = Bag.Change(filled, owned, known, 3, "D", 1)
	eq(changed, nil)
	assert(why, "needs a reason")
	changed = Bag.Change(filled, owned, known, 3, "", 2) :: { string }
	eq(changed[2], "")
	eq(Bag.Change(filled, owned, known, 3, "A", 9), nil)
end)

test("Shop: price, unique, max", function()
	local cat = { Coil = { price = 100, unique = true }, Potion = { price = 10, max = 2 } }
	local data = { Coins = 120, items = {} }
	assert(Shop.Buy(cat, data, "Coil"))
	eq(data.Coins, 20)
	local ok, why = Shop.Buy(cat, data, "Coil")
	eq(ok, false)
	eq(why, "Already owned.")
	assert(Shop.Buy(cat, data, "Potion"))
	assert(Shop.Buy(cat, data, "Potion"))
	eq((Shop.Buy(cat, data, "Potion")), false)
	eq((Shop.Buy(cat, data, 42)), false)
	eq(Shop.List(cat)[1].id, "Potion")
end)

test("Score: best of 3 and draws", function()
	local s = Score.new({ "Blue", "Red" })
	Score.ApplyRound(s, "Blue")
	Score.ApplyRound(s, "draw")
	eq((Score.CheckEnd(s, 2, { WinsNeeded = 2, MaxRounds = 5 })), false)
	Score.ApplyRound(s, "Blue")
	local over, winner = Score.CheckEnd(s, 3, { WinsNeeded = 2, MaxRounds = 5 })
	eq(over, true)
	eq(winner, "Blue")
	local t = Score.new({ "Blue", "Red" })
	local _, w = Score.CheckEnd(t, 5, { WinsNeeded = 2, MaxRounds = 5 })
	eq(w, "draw")
end)

test("RateLimit: bursts then refills", function()
	local limit = RateLimit.new(2, 3)
	local key = {}
	eq(limit:Allow(key, 0), true)
	eq(limit:Allow(key, 0), true)
	eq(limit:Allow(key, 0), true)
	eq(limit:Allow(key, 0), false)
	eq(limit:Allow(key, 0.5), true)
end)

test("Sampling: distinct offers", function()
	local offer = Sampling.Offer({ "a", "b", "b", "c", "d" }, 3, rng(1))
	eq(#offer, 3)
	local seen = {}
	for _, id in offer do
		assert(not seen[id], "duplicate")
		seen[id] = true
	end
end)

print(`{passed} passed, {failed} failed`)
if failed > 0 then
	error("tests failed")
end
