--[[
	Lobby layout: the floating launch field where every flight starts.
	Distances are in studs. Angles are in degrees, 0 = +Z, going clockwise seen from above.
	Change numbers here and press Play; LobbyBuilder rebuilds the lobby from them.
]]

return table.freeze({
	-- The island floats high in the sky so it never overlaps an old map at ground level.
	Center = Vector3.new(0, 300, 0),
	IslandRadius = 110,
	IslandThickness = 12,

	-- One launch pad per player (servers should be set to 8 players).
	PadCount = 8,
	PadRingRadius = 72,
	PadRadius = 9,
	PadAngleOffset = 22.5, -- pads sit between the stations and the signs

	StationRingRadius = 40,
	Stations = table.freeze({
		table.freeze({
			Id = "Workshop",
			Title = "WORKSHOP",
			Subtitle = "Upgrade your rocket",
			Color = Color3.fromRGB(255, 170, 40),
			Angle = 45,
		}),
		table.freeze({
			Id = "Index",
			Title = "RELIC MUSEUM",
			Subtitle = "Your relic index",
			Color = Color3.fromRGB(80, 200, 255),
			Angle = 135,
		}),
		table.freeze({
			Id = "Rebirth",
			Title = "CORE REACTOR",
			Subtitle = "Rebirth for Cores",
			Color = Color3.fromRGB(190, 90, 255),
			Angle = 225,
		}),
		table.freeze({
			Id = "Shop",
			Title = "STORE",
			Subtitle = "Boosts and passes",
			Color = Color3.fromRGB(90, 230, 120),
			Angle = 315,
		}),
	}),

	-- Signs between the stations.
	WelcomeSignAngle = 0,
	LeaderboardAngle = 180,
	SignRingRadius = 44,

	-- The first layer barrier hangs above the island so the next goal is always visible.
	Barrier = table.freeze({
		Name = "FOG WALL",
		HeightAboveIsland = 260,
		Radius = 150,
		Thickness = 6,
		Color = Color3.fromRGB(225, 230, 240),
	}),

	CloudCount = 36,
	CloudSeed = 42, -- same clouds every time

	Colors = table.freeze({
		Grass = Color3.fromRGB(95, 175, 85),
		Plaza = Color3.fromRGB(205, 205, 215),
		Rock = Color3.fromRGB(110, 100, 95),
		PadFree = Color3.fromRGB(150, 150, 160),
		PadOwned = Color3.fromRGB(0, 220, 255),
		PadTop = Color3.fromRGB(60, 62, 70),
		RocketBody = Color3.fromRGB(240, 240, 245),
		RocketTrim = Color3.fromRGB(230, 60, 50),
		Sign = Color3.fromRGB(30, 32, 40),
		Text = Color3.fromRGB(255, 255, 255),
	}),
})
