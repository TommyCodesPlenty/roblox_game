--[[
	The 8 sky layers of the Earth run, bottom to top.
	Top = the altitude (metres) of the layer's barrier. A player stops at the barrier of their
	highest unlocked layer until that barrier is broken (BarrierService), which unlocks the next layer.

	CashPerMetre: Cash for each metre climbed inside this layer (before multipliers).
	HazardDensity / PickupDensity: share of the run's hazard and pickup slots that are live here.
	HitMult: how much fuel a hit costs compared with layer 1.
	BarrierHP: the barrier's shared server HP. RamGate: an upgrade the rocket needs to damage it.
	Wind: sideways push in the 2D run (Stabilisers resist it).
	Sky: two colours for the 2D background gradient (bottom, top) and an accent colour.
]]

export type Layer = {
	Index: number,
	Name: string,
	Bottom: number,
	Top: number,
	CashPerMetre: number,
	HazardDensity: number,
	PickupDensity: number,
	HitMult: number,
	Wind: number,
	Hazards: { string },
	Barrier: string,
	BarrierHP: number,
	RamGate: { Upgrade: string, Level: number, Text: string }?,
	SkyBottom: Color3,
	SkyTop: Color3,
	Accent: Color3,
}

local layers: { Layer } = {
	{
		Index = 1,
		Name = "Launch Field",
		Bottom = 0,
		Top = 300,
		CashPerMetre = 0.8,
		HazardDensity = 0.25,
		PickupDensity = 0.9,
		HitMult = 1,
		Wind = 0,
		Hazards = { "Bird", "Balloon" },
		Barrier = "Fog Wall",
		BarrierHP = 120,
		SkyBottom = Color3.fromRGB(150, 210, 255),
		SkyTop = Color3.fromRGB(90, 170, 245),
		Accent = Color3.fromRGB(255, 220, 80),
	},
	{
		Index = 2,
		Name = "Cloud Sea",
		Bottom = 300,
		Top = 2000,
		CashPerMetre = 0.6,
		HazardDensity = 0.5,
		PickupDensity = 0.9,
		HitMult = 1,
		Wind = 0,
		Hazards = { "Storm Cloud", "Bird", "Kite" },
		Barrier = "Cloud Whale",
		BarrierHP = 2500,
		SkyBottom = Color3.fromRGB(120, 185, 245),
		SkyTop = Color3.fromRGB(70, 140, 230),
		Accent = Color3.fromRGB(255, 255, 255),
	},
	{
		Index = 3,
		Name = "Jet Stream",
		Bottom = 2000,
		Top = 10000,
		CashPerMetre = 0.7,
		HazardDensity = 0.6,
		PickupDensity = 1,
		HitMult = 1.1,
		Wind = 0.35,
		Hazards = { "Jet", "Storm Cloud", "Wind Gust" },
		Barrier = "Gale Ring",
		BarrierHP = 60000,
		SkyBottom = Color3.fromRGB(80, 140, 225),
		SkyTop = Color3.fromRGB(45, 95, 200),
		Accent = Color3.fromRGB(170, 240, 255),
	},
	{
		Index = 4,
		Name = "Storm Belt",
		Bottom = 10000,
		Top = 40000,
		CashPerMetre = 0.8,
		HazardDensity = 0.7,
		PickupDensity = 1,
		HitMult = 1.25,
		Wind = 0.25,
		Hazards = { "Lightning", "Thundercloud", "Hail" },
		Barrier = "Thunderhead",
		BarrierHP = 1.5e6,
		RamGate = { Upgrade = "Hull", Level = 5, Text = "Needs Hull 5 to hurt the Thunderhead" },
		SkyBottom = Color3.fromRGB(70, 80, 120),
		SkyTop = Color3.fromRGB(35, 40, 75),
		Accent = Color3.fromRGB(255, 240, 90),
	},
	{
		Index = 5,
		Name = "Aurora",
		Bottom = 40000,
		Top = 120000,
		CashPerMetre = 0.9,
		HazardDensity = 0.75,
		PickupDensity = 1,
		HitMult = 1.35,
		Wind = 0.3,
		Hazards = { "Aurora Wisp", "Magnet Storm", "Weather Probe" },
		Barrier = "Aurora Serpent",
		BarrierHP = 1.2e8,
		RamGate = { Upgrade = "HeatShield", Level = 1, Text = "Needs a Heat Shield to pass the Aurora" },
		SkyBottom = Color3.fromRGB(30, 60, 90),
		SkyTop = Color3.fromRGB(20, 25, 60),
		Accent = Color3.fromRGB(90, 255, 170),
	},
	{
		Index = 6,
		Name = "Edge of Space",
		Bottom = 120000,
		Top = 500000,
		CashPerMetre = 1,
		HazardDensity = 0.8,
		PickupDensity = 1,
		HitMult = 1.5,
		Wind = 0,
		Hazards = { "Heat Flare", "Old Satellite", "Ice Shard" },
		Barrier = "Satellite Swarm",
		BarrierHP = 6e9,
		SkyBottom = Color3.fromRGB(20, 25, 55),
		SkyTop = Color3.fromRGB(8, 8, 25),
		Accent = Color3.fromRGB(255, 140, 60),
	},
	{
		Index = 7,
		Name = "Low Orbit",
		Bottom = 500000,
		Top = 2000000,
		CashPerMetre = 1.1,
		HazardDensity = 0.9,
		PickupDensity = 1,
		HitMult = 1.7,
		Wind = 0,
		Hazards = { "Space Junk", "Solar Panel", "Lost Wrench" },
		Barrier = "Junk Titan",
		BarrierHP = 3e11,
		SkyBottom = Color3.fromRGB(10, 10, 30),
		SkyTop = Color3.fromRGB(2, 2, 12),
		Accent = Color3.fromRGB(160, 200, 255),
	},
	{
		Index = 8,
		Name = "Meteor Ring",
		Bottom = 2000000,
		Top = 10000000,
		CashPerMetre = 1.25,
		HazardDensity = 1,
		PickupDensity = 1,
		HitMult = 2,
		Wind = 0,
		Hazards = { "Meteor", "Comet", "Rock Swarm" },
		Barrier = "Meteor King",
		BarrierHP = 2e13,
		SkyBottom = Color3.fromRGB(25, 8, 30),
		SkyTop = Color3.fromRGB(5, 0, 10),
		Accent = Color3.fromRGB(255, 90, 60),
	},
}

local Layers = {}
Layers.List = layers
Layers.Count = #layers

-- The layer an altitude is in (1 to Count).
function Layers.At(altitude: number): Layer
	for _, layer in layers do
		if altitude < layer.Top then
			return layer
		end
	end
	return layers[#layers]
end

function Layers.Get(index: number): Layer
	return layers[math.clamp(index, 1, #layers)]
end

return Layers
