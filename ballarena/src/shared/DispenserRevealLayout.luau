local L = {}
function L.CardWidth(viewport, settings)
	return 2 * math.floor(math.clamp(viewport / 4.6, settings.MinCardWidth, settings.MaxCardWidth) / 2)
end
function L.Offset(index, width, gap, viewport)
	return viewport / 2 - ((index - 1) * (width + gap) + width / 2)
end
function L.Ease(t, power)
	return 1 - (1 - math.clamp(t, 0, 1)) ^ power
end
function L.Build(award, balls, economy, rng, settings, poolId)
	local pool = economy.GetPool(balls, poolId)
	assert(table.find(pool, award), "Award is not in the current dispenser pool")
	local cards = {}
	for i = 1, settings.CardCount do
		cards[i] = economy.Roll(balls, rng, poolId)
	end
	cards[settings.WinnerIndex] = award
	return cards
end
return table.freeze(L)
