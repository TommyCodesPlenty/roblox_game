--[[
	Relics found with Radar Scans (RelicService). Each layer has 5 relics, one per rarity.
	A scan picks the rarity first (weights below, shifted by luck), then that layer's relic.
	A tiny share of finds are Prismatic: same relic, rainbow, double bonus, announced to the server.

	Bonuses are permanent and count each relic once (and its Prismatic once more):
	  CashBonus: added to the relic Cash multiplier (0.02 = +2%)
	Completing all 5 relics of a layer adds SetSpeedBonus to climb speed.
]]

export type Rarity = {
	Name: string,
	Weight: number,
	CashBonus: number,
	Color: Color3,
}

local Relics = {}

Relics.Rarities = {
	{ Name = "Common", Weight = 55, CashBonus = 0.03, Color = Color3.fromRGB(200, 200, 200) },
	{ Name = "Uncommon", Weight = 28, CashBonus = 0.06, Color = Color3.fromRGB(90, 220, 110) },
	{ Name = "Rare", Weight = 12, CashBonus = 0.12, Color = Color3.fromRGB(70, 150, 255) },
	{ Name = "Epic", Weight = 4, CashBonus = 0.25, Color = Color3.fromRGB(190, 90, 255) },
	{ Name = "Legendary", Weight = 1, CashBonus = 0.5, Color = Color3.fromRGB(255, 190, 40) },
} :: { Rarity }

Relics.PrismaticChance = 1 / 750
Relics.SetSpeedBonus = 0.05
Relics.SetCashBonus = 0.15

-- [layer] = { five names, Common to Legendary }
Relics.ByLayer = {
	{ "Lost Kite", "Paper Plane", "Crop Duster Bolt", "Golden Feather", "First Flight Medal" },
	{ "Cloud Puff Jar", "Rain Gauge", "Weather Vane", "Rainbow Shard", "Cloud Whale Pearl" },
	{ "Jet Fuel Cap", "Pilot Wings", "Black Box", "Contrail Ribbon", "Sound Barrier Bell" },
	{ "Storm Battery", "Hailstone", "Lightning Rod", "Ball Lightning", "Thunderhead Eye" },
	{ "Aurora Ribbon", "Compass Needle", "Solar Wind Vial", "Polar Crown", "Serpent Scale" },
	{ "Weather Balloon", "Heat Tile", "Spy Camera", "Astronaut Glove", "Edge Compass" },
	{ "Lost Satellite", "Space Wrench", "Station Module", "Golden Record", "Orbit Key" },
	{ "Meteor Shard", "Comet Dust", "Star Iron", "Alien Probe", "Meteor King Crown" },
}

-- Stable id for a relic: "<layer>_<rarity index>".
function Relics.Id(layer: number, rarity: number): string
	return `{layer}_{rarity}`
end

function Relics.Parse(id: string): (number, number)
	local layer, rarity = string.match(id, "^(%d+)_(%d+)$")
	return tonumber(layer) or 1, tonumber(rarity) or 1
end

function Relics.Name(id: string): string
	local layer, rarity = Relics.Parse(id)
	local names = Relics.ByLayer[layer]
	return if names then names[rarity] or "?" else "?"
end

-- Rarity weights after luck: higher rarities scale up with luck, Common stays fixed.
function Relics.Weights(luck: number): { number }
	local weights = {}
	for i, rarity in Relics.Rarities do
		weights[i] = rarity.Weight * math.max(luck, 1) ^ ((i - 1) * 0.6)
	end
	return weights
end

return Relics
