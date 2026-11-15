--[[
	ArenaBuilder: builds the lobby and the 10 numbered arenas in Workspace from
	Config.Layout, in the Neon Arcade style. Everything is made of plain parts, so the
	place needs no map and no uploaded assets. Colours come from Config/Theme.luau.

	Every arena is made by the same BuildArena() call with a different origin, so they
	are identical copies apart from their glow colour.

	Each arena model gets:
	  Screen   backdrop, grid and a glowing frame around the playfield (clients draw the balls)
	  Cabinet  dark housing, base and side towers (left tower blue, right tower red)
	  Pad1/2   circular entry pads with a name label
	  Sign     arena number + live status
	  View1/2  small platforms where participants stand during a match

	Performance: glow comes from the Neon material plus bloom. There are no real lights
	on the repeated arena pieces, and decoration never collides.
]]

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local ArenaBuilder = {}

local Theme = nil -- set in BuildAll from config.Theme

local function rgb(c): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local COLORS = {}
ArenaBuilder.Colors = COLORS

local function loadColors(theme)
	Theme = theme
	COLORS.Backdrop = rgb(theme.Screen)
	COLORS.Grid = rgb(theme.Grid)
	COLORS.Pedestal = rgb(theme.Panel)
	COLORS.Trim = rgb(theme.PanelLight)
	COLORS.PadBase = rgb(theme.Void)
	COLORS.PadOpen = rgb(theme.Green)
	COLORS.Floor = rgb(theme.Panel)
	COLORS.FloorLine = rgb(theme.Grid)
	COLORS.Cyan = rgb(theme.Cyan)
	COLORS.Magenta = rgb(theme.Magenta)
	COLORS.Gold = rgb(theme.Gold)
	COLORS.Ink = rgb(theme.Ink)
	COLORS.InkSoft = rgb(theme.InkSoft)
end

