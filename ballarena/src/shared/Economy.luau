--[[
	Economy: coins, rarities and the two ball dispensers.

	Coins: a win, a loss and a draw each pay a fixed amount (MatchReward).
	Dispensers: each pool has its own list of balls and its own price.
	  Brainrot  only the balls listed in `ids`
	  Normal    every other ball
	A ball's chance comes from its rarity weight, shared between the balls of that rarity.
]]

local Economy = {
	CoinsPerWin = 100,
	CoinsPerLoss = 20,
	CoinsPerDraw = 20,
	RollCost = 0,
}

Economy.Pools = {
	Brainrot = {
		name = "Brainrot Dispenser",
		ids = { "Tung", "Verity", "SixSeven" },
		cost = 0,
		weights = {},
	},
	Normal = { name = "Normal Ball Dispenser", allOther = true, cost = 0, weights = {} },
}
-- The order the dispensers are shown in
Economy.PoolOrder = { "Normal", "Brainrot" }

local tiers = {
	Common = { weight = 65, order = 1, color = Color3.fromRGB(210, 220, 239) },
	Rare = { weight = 24.5, order = 2, color = Color3.fromRGB(103, 194, 255) },
	Epic = { weight = 8, order = 3, color = Color3.fromRGB(197, 135, 255) },
	Legendary = { weight = 2, order = 4, color = Color3.fromRGB(255, 204, 89) },
	Mythic = { weight = 0.5, order = 5, color = Color3.fromRGB(255, 116, 190) },
}
Economy.Rarities = tiers

function Economy.MatchReward(verdict: string): number
	return if verdict == "win"
		then Economy.CoinsPerWin
		elseif verdict == "loss" then Economy.CoinsPerLoss
		elseif verdict == "draw" then Economy.CoinsPerDraw
		else 0
end

function Economy.GetCost(poolId: string?): number?
	local pool = Economy.Pools[poolId or "Normal"]
	return pool and pool.cost
end

function Economy.GetPool(balls, poolId: string?): { string }
	local pool = Economy.Pools[poolId or "Normal"]
	if not pool then
		return {}
	end
	local ids = {}
	if pool.ids then
		for _, id in pool.ids do
			if balls[id] then
				table.insert(ids, id)
			end
		end
	else
		local excluded = {}
		for _, id in Economy.Pools.Brainrot.ids do
			excluded[id] = true
		end
		for id in balls do
			if not excluded[id] then
				table.insert(ids, id)
			end
		end
	end
	table.sort(ids)
	return ids
end

-- Preserve historical per-ball relative weights. Former store-only balls use
-- the existing average weight of their rarity, so they remain obtainable.
function Economy.BaseWeights(balls)
	local counts = {}
	for _, def in balls do
		if not def.freeClaim then
			counts[def.rarity] = (counts[def.rarity] or 0) + 1
		end
	end
	local weights = {}
	for id, def in balls do
		weights[id] = tiers[def.rarity].weight / math.max(1, counts[def.rarity] or 0)
	end
	return weights
end

function Economy.GetOdds(balls, poolId: string?)
	poolId = poolId or "Normal"
	local pool = Economy.GetPool(balls, poolId)
	local base = Economy.BaseWeights(balls)
	local sum = 0
	local odds = {}
	for _, id in pool do
		local weight = Economy.Pools[poolId].weights[id] or base[id]
		odds[id] = weight
		sum += weight
	end
	for id, value in odds do
		odds[id] = value / sum
	end
	return odds, pool
end

function Economy.Roll(balls, rng, poolId: string?): string
	local odds, pool = Economy.GetOdds(balls, poolId)
	local n = rng:NextNumber()
	local sum = 0
	for _, id in pool do
		sum += odds[id]
		if n < sum then
			return id
		end
	end
	return pool[#pool]
end

-- Which dispenser a ball comes from
function Economy.PoolOf(balls, id: string): string?
	for _, poolId in Economy.PoolOrder do
		if table.find(Economy.GetPool(balls, poolId), id) then
			return poolId
		end
	end
	return nil
end

return table.freeze(Economy)
