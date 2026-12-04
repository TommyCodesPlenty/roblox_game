--[[
	Lobby layout: the launch complex where every flight starts.
	Distances are in studs. Angles are in degrees, 0 = +Z, going clockwise seen from above.

	The buildings, terrain and city are Blender models (tools/blender/build_lobby.py, imported into
	Studio as Workspace.LobbyArt). The numbers marked "matches Blender" must stay the same as the
	ones at the top of that script, or the prompts and pads will not line up with the models.
]]

return table.freeze({
	Center = Vector3.new(0, 0, 0), -- middle of the launch complex, at ground level

	-- One launch pad per player (servers should be set to 8 players). Matches Blender.
	PadCount = 8,
	PadRingRadius = 110,
	PadRadius = 9,
	PadAngleOffset = 22.5,
	PadTopY = 1.05,

	-- Station buildings sit on this ring and face the middle. Matches Blender.
	StationRingRadius = 230,
	StationCounterInset = 24, -- the counter (where the prompt is) is this far in from the building centre
	Stations = table.freeze({
		table.freeze({
			Id = "Workshop",
			Title = "WORKSHOP",
			Subtitle = "Upgrade your rocket",
			Color = Color3.fromRGB(255, 150, 40),
			Angle = 40,
		}),
		table.freeze({
			Id = "Index",
			Title = "RELIC MUSEUM",
			Subtitle = "Your relic index",
			Color = Color3.fromRGB(80, 200, 255),
			Angle = 120,
		}),
		table.freeze({
			Id = "Rebirth",
			Title = "CORE REACTOR",
			Subtitle = "Rebirth for Cores",
			Color = Color3.fromRGB(190, 110, 255),
			Angle = 240,
		}),
		table.freeze({
			Id = "Shop",
			Title = "STORE",
			Subtitle = "Boosts and passes",
			Color = Color3.fromRGB(90, 230, 120),
			Angle = 320,
		}),
	}),

	-- Spawn plaza and the two sign frames beside it (screens face +Z, towards the spawn). Matches Blender.
	Spawn = Vector3.new(0, 0.7, 200),
	HowToPlaySign = Vector3.new(-62, 0, 170),
	LeaderboardSign = Vector3.new(62, 0, 170),

	-- The first layer barrier hangs high above the complex so the next goal is always visible.
	Barrier = table.freeze({
		Name = "FOG WALL",
		Height = 520,
		Radius = 450,
		Thickness = 8,
		Color = Color3.fromRGB(225, 230, 240),
	}),

	-- The giant rocket in the middle launches on a timer for everyone to watch.
	Showcase = table.freeze({
		IntervalSeconds = 150, -- time between launches
		AnnounceSeconds = 10, -- countdown toasts for the last N seconds
		FlightHeight = 1800,
		FlightSeconds = 14,
		ResetSeconds = 20, -- how long until a new rocket is back on the mount
		CountdownHeight = 135, -- where the "NEXT LAUNCH" board floats over the mount
	}),

	Colors = table.freeze({
		PadFree = Color3.fromRGB(150, 150, 160),
		PadOwned = Color3.fromRGB(0, 220, 255),
		Sign = Color3.fromRGB(30, 32, 40),
		Text = Color3.fromRGB(255, 255, 255),
	}),
})
