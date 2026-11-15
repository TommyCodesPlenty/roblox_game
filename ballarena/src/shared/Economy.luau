local Economy = {
	CoinsPerWin = 100,
	RollCost = 0,
}

local tiers = {
	Common = { weight = 65, order = 1, color = Color3.fromRGB(210, 220, 239) },
	Rare = { weight = 24.5, order = 2, color = Color3.fromRGB(103, 194, 255) },
	Epic = { weight = 8, order = 3, color = Color3.fromRGB(197, 135, 255) },
	Legendary = { weight = 2, order = 4, color = Color3.fromRGB(255, 204, 89) },
	Mythic = { weight = 0.5, order = 5, color = Color3.fromRGB(255, 116, 190) },
}
for _, tier in tiers do
	table.freeze(tier)
end
Economy.Rarities = table.freeze(tiers)

function Economy.GetPool(balls)
	local ids = {}
	for id, def in balls do
		if not def.freeClaim then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

-- The tier weights apply to the whole tier, split equally among its balls.
function Economy.GetOdds(balls)
	local pool = Economy.GetPool(balls)
	local counts, odds = {}, {}
	local total = 0
	for _, id in pool do
		local rarity = balls[id].rarity
		if not counts[rarity] then
			total += tiers[rarity].weight
		end
		counts[rarity] = (counts[rarity] or 0) + 1
	end
	for _, id in pool do
		local rarity = balls[id].rarity
		odds[id] = tiers[rarity].weight / total / counts[rarity]
	end
	return odds, pool
end

function Economy.Roll(balls, rng)
	local odds, pool = Economy.GetOdds(balls)
	local threshold = rng:NextNumber()
	local cumulative = 0
	for _, id in pool do
		cumulative += odds[id]
		if threshold < cumulative then
			return id
		end
	end
	return pool[#pool]
end

return table.freeze(Economy)
