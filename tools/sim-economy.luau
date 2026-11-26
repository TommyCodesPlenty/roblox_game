--[[
	Economy simulator: plays the game with a bot, using the real flight and upgrade rules,
	and prints when each milestone happens. Use it after changing any number in Shared/Config.

	Usage (from the repo root):
		lune run tools/sim-economy [hours] [players]

	The bot: launches back to back (each flight plus 7 s to relaunch), grabs 55% of pickups,
	hits 20% of hazards, buys the cheapest useful upgrade, scans now and then, and rebirths as
	soon as it can. `players` = how many players share the server barriers (default 1).
]]

local process = require("@lune/process")
local loader = require("./lib/loader")
local roblox = require("@lune/roblox") :: any

local globals: { [string]: any } = { print = print, warn = print }
for key, value in roblox do
	globals[key] = value
end
loader.setGlobals(globals)

local hours = tonumber(process.args[1]) or 30
local players = tonumber(process.args[2]) or 1

local Config = loader.require("src/shared/Config/init.luau")
local Flight = loader.require("src/shared/Game/Flight.luau")
local Progress = loader.require("src/shared/Game/Progress.luau")
local Stats = loader.require("src/shared/Game/Stats.luau")

local Layers = Config.Layers
local Upgrades = Config.Upgrades

local data = Progress.NewData()
local time = 0
local barrierHp = Layers.Get(1).BarrierHP
local seed = 12345
local rngState = 99
local function rand()
	rngState = (rngState * 48271) % 2147483647
	return rngState / 2147483647
end

local function clock(seconds: number): string
	return string.format("%dh%02dm", seconds // 3600, (seconds % 3600) // 60)
end

local function short(n: number): string
	if n < 1e3 then
		return tostring(math.floor(n))
	end
	local units = { "K", "M", "B", "T", "Qa", "Qi" }
	local i = 0
	while n >= 1000 and i < #units do
		n /= 1000
		i += 1
	end
	return string.format("%.2f%s", n, units[i])
end

-- How much the bot wants each Cash upgrade (higher = buys it more readily).
local WANT =
	{ Engine = 1, Fuel = 0.9, Economy = 0.7, Hull = 0.45, Magnet = 0.15, Stabilisers = 0.1, HeatShield = 50 }
local SWANT = { Luck = 0.5, StardustGain = 0.5, Breaker = 1, AutoPilot = 0.3, Thrifty = 0.8 }
local CWANT =
	{ CoreCash = 1, CoreThrust = 1, HeadStart = 0.9, CoreLuck = 0.3, CoreRam = 0.8, AutoBoost = 0.2 }

local function shop(tree: string, wants)
	for _ = 1, 500 do
		local best, bestScore = nil, math.huge
		for _, up in Upgrades.ByTree[tree] do
			local want = wants[up.Id] or 0
			-- Gate: the Storm Belt barrier needs Hull 5.
			if up.Id == "Hull" and data.Layer == 4 and Stats.Level(data, "Hull") < 5 then
				want = 20
			end
			if want > 0 and Progress.CanBuy(data, up.Id) then
				local score = Progress.UpgradeCost(data, up.Id) / want
				if score < bestScore then
					best, bestScore = up.Id, score
				end
			end
		end
		if not best then
			return
		end
		Progress.Buy(data, best)
	end
end

local lastLayer, lastRebirth = 0, -1
local flights = 0
print(`Simulating {hours} h, {players} player(s) on the barriers`)
while time < hours * 3600 do
	local stats = Stats.Compute(data)
	seed += 1
	local run = Flight.Generate(seed)
	local cap = Progress.Cap(data)
	local fights = Progress.CanFight(data)
	local result = Flight.BotRun(run, stats, cap, fights, 0.55, 0.2)
	flights += 1
	time += result.Duration + 7

	Progress.AddCash(data, result.Cash)
	data.Stardust += math.floor(result.Dust * stats.StardustMult + 0.5)
	data.BestAlt = math.max(data.BestAlt, result.Altitude)
	data.RecordAlt = math.max(data.RecordAlt, result.Altitude)
	data.BestRunCash = math.max(data.BestRunCash, result.Cash)

	if result.Damage > 0 then
		barrierHp -= result.Damage * players
		if barrierHp <= 0 then
			data.Layer += 1
			barrierHp = if data.Layer <= Layers.Count then Layers.Get(data.Layer).BarrierHP else math.huge
		end
	end

	shop("Cash", WANT)
	shop("Stardust", SWANT)
	shop("Cores", CWANT)

	-- Scan sometimes with spare Cash.
	if data.Layer >= Config.Economy.Scan.UnlockLayer and flights % 2 == 0 then
		local cost = Progress.ScanCost(data)
		if data.Cash >= cost then
			data.Cash -= cost
			local id, prismatic = Progress.RollRelic(Progress.ScanLayers(data), stats.Luck, 1, rand)
			data.Relics[id] = (data.Relics[id] or 0) + 1
			if prismatic then
				data.Prismatic[id] = (data.Prismatic[id] or 0) + 1
			end
		end
	end

	if data.Layer ~= lastLayer or data.Rebirths ~= lastRebirth then
		lastLayer, lastRebirth = data.Layer, data.Rebirths
		local found = 0
		for _ in data.Relics do
			found += 1
		end
		print(
			string.format(
				"%s  R%d  layer %d %-14s  flight %5.1fs alt %8s cash/flight %8s  E%d F%d Ec%d H%d  relics %d/40 cores %d dust %s",
				clock(time),
				data.Rebirths,
				data.Layer,
				Layers.Get(math.min(data.Layer, 8)).Name,
				result.Duration,
				short(result.Altitude),
				short(result.Cash),
				Stats.Level(data, "Engine"),
				Stats.Level(data, "Fuel"),
				Stats.Level(data, "Economy"),
				Stats.Level(data, "Hull"),
				found,
				data.CoresTotal,
				short(data.Stardust)
			)
		)
	end

	if Progress.AllBroken(data) and not data.Completed then
		data.Completed = true
		print(
			`*** Earth sky complete (Meteor King broken) at {clock(time)} after {data.Rebirths} rebirths ***`
		)
		break
	end

	if Progress.CanRebirth(data) then
		local _, cores = Progress.Rebirth(data)
		print(`--- rebirth {data.Rebirths} at {clock(time)}: +{cores} Cores`)
		barrierHp = Layers.Get(1).BarrierHP
	end
end
print(`Done: {clock(time)}, {flights} flights`)
