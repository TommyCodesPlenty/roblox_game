--[[
	How things look in the 3D flight: which Blender model (ReplicatedStorage.FlightAssets) each
	pickup, hazard and barrier boss uses, and how big it is shown (studs, longest side).
	If a model is missing the flight uses a simple coloured block, so the game still works.

	Motion: "Spin" turns around the vertical axis, "Bob" floats up and down, "Drift" moves sideways,
	"Flap" rocks side to side, "Strike" is lightning (a warning column, then a bolt).
]]

return {
	LaneWidth = 56, -- studs across the play area
	TopY = 64, -- slots appear this far above the rocket

	Rockets = {
		{ Asset = "Rocket_1", Size = 12 },
		{ Asset = "Rocket_2", Size = 14 },
		{ Asset = "Rocket_3", Size = 16 },
		{ Asset = "Rocket_4", Size = 17 },
		{ Asset = "Rocket_5", Size = 18 },
	},

	Pickups = {
		Fuel = { Asset = "Pickup_Fuel", Size = 4.5, Motion = "Spin", Color = Color3.fromRGB(230, 60, 50) },
		Golden = {
			Asset = "Pickup_Golden",
			Size = 5.5,
			Motion = "Spin",
			Color = Color3.fromRGB(255, 200, 40),
		},
		Coin = { Asset = "Pickup_Coin", Size = 3.6, Motion = "Spin", Color = Color3.fromRGB(255, 215, 60) },
		Ring = { Asset = "Pickup_Ring", Size = 8, Motion = "Bob", Color = Color3.fromRGB(0, 220, 255) },
		Dust = { Asset = "Pickup_Dust", Size = 5, Motion = "Bob", Color = Color3.fromRGB(200, 140, 255) },
	},

	Hazards = {
		Bird = { Asset = "Hazard_Bird", Size = 5.5, Motion = "Flap" },
		Balloon = { Asset = "Hazard_Balloon", Size = 7, Motion = "Bob" },
		Kite = { Asset = "Hazard_Kite", Size = 6.5, Motion = "Flap" },
		["Storm Cloud"] = { Asset = "Hazard_Cloud", Size = 10, Motion = "Bob" },
		Jet = { Asset = "Hazard_Jet", Size = 9, Motion = "Drift" },
		["Wind Gust"] = { Asset = "Hazard_Gust", Size = 8, Motion = "Spin" },
		Lightning = { Asset = "Hazard_Lightning", Size = 12, Motion = "Strike" },
		Thundercloud = {
			Asset = "Hazard_Cloud",
			Size = 11,
			Motion = "Bob",
			Tint = Color3.fromRGB(80, 80, 100),
		},
		Hail = { Asset = "Hazard_Hail", Size = 5, Motion = "Spin" },
		["Aurora Wisp"] = { Asset = "Hazard_Wisp", Size = 6, Motion = "Drift" },
		["Magnet Storm"] = {
			Asset = "Hazard_Wisp",
			Size = 7,
			Motion = "Spin",
			Tint = Color3.fromRGB(255, 90, 200),
		},
		["Weather Probe"] = { Asset = "Hazard_Probe", Size = 6, Motion = "Bob" },
		["Heat Flare"] = { Asset = "Hazard_Flare", Size = 6, Motion = "Spin" },
		["Old Satellite"] = { Asset = "Hazard_Satellite", Size = 9, Motion = "Spin" },
		["Ice Shard"] = {
			Asset = "Hazard_Hail",
			Size = 6,
			Motion = "Spin",
			Tint = Color3.fromRGB(170, 230, 255),
		},
		["Space Junk"] = { Asset = "Hazard_Junk", Size = 6, Motion = "Spin" },
		["Solar Panel"] = { Asset = "Hazard_Panel", Size = 8, Motion = "Spin" },
		["Lost Wrench"] = { Asset = "Hazard_Wrench", Size = 5, Motion = "Spin" },
		Meteor = { Asset = "Hazard_Meteor", Size = 7, Motion = "Spin" },
		Comet = { Asset = "Hazard_Comet", Size = 9, Motion = "Drift" },
		["Rock Swarm"] = { Asset = "Hazard_Meteor", Size = 5, Motion = "Spin" },
		Boss = { Asset = "Hazard_BossOrb", Size = 5, Motion = "Spin" },
	},

	-- Barrier bosses, one per layer, shown at the top of the screen during the fight.
	Bosses = {
		{ Asset = "Boss_1", Size = 50 },
		{ Asset = "Boss_2", Size = 44 },
		{ Asset = "Boss_3", Size = 40 },
		{ Asset = "Boss_4", Size = 44 },
		{ Asset = "Boss_5", Size = 48 },
		{ Asset = "Boss_6", Size = 44 },
		{ Asset = "Boss_7", Size = 46 },
		{ Asset = "Boss_8", Size = 46 },
	},

	Cloud = { Asset = "Deco_Cloud", Size = 18 },
	Parachute = { Asset = "Deco_Parachute", Size = 12 },
}
