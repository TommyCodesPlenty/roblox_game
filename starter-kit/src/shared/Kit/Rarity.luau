--[[
	Rarity: weighted random rolls with luck. Pure Luau (no Roblox APIs), so the same
	code runs on the server, the client (for showing odds) and in Lune tests.

	Built from Ball Arena's dispenser odds (shared/Economy.luau).

	  local entries = Rarity.FromTiers(items, tiers)   -- split each tier's weight across its items
	  local odds = Rarity.Odds(entries, luck)          -- { [id] = chance 0..1 }
	  local id = Rarity.Roll(entries, Random.new(), luck)

	`items`  = { [id] = { rarity = "Rare" } }
	`tiers`  = { Rare = { weight = 24.5, order = 2 } }
	`luck`   = 1 means normal odds. Luck 2 doubles the weight of every entry whose normal
	           chance is below `rareBelow` (default 10 %), so rare things get rarer-friendly
	           without touching commons.
	`rng`    = a Random, or anything with :NextNumber() returning 0 <= n < 1.
]]

export type Entry = { id: string, weight: number }

local Rarity = {}

-- One entry per item; a tier's weight is shared equally by the items in that tier.
function Rarity.FromTiers(items: { [string]: any }, tiers: { [string]: any }): { Entry }
	local perTier = {}
	for _, def in items do
		perTier[def.rarity] = (perTier[def.rarity] or 0) + 1
	end
	local entries = {}
	for id, def in items do
		local tier = tiers[def.rarity]
		assert(tier, `Rarity: item {id} has unknown rarity {def.rarity}`)
		table.insert(entries, { id = id, weight = tier.weight / perTier[def.rarity] })
	end
	-- Stable order so a given random number always maps to the same item
	table.sort(entries, function(a, b)
		return a.id < b.id
	end)
	return entries
end

local function total(entries: { Entry }): number
	local sum = 0
	for _, e in entries do
		sum += math.max(0, e.weight)
	end
	return sum
end

-- Applies luck and returns a new list of entries.
function Rarity.WithLuck(entries: { Entry }, luck: number?, rareBelow: number?): { Entry }
	luck = math.max(1, luck or 1)
	if luck == 1 then
		return entries
	end
	local threshold = (rareBelow or 0.1) * total(entries)
	local out = table.create(#entries)
	for i, e in entries do
		local w = math.max(0, e.weight)
		out[i] = { id = e.id, weight = if w < threshold then w * luck else w }
	end
	return out
end

function Rarity.Odds(entries: { Entry }, luck: number?, rareBelow: number?): { [string]: number }
	local lucky = Rarity.WithLuck(entries, luck, rareBelow)
	local sum = total(lucky)
	local odds = {}
	for _, e in lucky do
		odds[e.id] = if sum > 0 then math.max(0, e.weight) / sum else 0
	end
	return odds
end

function Rarity.Roll(entries: { Entry }, rng, luck: number?, rareBelow: number?): string?
	local lucky = Rarity.WithLuck(entries, luck, rareBelow)
	local sum = total(lucky)
	if sum <= 0 then
		return nil
	end
	local n = rng:NextNumber() * sum
	for _, e in lucky do
		n -= math.max(0, e.weight)
		if n < 0 then
			return e.id
		end
	end
	return lucky[#lucky].id
end

-- "1 in 250" style text for odds screens.
function Rarity.OneIn(chance: number): string
	if chance <= 0 then
		return "never"
	end
	local n = 1 / chance
	return if n < 10 then string.format("1 in %.1f", n) else `1 in {math.floor(n + 0.5)}`
end

return table.freeze(Rarity)
