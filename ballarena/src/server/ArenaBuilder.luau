--[[
	ArenaBuilder: builds the sunny island world and the 10 identical numbered arenas in
	Workspace from Config.Layout, out of plain SmoothPlastic parts (see Build.luau).

	The world: a long grassy hub island with the spawn plaza, store, dispenser and ball
	showcase (LobbyExtension), and one small island per arena, linked to the hub by a
	wooden bridge. The islands float on a sea of clouds. The cloud sea is solid, so
	nobody can fall out of the world: step off an island and you just hop back up.

	Every arena is made by the same BuildArena() call with a different origin, so they
	are identical copies apart from the frame colour.

	Each arena model gets:
	  Screen   backdrop + chunky frame around the playfield (balls are drawn by clients)
	  Pad1/2   round entry pads with a name label
	  Sign     arena number + live status
	  View1/2  small stools where participants stand during a match
]]

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local Build = require(script.Parent.Build)

local ArenaBuilder = {}

local WHITE = Color3.new(1, 1, 1)
local PAD_OPEN = Color3.fromRGB(88, 214, 80)

local function label(parent: Instance, text: string, maxDistance: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.MaxDistance = maxDistance
	gui.LightInfluence = 0
	gui.Parent = parent
	local tl = Instance.new("TextLabel")
	tl.Name = "Text"
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.FredokaOne
	tl.TextScaled = true
	tl.TextColor3 = WHITE
	tl.Text = text
	tl.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Build.Outline
	stroke.Thickness = 3
	stroke.Parent = tl
	return tl
end

-- A bright sunny day: blue sky, soft clouds, warm light and soft shadows.
local function setupLighting()
	for _, child in Lighting:GetChildren() do
		if child:IsA("Sky") or child:IsA("Atmosphere") or child:IsA("PostEffect") then
			child:Destroy()
		end
	end
	Lighting.ClockTime = 13.5
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = 3
	Lighting.Ambient = Color3.fromRGB(150, 150, 160)
	Lighting.OutdoorAmbient = Color3.fromRGB(176, 186, 204)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 244, 214)
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.6
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 0.3

	local sky = Instance.new("Sky")
	sky.Name = "BallArenaSky"
	sky.SunAngularSize = 14
	sky.Parent = Lighting
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "BallArenaAtmosphere"
	atmosphere.Density = 0.12
	atmosphere.Offset = 0.25
	atmosphere.Haze = 0
	atmosphere.Glare = 0
	atmosphere.Color = Color3.fromRGB(199, 226, 255)
	atmosphere.Decay = Color3.fromRGB(255, 255, 255)
	atmosphere.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Name = "BallArenaBloom"
	bloom.Intensity = 0.2
	bloom.Size = 20
	bloom.Threshold = 1.8
	bloom.Parent = Lighting
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "BallArenaColor"
	cc.Saturation = 0.2
	cc.Contrast = 0.05
	cc.TintColor = Color3.fromRGB(255, 252, 244)
	cc.Parent = Lighting

	-- Soft drifting clouds in the sky (not available in every place: skip if it fails)
	pcall(function()
		local terrain = Workspace:FindFirstChildOfClass("Terrain")
		if terrain then
			local old = terrain:FindFirstChildOfClass("Clouds")
			if old then
				old:Destroy()
			end
			local clouds = Instance.new("Clouds")
			clouds.Cover = 0.55
			clouds.Density = 0.3
			clouds.Color = WHITE
			clouds.Parent = terrain
		end
	end)
end

-- Where arena `index` meets the hub: its centre X, and which side of the hub it is on.
local function arenaSide(layout, index: number): (number, number)
	local origin = layout.GetOrigin(index)
	return origin.Position.X, if origin.Position.Z < 0 then -1 else 1
end

ArenaBuilder.HubHalfDepth = 29

