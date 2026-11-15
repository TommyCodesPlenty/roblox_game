local T = {}
local S = game.ReplicatedStorage.BallArena
local C = require(S.Config)
local E = require(S.Economy)
local D = require(script.Parent.DataServiceMock)
local M = require(script.Parent.MockStore)
local function eq(a, b)
	assert(a == b, tostring(a) .. " != " .. tostring(b))
end
local function player(id)
	local p = { UserId = id, Name = "CurrencyQA" .. id, Parent = true, attrs = {} }
	function p:SetAttribute(k, v)
		self.attrs[k] = v
	end
	return p
end
function T.Run()
	M.records = {}
	M.fail = false
	M.delay = nil
	D.Init(C)
	local result = {}
	local function test(name, fn)
		local ok, err = pcall(fn)
		result[#result + 1] = { name = name, passed = ok, error = if ok then nil else tostring(err) }
	end
	test("100 win / 20 loss / 20 draw; unique receipts and persisted balances", function()
		for i, v in { "win", "loss", "draw" } do
			local p = player(9600 + i)
			D.Load(p)
			eq(D.RecordResult(p, v, "forfeit", "match-" .. i), E.MatchReward(v))
			eq(p.attrs.Coins, E.MatchReward(v))
			eq(D.RecordResult(p, v, "forfeit", "match-" .. i), 0)
			eq(p.attrs.Coins, E.MatchReward(v))
			D.Release(p)
			D.Load(p)
			eq(p.attrs.Coins, E.MatchReward(v))
			eq(D.RecordResult(p, v, "forfeit", "match-" .. i), 0)
			D.Release(p)
		end
	end)
	test("Completed match returns base coins and existing daily bonus remains independent", function()
		local p = player(9610)
		D.Load(p)
		eq(D.RecordResult(p, "win", "rounds", "normal-result"), 100)
		assert(p.attrs.Coins >= 100)
		local expected = p.attrs.Coins
		D.Release(p)
		D.Load(p)
		eq(p.attrs.Coins, expected)
		eq(D.RecordResult(p, "win", "rounds", "normal-result"), 0)
		eq(p.attrs.Coins, expected)
		D.Release(p)
	end)
	test("Cancelled and unstarted matches earn nothing; forfeits pay both once", function()
		local Match = require(game.ServerScriptService.BallArena.Match)
		local a, b = player(9620), player(9621)
		D.Load(a)
		D.Load(b)
		local n = 0
		local deps = {
			resultId = "forfeit-id",
			config = C,
			rng = Random.new(4),
			abilities = require(S.Sim.Abilities),
			modules = {
				CombatSim = require(S.Sim.CombatSim),
				Sampling = require(S.Sampling),
				MatchRules = require(S.MatchRules),
			},
			now = function()
				return 0
			end,
			getLoadout = function()
				return { "Default", "Heavy", "Gun" }
			end,
			send = function() end,
			lockPlayer = function() end,
			unlockPlayer = function() end,
			onEnded = function() end,
			recordResult = function(...)
				n += 1
				return D.RecordResult(...)
			end,
		}
		local m = Match.new(1, a, b, deps)
		m:HandlePlayerLeft(a)
		eq(n, 0)
		m = Match.new(1, a, b, deps)
		m:Start()
		m:End()
		eq(n, 0)
		m = Match.new(2, a, b, deps)
		m:Start()
		m:HandlePlayerLeft(a)
		eq(n, 2)
		eq(a.attrs.Coins, 20)
		eq(b.attrs.Coins, 100)
		eq(m.result.coins[1], 20)
		eq(m.result.coins[2], 100)
		m:HandlePlayerLeft(a)
		m:_finishMatch(2, "forfeit")
		m:End()
		eq(n, 2)
		D.Release(a)
		D.Release(b)
		eq(M.records.u_9620.coins, 20)
		eq(M.records.u_9621.coins, 100)
	end)
	test("Two complete disjoint pools, correct brainrot IDs, normalized relative weights", function()
		local a = E.GetPool(C.Balls, "Brainrot")
		local b = E.GetPool(C.Balls, "Normal")
		eq(#a, 3)
		for _, id in { "Tung", "Verity", "SixSeven" } do
			assert(table.find(a, id))
			assert(not table.find(b, id))
		end
		for id in C.Balls do
			assert(table.find(a, id) or table.find(b, id))
		end
		local base = E.BaseWeights(C.Balls)
		for _, pool in { "Brainrot", "Normal" } do
			local odds = E.GetOdds(C.Balls, pool)
			local total = 0
			for _, v in odds do
				total += v
			end
			assert(math.abs(total - 1) < 1e-9)
			local rng = Random.new(991)
			for i = 1, 3000 do
				assert(table.find(E.GetPool(C.Balls, pool), E.Roll(C.Balls, rng, pool)))
			end
			eq(E.GetCost(pool), 0)
		end
		local odds = E.GetOdds(C.Balls, "Normal")
		assert(math.abs(odds.Default / odds.Gun - base.Default / base.Gun) < 1e-9)
	end)
	test("Reveal cards and inventory grants stay inside their selected pool", function()
		local L = require(S.DispenserRevealLayout)
		local settings = require(S.DispenserRevealConfig)
		local p = player(9630)
		D.Load(p)
		for _, poolId in { "Brainrot", "Normal" } do
			local pool = E.GetPool(C.Balls, poolId)
			for _, id in pool do
				local cards = L.Build(id, C.Balls, E, Random.new(2), settings, poolId)
				eq(cards[settings.WinnerIndex], id)
				for _, v in cards do
					assert(table.find(pool, v))
				end
			end
			for i = 1, 10 do
				local id, message = D.Roll(p, poolId)
				assert(id, message)
				assert(table.find(pool, id))
			end
		end
		local counts = game.HttpService:JSONDecode(p.attrs.BallInventory)
		local slots = p.attrs.BallLoadout
		D.Release(p)
		D.Load(p)
		local after = game.HttpService:JSONDecode(p.attrs.BallInventory)
		for id, n in counts do
			eq(after[id], n)
		end
		eq(slots, p.attrs.BallLoadout)
		D.Release(p)
	end)
	test("No store or how-to-play board; one floor; one dispenser per pool", function()
		local root = workspace.BallArena
		local n = 0
		for _, v in root:GetDescendants() do
			assert(
				v.Name ~= "ShopArea"
					and v.Name ~= "StoreInteraction"
					and v.Name ~= "HowToPlay"
					and v.Name ~= "QuickStart"
					and v.Name ~= "OpenBallStore"
			)
			if v.Name == "LobbyFloor" then
				n += 1
			end
		end
		eq(n, 1)
		eq(#root.MainLobby.Dispensers:GetChildren(), 2)
		for poolId in E.Pools do
			local machine = root.MainLobby.Dispensers[poolId]
			eq(machine:GetAttribute("PoolId"), poolId)
			eq(machine.PrimaryPart.OpenBallDispenser:GetAttribute("PoolId"), poolId)
		end
	end)
	return result
end
return T
