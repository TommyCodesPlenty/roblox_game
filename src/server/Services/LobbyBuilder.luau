--[[
	LobbyBuilder
	Builds the gameplay layer of the lobby in Workspace.Lobby, from Shared.Config.Lobby.
	The art (terrain, city, launch complex, station buildings, rockets) is the Blender model
	Workspace.LobbyArt; this module only adds what the game needs on top of it:

	  - SafetyFloor: an invisible floor at ground level, in case of a seam in the Blender ground
	  - Spawn on the spawn plaza
	  - Pads: one invisible trigger per launch pad with a glowing rim, the owner label and the
	    Launch prompt (tag "LaunchPad")
	  - Stations: a prompt at each building's counter plus a floating title (tag "Station")
	  - Signs: the how-to-play and leaderboard screens on the Blender sign frames
	  - Barrier: the Fog Wall far overhead
	  - Sky lighting

	When a Lobby is already saved in the place, this module leaves it alone and uses it as it is.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local L = Config.Lobby
local C = L.Colors

local LobbyBuilder = {}

local CENTER = L.Center

-- Helpers ---------------------------------------------------------------

local function dir(angleDegrees: number): Vector3
	local a = math.rad(angleDegrees)
	return Vector3.new(math.sin(a), 0, math.cos(a))
end

local function ground(angleDegrees: number, radius: number, height: number): Vector3
	return CENTER + dir(angleDegrees) * radius + Vector3.new(0, height, 0)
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

-- An invisible part that only carries prompts, labels or screens.
local function anchorPart(name: string, cf: CFrame, size: Vector3, parent: Instance): Part
	return newPart({
		Name = name,
		Size = size,
		CFrame = cf,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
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
	textLabel.FontFace = Font.fromEnum(font)
	textLabel.Text = text
	textLabel.TextColor3 = color
	textLabel.TextScaled = true
	textLabel.TextWrapped = true
	textLabel.Parent = parent
	return textLabel
end

local function stroke(parent: Instance, thickness: number)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Parent = parent
end

local function newPrompt(name: string, action: string, object: string, parent: Instance): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

-- Pieces ----------------------------------------------------------------

local function buildFloorAndSpawn(lobby: Model)
	newPart({
		Name = "SafetyFloor",
		Size = Vector3.new(1600, 2, 1600),
		CFrame = CFrame.new(CENTER + Vector3.new(0, -1.05, 0)),
		Transparency = 1,
		CastShadow = false,
	}, lobby)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 0.2, 10)
	spawn.CFrame = CFrame.lookAt(L.Spawn, Vector3.new(CENTER.X, L.Spawn.Y, CENTER.Z))
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Duration = 0 -- no force field bubble
	spawn.Neutral = true
	spawn.Parent = lobby
end

local function buildPads(lobby: Model)
	local folder = Instance.new("Folder")
	folder.Name = "Pads"
	folder.Parent = lobby

	for i = 1, L.PadCount do
		local angle = L.PadAngleOffset + (i - 1) * 360 / L.PadCount
		local position = ground(angle, L.PadRingRadius, 0)

		local model = Instance.new("Model")
		model.Name = "Pad" .. i

		-- Glowing rim just outside the Blender hazard ring: grey when free, blue when owned.
		local ring = newPart({
			Name = "Ring",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, (L.PadRadius + 2.4) * 2, (L.PadRadius + 2.4) * 2),
			CFrame = CFrame.new(position + Vector3.new(0, 0.32, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = C.PadFree,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		}, model)

		local pad = anchorPart(
			"Pad",
			CFrame.new(position + Vector3.new(0, L.PadTopY, 0)),
			Vector3.new(L.PadRadius * 2, 0.2, L.PadRadius * 2),
			model
		)
		pad:SetAttribute("PadIndex", i)
		pad:AddTag("LaunchPad")

		-- The Launch prompt floats in front of the rocket, on the side facing the middle.
		local attachment = Instance.new("Attachment")
		attachment.Name = "PromptAttachment"
		attachment.Position = Vector3.new(0, 4, 0) - dir(angle) * 3.5
		attachment.Parent = pad
		newPrompt("LaunchPrompt", "Launch", "Rocket", attachment)

		local billboard = Instance.new("BillboardGui")
		billboard.Name = "OwnerBillboard"
		billboard.Size = UDim2.new(16, 0, 3.2, 0) -- studs, so it shrinks with distance
		billboard.StudsOffsetWorldSpace = Vector3.new(0, 19, 0)
		billboard.MaxDistance = 260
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
		stroke(ownerLabel, 2)

		model.PrimaryPart = ring
		model.Parent = folder
	end
end

local function buildStations(lobby: Model)
	local folder = Instance.new("Folder")
	folder.Name = "Stations"
	folder.Parent = lobby

	for _, station in L.Stations do
		local model = Instance.new("Model")
		model.Name = station.Id

		local counterPosition = ground(station.Angle, L.StationRingRadius - L.StationCounterInset, 3)
		local counter = anchorPart("Counter", CFrame.new(counterPosition), Vector3.new(12, 4, 4), model)
		local prompt = newPrompt("StationPrompt", "Open", station.Title, counter)
		prompt.MaxActivationDistance = 16
		prompt:SetAttribute("StationId", station.Id)
		prompt:SetAttribute("StationTitle", station.Title)
		prompt:AddTag("Station")

		local titleAnchor = anchorPart(
			"TitleAnchor",
			CFrame.new(ground(station.Angle, L.StationRingRadius, 44)),
			Vector3.one,
			model
		)
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "TitleBillboard"
		billboard.Size = UDim2.new(34, 0, 9, 0) -- in studs, so it shrinks with distance
		billboard.MaxDistance = 600
		billboard.LightInfluence = 0
		billboard.Parent = titleAnchor
		local title = label(
			billboard,
			"Title",
			station.Title,
			UDim2.new(),
			UDim2.fromScale(1, 0.65),
			station.Color,
			Enum.Font.GothamBlack
		)
		stroke(title, 3)
		local subtitle = label(
			billboard,
			"Subtitle",
			station.Subtitle,
			UDim2.fromScale(0, 0.65),
			UDim2.fromScale(1, 0.35),
			C.Text,
			Enum.Font.GothamBold
		)
		stroke(subtitle, 2)

		model.PrimaryPart = counter
		model.Parent = folder
	end
end

local function buildSign(
	parent: Instance,
	name: string,
	at: Vector3,
	title: string,
	body: string,
	titleColor: Color3
)
	-- The Blender frame's front is at `at`; the screen sits just in front of it, facing +Z.
	local position = Vector3.new(at.X, at.Y + 12, at.Z + 0.15)
	local screen = newPart({
		Name = name,
		Size = Vector3.new(26, 14, 0.2),
		CFrame = CFrame.lookAt(position, position + Vector3.new(0, 0, 1)),
		Color = C.Sign,
		CanCollide = false,
	}, parent)

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0
	gui.Parent = screen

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
end

local function buildSigns(lobby: Model)
	local folder = Instance.new("Folder")
	folder.Name = "Signs"
	folder.Parent = lobby

	buildSign(
		folder,
		"HowToPlay",
		L.HowToPlaySign,
		"ROCKET INCREMENTAL",
		"1. Walk to your glowing pad\n2. Launch and fly as high as you can\n3. Spend Cash at the Workshop\n4. Break the Fog Wall together",
		C.PadOwned
	)
	buildSign(
		folder,
		"Leaderboard",
		L.LeaderboardSign,
		"HIGHEST FLIGHTS",
		"Records show up here after the first flights.",
		Color3.fromRGB(255, 200, 60)
	)
end

local function buildBarrier(lobby: Model)
	local B = L.Barrier
	local barrier = newPart({
		Name = "Barrier",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(B.Thickness, B.Radius * 2, B.Radius * 2),
		CFrame = CFrame.new(CENTER + Vector3.new(0, B.Height, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = B.Color,
		Material = Enum.Material.ForceField,
		Transparency = 0.15,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	}, lobby)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "BarrierBillboard"
	billboard.Size = UDim2.fromOffset(460, 110)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, -10, 0)
	billboard.MaxDistance = 3000
	billboard.LightInfluence = 0
	billboard.Parent = barrier

	local title =
		label(billboard, "Title", B.Name, UDim2.new(), UDim2.fromScale(1, 0.5), C.Text, Enum.Font.GothamBlack)
	stroke(title, 3)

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

local function setUpSky()
	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2.4
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 160, 185)
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.4
	Lighting.GlobalShadows = true

	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Density = 0.3
		atmosphere.Offset = 0.1
		atmosphere.Color = Color3.fromRGB(200, 222, 255)
		atmosphere.Decay = Color3.fromRGB(110, 145, 205)
		atmosphere.Glare = 0.3
		atmosphere.Haze = 1.4
		atmosphere.Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("BloomEffect") then
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity = 0.5
		bloom.Size = 24
		bloom.Threshold = 1.7
		bloom.Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("ColorCorrectionEffect") then
		local grade = Instance.new("ColorCorrectionEffect")
		grade.Saturation = 0.12
		grade.Contrast = 0.05
		grade.Parent = Lighting
	end
end

-- Spawn points from an older map would put players somewhere else.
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
		buildFloorAndSpawn(model)
		buildPads(model)
		buildStations(model)
		buildSigns(model)
		buildBarrier(model)
		model.Parent = Workspace
		lobby = model
		print("[LobbyBuilder] built the lobby")
	end

	if not Workspace:FindFirstChild("LobbyArt") then
		warn(
			"[LobbyBuilder] Workspace.LobbyArt is missing: import RocketLobby.glb and run SetupLobbyArt (see README)"
		)
	end

	setUpSky()
	disableOtherSpawns(lobby :: Instance)
end

function LobbyBuilder.Start() end

return LobbyBuilder