function ArenaBuilder.BuildLobby(root: Folder, config)
	local layout = config.Layout
	local width = layout.ArenasPerRow * layout.ArenaSpacing + 80
	local depth = layout.RowDistance * 2 + 100
	local hubHalf = ArenaBuilder.HubHalfDepth
	local arenaEdge = layout.RowDistance - 36 -- |z| of the front edge of the arena islands

	-- The cloud sea: solid, three studs below the grass
	Build.part(
		root,
		"LobbyFloor",
		Vector3.new(width + 500, 1, depth + 500),
		Vector3.new(0, -3.5, 0),
		Build.color("Cloud"),
		{ CastShadow = false }
	)
	-- Invisible walls around the world
	for _, wall in
		{
			{ Vector3.new(width, 80, 2), Vector3.new(0, 36, -depth / 2) },
			{ Vector3.new(width, 80, 2), Vector3.new(0, 36, depth / 2) },
			{ Vector3.new(2, 80, depth), Vector3.new(-width / 2, 36, 0) },
			{ Vector3.new(2, 80, depth), Vector3.new(width / 2, 36, 0) },
		}
	do
		Build.part(
			root,
			"WorldEdge",
			wall[1],
			wall[2],
			WHITE,
			{ Transparency = 1, CastShadow = false, CanQuery = false }
		)
	end

	-- The hub island, with a sandy promenade along each side
	Build.island(root, "HubIsland", CFrame.new(0, 0, 0), width - 30, hubHalf * 2, 14)
	local scenery = Instance.new("Model")
	scenery.Name = "Scenery"
	scenery.Parent = root
	for _, z in { -22, 22 } do
		Build.deco(
			scenery,
			"Promenade",
			Vector3.new(width - 60, 0.12, 8),
			Vector3.new(0, 0.06, z),
			Build.color("Path")
		)
	end

	-- One wooden bridge per arena, with a fence along the hub edge between bridges
	local gap = arenaEdge - hubHalf
	local bridgeXs = { [-1] = {}, [1] = {} }
	for index = 1, layout.ArenaCount do
		local x, side = arenaSide(layout, index)
		table.insert(bridgeXs[side], x)
		local z = side * (hubHalf + gap / 2)
		Build.part(
			scenery,
			"BridgeDeck",
			Vector3.new(10, 0.6, gap + 2),
			Vector3.new(x, -0.2, z),
			Build.color("Wood"),
			{ CastShadow = false }
		)
		for i = -1, 1 do
			Build.deco(
				scenery,
				"BridgePlank",
				Vector3.new(10, 0.1, 0.3),
				Vector3.new(x, 0.12, z + i * 2),
				Build.color("WoodDark")
			)
		end
		for _, sx in { -1, 1 } do
			Build.part(
				scenery,
				"BridgeRail",
				Vector3.new(0.6, 0.5, gap + 2),
				Vector3.new(x + sx * 5.2, 1.8, z),
				Build.color("Red"),
				{ CastShadow = false }
			)
			for _, sz in { -1, 1 } do
				Build.deco(
					scenery,
					"BridgePost",
					Vector3.new(0.9, 2.2, 0.9),
					Vector3.new(x + sx * 5.2, 0.9, z + sz * (gap / 2 + 0.5)),
					Build.color("WoodDark")
				)
				Build.ball(
					scenery,
					"BridgeKnob",
					1.3,
					Vector3.new(x + sx * 5.2, 2.3, z + sz * (gap / 2 + 0.5)),
					Build.color("Yellow")
				)
			end
		end
		Build.deco(
			scenery,
			"BridgePath",
			Vector3.new(8, 0.12, hubHalf - 26),
			Vector3.new(x, 0.06, side * (26 + (hubHalf - 26) / 2)),
			Build.color("Path")
		)
	end
	for side, xs in bridgeXs do
		table.sort(xs)
		local z = side * (hubHalf - 1)
		local from = -(width / 2 - 32)
		for _, x in xs do
			Build.fence(scenery, Vector3.new(from, 0, z), Vector3.new(x - 6.5, 0, z))
			from = x + 6.5
		end
		Build.fence(scenery, Vector3.new(from, 0, z), Vector3.new(width / 2 - 32, 0, z))
	end

	-- Puffy clouds on the sea between the islands, and bigger ones far away in the sky
	local half = layout.ArenaSpacing / 2
	for column = 0, layout.ArenasPerRow do
		local x = (column - layout.ArenasPerRow / 2) * layout.ArenaSpacing
		for _, side in { -1, 1 } do
			Build.cloud(scenery, Vector3.new(x + 6, -2.4, side * (hubHalf + gap / 2)), 16)
			Build.cloud(scenery, Vector3.new(x - 4, -2.2, side * (layout.RowDistance - 8)), 20)
			Build.cloud(scenery, Vector3.new(x + half * 0.9, -2.3, side * (layout.RowDistance + 34)), 24)
		end
	end
	for i = 1, 12 do
		local angle = i / 12 * math.pi * 2
		Build.cloud(
			scenery,
			Vector3.new(math.cos(angle) * 330, 46 + (i % 3) * 16, math.sin(angle) * 230),
			60 + (i % 4) * 14
		)
	end

	-- Where players appear. LobbyExtension places it on the plaza.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 0.2, 10)
	spawn.CFrame = CFrame.new(0, 0.1, 6)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CastShadow = false
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Parent = root
end

