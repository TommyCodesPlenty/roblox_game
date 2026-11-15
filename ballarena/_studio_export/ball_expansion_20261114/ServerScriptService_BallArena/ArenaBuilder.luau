--[[
	ArenaBuilder: builds the lobby and the 10 identical numbered arenas in Workspace
	from Config.Layout, using simple original placeholder parts.

	Every arena is made by the same Build() call with a different origin, so they are
	identical copies; nothing about one arena is special-cased.

	Each arena model gets:
	  Screen   backdrop + frame around the 70 x 50 playfield (balls are drawn by clients)
	  Pad1/2   circular entry pads with a name label
	  Sign     arena number + live status
	  View1/2  small platforms where participants stand during a match
]]

local Workspace = game:GetService("Workspace")

local ArenaBuilder = {}

local Lighting = game:GetService("Lighting")

local COLORS = {
	Backdrop = Color3.fromRGB(16, 18, 32),
	Grid = Color3.fromRGB(36, 42, 70),
	Pedestal = Color3.fromRGB(30, 32, 48),
	PadBase = Color3.fromRGB(22, 24, 36),
	PadOpen = Color3.fromRGB(70, 220, 120),
	Floor = Color3.fromRGB(44, 48, 64),
	FloorLine = Color3.fromRGB(90, 110, 255),
}

-- Each arena gets its own accent colour (frame, number, sign) so they're easy to tell apart
local function accent(index: number): Color3
	return Color3.fromHSV(((index - 1) / 10 + 0.5) % 1, 0.6, 1)
end
ArenaBuilder.Colors = COLORS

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

-- Bright, slightly stylised look: bloom makes the neon frames and pads glow.
local function setupLighting()
	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2
	Lighting.Ambient = Color3.fromRGB(70, 70, 95)
	Lighting.OutdoorAmbient = Color3.fromRGB(120, 120, 150)
	Lighting.GlobalShadows = true
	for _, child in Lighting:GetChildren() do
		if child.Name:sub(1, 9) == "BallArena" then
			child:Destroy()
		end
	end
	local bloom = Instance.new("BloomEffect")
	bloom.Name = "BallArenaBloom"
	bloom.Intensity = 0.7
	bloom.Size = 28
	bloom.Threshold = 1.4
	bloom.Parent = Lighting
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "BallArenaColor"
	cc.Saturation = 0.15
	cc.Contrast = 0.08
	cc.Parent = Lighting
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "BallArenaAtmosphere"
	atmosphere.Density = 0.2
	atmosphere.Haze = 0.6
	atmosphere.Color = Color3.fromRGB(200, 215, 255)
	atmosphere.Decay = Color3.fromRGB(110, 120, 170)
	atmosphere.Parent = Lighting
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
		Material = Enum.Material.SmoothPlastic,
		Parent = root,
	})
	-- Glowing guide lines in front of each row of arenas
	for _, z in { -(layout.RowDistance - 22), layout.RowDistance - 22 } do
		part({
			Name = "GuideLine",
			Size = Vector3.new(width - 40, 0.1, 0.6),
			CFrame = CFrame.new(0, 0.05, z),
			Color = COLORS.FloorLine,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = root,
		})
	end
	-- Instructions board in the middle of the lobby
	local board = part({
		Name = "HowToPlay",
		Size = Vector3.new(26, 12, 1),
		CFrame = CFrame.new(0, 8, -14),
		Color = COLORS.Backdrop,
		Parent = root,
	})
	-- Where players appear (facing the board)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = CFrame.new(0, 0.5, 10)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 1
	spawn.CastShadow = false -- no force field
	spawn.Color = Color3.fromRGB(90, 140, 255)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Parent = root
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 30
		sg.LightInfluence = 0
		sg.Parent = board
		local tl = Instance.new("TextLabel")
		tl.Size = UDim2.fromScale(1, 1)
		tl.BackgroundTransparency = 1
		tl.TextColor3 = Color3.new(1, 1, 1)
		tl.Font = Enum.Font.FredokaOne
		tl.TextScaled = true
		tl.Text = "BALL ARENA\n\nStand on a green pad in front of any arena.\n"
			.. "When another player takes the other pad, the 1v1 starts.\nFirst to 2 round wins!"
		tl.Parent = sg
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
	local function deco(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		transparency: number?,
		material
	)
		part({
			Name = name,
			Size = size,
			CFrame = cf,
			Color = color,
			Transparency = transparency or 0,
			Material = material or Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Parent = model,
		})
	end
	local sideColors = config.Sides.Colors
	local leftTint = Color3.fromRGB(sideColors[1][1], sideColors[1][2], sideColors[1][3])
	local rightTint = Color3.fromRGB(sideColors[2][1], sideColors[2][2], sideColors[2][3])
	deco("LeftHalf", Vector3.new(W / 2, H, 0.05), at(-W / 4, 0, -2.47), leftTint, 0.85)
	deco("RightHalf", Vector3.new(W / 2, H, 0.05), at(W / 4, 0, -2.47), rightTint, 0.85)
	for gx = -W / 2 + W / 8, W / 2 - W / 8 + 0.01, W / 8 do
		deco("GridV", Vector3.new(0.15, H, 0.05), at(gx, 0, -2.44), COLORS.Grid, 0.2)
	end
	for gy = -H / 2 + H / 6, H / 2 - H / 6 + 0.01, H / 6 do
		deco("GridH", Vector3.new(W, 0.15, 0.05), at(0, gy, -2.44), COLORS.Grid, 0.2)
	end
	deco("CentreLine", Vector3.new(0.4, H, 0.05), at(0, 0, -2.42), accentColor, 0.4, Enum.Material.Neon)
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
	-- Pedestal from the floor up to the screen, so the screen isn't floating
	local floorY = layout.FloorY
	local pedestalHeight = (-H / 2 - t) - floorY
	local pedestal = part({
		Name = "Pedestal",
		Size = Vector3.new(W + 4, pedestalHeight, 6),
		CFrame = at(0, floorY + pedestalHeight / 2, -1) * CFrame.Angles(0, math.pi, 0),
		Color = COLORS.Pedestal,
		Parent = model,
	})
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
	status.TextColor3 = Color3.fromRGB(200, 255, 210)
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
		pad:SetAttribute("PadIndex", padIndex)
		local nameLabel = label(pad, "Open", UDim2.fromOffset(220, 50), Vector3.new(0, 9, 0), 150)
		local anchor = Instance.new("Attachment")
		anchor.Name = "PadLabelAnchor"
		anchor.Position = pad.CFrame:VectorToObjectSpace(Vector3.new(0, 9, 0))
		anchor.Parent = pad
		local gui = nameLabel.Parent
		gui.Adornee = anchor
		gui.StudsOffsetWorldSpace = Vector3.zero
		gui.Size = UDim2.fromScale(12, 2.5)
		gui.AlwaysOnTop = true
		gui.Enabled = false
		nameLabel.AnchorPoint = Vector2.zero
		nameLabel.Position = UDim2.fromScale(0, 0)
		nameLabel.TextXAlignment = Enum.TextXAlignment.Center
		pads[padIndex] = { part = pad, label = nameLabel }
	end

	-- Viewing platforms (participants stand here during a match)
	for side, localPos in layout.ViewingPositions do
		part({
			Name = `View{side}`,
			Size = Vector3.new(6, 1, 6),
			CFrame = origin * CFrame.new(localPos + Vector3.new(0, 0.5, 0)),
			Color = COLORS.Pedestal,
			Parent = model,
		})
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
