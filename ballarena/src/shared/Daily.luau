local Daily = {}

Daily.Goals = table.freeze({
	{ field = "played", target = 1, coins = 50, text = "Finish a match" },
	{ field = "played", target = 3, coins = 100, text = "Finish three matches" },
	{ field = "won", target = 2, coins = 150, text = "Win two matches" },
})

function Daily.Day()
	return math.floor(os.time() / 86400)
end

local function count(record, field)
	local n = type(record) == "table" and record[field]
	return if type(n) == "number" and n >= 0 and n < math.huge then math.floor(n) else 0
end

-- Each day's thresholds are crossed only once, even when two servers merge results.
function Daily.Advance(previous, delta)
	local nextProgress = {
		played = count(previous, "played") + count(delta, "played"),
		won = count(previous, "won") + count(delta, "won"),
	}
	local coins = 0
	for _, goal in Daily.Goals do
		if count(previous, goal.field) < goal.target and nextProgress[goal.field] >= goal.target then
			coins += goal.coins
		end
	end
	return nextProgress, coins
end

return table.freeze(Daily)
