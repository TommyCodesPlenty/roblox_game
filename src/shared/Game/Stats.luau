--[[
	Stats: turns a player's saved data into the numbers a flight uses.
	Server and client both call this, so the shop can show "next level" previews that match.

	ctx (optional) holds things that are not in the save:
	  Passes: { [key]: true }   owned gamepasses
	  Boosts: { Cash = n, Luck = n, Stardust = n }   extra multipliers (timed boosts, sky events)
]]

local Config = require(script.Parent.Parent.Config)

local Relics = Config.Relics
local Economy = Config.Economy

export type Stats = {
	Speed: number, -- metres per second at full thrust
	FuelMax: number, -- seconds of burn
	HitLoss: number, -- seconds of fuel lost per hit (layer 1)
	RamDamage: number, -- barrier damage per ram at full fuel
	Magnet: number, -- pickup radius as a share of the lane width
	Steer: number, -- lane widths per second
	WindResist: number, -- 0..1
	CashMult: number,
	StardustMult: number,
	Luck: number,
	AutoEfficiency: number, -- 0 when auto-launch is locked
	Discount: number, -- multiplier on Cash and Stardust upgrade prices
	RelicCash: number, -- for display
	RelicSpeed: number,
}

local Stats = {}

function Stats.Level(data, id: string): number
	local up = Config.Upgrades.ById[id]
	if not up then
		return 0
	end
	local tree = if up.Tree == "Cash" then data.Up elseif up.Tree == "Stardust" then data.SUp else data.CUp
	return (tree and tree[id]) or 0
end

-- Permanent bonuses from the relic index.
function Stats.RelicBonuses(data): (number, number)
	local cash, speed = 0, 0
	local relics = data.Relics or {}
	local prismatic = data.Prismatic or {}
	for layer = 1, #Relics.ByLayer do
		local complete = true
		for rarity, info in Relics.Rarities do
			local id = Relics.Id(layer, rarity)
			if (relics[id] or 0) > 0 then
				cash += info.CashBonus
			else
				complete = false
			end
			if (prismatic[id] or 0) > 0 then
				cash += info.CashBonus * 2
			end
		end
		if complete then
			speed += Relics.SetSpeedBonus
			cash += Relics.SetCashBonus
		end
	end
	return 1 + cash, 1 + speed
end

function Stats.Compute(data, ctx: any?): Stats
	ctx = ctx or {}
	local passes = ctx.Passes or {}
	local boosts = ctx.Boosts or {}
	local function lv(id)
		return Stats.Level(data, id)
	end

	local headStart = lv("HeadStart") * 5
	local engine = lv("Engine") + headStart
	local fuel = math.min(lv("Fuel") + headStart, 60)
	local hull = lv("Hull")

	local relicCash, relicSpeed = Stats.RelicBonuses(data)
	local coresTotal = data.CoresTotal or 0

	local autoLevel = lv("AutoPilot")
	local autoUnlocked = autoLevel > 0 or passes.AutoLaunch
	local autoEfficiency = 0
	if autoUnlocked then
		autoEfficiency = Economy.Auto.BaseEfficiency
			+ Economy.Auto.PerLevel * math.max(autoLevel - 1, 0)
			+ 0.1 * lv("AutoBoost")
	end

	return {
		Speed = 10 * 1.11 ^ engine * (1 + 0.08 * lv("CoreThrust")) * relicSpeed,
		FuelMax = 10 + 0.6 * fuel,
		HitLoss = 1.8 * 0.95 ^ hull,
		RamDamage = 10 * 1.13 ^ hull * (1 + 0.1 * lv("Breaker")) * (1 + 0.25 * lv("CoreRam")),
		Magnet = 0.055 + 0.006 * lv("Magnet"),
		Steer = 1.1 + 0.06 * lv("Stabilisers"),
		WindResist = math.min(0.045 * lv("Stabilisers"), 0.9),
		CashMult = 1.1 ^ lv("Economy")
			* (1 + Economy.Rebirth.CashBonusPerCore * coresTotal)
			* (1 + 0.3 * lv("CoreCash"))
			* relicCash
			* (if passes.DoubleCash then 2 else 1)
			* (boosts.Cash or 1),
		StardustMult = (1 + 0.2 * lv("StardustGain"))
			* (1 + 0.15 * lv("CoreLuck"))
			* (if passes.DoubleStardust then 2 else 1)
			* (boosts.Stardust or 1),
		Luck = (1 + 0.1 * lv("Luck"))
			* (1 + 0.2 * lv("CoreLuck"))
			* (if passes.UltraLucky then 1.5 else 1)
			* (boosts.Luck or 1),
		AutoEfficiency = autoEfficiency,
		Discount = 0.97 ^ lv("Thrifty"),
		RelicCash = relicCash,
		RelicSpeed = relicSpeed,
	}
end

-- Which rocket model to show: a new look every few Engine levels.
Stats.RocketTiers = { 0, 15, 35, 60, 90 }
function Stats.RocketTier(data): number
	local engine = Stats.Level(data, "Engine") + Stats.Level(data, "HeadStart") * 5
	local tier = 1
	for i, needed in Stats.RocketTiers do
		if engine >= needed then
			tier = i
		end
	end
	return tier
end

return Stats