-- Builds one arena at `origin`. Returns the model and handles ArenaService needs.
function ArenaBuilder.BuildArena(root: Folder, index: number, origin: CFrame, config)
	local combat, layout = config.Combat, config.Layout
	local W, H = combat.FieldWidth, combat.FieldHeight
	local floorY = layout.FloorY
	local model = Instance.new("Model")
	model.Name = string.format("Arena%02d", index)
	model:SetAttribute("ArenaId", index)

	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end
	local function ground(x: number, z: number): Vector3
		return (origin * CFrame.new(x, floorY, z)).Position
	end

	local accents = config.Theme.ArenaAccents
	local accentColor = Build.rgb(accents[(index - 1) % #accents + 1])
	local pastel = accentColor:Lerp(WHITE, 0.45)
	model:SetAttribute("Accent", accentColor)

	-- The island this arena stands on (local z -14 .. 36), with a sandy pad plaza
	Build.island(model, "Island", at(0, floorY, 11), W + 26, 50, 10)
	Build.deco(model, "PadPlaza", Vector3.new(34, 0.12, 12), at(0, floorY + 0.06, 30), Build.color("Path"))
	local scenery = Instance.new("Model")
	scenery.Name = "Scenery"
	scenery.Parent = model
	for _, sx in { -1, 1 } do
		Build.tree(scenery, ground(sx * (W / 2 + 8), -8), 10)
		Build.bush(scenery, ground(sx * (W / 2 - 4), -10), 4)
		Build.flowers(scenery, ground(sx * 24, 31), index + sx)
		Build.flowers(scenery, ground(sx * (W / 2 + 6), 24), index * 2 + sx)
	end
	Build.fence(scenery, ground(-W / 2 + 6, -12.5), ground(W / 2 - 6, -12.5))

	-- Screen: a bright backdrop behind the balls (balls sit at Z = 0)
	local back = -(combat.BallRadius + 1)
	Build.part(
		model,
		"Backdrop",
		Vector3.new(W + 2, H + 2, 1),
		at(0, 0, back - 0.5),
		Build.color("Field"),
		{ CastShadow = false }
	)
	local sideColors = config.Sides.Colors
	Build.deco(
		model,
		"LeftHalf",
		Vector3.new(W / 2, H, 0.05),
		at(-W / 4, 0, back + 0.03),
		Build.rgb(sideColors[1]),
		{ Transparency = 0.82 }
	)
	Build.deco(
		model,
		"RightHalf",
		Vector3.new(W / 2, H, 0.05),
		at(W / 4, 0, back + 0.03),
		Build.rgb(sideColors[2]),
		{ Transparency = 0.82 }
	)
	local line = Build.color("FieldLine")
	for gx = -W / 2 + W / 8, W / 2 - W / 8 + 0.01, W / 8 do
		Build.deco(model, "GridV", Vector3.new(0.2, H, 0.05), at(gx, 0, back + 0.06), line)
	end
	for gy = -H / 2 + H / 6, H / 2 - H / 6 + 0.01, H / 6 do
		Build.deco(model, "GridH", Vector3.new(W, 0.2, 0.05), at(0, gy, back + 0.06), line)
	end
	Build.deco(model, "CentreLine", Vector3.new(0.6, H, 0.05), at(0, 0, back + 0.08), pastel)
	local ring = Build.disc(
		model,
		"CentreCircle",
		14,
		0.05,
		at(0, 0, back + 0.07) * CFrame.Angles(math.pi / 2, 0, 0),
		pastel,
		{ CanCollide = false, CanQuery = false, CastShadow = false }
	)
	ring.CanTouch = false
	local inner = Build.disc(
		model,
		"CentreCircleInner",
		12.6,
		0.05,
		at(0, 0, back + 0.09) * CFrame.Angles(math.pi / 2, 0, 0),
		Build.color("Field"),
		{ CanCollide = false, CanQuery = false, CastShadow = false }
	)
	inner.CanTouch = false

	-- Frame: four chunky bars exactly on the playfield boundary, like a toy box
	local t = 2.5
	local frameDepth = combat.BallRadius * 2 + 3
	local frameZ = -0.5
	for _, spec in
		{
			{ "WallTop", Vector3.new(W + 2 * t, t, frameDepth), at(0, H / 2 + t / 2, frameZ) },
			{ "WallBottom", Vector3.new(W + 2 * t, t, frameDepth), at(0, -H / 2 - t / 2, frameZ) },
			{ "WallLeft", Vector3.new(t, H, frameDepth), at(-W / 2 - t / 2, 0, frameZ) },
			{ "WallRight", Vector3.new(t, H, frameDepth), at(W / 2 + t / 2, 0, frameZ) },
		}
	do
		Build.part(model, spec[1], spec[2], spec[3], accentColor, { CanCollide = false })
	end
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			Build.ball(
				model,
				"FrameCorner",
				t * 1.9,
				at(sx * (W / 2 + t / 2), sy * (H / 2 + t / 2), frameZ + frameDepth / 2 - 0.4),
				WHITE
			)
		end
	end

	-- Stand from the island up to the screen, with the big arena number facing the lobby
	local standHeight = (-H / 2 - t) - floorY
	local stand = Build.part(
		model,
		"Pedestal",
		Vector3.new(W + 2, standHeight, frameDepth - 2),
		at(0, floorY + standHeight / 2, frameZ) * CFrame.Angles(0, math.pi, 0),
		pastel
	)
	Build.sign(stand, Enum.NormalId.Front, `ARENA {index}`, WHITE, 20)

	-- Sign above the screen: arena number + status (text updated by ArenaService).
	-- A part's Front face points along its -Z, so the sign is turned to face the lobby.
	local signCF = at(layout.SignPosition.X, layout.SignPosition.Y + 1, layout.SignPosition.Z)
		* CFrame.Angles(0, math.pi, 0)
	Build.part(model, "SignBack", Vector3.new(31.4, 7.4, 0.8), signCF * CFrame.new(0, 0, 0.3), accentColor)
	local sign = Build.part(model, "Sign", Vector3.new(30, 6, 1), signCF, WHITE)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 25
	sg.LightInfluence = 0
	sg.Parent = sign
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.fromScale(1, 0.55)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = accentColor
	title.Text = `ARENA {index}`
	title.Parent = sg
	local titleStroke = Instance.new("UIStroke")
	titleStroke.Color = Build.Outline
	titleStroke.Thickness = 3
	titleStroke.Parent = title
	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.Position = UDim2.fromScale(0.03, 0.56)
	status.Size = UDim2.fromScale(0.94, 0.38)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.FredokaOne
	status.TextScaled = true
	status.TextColor3 = Build.Outline
	status.Text = "Open: stand on a pad"
	status.Parent = sg

	-- Entry pads (flat cylinders). Occupancy is checked by position on the server.
	local pads = {}
	for padIndex, localPos in layout.PadPositions do
		Build.disc(
			model,
			`PadBase{padIndex}`,
			layout.PadRadius * 2 + 1.6,
			0.4,
			origin * CFrame.new(localPos + Vector3.new(0, 0.2, 0)),
			WHITE,
			{ CastShadow = false }
		)
		local pad = Build.disc(
			model,
			`Pad{padIndex}`,
			layout.PadRadius * 2,
			0.6,
			origin * CFrame.new(localPos + Vector3.new(0, 0.3, 0)),
			PAD_OPEN,
			{ CastShadow = false }
		)
		pad:SetAttribute("PadIndex", padIndex)
		local anchor = Instance.new("Attachment")
		anchor.Name = "PadLabelAnchor"
		anchor.Position = pad.CFrame:VectorToObjectSpace(Vector3.new(0, 9, 0))
		anchor.Parent = pad
		local nameLabel = label(pad, "Open", 150)
		local gui = nameLabel.Parent :: BillboardGui
		gui.Adornee = anchor
		gui.Size = UDim2.fromScale(12, 2.5)
		gui.AlwaysOnTop = true
		gui.Enabled = false
		pads[padIndex] = { part = pad, label = nameLabel }
	end

	-- Stools in the side colours (participants stand here during a match)
	for side, localPos in layout.ViewingPositions do
		Build.disc(
			model,
			`View{side}`,
			6,
			1,
			origin * CFrame.new(localPos + Vector3.new(0, 0.5, 0)),
			Build.rgb(sideColors[side]):Lerp(WHITE, 0.35),
			{ CastShadow = false }
		)
	end

	model.WorldPivot = origin
	model.Parent = root
	return {
		model = model,
		origin = origin,
		pads = pads,
		statusLabel = status,
	}
end

function ArenaBuilder.BuildAll(config)
	local existing = Workspace:FindFirstChild("BallArena")
	if existing then
		existing:Destroy()
	end
	setupLighting()
	local root = Instance.new("Folder")
	root.Name = "BallArena"
	ArenaBuilder.BuildLobby(root, config)
	require(script.Parent.LobbyExtension).Build(root)
	local arenas = {}
	for index = 1, config.Layout.ArenaCount do
		arenas[index] = ArenaBuilder.BuildArena(root, index, config.Layout.GetOrigin(index), config)
	end
	root.Parent = Workspace
	return arenas
end

return ArenaBuilder
