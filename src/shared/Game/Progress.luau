--[[
	Progress: the save data shape and every rule that changes it (buy, rebirth, scan cost, barrier
	cap). Pure functions with no Roblox services, so the server, the client (for previews) and the
	economy simulator (tools/sim-economy.luau) all use the same rules.
]]

local Config = require(script.Parent.Parent.Config)
local Stats = require(script.Parent.Stats)

local Upgrades = Config.Upgrades
local Layers = Config.Layers
local Economy = Config.Economy

local Progress = {}

Progress.Version = 1

function Progress.NewData()
	return {
		Version = Progress.Version,
		Cash = 0,
		Stardust = 0,
		Cores = 0, -- spendable in the Core tree
		CoresTotal = 0, -- ever earned, each gives a permanent Cash bonus
		Rebirths = 0,
		Up = {}, -- Cash tree levels
		SUp = {}, -- Stardust tree levels
		CUp = {}, -- Core tree levels
		Layer = 1, -- highest unlocked layer; its barrier blocks you until broken
		BestAlt = 0, -- best altitude this rebirth
		RecordAlt = 0, -- best altitude ever
		BestRunCash = 0, -- best single flight's Cash this rebirth
		RunCash = 0, -- Cash earned this rebirth (decides Cores)
		TotalCash = 0,
		Relics = {}, -- [relic id] = count
		Prismatic = {}, -- [relic id] = count
		FreeScans = 1,
		Scans = 0,
		Launches = 0,
		Daily = { Day = 0, Streak = 0 },
		Codes = {},
		Boosts = {}, -- [Cash|Luck|Stardust] = unix time it ends
		LastOnline = 0,
		AutoLaunch = false,
		Completed = false, -- broke the Meteor King
		PlaySeconds = 0,
		Islands = {}, -- [island id] = true once landed on
		Chests = {}, -- [island id] = unix time the chest was last opened
	}
end

-- Fills in fields added after a save was made.
function Progress.Reconcile(data)
	local template = Progress.NewData()
	for key, value in template do
		if data[key] == nil then
			data[key] = if type(value) == "table" then table.clone(value) else value
		end
	end
	data.Version = Progress.Version
	return data
end

-- Altitude of the barrier that stops this player (the top of their highest unlocked layer).
function Progress.Cap(data): number
	return Layers.Get(data.Layer).Top
end

-- Can this player's rocket fight their current barrier? (false at the world's edge or when the
-- barrier's gate upgrade is missing). Returns ok, reason.
function Progress.CanFight(data): (boolean, string?)
	if Progress.AllBroken(data) then
		return false, nil
	end
	local gate = Layers.Get(data.Layer).RamGate
	if gate and Stats.Level(data, gate.Upgrade) < gate.Level then
		return false, gate.Text
	end
	return true, nil
end

-- True when every barrier is broken (the cap is then just the edge of the Earth sky).
function Progress.AllBroken(data): boolean
	return data.Layer > Layers.Count
end

function Progress.UpgradeUnlocked(data, upgrade): boolean
	return data.Layer >= (upgrade.UnlockLayer or 1)
end

function Progress.UpgradeCost(data, id: string): number
	local upgrade = Upgrades.ById[id]
	local stats = Stats.Compute(data)
	return Upgrades.Cost(upgrade, Stats.Level(data, id), stats.Discount)
end

-- Returns ok, reason.
function Progress.CanBuy(data, id: string): (boolean, string?)
	local upgrade = Upgrades.ById[id]
	if not upgrade then
		return false, "Unknown upgrade"
	end
	if not Progress.UpgradeUnlocked(data, upgrade) then
		return false, `Unlocks in {Layers.Get(upgrade.UnlockLayer :: number).Name}`
	end
	local level = Stats.Level(data, id)
	if upgrade.Max and level >= upgrade.Max then
		return false, "Maxed"
	end
	local cost = Progress.UpgradeCost(data, id)
	local wallet = if upgrade.Tree == "Cash"
		then "Cash"
		elseif upgrade.Tree == "Stardust" then "Stardust"
		else "Cores"
	if (data[wallet] or 0) < cost then
		return false, `Not enough {wallet}`
	end
	return true, nil
end

function Progress.Buy(data, id: string): (boolean, string?)
	local ok, reason = Progress.CanBuy(data, id)
	if not ok then
		return false, reason
	end
	local upgrade = Upgrades.ById[id]
	local cost = Progress.UpgradeCost(data, id)
	local wallet = if upgrade.Tree == "Cash"
		then "Cash"
		elseif upgrade.Tree == "Stardust" then "Stardust"
		else "Cores"
	local treeKey = if upgrade.Tree == "Cash" then "Up" elseif upgrade.Tree == "Stardust" then "SUp" else "CUp"
	data[wallet] -= cost
	data[treeKey][id] = (data[treeKey][id] or 0) + 1
	return true, nil
end

function Progress.RebirthLayer(data): number
	return Economy.RebirthLayer(data.Rebirths)
end

function Progress.CanRebirth(data): (boolean, string?)
	local needed = Progress.RebirthLayer(data)
	if data.Layer <= needed then
		return false, `Break the {Layers.Get(needed).Barrier} first`
	end
	return true, nil
end

function Progress.RebirthCores(data): number
	return Economy.CoresFor(data.RunCash)
end

function Progress.Rebirth(data): (boolean, number | string)
	local ok, reason = Progress.CanRebirth(data)
	if not ok then
		return false, reason :: string
	end
	local cores = Progress.RebirthCores(data)
	data.Cores += cores
	data.CoresTotal += cores
	data.Rebirths += 1
	data.Cash = 0
	data.Up = {}
	data.Layer = 1
	data.BestAlt = 0
	data.BestRunCash = 0
	data.RunCash = 0
	return true, cores
end

-- Adds a flight's Cash (keeps the run and lifetime totals in step).
function Progress.AddCash(data, amount: number)
	amount = math.max(0, math.floor(amount))
	data.Cash += amount
	data.RunCash += amount
	data.TotalCash += amount
end

function Progress.ScanCost(data): number
	local S = Economy.Scan
	return math.max(S.MinCost, math.floor(data.BestRunCash * S.CostOfBestRun))
end

-- The highest layer a scan can roll from: the highest layer you have flown into this rebirth,
-- or any layer you unlocked before (relics stay findable after a rebirth).
function Progress.ScanLayers(data): number
	local flown = Layers.At(math.max(data.BestAlt - 0.01, 0)).Index
	return math.max(flown, 1)
end

-- Rolls a relic: returns relic id and whether it is Prismatic. rand() returns 0..1.
function Progress.RollRelic(
	layer: number,
	luck: number,
	prismaticMult: number,
	rand: () -> number
): (string, boolean)
	local Relics = Config.Relics
	local weights = Relics.Weights(luck)
	local total = 0
	for _, w in weights do
		total += w
	end
	local pick = rand() * total
	local rarity = #weights
	for i, w in weights do
		pick -= w
		if pick <= 0 then
			rarity = i
			break
		end
	end
	local prismatic = rand() < Relics.PrismaticChance * prismaticMult * math.max(1, luck) ^ 0.5
	return Relics.Id(layer, rarity), prismatic
end

return Progress
