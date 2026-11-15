--[[
	Picks the ball cards offered each round from a player's owned inventory.
	Works for any inventory size: 3 owned -> all 3 in random order; 20 owned -> 3 random
	distinct ones. `rng` is a Random object (or anything with :NextInteger(min, max)).
]]

local Sampling = {}

-- Returns up to `count` distinct ids from `owned`, in random order.
function Sampling.Offer(owned: { string }, count: number, rng): { string }
	-- Deduplicate while keeping the original order
	local pool, seen = {}, {}
	for _, id in owned do
		if not seen[id] then
			seen[id] = true
			table.insert(pool, id)
		end
	end
	-- Partial Fisher-Yates shuffle
	local n = #pool
	local take = math.min(count, n)
	for i = 1, take do
		local j = rng:NextInteger(i, n)
		pool[i], pool[j] = pool[j], pool[i]
	end
	local result = table.create(take)
	for i = 1, take do
		result[i] = pool[i]
	end
	return result
end

function Sampling.Pick(list: { any }, rng): any
	return list[rng:NextInteger(1, #list)]
end

return Sampling
