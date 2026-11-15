local Economy = {
	CoinsPerWin = 100,
	RollCost = 500,
}

function Economy.GetPool(balls)
	local ids = {}
	for id in balls do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

return table.freeze(Economy)
