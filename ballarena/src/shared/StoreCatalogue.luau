local Balls = require(script.Parent.Config.Balls)
local Stats = require(script.Parent.BallStats)
local items = {}
for _, id in { "Verity", "Zone", "CR6", "Tung" } do
	local d = Balls[id]
	table.insert(items, {
		id = id,
		category = "Balls",
		name = d.displayName,
		description = d.description,
		health = d.maxHealth,
		impactDamage = d.impactDamage,
		ability = Stats.Ability(d),
		price = "Free",
		state = "available",
	})
end
return { Items = items, States = { available = true, owned = true, unavailable = true } }