-- Each arena gets a glow colour (frame, number, sign) so they're easy to tell apart
local function accent(index: number): Color3
	local list = Theme.ArenaAccents
	return rgb(list[(index - 1) % #list + 1])
end

local function part(props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

-- Decoration: never collides, never casts a shadow
local function deco(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material,
	transparency: number?
)
	return part({
		Name = name,
		Size = size,
		CFrame = cf,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Transparency = transparency or 0,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = parent,
	})
end

local function neon(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	transparency: number?
)
	return deco(parent, name, size, cf, color, Enum.Material.Neon, transparency)
end

-- Text on one face of a part
local function faceText(target: Part, face: Enum.NormalId, text: string, color: Color3, pixelsPerStud: number)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = pixelsPerStud
	sg.LightInfluence = 0
	sg.Parent = target
	local tl = Instance.new("TextLabel")
	tl.Name = "Text"
	tl.Size = UDim2.fromScale(0.94, 0.9)
	tl.Position = UDim2.fromScale(0.03, 0.05)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.FredokaOne
	tl.TextScaled = true
	tl.TextColor3 = color
	tl.Text = text
	tl.Parent = sg
	return tl, sg
end

local function label(parent: Instance, text: string, size: UDim2, offset: Vector3, maxDistance: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = size
	gui.StudsOffsetWorldSpace = offset
	gui.MaxDistance = maxDistance
	gui.LightInfluence = 0
	gui.Parent = parent
	local tl = Instance.new("TextLabel")
	tl.Name = "Text"
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.FredokaOne
	tl.TextScaled = true
	tl.TextColor3 = Color3.new(1, 1, 1)
	tl.TextStrokeTransparency = 0.3
	tl.Text = text
	tl.Parent = gui
	return tl
end

-- Night-time arcade: dark sky, neutral ambient so players stay readable, bloom for the neon.
local function setupLighting()
	-- Remove the place's own sky and effects by class, or two of each would fight
	for _, child in Lighting:GetChildren() do
		if child:IsA("Sky") or child:IsA("Atmosphere") or child:IsA("PostEffect") then
			child:Destroy()
		end
	end
	Lighting.ClockTime = 0
	Lighting.Brightness = 1.5
	Lighting.Ambient = Color3.fromRGB(86, 88, 104)
	Lighting.OutdoorAmbient = Color3.fromRGB(96, 98, 116)
	Lighting.GlobalShadows = true
	Lighting.ExposureCompensation = 0.15
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.6
	local sky = Instance.new("Sky")
	sky.Name = "BallArenaSky"
	sky.StarCount = 4000
	sky.SunAngularSize = 0
	sky.MoonAngularSize = 9
	sky.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Name = "BallArenaBloom"
	bloom.Intensity = 0.9
	bloom.Size = 30
	bloom.Threshold = 1.1
	bloom.Parent = Lighting
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "BallArenaColor"
	cc.Saturation = 0.2
	cc.Contrast = 0.12
	cc.TintColor = Color3.fromRGB(246, 248, 255)
	cc.Parent = Lighting
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "BallArenaAtmosphere"
	atmosphere.Density = 0.14
	atmosphere.Haze = 1
	atmosphere.Color = Color3.fromRGB(70, 84, 150)
	atmosphere.Decay = Color3.fromRGB(28, 30, 70)
	atmosphere.Parent = Lighting
end

-- A light pylon: dark post, glowing strip and cap
local function pylon(root: Instance, x: number, z: number, color: Color3)
	part({
		Name = "Pylon",
		Size = Vector3.new(2, 14, 2),
		CFrame = CFrame.new(x, 7, z),
		Color = COLORS.Pedestal,
		Material = Enum.Material.Metal,
		Parent = root,
	})
	neon(root, "PylonStrip", Vector3.new(2.2, 9, 0.5), CFrame.new(x, 8, z), color)
	neon(root, "PylonCap", Vector3.new(3, 0.6, 3), CFrame.new(x, 14.3, z), color)
end

-- A pedestal that shows one ball. The ball itself is drawn by each client (BallModels).
local function showcase(root: Instance, config, x: number, z: number, ballId: string?)
	local def = ballId and config.Balls[ballId]
	local rarity = def and config.Rarity[def.rarity]
	local glow = if rarity then rgb(rarity.color) else COLORS.InkSoft
	local facing = if x < 0 then -math.pi / 2 else math.pi / 2 -- text faces the plaza
	local base = part({
		Name = "Showcase",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.6, 11, 11),
		CFrame = CFrame.new(x, 0.8, z) * CFrame.Angles(0, 0, math.pi / 2),
		Color = COLORS.Trim,
		Material = Enum.Material.Metal,
		Parent = root,
	})
	base:SetAttribute("ShowcaseBall", ballId or "")
	neon(
		root,
		"ShowcaseRing",
		Vector3.new(0.4, 12.4, 12.4),
		CFrame.new(x, 0.25, z) * CFrame.Angles(0, 0, math.pi / 2),
		glow
	)
	neon(
		root,
		"ShowcaseBeam",
		Vector3.new(11, 9, 9),
		CFrame.new(x, 7, z) * CFrame.Angles(0, 0, math.pi / 2),
		glow,
		0.92
	).Shape =
		Enum.PartType.Cylinder
	local plate = deco(
		root,
		"ShowcasePlate",
		Vector3.new(12, 5, 0.6),
		CFrame.new(x, 15.5, z) * CFrame.Angles(0, facing, 0),
		COLORS.Backdrop
	)
	neon(root, "ShowcasePlateGlow", Vector3.new(12.6, 5.6, 0.3), plate.CFrame * CFrame.new(0, 0, 0.3), glow)
	local text = if def
		then `{string.upper(def.displayName)}\n{rarity.name}  ·  {def.maxHealth} HP`
		else "? ? ?\nCOMING SOON"
	faceText(plate, Enum.NormalId.Front, text, if def then COLORS.Ink else COLORS.InkSoft, 30)
end

function ArenaBuilder.BuildLobby(root: Folder, config)
	local layout = config.Layout
	-- Big floor under the lobby and both rows (the place's Baseplate may also exist)
	local width = layout.ArenasPerRow * layout.ArenaSpacing + 80
	local depth = layout.RowDistance * 2 + 80
	part({
		Name = "LobbyFloor",
		Size = Vector3.new(width, 1, depth),
		CFrame = CFrame.new(0, -0.5, 0),
		Color = COLORS.Floor,
		Parent = root,
	})
	-- Faint glowing grid on the floor
	for x = -width / 2 + 30, width / 2 - 30, 40 do
		neon(
			root,
			"FloorGridZ",
			Vector3.new(0.3, 0.06, depth - 8),
			CFrame.new(x, 0.03, 0),
			COLORS.FloorLine,
			0.35
		)
	end
	for z = -depth / 2 + 30, depth / 2 - 30, 40 do
		neon(
			root,
			"FloorGridX",
			Vector3.new(width - 8, 0.06, 0.3),
			CFrame.new(0, 0.03, z),
			COLORS.FloorLine,
			0.35
		)
	end
	-- Bright guide lines in front of each row of arenas: cyan north, magenta south
	local guideZ = layout.RowDistance - 22
	neon(root, "GuideLine", Vector3.new(width - 40, 0.1, 0.8), CFrame.new(0, 0.06, -guideZ), COLORS.Cyan)
	neon(root, "GuideLine", Vector3.new(width - 40, 0.1, 0.8), CFrame.new(0, 0.06, guideZ), COLORS.Magenta)

	-- Central plaza: a raised disc with a glowing rim
	part({
		Name = "Plaza",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, 52, 52),
		CFrame = CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color = COLORS.Trim,
		Parent = root,
	})
	neon(
		root,
		"PlazaRim",
		Vector3.new(0.3, 54, 54),
		CFrame.new(0, 0.16, 0) * CFrame.Angles(0, 0, math.pi / 2),
		COLORS.Cyan
	).Shape =
		Enum.PartType.Cylinder
	neon(
		root,
		"PlazaInner",
		Vector3.new(0.1, 30, 30),
		CFrame.new(0, 0.62, 0) * CFrame.Angles(0, 0, math.pi / 2),
		COLORS.Magenta,
		0.75
	).Shape =
		Enum.PartType.Cylinder

	-- Instructions board, framed in neon, on two posts
	local board = part({
		Name = "HowToPlay",
		Size = Vector3.new(26, 12, 1),
		CFrame = CFrame.new(0, 9, -14),
		Color = COLORS.Backdrop,
		Parent = root,
	})
	neon(root, "HowToPlayGlow", Vector3.new(27.2, 13.2, 0.4), CFrame.new(0, 9, -14), COLORS.Cyan)
	for _, x in { -11, 11 } do
		deco(
			root,
			"HowToPlayPost",
			Vector3.new(1.2, 3, 1.2),
			CFrame.new(x, 1.5, -14),
			COLORS.Pedestal,
			Enum.Material.Metal
		)
	end
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		faceText(
			board,
			face,
			"BALL ARENA\n\nStand on a green pad in front of any arena.\n"
				.. "When another player takes the other pad, the 1v1 starts.\nFirst to 2 round wins!",
			COLORS.Ink,
			30
		)
	end
	-- Centrepiece: a giant hologram ball floating above the board. Clients spin it slowly.
	local holo = neon(root, "HoloBall", Vector3.new(14, 14, 14), CFrame.new(0, 30, -14), COLORS.Cyan, 0.55)
	holo.Shape = Enum.PartType.Ball
	holo.Material = Enum.Material.ForceField
	local core = neon(root, "HoloCore", Vector3.new(6, 6, 6), CFrame.new(0, 30, -14), COLORS.Magenta, 0.1)
	core.Shape = Enum.PartType.Ball
	for i, tilt in { 0, math.rad(60), math.rad(-60) } do
		local band = neon(
			root,
			"HoloBand",
			Vector3.new(0.5, 17, 17),
			CFrame.new(0, 30, -14) * CFrame.Angles(tilt, 0, math.rad(90)),
			if i == 1 then COLORS.Gold else COLORS.Cyan,
			0.5
		)
		band.Shape = Enum.PartType.Cylinder
		band:SetAttribute("SpinSpeed", 0.25 + i * 0.1)
	end
	local holoLight = Instance.new("PointLight")
	holoLight.Color = COLORS.Cyan
	holoLight.Range = 60
	holoLight.Brightness = 1.5
	holoLight.Parent = core

	-- Where players appear (facing the board)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = CFrame.new(0, 0.5, 10)
	spawn.Neutral = true
	spawn.Duration = 0 -- no force field
	spawn.Color = COLORS.Cyan
	spawn.Material = Enum.Material.Neon
	spawn.Transparency = 0.6
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = root

	-- Ball display: one pedestal per ball, plus a locked one for the future
	local ids = {}
	for id in config.Balls do
		table.insert(ids, id)
	end
	local order = {}
	for i, name in config.Rarity.Order do
		order[name] = i
	end
	table.sort(ids, function(a, b)
		local ra, rb = order[config.Balls[a].rarity] or 0, order[config.Balls[b].rarity] or 0
		return if ra ~= rb then ra < rb else a < b
	end)
	local spots = { { -34, -8 }, { -34, 10 }, { 34, -8 }, { 34, 10 } }
	for i, spot in spots do
		showcase(root, config, spot[1], spot[2], ids[i])
	end

	-- Gates onto the two walkways
	local half = layout.ArenasPerRow
	for _, gate in
		{
			{ z = -32, text = `ARENAS 1 - {half}`, color = COLORS.Cyan, face = Enum.NormalId.Back },
			{
				z = 32,
				text = `ARENAS {half + 1} - {layout.ArenaCount}`,
				color = COLORS.Magenta,
				face = Enum.NormalId.Front,
			},
		}
	do
		for _, x in { -14, 14 } do
			part({
				Name = "GatePost",
				Size = Vector3.new(2.5, 16, 2.5),
				CFrame = CFrame.new(x, 8, gate.z),
				Color = COLORS.Pedestal,
				Material = Enum.Material.Metal,
				Parent = root,
			})
			neon(root, "GatePostGlow", Vector3.new(2.7, 12, 0.6), CFrame.new(x, 8, gate.z), gate.color)
		end
		local beam =
			deco(root, "GateBeam", Vector3.new(31, 4.5, 1.5), CFrame.new(0, 17, gate.z), COLORS.Backdrop)
		neon(root, "GateBeamGlow", Vector3.new(31.8, 5.3, 0.8), CFrame.new(0, 17, gate.z), gate.color)
		faceText(beam, gate.face, gate.text, gate.color, 25)
	end

	-- Light pylons along both walkways, between the arenas
	for column = 0, layout.ArenasPerRow do
		local x = (column - layout.ArenasPerRow / 2) * layout.ArenaSpacing
		pylon(root, x, -guideZ - 6, COLORS.Cyan)
		pylon(root, x, guideZ + 6, COLORS.Magenta)
	end

	-- Edge: a low wall with a glowing top, so nobody walks off
	for _, wall in
		{
			{ Vector3.new(width, 7, 2), CFrame.new(0, 3.5, -depth / 2 + 1) },
			{ Vector3.new(width, 7, 2), CFrame.new(0, 3.5, depth / 2 - 1) },
			{ Vector3.new(2, 7, depth), CFrame.new(-width / 2 + 1, 3.5, 0) },
			{ Vector3.new(2, 7, depth), CFrame.new(width / 2 - 1, 3.5, 0) },
		}
	do
		part({ Name = "EdgeWall", Size = wall[1], CFrame = wall[2], Color = COLORS.Pedestal, Parent = root })
		neon(
			root,
			"EdgeGlow",
			Vector3.new(wall[1].X, 0.4, wall[1].Z),
			wall[2] * CFrame.new(0, 3.7, 0),
			COLORS.FloorLine
		)
	end

	-- Skyline: dark towers with lit stripes outside the walls, for depth. Same every time.
	local rng = Random.new(7)
	local glows = { COLORS.Cyan, COLORS.Magenta, COLORS.Gold, rgb(Theme.Violet) }
	local function tower(x: number, z: number)
		local w, h = rng:NextInteger(18, 34), rng:NextInteger(40, 110)
		local cf = CFrame.new(x, h / 2 - 1, z)
		deco(root, "Tower", Vector3.new(w, h, w), cf, rgb(Theme.Void))
		local glow = glows[rng:NextInteger(1, #glows)]
		local stripe = Vector3.new(w + 0.4, 1.2, w + 0.4)
		for level = 1, rng:NextInteger(1, 3) do
			neon(root, "TowerStripe", stripe, cf * CFrame.new(0, h / 2 - level * 9, 0), glow, 0.2)
		end
	end
	for x = -width / 2, width / 2, 46 do
		tower(x + rng:NextInteger(-8, 8), -depth / 2 - rng:NextInteger(30, 70))
		tower(x + rng:NextInteger(-8, 8), depth / 2 + rng:NextInteger(30, 70))
	end
	for z = -depth / 2 + 30, depth / 2 - 30, 50 do
		tower(-width / 2 - rng:NextInteger(30, 70), z)
		tower(width / 2 + rng:NextInteger(30, 70), z)
	end
end

-- Builds one arena at `origin`. Returns the model and handles ArenaService needs.
function ArenaBuilder.BuildArena(root: Folder, index: number, origin: CFrame, config)
	local combat, layout = config.Combat, config.Layout
	local W, H = combat.FieldWidth, combat.FieldHeight
	local model = Instance.new("Model")
	model.Name = string.format("Arena%02d", index)
	model:SetAttribute("ArenaId", index)

	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end

	-- Screen: backdrop sits behind the balls (balls are 2 studs in radius at Z = 0)
	part({
		Name = "Backdrop",
		Size = Vector3.new(W + 4, H + 4, 1),
		CFrame = at(0, 0, -3),
		Color = COLORS.Backdrop,
		Parent = model,
	})
	local accentColor = accent(index)
	model:SetAttribute("Accent", accentColor)
	-- Playfield markings: faint grid, tinted halves, centre line and circle
	local sideColors = config.Sides.Colors
	local leftTint = Color3.fromRGB(sideColors[1][1], sideColors[1][2], sideColors[1][3])
	local rightTint = Color3.fromRGB(sideColors[2][1], sideColors[2][2], sideColors[2][3])
	deco(model, "LeftHalf", Vector3.new(W / 2, H, 0.05), at(-W / 4, 0, -2.47), leftTint, nil, 0.88)
	deco(model, "RightHalf", Vector3.new(W / 2, H, 0.05), at(W / 4, 0, -2.47), rightTint, nil, 0.88)
	for gx = -W / 2 + W / 8, W / 2 - W / 8 + 0.01, W / 8 do
		neon(model, "GridV", Vector3.new(0.12, H, 0.05), at(gx, 0, -2.44), COLORS.Grid, 0.3)
	end
	for gy = -H / 2 + H / 6, H / 2 - H / 6 + 0.01, H / 6 do
		neon(model, "GridH", Vector3.new(W, 0.12, 0.05), at(0, gy, -2.44), COLORS.Grid, 0.3)
	end
	neon(model, "CentreLine", Vector3.new(0.4, H, 0.05), at(0, 0, -2.42), accentColor, 0.4)
	local ring = Instance.new("Part")
	ring.Name = "CentreCircle"
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CastShadow = false
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.05, 14, 14)
	ring.CFrame = at(0, 0, -2.43) * CFrame.Angles(0, math.pi / 2, 0)
	ring.Color = accentColor
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.6
	ring.Parent = model
	local inner = ring:Clone()
	inner.Name = "CentreCircleInner"
	inner.Size = Vector3.new(0.05, 13, 13)
	inner.CFrame = at(0, 0, -2.42) * CFrame.Angles(0, math.pi / 2, 0)
	inner.Color = COLORS.Backdrop
	inner.Material = Enum.Material.SmoothPlastic
	inner.Transparency = 0
	inner.Parent = model
	-- Frame: four bars exactly on the playfield boundary
	local t = 1
	local frameDepth = 5
	for _, spec in
		{
			{ "WallTop", Vector3.new(W + 2 * t, t, frameDepth), at(0, H / 2 + t / 2, 0) },
			{ "WallBottom", Vector3.new(W + 2 * t, t, frameDepth), at(0, -H / 2 - t / 2, 0) },
			{ "WallLeft", Vector3.new(t, H, frameDepth), at(-W / 2 - t / 2, 0, 0) },
			{ "WallRight", Vector3.new(t, H, frameDepth), at(W / 2 + t / 2, 0, 0) },
		}
	do
		part({
			Name = spec[1],
			Size = spec[2],
			CFrame = spec[3],
			Color = accentColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = model,
		})
	end
	-- Cabinet: a dark housing around the glowing frame, so the screen reads as a machine
	local housing = 3
	local outerW, outerH = W + 2 * t, H + 2 * t
	for _, spec in
		{
			{
				Vector3.new(outerW + 2 * housing, housing, frameDepth + 2),
				at(0, outerH / 2 + housing / 2, -1.2),
			},
			{ Vector3.new(housing, outerH, frameDepth + 2), at(-outerW / 2 - housing / 2, 0, -1.2) },
			{ Vector3.new(housing, outerH, frameDepth + 2), at(outerW / 2 + housing / 2, 0, -1.2) },
		}
	do
		deco(model, "Housing", spec[1], spec[2], COLORS.Pedestal, Enum.Material.Metal)
	end
	local floorY = layout.FloorY
	-- Side towers from the floor to above the screen. Left glows blue, right glows red,
	-- so players can see which side is theirs from across the lobby.
	local towerHeight = (H / 2 + t + housing + 4) - floorY
	for side, x in { -(outerW / 2 + housing + 2.5), outerW / 2 + housing + 2.5 } do
		local tint = if side == 1 then leftTint else rightTint
		local mid = floorY + towerHeight / 2
		deco(model, "Tower", Vector3.new(5, towerHeight, 7), at(x, mid, -1), COLORS.Trim, Enum.Material.Metal)
		for _, dx in { -2, 2 } do
			neon(model, "TowerGlow", Vector3.new(0.5, towerHeight - 4, 0.5), at(x + dx, mid, 2.6), tint)
		end
		neon(model, "TowerCap", Vector3.new(5.6, 0.7, 7.6), at(x, floorY + towerHeight + 0.35, -1), tint)
		for i = 0, 2 do
			-- Speaker rings
			local ringPart = deco(
				model,
				"Speaker",
				Vector3.new(0.4, 3.4, 3.4),
				at(x, floorY + 5 + i * 4.5, 2.55) * CFrame.Angles(0, math.pi / 2, 0),
				COLORS.PadBase
			)
			ringPart.Shape = Enum.PartType.Cylinder
		end
	end
	-- Floor apron in front of the arena, with glowing edges that lead to the pads
	local apronDepth = 38
	deco(
		model,
		"Apron",
		Vector3.new(outerW + 16, 0.12, apronDepth),
		at(0, floorY + 0.06, 2 + apronDepth / 2),
		COLORS.Trim
	)
	for _, x in { -(outerW / 2 + 8), outerW / 2 + 8 } do
		neon(
			model,
			"ApronEdge",
			Vector3.new(0.5, 0.14, apronDepth),
			at(x, floorY + 0.09, 2 + apronDepth / 2),
			accentColor,
			0.2
		)
	end
	neon(
		model,
		"ApronFront",
		Vector3.new(outerW + 16, 0.14, 0.5),
		at(0, floorY + 0.09, 2 + apronDepth),
		accentColor,
		0.2
	)
	-- Base from the floor up to the screen, so the screen isn't floating
	local pedestalHeight = (-H / 2 - t) - floorY
	local pedestal = part({
		Name = "Pedestal",
		Size = Vector3.new(W + 4, pedestalHeight, 8),
		CFrame = at(0, floorY + pedestalHeight / 2, -1) * CFrame.Angles(0, math.pi, 0),
		Color = COLORS.Pedestal,
		Parent = model,
	})
	neon(model, "PedestalGlow", Vector3.new(W + 4.4, 0.5, 8.4), at(0, floorY + 0.4, -1), accentColor)
	-- Big arena number on the pedestal, facing the lobby
	local numberGui = Instance.new("SurfaceGui")
	numberGui.Face = Enum.NormalId.Front
	numberGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	numberGui.PixelsPerStud = 20
	numberGui.LightInfluence = 0
	numberGui.Parent = pedestal
	local numberLabel = Instance.new("TextLabel")
	numberLabel.Size = UDim2.fromScale(1, 1)
	numberLabel.BackgroundTransparency = 1
	numberLabel.Font = Enum.Font.FredokaOne
	numberLabel.TextScaled = true
	numberLabel.TextColor3 = accentColor
	numberLabel.Text = `ARENA {index}`
	numberLabel.Parent = numberGui

	-- Sign above the screen: arena number + status (text updated by ArenaService)
	local sign = part({
		Name = "Sign",
		Size = Vector3.new(30, 6, 1),
		CFrame = at(layout.SignPosition.X, layout.SignPosition.Y, layout.SignPosition.Z),
		Color = COLORS.Backdrop,
		Parent = model,
	})
	neon(model, "SignGlow", Vector3.new(31, 7, 0.4), sign.CFrame, accentColor)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 25
	sg.LightInfluence = 0
	sg.Parent = sign
	-- A part's Front face points along its -Z. Turn the sign so Front faces the lobby (+Z).
	sign.CFrame = sign.CFrame * CFrame.Angles(0, math.pi, 0)
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.fromScale(1, 0.55)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = accentColor
	title.Text = `ARENA {index}`
	title.Parent = sg
	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.Position = UDim2.fromScale(0, 0.55)
	status.Size = UDim2.fromScale(1, 0.45)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.GothamBold
	status.TextScaled = true
	status.TextColor3 = COLORS.Ink
	status.Text = "Open: stand on a pad"
	status.Parent = sg

	-- Entry pads (flat cylinders). Occupancy is checked by position on the server.
	local pads = {}
	for padIndex, localPos in layout.PadPositions do
		-- Dark rim under the glowing pad
		part({
			Name = `PadBase{padIndex}`,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, layout.PadRadius * 2 + 1.6, layout.PadRadius * 2 + 1.6),
			CFrame = origin
				* CFrame.new(localPos + Vector3.new(0, 0.2, 0))
				* CFrame.Angles(0, 0, math.pi / 2),
			Color = COLORS.PadBase,
			Parent = model,
		})
		local pad = part({
			Name = `Pad{padIndex}`,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.6, layout.PadRadius * 2, layout.PadRadius * 2),
			CFrame = origin
				* CFrame.new(localPos + Vector3.new(0, 0.3, 0))
				* CFrame.Angles(0, 0, math.pi / 2),
			Color = COLORS.PadOpen,
			Material = Enum.Material.Neon,
			Parent = model,
		})
		-- A wide soft halo under the pad, in that side's colour
		local halo = neon(
			model,
			`PadHalo{padIndex}`,
			Vector3.new(0.1, layout.PadRadius * 2 + 5, layout.PadRadius * 2 + 5),
			origin * CFrame.new(localPos + Vector3.new(0, 0.14, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			if padIndex == 1 then leftTint else rightTint,
			0.7
		)
		halo.Shape = Enum.PartType.Cylinder
		pad:SetAttribute("PadIndex", padIndex)
		local nameLabel = label(pad, "Open", UDim2.fromOffset(220, 50), Vector3.new(0, 5, 0), 150)
		pads[padIndex] = { part = pad, label = nameLabel }
	end

	-- Viewing platforms (participants stand here during a match)
	for side, localPos in layout.ViewingPositions do
		part({
			Name = `View{side}`,
			Size = Vector3.new(6, 1, 6),
			CFrame = origin * CFrame.new(localPos + Vector3.new(0, 0.5, 0)),
			Color = COLORS.Trim,
			Material = Enum.Material.Metal,
			Parent = model,
		})
		neon(
			model,
			`ViewGlow{side}`,
			Vector3.new(6.6, 0.3, 6.6),
			origin * CFrame.new(localPos + Vector3.new(0, 0.2, 0)),
			if side == 1 then leftTint else rightTint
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
	loadColors(config.Theme)
	setupLighting()
	local root = Instance.new("Folder")
	root.Name = "BallArena"
	ArenaBuilder.BuildLobby(root, config)
	local arenas = {}
	for index = 1, config.Layout.ArenaCount do
		arenas[index] = ArenaBuilder.BuildArena(root, index, config.Layout.GetOrigin(index), config)
	end
	root.Parent = Workspace
	return arenas
end

return ArenaBuilder
