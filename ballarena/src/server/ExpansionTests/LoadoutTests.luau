local T = {}
local Shared = game.ReplicatedStorage.BallArena
local Config = require(Shared.Config)
local L = require(Shared.Loadout)
local D = require(script.Parent.DataServiceMock)
local M = require(script.Parent.MockStore)
local function eq(a, b, msg)
	assert(a == b, (msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a))
end
local function player(id)
	local p = { UserId = id, Name = "LoadoutTest" .. id, attrs = {}, Parent = true }
	function p:SetAttribute(k, v)
		self.attrs[k] = v
	end
	function p:GetAttribute(k)
		return self.attrs[k]
	end
	return p
end
local function slots(p)
	return game.HttpService:JSONDecode(p.attrs.BallLoadout)
end
local function yes()
	return true
end
function T.Run()
	M.records = {}
	M.fail = false
	M.delay = nil
	D.Init(Config)
	local result = {}
	local function test(name, fn)
		local ok, err = pcall(fn)
		table.insert(result, { name = name, passed = ok, error = if ok then nil else tostring(err) })
	end
	test("New player starter loadout and unique ownership", function()
		local p = player(9101)
		D.Load(p)
		assert(L.Equal(D.GetLoadout(p), { "Default", "Heavy", "Gun" }))
		eq(#D.GetOwnedBalls(p), 3)
		eq(p.attrs.InventoryReady, true)
		D.Release(p)
	end)
	test("Saved ID repair never equips unowned balls", function()
		eq(L.Equal({ "Default", "Heavy", "Gun", "CR6" }, { "Default", "Heavy", "Gun" }), false)
		local r = L.Validate(
			{ "Gun", "Verity", "Verity" },
			{ Verity = 1, Zone = 1 },
			Config.Balls,
			true,
			{ "Default", "Heavy", "Gun" }
		)
		eq(L.Count(r), 2)
		assert(not table.find(r, "Gun"))
		assert(not table.find(r, "Default"))
		assert(table.find(r, "Zone"))
		local p = player(9102)
		M.records.u_9102 =
			{ ballCounts = { Verity = 1, Zone = 1 }, loadout = { "Bogus", "Verity", "Verity" } }
		D.Load(p)
		local s = D.GetLoadout(p)
		eq(L.Count(s), 3)
		eq(s[2], "Verity")
		assert(not table.find(s, "Bogus"))
		D.Release(p)
	end)
	test("Only owned distinct valid IDs and slot bounds", function()
		local p = player(9103)
		D.Load(p)
		for _, request in
			{
				{ "Verity", 1 },
				{ "Default", 2 },
				{ "Default", 0 },
				{ "Default", 4 },
				{ "Default", 1.5 },
				{
					"Default",
					0 / 0,
				},
				{
					false,
					1,
				},
			}
		do
			eq(D.SetLoadoutSlot(p, request[1], request[2], yes), false)
		end
		assert(L.Equal(slots(p), { "Default", "Heavy", "Gun" }))
		D.Release(p)
	end)
	test("Equip, unequip, replace, incomplete ready rejection and confirmed state", function()
		local p = player(9104)
		D.Load(p)
		eq(D.ClaimFree(p, "Verity"), true)
		eq(game.HttpService:JSONDecode(p.attrs.BallInventory).Verity, 1)
		eq(D.SetLoadoutSlot(p, "", 2, yes), true)
		eq(D.GetLoadout(p), nil)
		eq(L.Count(slots(p)), 2)
		eq(D.SetLoadoutSlot(p, "Verity", 2, yes), true)
		eq(slots(p)[2], "Verity")
		eq(D.SetLoadoutSlot(p, "Heavy", 1, yes), true)
		assert(L.Equal(D.GetLoadout(p), { "Heavy", "Verity", "Gun" }))
		D.Release(p)
		D.Load(p)
		assert(L.Equal(D.GetLoadout(p), { "Heavy", "Verity", "Gun" }))
		assert(table.find(D.GetOwnedBalls(p), "Verity"))
		D.Release(p)
	end)
	test("Rapid claims are unique while transaction yields", function()
		local p = player(9105)
		D.Load(p)
		M.delay = 0.04
		local finished = false
		local first
		task.spawn(function()
			first = D.ClaimFree(p, "CR6")
			finished = true
		end)
		task.wait(0.01)
		eq(D.ClaimFree(p, "CR6"), false)
		while not finished do
			task.wait()
		end
		M.delay = nil
		eq(first, true)
		eq(D.ClaimFree(p, "CR6"), false)
		eq(M.records.u_9105.ballCounts.CR6, 1)
		local n = 0
		for _, id in D.GetOwnedBalls(p) do
			if id == "CR6" then
				n += 1
			end
		end
		eq(n, 1)
		D.Release(p)
	end)
	test("Match-locked edits and transaction failure leave confirmed slots intact", function()
		local p = player(9106)
		D.Load(p)
		local before = table.clone(slots(p))
		eq(
			D.SetLoadoutSlot(p, "", 1, function()
				return false
			end),
			false
		)
		assert(L.Equal(slots(p), before))
		M.fail = true
		eq(D.SetLoadoutSlot(p, "", 1, yes), false)
		assert(L.Equal(slots(p), before))
		M.fail = false
		D.Release(p)
	end)
	test("Failed loading never overwrites saved record", function()
		local p = player(9107)
		local record = { ballCounts = { Verity = 1 }, loadout = { "Verity", "Gun", "Heavy" } }
		M.records.u_9107 = record
		M.fail = true
		D.Load(p)
		eq(p.attrs.SaveMode, "Temporary")
		eq(D.SetLoadoutSlot(p, "", 1, yes), true)
		eq(D.ClaimFree(p, "Zone"), false)
		D.Release(p)
		M.fail = false
		eq(M.records.u_9107, record)
		eq(M.records.u_9107.loadout[1], "Verity")
	end)
	test("Countdown validation, cancellation and lock revalidation", function()
		local Lobby = require(game.ServerScriptService.BallArena.Lobby)
		local a, b = {}, {}
		local valid = { [a] = true, [b] = false }
		local now = 0
		local starts = 0
		local lobby = Lobby.new({
			arenaCount = 1,
			readyCountdown = 3,
			now = function()
				return now
			end,
			canStart = function(p)
				return valid[p]
			end,
			startMatch = function()
				starts += 1
			end,
			onChanged = function() end,
		})
		local presence = { [a] = { arenaId = 1, pad = 1 }, [b] = { arenaId = 1, pad = 2 } }
		lobby:Update(presence)
		eq(lobby:GetArena(1).state, "Open")
		valid[b] = true
		lobby:Update(presence)
		eq(lobby:GetArena(1).state, "Countdown")
		valid[a] = false
		now = 4
		lobby:Update(presence)
		eq(starts, 0)
		eq(lobby:GetArena(1).state, "Open")
		lobby:_begin(lobby:GetArena(1), a, b)
		eq(starts, 0)
		valid[a] = true
		lobby:Update(presence)
		now = 8
		lobby:Update(presence)
		eq(starts, 1)
	end)
	test("Match copies three choices for all rounds and preserves secrecy", function()
		local Match = require(game.ServerScriptService.BallArena.Match)
		local a, b = player(-11), player(-12)
		local current = { "Verity", "CR6", "Zone" }
		local now = 0
		local deps = {
			config = Config,
			abilities = require(Shared.Sim.Abilities),
			modules = {
				CombatSim = require(Shared.Sim.CombatSim),
				Sampling = require(Shared.Sampling),
				MatchRules = require(Shared.MatchRules),
			},
			rng = Random.new(4),
			now = function()
				return now
			end,
			getLoadout = function()
				return current
			end,
			send = function() end,
			lockPlayer = function() end,
			unlockPlayer = function() end,
			recordResult = function() end,
			onEnded = function() end,
		}
		local m = Match.new(1, a, b, deps)
		m:Start()
		assert(L.Equal(m.offers[1], current))
		current[1] = "Tung"
		m:_enterSelection()
		eq(m.offers[1][1], "Verity")
		eq(m:HandleSelect(a, m.id, m.round, "Tung"), false)
		eq(m:HandleSelect(a, m.id, m.round, "Verity"), true)
		eq(m:GetStateFor(b).myChoice, nil)
		eq(m:GetStateFor(b).balls, nil)
		local other = Match.new(2, a, b, deps)
		other:Start()
		eq(other.offers[1][1], "Tung")
		eq(m.offers[1][1], "Verity")
		m:End()
		other:End()
	end)
	return result
end
return T
