--[[
	Rarity tiers. Looks only: the card colour and how flashy a ball's effects are.
	They don't change any stat. Set a ball's tier with `rarity` in Config/Balls.luau.
]]

return {
	Order = { "Common", "Rare", "Epic", "Legendary", "Mythic" },
	Common = { name = "COMMON", color = { 170, 184, 204 }, trailLifetime = 0.25, satellites = 0 },
	Rare = { name = "RARE", color = { 150, 110, 255 }, trailLifetime = 0.35, satellites = 0 },
	Epic = { name = "EPIC", color = { 255, 62, 165 }, trailLifetime = 0.45, satellites = 2 },
	Legendary = { name = "LEGENDARY", color = { 255, 210, 62 }, trailLifetime = 0.6, satellites = 3 },
	Mythic = { name = "MYTHIC", color = {255, 116, 190}, trailLifetime = .6, satellites = 3 },
}
