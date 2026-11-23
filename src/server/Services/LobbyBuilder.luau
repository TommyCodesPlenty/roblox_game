--[[
	LobbyBuilder
	Builds the lobby (the floating launch field) in Workspace when the server starts,
	from the numbers in Shared.Config.Lobby. Everything is plain anchored Parts, so it is free
	and easy to restyle.

	What it builds, inside Workspace.Lobby:
	  - Island: grass disc with a concrete plaza on top and rock underneath, with an edge fence
	  - Spawn and a big rocket monument in the middle
	  - Pads: 8 launch pads in a ring, each with a small rocket (tag "LaunchPad")
	  - Stations: Workshop, Relic Museum, Core Reactor and Store booths (tag "Station")
	  - Signs: a how-to-play board and a leaderboard board
	  - Barrier: the Fog Wall hanging overhead, the first thing players will break
	  - Clouds around and below the island, plus sky lighting

	Want to hand-edit the lobby in Studio? Press Play, select Workspace.Lobby in the Explorer,
	copy it (Ctrl+C), stop, then paste it into Workspace (Ctrl+V) and save. When a Lobby is
	already in the place, this module leaves it alone and uses it as it is.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local L = Config.Lobby
local C = L.Colors

local LobbyBuilder = {}

local CENTER = L.Center
local PLAZA_HEIGHT = 0.4
local TOP = CENTER.Y + PLAZA_HEIGHT -- the height players walk on

-- Helpers ---------------------------------------------------------------

local function dir(angleDegrees: number): Vector3
	local a = math.rad(angleDegrees)
	return Vector3.new(math.sin(a), 0, math.cos(a))
end

local function ground(angleDegrees: number, radius: number): Vector3
	return Vector3.new(CENTER.X, TOP, CENTER.Z) + dir(angleDegrees) * radius
end

-- A CFrame at `position` whose front (-Z) faces the middle of the island.
local function facingCenter(position: Vector3): CFrame
	return CFrame.lookAt(position, Vector3.new(CENTER.X, position.Y, CENTER.Z))
end

local function newPart(props: { [string]: any }, parent: Instance): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = parent
	return part
end

-- Decoration that players walk through and that ray casts ignore.
local function ghost(part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

-- An upright cylinder: `cf` is its centre, `height` along world Y.
local function cylinder(name: string, cf: CFrame, height: number, diameter: number, parent: Instance): Part
	return newPart({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, diameter, diameter),
		CFrame = cf * CFrame.Angles(0, 0, math.rad(90)),
	}, parent)
end

local function label(
	parent: Instance,
	name: string,
	text: string,
	position: UDim2,
	size: UDim2,
	color: Color3,
	font: Enum.Font
): TextLabel
	local textLabel = Instance.new("TextLabel")
	textLabel.Name = name
	textLabel.BackgroundTransparency = 1
	textLabel.Position = position
	textLabel.Size = size
	textLabel.Font = font
	textLabel.Text = text
	textLabel.TextColor3 = color
	textLabel.TextScaled = true
	textLabel.TextWrapped = true
	textLabel.Parent = parent
	return textLabel
end

local function surfaceGui(part: BasePart): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0
	gui.Parent = part
	return gui
end

-- Rocket ----------------------------------------------------------------

-- A little low-poly rocket standing on `base` (the point under its engine). About 12.5 x scale tall.
local function buildRocket(name: string, base: CFrame, scale: number, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = name
	local s = scale

	local body = cylinder("Body", base * CFrame.new(0, 5.5 * s, 0), 8 * s, 3 * s, model)
	body.Color = C.RocketBody

	local band = cylinder("Band", base * CFrame.new(0, 7.8 * s, 0), 0.6 * s, 3.1 * s, model)
	band.Color = C.RocketTrim

	-- Stepped nose cone (Roblox has no cone part, so three shrinking cylinders).
	for i, diameter in { 2.4, 1.6, 0.8 } do
		local nose =
			cylinder("Nose" .. i, base * CFrame.new(0, (9.5 + i - 0.5) * s, 0), 1 * s, diameter * s, model)
		nose.Color = C.RocketTrim
	end

	local window = newPart({
		Name = "Window",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 1.3 * s,
		CFrame = base * CFrame.new(0, 6.3 * s, -1.25 * s),
		Color = Color3.fromRGB(120, 210, 255),
		Material = Enum.Material.Glass,
		Transparency = 0.2,
	}, model)
	ghost(window)

	local nozzle = cylinder("Nozzle", base * CFrame.new(0, 1 * s, 0), 1 * s, 2 * s, model)
	nozzle.Color = Color3.fromRGB(70, 70, 80)
	nozzle.Material = Enum.Material.Metal

	for i = 0, 2 do
		newPart({
			Name = "Fin" .. (i + 1),
			Size = Vector3.new(0.4 * s, 3 * s, 2.2 * s),
			CFrame = base * CFrame.Angles(0, math.rad(i * 120), 0) * CFrame.new(0, 1.5 * s, 2.3 * s),
			Color = C.RocketTrim,
		}, model)
	end

	model.PrimaryPart = body
	model.Parent = parent
	return model
end

-- Pieces of the lobby -------------------------------------------------

local function buildIsland(lobby: Model)
	local folder = Instance.new("Folder")
	folder.Name = "Island"
	folder.Parent = lobby

	local R = L.IslandRadius
	local T = L.IslandThickness

	local grass = cylinder("Grass", CFrame.new(CENTER - Vector3.new(0, T / 2, 0)), T, R * 2, folder)
	grass.Color = C.Grass
	grass.Material = Enum.Material.Grass

	local plaza = cylinder(
		"Plaza",
		CFrame.new(CENTER + Vector3.new(0, PLAZA_HEIGHT / 2, 0)),
		PLAZA_HEIGHT,
		(R - 14) * 2,
		folder
	)
	plaza.Color = C.Plaza
	plaza.Material = Enum.Material.Concrete

	-- Rock underneath, shrinking towards the bottom, so it reads as a floating island.
	local y = CENTER.Y - T
	for i, layer in { { 0.85, 14 }, { 0.6, 16 }, { 0.32, 18 } } do
		local height = layer[2]
		local rock = cylinder(
			"Rock" .. i,
			CFrame.new(CENTER.X, y - height / 2, CENTER.Z),
			height,
			R * 2 * layer[1],
			folder
		)
		rock.Color = C.Rock
		rock.Material = Enum.Material.Rock
		y -= height
	end

	-- Edge: an invisible wall so nobody falls off, plus a glowing rail you can see.
	local segments = 40
	local width = 2 * R * math.sin(math.pi / segments) + 0.5
	for i = 1, segments do
		local angle = (i - 0.5) * 360 / segments
		local edge = Vector3.new(CENTER.X, CENTER.Y, CENTER.Z) + dir(angle) * (R - 1)
		newPart({
			Name = "EdgeWall",
			Size = Vector3.new(width, 14, 1),
			CFrame = facingCenter(edge + Vector3.new(0, 7, 0)),
			Transparency = 1,
			CastShadow = false,
		}, folder)
		local rail = newPart({
			Name = "Rail",
			Size = Vector3.new(width, 0.5, 0.5),
			CFrame = facingCenter(edge + Vector3.new(0, 3, 0)),
			Color = Color3.fromRGB(255, 255, 255),
			Material = Enum.Material.Neon,
		}, folder)
		ghost(rail)
	end
end

local function buildCenter(lobby: Model)
	local folder = Instance.new("Folder")
	folder.Name = "Center"
	folder.Parent = lobby

	local middle = Vector3.new(CENTER.X, TOP, CENTER.Z)

	local pedestal = cylinder("Pedestal", CFrame.new(middle + Vector3.new(0, 1.5, 0)), 3, 18, folder)
	pedestal.Color = C.Sign
	local glow = cylinder("PedestalGlow", CFrame.new(middle + Vector3.new(0, 0.2, 0)), 0.4, 21, folder)
	glow.Color = C.PadOwned
	glow.Material = Enum.Material.Neon
	ghost(glow)

	buildRocket("Monument", CFrame.new(middle + Vector3.new(0, 3, 0)), 3.5, folder)

	local spawnPosition = ground(L.WelcomeSignAngle, 22) + Vector3.new(0, 0.5, 0)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = facingCenter(spawnPosition)
	spawn.Color = C.PadOwned
	spawn.Material = Enum.Material.Neon
	spawn.Transparency = 0.6
	spawn.Duration = 0 -- no force field bubble
	spawn.Neutral = true
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = folder
end

local function buildPads(lobby: Model)
	local folder = Instance.new("Folder")
	folder.Name = "Pads"
	folder.Parent = lobby

	local R = L.PadRadius
	for i = 1, L.PadCount do
		local angle = L.PadAngleOffset + (i - 1) * 360 / L.PadCount
		local position = ground(angle, L.PadRingRadius)

		local model = Instance.new("Model")
		model.Name = "Pad" .. i

		local ring = cylinder("Ring", CFrame.new(position + Vector3.new(0, 0.3, 0)), 0.6, R * 2 + 2, model)
		ring.Color = C.PadFree
		ring.Material = Enum.Material.Neon

		local pad = cylinder("Pad", CFrame.new(position + Vector3.new(0, 0.5, 0)), 1, R * 2, model)
		pad.Color = C.PadTop
		pad.Material = Enum.Material.DiamondPlate
		pad:SetAttribute("PadIndex", i)
		CollectionService:AddTag(pad, "LaunchPad")

		buildRocket("Rocket", CFrame.new(position + Vector3.new(0, 1, 0)), 1, model)

		-- The Launch prompt floats in front of the rocket, on the side facing the middle.
		local attachment = Instance.new("Attachment")
		attachment.Name = "PromptAttachment"
		attachment.Parent = pad
		attachment.WorldPosition = position + Vector3.new(0, 4, 0) - dir(angle) * 3

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "LaunchPrompt"
		prompt.ActionText = "Launch"
		prompt.ObjectText = "Rocket"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 14
		prompt.RequiresLineOfSight = false
		prompt.Parent = attachment

		local billboard = Instance.new("BillboardGui")
		billboard.Name = "OwnerBillboard"
		billboard.Size = UDim2.fromOffset(260, 50)
		billboard.StudsOffsetWorldSpace = Vector3.new(0, 15, 0)
		billboard.MaxDistance = 180
		billboard.LightInfluence = 0
		billboard.Parent = pad
		local ownerLabel = label(
			billboard,
			"OwnerLabel",
			"Free pad",
			UDim2.new(),
			UDim2.fromScale(1, 1),
			C.Text,
			Enum.Font.GothamBlack
		)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Parent = ownerLabel

		model.PrimaryPart = pad
		model.Parent = folder
	end
end

local function buildStation(folder: Folder, station: any)
	local model = Instance.new("Model")
	model.Name = station.Id

	local cf = facingCenter(ground(station.Angle, L.StationRingRadius))
	local color: Color3 = station.Color

	local floor = newPart(
		{ Name = "Floor", Size = Vector3.new(22, 1, 16), CFrame = cf * CFrame.new(0, 0.5, 0), Color = C.Sign },
		model
	)
	floor.Material = Enum.Material.DiamondPlate

	local wall = newPart(
		{ Name = "Wall", Size = Vector3.new(22, 13, 1), CFrame = cf * CFrame.new(0, 7, 7.5), Color = C.Sign },
		model
	)
	local gui = surfaceGui(wall)
	label(
		gui,
		"Title",
		station.Title,
		UDim2.fromScale(0.05, 0.12),
		UDim2.fromScale(0.9, 0.38),
		color,
		Enum.Font.GothamBlack
	)
	label(
		gui,
		"Subtitle",
		station.Subtitle,
		UDim2.fromScale(0.1, 0.55),
		UDim2.fromScale(0.8, 0.2),
		C.Text,
		Enum.Font.GothamBold
	)

	for _, x in { -10.5, 10.5 } do
		newPart({
			Name = "Pillar",
			Size = Vector3.new(1, 13, 1),
			CFrame = cf * CFrame.new(x, 7, -7),
			Color = color,
		}, model)
	end
	newPart(
		{ Name = "Roof", Size = Vector3.new(24, 1, 18), CFrame = cf * CFrame.new(0, 14, 0), Color = color },
		model
	)
	local trim = newPart({
		Name = "Trim",
		Size = Vector3.new(24, 0.4, 0.4),
		CFrame = cf * CFrame.new(0, 13.3, -8.8),
		Color = color,
		Material = Enum.Material.Neon,
	}, model)
	ghost(trim)

	local counter = newPart(
		{ Name = "Counter", Size = Vector3.new(12, 4, 2), CFrame = cf * CFrame.new(0, 3, 1), Color = color },
		model
	)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "StationPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = station.Title
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("StationId", station.Id)
	prompt:SetAttribute("StationTitle", station.Title)
	CollectionService:AddTag(prompt, "Station")
	prompt.Parent = counter

	model.PrimaryPart = floor
	model.Parent = folder
end

local function buildStations(lobby: Model)
	local folder = Instance.new("Folder")
	folder.Name = "Stations"
	folder.Parent = lobby
	for _, station in L.Stations do
		buildStation(folder, station)
	end
end

local function buildSign(
	parent: Instance,
	name: string,
	angle: number,
	title: string,
	body: string,
	titleColor: Color3
)
	local model = Instance.new("Model")
	model.Name = name

	local cf = facingCenter(ground(angle, L.SignRingRadius))
	local board = newPart(
		{ Name = "Board", Size = Vector3.new(26, 14, 1), CFrame = cf * CFrame.new(0, 11, 0), Color = C.Sign },
		model
	)
	for _, x in { -11, 11 } do
		newPart(
			{ Name = "Post", Size = Vector3.new(1, 4, 1), CFrame = cf * CFrame.new(x, 2, 0), Color = C.Sign },
			model
		)
	end

	local gui = surfaceGui(board)
	label(
		gui,
		"Title",
		title,
		UDim2.fromScale(0.05, 0.06),
		UDim2.fromScale(0.9, 0.22),
		titleColor,
		Enum.Font.GothamBlack
	)
	local bodyLabel = label(
		gui,
		"Body",
		body,
		UDim2.fromScale(0.08, 0.34),
		UDim2.fromScale(0.84, 0.6),
		C.Text,
		Enum.Font.GothamBold
	)
	bodyLabel.TextXAlignment = Enum.TextXAlignment.Left
	bodyLabel.TextYAlignment = Enum.TextYAlignment.Top

	model.PrimaryPart = board
	model.Parent = parent
end

local function buildSigns(lobby: Model)
	local folder = Instance.new("Folder")
	folder.Name = "Signs"
	folder.Parent = lobby

	buildSign(
		folder,
		"HowToPlay",
		L.WelcomeSignAngle,
		"ROCKET INCREMENTAL",
		"1. Walk to your glowing pad\n2. Launch and fly as high as you can\n3. Spend Cash at the Workshop\n4. Break the Fog Wall together",
		C.PadOwned
	)
	buildSign(
		folder,
		"Leaderboard",
		L.LeaderboardAngle,
		"HIGHEST FLIGHTS",
		"Records show up here after the first flights.",
		Color3.fromRGB(255, 200, 60)
	)
end

local function buildBarrier(lobby: Model)
	local B = L.Barrier
	local barrier = cylinder(
		"Barrier",
		CFrame.new(CENTER.X, TOP + B.HeightAboveIsland, CENTER.Z),
		B.Thickness,
		B.Radius * 2,
		lobby
	)
	barrier.Color = B.Color
	barrier.Material = Enum.Material.ForceField
	barrier.Transparency = 0.15
	ghost(barrier)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "BarrierBillboard"
	billboard.Size = UDim2.fromOffset(460, 110)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, -8, 0)
	billboard.MaxDistance = 2000
	billboard.LightInfluence = 0
	billboard.Parent = barrier

	local title =
		label(billboard, "Title", B.Name, UDim2.new(), UDim2.fromScale(1, 0.5), C.Text, Enum.Font.GothamBlack)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Parent = title

	local bar = Instance.new("Frame")
	bar.Name = "HPBar"
	bar.Position = UDim2.fromScale(0.1, 0.6)
	bar.Size = UDim2.fromScale(0.8, 0.22)
	bar.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	bar.Parent = billboard
	local fill = Instance.new("Frame")
	fill.Name = "HPFill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(255, 80, 80)
	fill.Parent = bar
	for _, frame in { bar, fill } do
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = frame
	end
	label(bar, "HPText", "100%", UDim2.new(), UDim2.fromScale(1, 1), C.Text, Enum.Font.GothamBold).ZIndex = 2
end

local function buildClouds(lobby: Model)
	local folder = Instance.new("Folder")
	folder.Name = "Clouds"
	folder.Parent = lobby

	local rng = Random.new(L.CloudSeed)
	for i = 1, L.CloudCount do
		local angle = rng:NextNumber(0, 360)
		local distance = rng:NextNumber(L.IslandRadius + 30, L.IslandRadius + 300)
		local height = rng:NextNumber(-120, 90)
		local middle = Vector3.new(CENTER.X, CENTER.Y + height, CENTER.Z) + dir(angle) * distance

		-- Each cloud is a few overlapping white balls.
		for j = 1, 3 do
			local size = rng:NextNumber(18, 42)
			local offset =
				Vector3.new(rng:NextNumber(-18, 18), rng:NextNumber(-4, 6), rng:NextNumber(-18, 18))
			local puff = newPart({
				Name = "Cloud" .. i .. "_" .. j,
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * size,
				CFrame = CFrame.new(middle + offset),
				Color = Color3.fromRGB(255, 255, 255),
				Transparency = 0.08,
			}, folder)
			ghost(puff)
		end
	end
end

local function setUpSky()
	Lighting.ClockTime = 14
	Lighting.Brightness = 2.2
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 160, 185)
	Lighting.GlobalShadows = true

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Density = 0.28
		atmosphere.Offset = 0.2
		atmosphere.Color = Color3.fromRGB(200, 222, 255)
		atmosphere.Decay = Color3.fromRGB(110, 145, 205)
		atmosphere.Glare = 0.3
		atmosphere.Haze = 1.2
		atmosphere.Parent = Lighting
	end

	if not Lighting:FindFirstChildOfClass("BloomEffect") then
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity = 0.6
		bloom.Size = 24
		bloom.Threshold = 1.6
		bloom.Parent = Lighting
	end
end

-- Spawn points from an older map would put players on the ground far below.
local function disableOtherSpawns(lobby: Instance)
	for _, item in Workspace:GetDescendants() do
		if item:IsA("SpawnLocation") and not item:IsDescendantOf(lobby) then
			item.Enabled = false
		end
	end
end

-- Lifecycle ------------------------------------------------------------

function LobbyBuilder.Init()
	local lobby = Workspace:FindFirstChild("Lobby")
	if lobby then
		print("[LobbyBuilder] using the Lobby saved in the place")
	else
		local model = Instance.new("Model")
		model.Name = "Lobby"
		buildIsland(model)
		buildCenter(model)
		buildPads(model)
		buildStations(model)
		buildSigns(model)
		buildBarrier(model)
		buildClouds(model)
		model.Parent = Workspace
		lobby = model
		print("[LobbyBuilder] built the lobby")
	end

	setUpSky()
	disableOtherSpawns(lobby :: Instance)
end

function LobbyBuilder.Start() end

return LobbyBuilder
