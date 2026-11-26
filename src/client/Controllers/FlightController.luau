--[[
	FlightController: the flight you play, in 3D.

	The camera looks at a sky "lane" from the side. Your rocket (a Blender model that changes as
	you upgrade the Engine) sits low on the screen with your own avatar riding it, and steers
	left and right while it tilts, wobbles and spins. Pickups, hazards, the layer barrier and
	its boss come down at you. Under the hood it is the same run the server checks:
	Shared.Game.Flight steps in fixed DT, and every slot that reaches the rocket is checked
	against the rocket's position at that moment.

	Controls: A/D or arrow keys, a gamepad stick, or the on-screen arrows (touch).

	Other controllers listen with OnFlying(cb(flying)), OnResult(cb(payout)), OnMessage(cb(text)).
]]

local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Flight = require(ReplicatedStorage.Shared.Game.Flight)
local Format = require(ReplicatedStorage.Shared.Game.Format)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Stats = require(ReplicatedStorage.Shared.Game.Stats)
local Kit = require(script.Parent.Parent.UI.Kit)
local DataClient = require(script.Parent.DataClient)

local Layers = Config.Layers
local Look = Config.FlightLook
local C = Kit.Colors

local FlightController = {}

local player = Players.LocalPlayer
local ORIGIN = Vector3.new(0, 3000, 2600) -- far above the sea, out of sight of the lobby
local CAM_DIST = 52
local CAM_Y = 14
local LANE = Look.LaneWidth
local TOP_Y = Look.TopY
local BOTTOM_Y = -34

local flying = false
local flyingCallbacks, resultCallbacks, messageCallbacks = {}, {}, {}

local function emit(list, ...)
	for _, callback in list do
		task.spawn(callback, ...)
	end
end

function FlightController.OnFlying(cb)
	table.insert(flyingCallbacks, cb)
end
function FlightController.OnResult(cb)
	table.insert(resultCallbacks, cb)
end
function FlightController.OnMessage(cb)
	table.insert(messageCallbacks, cb)
end
function FlightController.IsFlying(): boolean
	return flying
end

-- Models ----------------------------------------------------------------------------------

local function assetFolder(): Instance?
	return ReplicatedStorage:FindFirstChild("FlightAssets")
end

-- Makes a copy of a Blender asset scaled so its longest side is `size` studs.
-- Returns a Model with a PrimaryPart, or a coloured block if the asset is missing.
local function makeModel(assetName: string, size: number, fallbackColor: Color3?, tint: Color3?): Model
	local model = Instance.new("Model")
	local folder = assetFolder()
	local template = folder and folder:FindFirstChild(assetName)
	local part: BasePart
	if template and template:IsA("BasePart") then
		part = template:Clone()
		local longest = math.max(part.Size.X, part.Size.Y, part.Size.Z)
		part.Size *= size / math.max(longest, 0.01)
		if tint then
			part.Color = tint
			if part:IsA("MeshPart") then
				part.TextureID = ""
			end
		end
	else
		part = Instance.new("Part")
		part.Size = Vector3.one * size * 0.7
		part.Color = fallbackColor or Color3.fromRGB(150, 150, 160)
		part.Material = Enum.Material.SmoothPlastic
	end
	part.Name = "Body"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = model
	model.PrimaryPart = part
	return model
end

local function baseRotation(model: Model): CFrame
	local body = model.PrimaryPart
	if body and body:GetAttribute("BaseRotation") == nil then
		body:SetAttribute("BaseRotation", body.CFrame.Rotation)
	end
	return if body then body:GetAttribute("BaseRotation") :: CFrame else CFrame.identity
end

local function place(model: Model, position: Vector3, rotation: CFrame?)
	local body = model.PrimaryPart
	if body then
		body.CFrame = CFrame.new(position) * (rotation or CFrame.identity) * baseRotation(model)
	end
end

local function neon(parent: Instance, size: Vector3, color: Color3, transparency: number?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	part.Transparency = transparency or 0
	part.Parent = parent
	return part
end

-- Scene -----------------------------------------------------------------------------------

type Scene = {
	Folder: Folder,
	Rocket: Model,
	RocketBody: BasePart,
	RocketHeight: number,
	Rider: Model?,
	Flame: ParticleEmitter,
	FlameLight: PointLight,
	Backdrop: Part,
	Gradient: UIGradient,
	Ground: Part,
	Clouds: { { Model: Model, X: number, Y: number, Z: number, Speed: number } },
	Streaks: { Part },
	Objects: { [number]: { Model: Model, Event: any, Kind: string, Look: any, Done: boolean, Seed: number } },
	Barrier: Part?,
	RecordLine: Part?,
	Boss: Model?,
	Shield: Part,
}

local scene: Scene? = nil

local function addRider(rocket: Model, body: BasePart, height: number): Model?
	local character = player.Character
	if not character then
		return nil
	end
	character.Archivable = true
	local ok, clone = pcall(function()
		return character:Clone()
	end)
	if not ok or not clone then
		return nil
	end
	local rider = clone :: Model
	for _, item in rider:GetDescendants() do
		if item:IsA("Script") or item:IsA("LocalScript") or item:IsA("Sound") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = false
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.Massless = true
		end
	end
	local humanoid = rider:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		pcall(function()
			humanoid.EvaluateStateMachine = false
		end)
		humanoid.PlatformStand = true
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator then
			animator:Destroy()
		end
	end
	local root = rider:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		rider:Destroy()
		return nil
	end
	-- Arms up, like riding a roller coaster.
	for _, name in { "RightShoulder", "LeftShoulder", "Right Shoulder", "Left Shoulder" } do
		local motor = rider:FindFirstChild(name, true)
		if motor and motor:IsA("Motor6D") then
			motor.C0 = motor.C0 * CFrame.Angles(math.rad(150), 0, 0)
		end
	end
	-- Hold on to the front of the rocket, facing the camera, a bit above the middle.
	local radius = math.max(body.Size.X, body.Size.Z) * 0.5
	rider.Parent = rocket
	rider:PivotTo(
		CFrame.new(body.Position + Vector3.new(0, height * 0.08, radius + 0.6)) * CFrame.Angles(0, math.pi, 0)
	)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = body
	weld.Part1 = root
	weld.Parent = root
	return rider
end

local function buildScene(data): Scene
	local folder = Instance.new("Folder")
	folder.Name = "FlightScene"

	-- Rocket: the Blender model for your Engine tier.
	local tier = Stats.RocketTier(data)
	local rocketLook = Look.Rockets[tier] or Look.Rockets[1]
	local rocket = makeModel(rocketLook.Asset, rocketLook.Size, Color3.fromRGB(235, 235, 240))
	rocket.Name = "Rocket"
	local body = rocket.PrimaryPart :: BasePart
	if body:IsA("Part") then
		body.Size = Vector3.new(3.4, rocketLook.Size, 3.4)
		body.Shape = Enum.PartType.Cylinder
		body.Size = Vector3.new(rocketLook.Size, 3.4, 3.4)
		body:SetAttribute("BaseRotation", CFrame.Angles(0, 0, math.rad(90)))
	end
	rocket.Parent = folder
	place(rocket, ORIGIN)
	local height = rocketLook.Size

	local attachment = Instance.new("Attachment")
	attachment.Name = "Engine"
	attachment.Parent = body
	-- World-aligned so the flame points down whatever rotation the imported mesh has.
	attachment.WorldCFrame = CFrame.new(ORIGIN - Vector3.new(0, height * 0.5, 0))
	local flame = Instance.new("ParticleEmitter")
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"
	flame.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 90, 30))
	flame.LightEmission = 1
	flame.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.6), NumberSequenceKeypoint.new(1, 0.4) })
	flame.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	flame.Lifetime = NumberRange.new(0.25, 0.45)
	flame.Rate = 120
	flame.Speed = NumberRange.new(22, 30)
	flame.SpreadAngle = Vector2.new(10, 10)
	flame.EmissionDirection = Enum.NormalId.Bottom
	flame.Parent = attachment
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 70)
	light.Range = 26
	light.Brightness = 3
	light.Parent = attachment

	local shield = neon(folder, Vector3.one * (height * 1.1), Color3.fromRGB(255, 220, 90), 1)
	shield.Shape = Enum.PartType.Ball
	shield.Material = Enum.Material.ForceField

	local rider = addRider(rocket, body, height)

	-- Sky backdrop with the layer's colours.
	local backdrop = neon(folder, Vector3.new(900, 700, 1), Color3.new(1, 1, 1))
	backdrop.Material = Enum.Material.SmoothPlastic
	backdrop.CFrame = CFrame.lookAt(ORIGIN + Vector3.new(0, CAM_Y, -180), ORIGIN + Vector3.new(0, CAM_Y, 100))
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Front
	surface.LightInfluence = 0
	surface.Brightness = 1.2
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 1
	surface.Parent = backdrop
	local sky = Instance.new("Frame")
	sky.Size = UDim2.fromScale(1, 1)
	sky.BorderSizePixel = 0
	sky.BackgroundColor3 = Color3.new(1, 1, 1)
	sky.Parent = surface
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Parent = sky

	-- Ground that falls away at liftoff.
	local ground = neon(folder, Vector3.new(700, 6, 220), Color3.fromRGB(90, 170, 80))
	ground.Material = Enum.Material.Grass
	ground.Position = ORIGIN + Vector3.new(0, -height * 0.5 - 3, -40)
	local pad = neon(folder, Vector3.new(18, 1, 18), Color3.fromRGB(70, 70, 80))
	pad.Material = Enum.Material.Concrete
	pad.Position = ground.Position + Vector3.new(0, 3.5, 40)
	local weld = Instance.new("WeldConstraint")
	pad.Anchored = false
	weld.Part0 = ground
	weld.Part1 = pad
	weld.Parent = pad

	-- Lane edges.
	for _, side in { -1, 1 } do
		local edge = neon(folder, Vector3.new(0.4, 140, 0.4), Color3.fromRGB(255, 255, 255), 0.85)
		edge.Position = ORIGIN + Vector3.new(side * (LANE / 2 + 3), CAM_Y, 0)
	end

	-- Parallax clouds and speed streaks.
	local clouds = {}
	for i = 1, 14 do
		local cloud =
			makeModel(Look.Cloud.Asset, Look.Cloud.Size * (0.6 + math.random() * 0.8), Color3.new(1, 1, 1))
		cloud.Parent = folder
		local cloudBody = cloud.PrimaryPart :: BasePart
		cloudBody.Transparency = 0.15
		table.insert(clouds, {
			Model = cloud,
			X = (math.random() - 0.5) * 220,
			Y = -40 + (i / 14) * 140,
			Z = -60 - math.random() * 70,
			Speed = 0.25 + math.random() * 0.35,
		})
	end
	local streaks = {}
	for _ = 1, 26 do
		local streak = neon(folder, Vector3.new(0.15, 6 + math.random() * 8, 0.15), Color3.new(1, 1, 1), 0.6)
		streak.Position = ORIGIN
			+ Vector3.new((math.random() - 0.5) * 120, math.random() * 120 - 40, -10 - math.random() * 30)
		table.insert(streaks, streak)
	end

	folder.Parent = Workspace
	return {
		Folder = folder,
		Rocket = rocket,
		RocketBody = body,
		RocketHeight = height,
		Rider = rider,
		Flame = flame,
		FlameLight = light,
		Backdrop = backdrop,
		Gradient = gradient,
		Ground = ground,
		Clouds = clouds,
		Streaks = streaks,
		Objects = {},
		Barrier = nil,
		RecordLine = nil,
		Boss = nil,
		Shield = shield,
	}
end

-- Flight UI -------------------------------------------------------------------------------

type UI = {
	Gui: ScreenGui,
	Altitude: TextLabel,
	Layer: TextLabel,
	Speed: TextLabel,
	FuelFill: Frame,
	Pickups: TextLabel,
	Boss: Frame,
	BossFill: Frame,
	BossLabel: TextLabel,
	Center: TextLabel,
	Flash: Frame,
	Fade: Frame,
}

local function buildUI(): UI
	local gui = Kit.new("ScreenGui", {
		Name = "FlightUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 10,
	})
	local altitude = Kit.Label(gui, "0 m", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 44),
		Size = UDim2.fromOffset(420, 64),
		FontFace = Kit.Black,
	})
	Kit.Stroke(altitude, Color3.new(0, 0, 0), 4)
	local layer = Kit.Label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 108),
		Size = UDim2.fromOffset(360, 28),
		FontFace = Kit.Black,
		TextColor3 = C.Gold,
	})
	Kit.Stroke(layer, Color3.new(0, 0, 0), 2)
	local speed = Kit.Label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 136),
		Size = UDim2.fromOffset(300, 22),
		TextColor3 = C.Dim,
	})
	Kit.Stroke(speed, Color3.new(0, 0, 0), 1.5)

	-- Fuel gauge (left).
	local fuel = Kit.Panel(gui, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 24, 0.5, 0),
		Size = UDim2.fromOffset(34, 280),
		BackgroundTransparency = 0.2,
	})
	local fuelFill = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 4, 1, -4),
		Size = UDim2.new(1, -8, 1, -8),
		BackgroundColor3 = Color3.fromRGB(255, 170, 40),
	}, fuel)
	Kit.Corner(fuelFill, 8)
	local fuelLabel = Kit.Label(gui, "FUEL", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 158),
		Size = UDim2.fromOffset(56, 22),
		FontFace = Kit.Black,
	})
	Kit.Stroke(fuelLabel, Color3.new(0, 0, 0), 1.5)

	local pickups = Kit.Label(gui, "", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 44),
		Size = UDim2.fromOffset(240, 60),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.Gold,
		FontFace = Kit.Black,
	})
	Kit.Stroke(pickups, Color3.new(0, 0, 0), 2)

	local boss = Kit.Panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 166),
		Size = UDim2.fromOffset(460, 44),
		Visible = false,
	})
	local bossBar = Kit.new("Frame", {
		Position = UDim2.fromOffset(8, 24),
		Size = UDim2.new(1, -16, 0, 14),
		BackgroundColor3 = Color3.fromRGB(20, 20, 30),
	}, boss)
	Kit.Corner(bossBar, 7)
	local bossFill = Kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Red }, bossBar)
	Kit.Corner(bossFill, 7)
	local bossLabel = Kit.Label(boss, "", {
		Size = UDim2.new(1, -16, 0, 20),
		Position = UDim2.fromOffset(8, 2),
		FontFace = Kit.Black,
	})

	local center = Kit.Label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(0.7, 0.12),
		FontFace = Kit.Black,
		TextColor3 = C.Gold,
		TextTransparency = 1,
	})
	local centerStroke = Kit.Stroke(center, Color3.new(0, 0, 0), 4)
	centerStroke.Transparency = 1

	local flash = Kit.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(255, 60, 60),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, gui)
	local fade = Kit.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 100,
	}, gui)

	-- Touch arrows.
	if UserInputService.TouchEnabled then
		for _, side in { -1, 1 } do
			local arrow = Kit.Button(
				gui,
				if side < 0 then "<" else ">",
				Color3.fromRGB(30, 30, 50),
				function() end,
				{
					AnchorPoint = Vector2.new(if side < 0 then 0 else 1, 1),
					Position = UDim2.new(if side < 0 then 0 else 1, side * -24, 1, -24),
					Size = UDim2.fromOffset(110, 110),
					BackgroundTransparency = 0.4,
					Name = if side < 0 then "TouchLeft" else "TouchRight",
				}
			)
			arrow.MouseButton1Down:Connect(function()
				FlightController._touch = side
			end)
			arrow.MouseButton1Up:Connect(function()
				if FlightController._touch == side then
					FlightController._touch = 0
				end
			end)
		end
	end

	gui.Parent = player:WaitForChild("PlayerGui")
	return {
		Gui = gui,
		Altitude = altitude,
		Layer = layer,
		Speed = speed,
		FuelFill = fuelFill,
		Pickups = pickups,
		Boss = boss,
		BossFill = bossFill,
		BossLabel = bossLabel,
		Center = center,
		Flash = flash,
		Fade = fade,
	}
end

FlightController._touch = 0

local function centerText(ui: UI, text: string, color: Color3?)
	ui.Center.Text = text
	ui.Center.TextColor3 = color or C.Gold
	ui.Center.TextTransparency = 0
	local stroke = ui.Center:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = 0
	end
	Kit.Pop(ui.Center)
	task.delay(1.4, function()
		Kit.Tween(ui.Center, 0.5, { TextTransparency = 1 })
		if stroke then
			Kit.Tween(stroke, 0.5, { Transparency = 1 })
		end
	end)
end

-- Effects ---------------------------------------------------------------------------------

local shake = 0

local function burst(position: Vector3, color: Color3, count: number)
	local current = scene
	if not current then
		return
	end
	local holder = neon(current.Folder, Vector3.one * 0.2, color, 1)
	holder.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new(1.4, 0)
	emitter.Lifetime = NumberRange.new(0.3, 0.6)
	emitter.Speed = NumberRange.new(14, 26)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(count)
	task.delay(0.8, function()
		holder:Destroy()
	end)
end

local function floatText(text: string, position: Vector3, color: Color3)
	local current = scene
	if not current then
		return
	end
	local anchor = neon(current.Folder, Vector3.one * 0.2, color, 1)
	anchor.Position = position
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(200, 40)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.Parent = anchor
	local label = Kit.Label(billboard, text, { TextColor3 = color, FontFace = Kit.Black })
	Kit.Stroke(label, Color3.new(0, 0, 0), 2)
	Kit.Tween(anchor, 0.9, { Position = position + Vector3.new(0, 8, 0) })
	Kit.Tween(label, 0.9, { TextTransparency = 1 })
	task.delay(1, function()
		anchor:Destroy()
	end)
end

local function setSky(current: Scene, layer)
	current.Gradient.Color = ColorSequence.new(layer.SkyTop, layer.SkyBottom)
	Lighting.FogColor = layer.SkyBottom
	local space = layer.Index >= 6
	for _, cloud in current.Clouds do
		local body = cloud.Model.PrimaryPart :: BasePart
		body.Transparency = if space then 1 elseif layer.Index >= 4 then 0.45 else 0.15
		if layer.Index == 4 then
			body.Color = Color3.fromRGB(110, 110, 130)
		end
	end
	for _, streak in current.Streaks do
		streak.Color = if space then Color3.fromRGB(255, 255, 220) else Color3.new(1, 1, 1)
	end
end

-- The run ---------------------------------------------------------------------------------

local function laneX(x: number): number
	return (x - 0.5) * LANE
end

local function lookFor(event, kind: string)
	if event.Cat == "P" then
		return Look.Pickups[kind] or Look.Pickups.Coin
	end
	return Look.Hazards[kind] or Look.Hazards.Bird
end

local function spawnObject(current: Scene, event, layerIndex: number)
	local kind = if event.Cat == "P"
		then Flight.PickupKind(event, layerIndex)
		else Flight.HazardKind(event, layerIndex)
	local look = lookFor(event, kind)
	local model = makeModel(look.Asset, look.Size, look.Color or Color3.fromRGB(120, 120, 130), look.Tint)
	model.Parent = current.Folder
	local entry =
		{ Model = model, Event = event, Kind = kind, Look = look, Done = false, Seed = math.random() * 10 }
	if look.Motion == "Strike" then
		-- Lightning: a warning column now, the bolt only right before it hits.
		local warning = neon(model, Vector3.new(6, 120, 0.5), Color3.fromRGB(255, 240, 90), 0.75)
		warning.Name = "Warning"
		warning.Position = ORIGIN + Vector3.new(laneX(event.X), CAM_Y, -1);
		(model.PrimaryPart :: BasePart).Transparency = 1
	end
	current.Objects[event.Id] = entry
	return entry
end

local function updateObject(entry, tNow: number)
	local event = entry.Event
	local dtTo = event.T - tNow
	local y = dtTo / Flight.TravelTime * TOP_Y
	local x = laneX(event.X)
	local look = entry.Look
	local motion = look.Motion
	local rotation = CFrame.identity
	local wobble = tNow * 2 + entry.Seed
	if motion == "Spin" then
		rotation = CFrame.Angles(0, wobble * 1.5, 0)
	elseif motion == "Bob" then
		y += math.sin(wobble * 2) * 0.8
		rotation = CFrame.Angles(0, math.sin(wobble) * 0.4, 0)
	elseif motion == "Flap" then
		rotation = CFrame.Angles(0, 0, math.sin(wobble * 5) * 0.35)
	elseif motion == "Drift" then
		rotation = CFrame.Angles(0, math.sin(wobble) * 0.3, math.sin(wobble * 0.7) * 0.2)
	elseif motion == "Strike" then
		local body = entry.Model.PrimaryPart :: BasePart
		body.Transparency = if dtTo < 0.25 and dtTo > -0.3 then 0 else 1
		y = 0
	end
	place(entry.Model, ORIGIN + Vector3.new(x, y, 0), rotation)
	return y
end

local function removeObject(current: Scene, id: number)
	local entry = current.Objects[id]
	if entry then
		entry.Model:Destroy()
		current.Objects[id] = nil
	end
end

-- Distance (in studs above the rocket) of something `metres` ahead at the current speed.
local function aheadY(metres: number, speed: number): number?
	if speed <= 0 then
		return nil
	end
	local seconds = metres / speed
	if seconds > Flight.TravelTime * 1.1 then
		return nil
	end
	return seconds / Flight.TravelTime * TOP_Y
end

local function runFlight(setup)
	local data = DataClient.Data
	local current = buildScene(data)
	scene = current
	local ui = buildUI()
	local camera = Workspace.CurrentCamera
	local oldCameraType = camera.CameraType
	local oldFov = camera.FieldOfView
	local oldFogEnd = Lighting.FogEnd
	local oldFogStart = Lighting.FogStart
	local oldFogColor = Lighting.FogColor
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 55
	Lighting.FogStart = 400
	Lighting.FogEnd = 2000

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = true
	end

	local stats = setup.Stats
	local run = Flight.Generate(setup.Seed)
	local state = Flight.NewState(run, stats, setup.Cap, setup.Fights)
	local touchedIds: { number } = {}
	local rocketX = 0.5
	local velocity = 0
	local tilt = 0
	local accumulator = 0
	local lastLayer = 0
	local spawnedUpTo = 0
	local bossShare = setup.BarrierShare or 1
	local layerAtLaunch = Layers.Get(setup.Layer)
	local announcedRam = false
	local recordPassed = setup.Record <= 0
	local intro = 0

	setSky(current, Layers.Get(1))
	ui.Layer.Text = string.upper(Layers.Get(1).Name)
	Kit.Tween(ui.Fade, 0.6, { BackgroundTransparency = 1 })
	centerText(ui, "LIFTOFF!", C.Gold)

	local function touched(event, kind: string): boolean
		local dx = math.abs(rocketX - event.X)
		local hit
		if event.Cat == "P" then
			hit = dx <= stats.Magnet + 0.035
		else
			hit = dx <= 0.06
		end
		if hit then
			table.insert(touchedIds, event.Id)
		end
		local _ = kind
		return hit
	end

	local function onEvent(event, kind: string, hit: boolean)
		local entry = current.Objects[event.Id]
		local at = ORIGIN + Vector3.new(laneX(event.X), 0, 0)
		if not hit then
			return
		end
		if event.Cat == "P" then
			local look = Look.Pickups[kind] or Look.Pickups.Coin
			burst(at, look.Color, 14)
			if kind == "Fuel" then
				floatText("+FUEL", at, Color3.fromRGB(255, 170, 40))
			elseif kind == "Golden" then
				floatText("FULL TANK + SHIELD!", at, C.Gold)
			elseif kind == "Ring" then
				floatText(if state.Combo % 3 == 0 then "COMBO!" else "BOOST!", at, C.Accent)
				camera.FieldOfView = 66
			elseif kind == "Dust" then
				floatText("+STARDUST", at, C.Dust)
			else
				floatText("+$", at, C.Cash)
			end
			if entry then
				removeObject(current, event.Id)
			end
		else
			burst(at, Color3.fromRGB(255, 90, 60), 22)
			floatText("-FUEL", at, C.Red)
			shake = 1.2
			ui.Flash.BackgroundTransparency = 0.55
			Kit.Tween(ui.Flash, 0.35, { BackgroundTransparency = 1 })
			if entry then
				removeObject(current, event.Id)
			end
		end
	end

	-- Input.
	local keyLeft, keyRight = false, false
	local function bind(name: string, setter: (boolean) -> ())
		ContextActionService:BindAction(
			name,
			function(_, inputState)
				setter(inputState == Enum.UserInputState.Begin or inputState == Enum.UserInputState.Change)
				return Enum.ContextActionResult.Sink
			end,
			false,
			table.unpack(
				if name == "FlightLeft"
					then { Enum.KeyCode.A, Enum.KeyCode.Left, Enum.KeyCode.DPadLeft }
					else { Enum.KeyCode.D, Enum.KeyCode.Right, Enum.KeyCode.DPadRight }
			)
		)
	end
	bind("FlightLeft", function(on)
		keyLeft = on
	end)
	bind("FlightRight", function(on)
		keyRight = on
	end)
	FlightController._touch = 0

	local finished = false
	local connection
	connection = RunService.RenderStepped:Connect(function(frameDt)
		frameDt = math.min(frameDt, 0.1)
		intro += frameDt

		-- Steering.
		local input = 0
		if keyLeft then
			input -= 1
		end
		if keyRight then
			input += 1
		end
		input += FlightController._touch
		local gamepad = UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
		for _, item in gamepad do
			if item.KeyCode == Enum.KeyCode.Thumbstick1 and math.abs(item.Position.X) > 0.2 then
				input += item.Position.X
			end
		end
		input = math.clamp(input, -1, 1)
		local layerNow = Layers.At(math.max(state.Alt - 0.01, 0))
		local wind = layerNow.Wind * (1 - stats.WindResist) * math.sin(state.T * 0.8) * 0.45
		local target = input * stats.Steer + wind
		velocity += (target - velocity) * math.min(1, frameDt * 9)
		if not state.Done then
			rocketX = math.clamp(rocketX + velocity * frameDt, 0.04, 0.96)
		end

		-- Fixed steps of the shared flight rules.
		if not state.Done then
			accumulator += frameDt
			while accumulator >= Flight.DT and not state.Done do
				accumulator -= Flight.DT
				Flight.Step(state, touched, onEvent)
			end
		end
		local tNow = state.T + (if state.Done then 0 else accumulator)

		-- Spawn what is about to come into view.
		local events = run.Events
		while spawnedUpTo < #events and events[spawnedUpTo + 1].T <= tNow + Flight.TravelTime + 0.2 do
			spawnedUpTo += 1
			local event = events[spawnedUpTo]
			if event.T > tNow and Flight.IsLive(event, layerNow.Index) then
				spawnObject(current, event, layerNow.Index)
			end
		end
		for id, entry in current.Objects do
			local y = updateObject(entry, tNow)
			if y < BOTTOM_Y then
				removeObject(current, id)
			end
		end

		-- Rocket pose: lean into turns, wobble, a slow spin when boosting.
		tilt += (-velocity * 20 - tilt) * math.min(1, frameDt * 8)
		local boosting = state.T < state.BoostUntil
		local rise = math.min(intro / 1.2, 1)
		local rocketY = -14 * (1 - rise) + math.sin(intro * 3) * 0.4
		local spin = if boosting then intro * 6 else math.sin(intro * 1.3) * 0.5
		place(
			current.Rocket,
			ORIGIN + Vector3.new(laneX(rocketX), rocketY, 0),
			CFrame.Angles(0, 0, math.rad(tilt)) * CFrame.Angles(0, spin, 0)
		)
		current.Shield.Transparency = if state.T < state.ShieldUntil then 0.3 else 1
		current.Shield.Position = current.RocketBody.Position
		current.Flame.Rate = if state.Done then 0 elseif boosting then 260 else 120
		current.Flame.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, if boosting then 4 else 2.6),
			NumberSequenceKeypoint.new(1, 0.4),
		})

		-- Ground falls away, clouds and streaks scroll with speed.
		local scroll = math.clamp(math.log10(math.max(state.Speed, 1)) * 12, 8, 70)
		current.Ground.CFrame -= Vector3.new(0, scroll * frameDt * 1.5, 0)
		for _, cloud in current.Clouds do
			cloud.Y -= scroll * cloud.Speed * frameDt
			if cloud.Y < -60 then
				cloud.Y += 160
				cloud.X = (math.random() - 0.5) * 220
			end
			place(cloud.Model, ORIGIN + Vector3.new(cloud.X, cloud.Y, cloud.Z))
		end
		for _, streak in current.Streaks do
			local p = streak.Position - Vector3.new(0, scroll * 3 * frameDt, 0)
			if p.Y < ORIGIN.Y - 40 then
				p = Vector3.new(ORIGIN.X + (math.random() - 0.5) * 120, ORIGIN.Y + 90, p.Z)
			end
			streak.Position = p
			streak.Transparency = if boosting then 0.3 else 0.65
		end

		-- Layer changes.
		if layerNow.Index ~= lastLayer then
			if lastLayer ~= 0 then
				centerText(ui, string.upper(layerNow.Name), layerNow.Accent)
			end
			lastLayer = layerNow.Index
			setSky(current, layerNow)
			ui.Layer.Text = string.upper(layerNow.Name)
		end

		-- Record line and the barrier coming into view.
		if not recordPassed then
			local y = aheadY(setup.Record - state.Alt, state.Speed)
			if y and not current.RecordLine then
				local line = neon(current.Folder, Vector3.new(LANE + 6, 0.4, 0.4), C.Gold, 0.2)
				local billboard = Instance.new("BillboardGui")
				billboard.Size = UDim2.fromOffset(160, 30)
				billboard.StudsOffset = Vector3.new(LANE / 2 - 6, 2, 0)
				billboard.Parent = line
				Kit.Label(billboard, "RECORD", { TextColor3 = C.Gold, FontFace = Kit.Black })
				current.RecordLine = line
			end
			if current.RecordLine then
				current.RecordLine.Position = ORIGIN + Vector3.new(0, y or -100, 0)
			end
			if state.Alt >= setup.Record then
				recordPassed = true
				centerText(ui, "NEW RECORD!", C.Gold)
				burst(current.RocketBody.Position, C.Gold, 40)
				if current.RecordLine then
					current.RecordLine:Destroy()
				end
			end
		end
		if setup.Cap then
			local y = if state.Rammed then nil else aheadY(setup.Cap - state.Alt, state.Speed)
			if y and not current.Barrier then
				local wall = neon(current.Folder, Vector3.new(LANE + 40, 3, 6), layerAtLaunch.Accent, 0.35)
				wall.Material = Enum.Material.ForceField
				current.Barrier = wall
			end
			if current.Barrier then
				current.Barrier.Position = ORIGIN + Vector3.new(0, y or (current.RocketHeight * 0.5 + 2), 0)
			end
		end

		-- The boss fight.
		if state.Rammed and not announcedRam then
			announcedRam = true
			if setup.Fights then
				local bossLook = Look.Bosses[setup.Layer] or Look.Bosses[1]
				local boss = makeModel(bossLook.Asset, bossLook.Size, layerAtLaunch.Accent)
				boss.Parent = current.Folder
				current.Boss = boss
				centerText(ui, string.upper(layerAtLaunch.Barrier) .. "!", C.Red)
				ui.Boss.Visible = true
				ui.BossLabel.Text = layerAtLaunch.Barrier
			else
				centerText(ui, setup.GateText or "BARRIER!", C.Red)
			end
			shake = 2
		end
		if current.Boss then
			local fightTime = state.T - state.RammedAt
			place(
				current.Boss,
				ORIGIN + Vector3.new(math.sin(intro * 0.8) * 10, 44 + math.sin(intro * 1.7) * 2, -8),
				CFrame.Angles(0, math.sin(intro) * 0.3, 0)
			)
			local maxHp = layerAtLaunch.BarrierHP
			local left = math.max(bossShare - state.Damage / maxHp, 0)
			ui.BossFill.Size = UDim2.fromScale(left, 1)
			ui.BossLabel.Text =
				`{layerAtLaunch.Barrier}  {math.ceil(left * 100)}%  ·  {Format.Number(state.Damage)} dmg`
			-- Ramming sparks.
			if math.floor(fightTime * 4) ~= math.floor((fightTime - frameDt) * 4) then
				burst(
					ORIGIN + Vector3.new(laneX(rocketX), current.RocketHeight * 0.6, 0),
					layerAtLaunch.Accent,
					8
				)
				shake = math.max(shake, 0.5)
			end
		end

		-- UI.
		ui.Altitude.Text = Format.Altitude(state.Alt)
		ui.Speed.Text = `{Format.Number(state.Speed)} m/s`
		ui.FuelFill.Size = UDim2.new(1, -8, math.clamp(state.Fuel / stats.FuelMax, 0, 1), -8)
		ui.FuelFill.BackgroundColor3 = if state.Fuel / stats.FuelMax < 0.25
			then C.Red
			else Color3.fromRGB(255, 170, 40)
		ui.Pickups.Text = `$ {state.Coins}   * {state.Dust}\nfuel cans {state.Tanks}`

		-- Camera.
		camera.FieldOfView += (55 - camera.FieldOfView) * math.min(1, frameDt * 2)
		shake = math.max(shake - frameDt * 3, 0)
		local offset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * shake
		local follow = laneX(rocketX) * 0.25
		camera.CFrame = CFrame.lookAt(
			ORIGIN + Vector3.new(follow, CAM_Y, CAM_DIST) + offset,
			ORIGIN + Vector3.new(follow, CAM_Y - 2, 0) + offset
		)

		if state.Done and not finished then
			finished = true
		end
	end)

	-- Wait for the run to end.
	while not finished do
		task.wait(0.1)
	end

	-- Landing: parachute out, fade, ask the server for the payout.
	local payout = nil
	task.spawn(function()
		payout = Remotes.Function("FinishRun"):InvokeServer(touchedIds)
	end)
	if state.Rammed and setup.Fights then
		centerText(ui, `{Format.Number(state.Damage)} DAMAGE!`, C.Red)
	elseif not state.Rammed then
		centerText(ui, "OUT OF FUEL!", C.Accent)
	end
	local chute = makeModel(Look.Parachute.Asset, Look.Parachute.Size, Color3.fromRGB(255, 120, 60))
	chute.Parent = current.Folder
	local landStart = os.clock()
	while os.clock() - landStart < 2.2 do
		local p = current.RocketBody.Position
		place(chute, p + Vector3.new(0, current.RocketHeight * 0.5 + 6, 0))
		task.wait()
	end
	Kit.Tween(ui.Fade, 0.4, { BackgroundTransparency = 0 })
	task.wait(0.45)
	local waited = 0
	while payout == nil and waited < 15 do
		task.wait(0.1)
		waited += 0.1
	end

	connection:Disconnect()
	ContextActionService:UnbindAction("FlightLeft")
	ContextActionService:UnbindAction("FlightRight")
	current.Folder:Destroy()
	scene = nil
	camera.CameraType = oldCameraType
	camera.FieldOfView = oldFov
	Lighting.FogEnd = oldFogEnd
	Lighting.FogStart = oldFogStart
	Lighting.FogColor = oldFogColor
	if root and root.Parent then
		root.Anchored = false
	end
	Kit.Tween(ui.Fade, 0.4, { BackgroundTransparency = 1 })
	task.delay(0.45, function()
		ui.Gui:Destroy()
	end)
	return payout or { Ok = false, Message = "The server didn't answer" }
end

function FlightController.Launch()
	if flying then
		return
	end
	if not DataClient.Data then
		return
	end
	flying = true
	local setup = Remotes.Function("Launch"):InvokeServer()
	if not setup or not setup.Ok then
		flying = false
		emit(messageCallbacks, if setup then setup.Message else "Can't launch right now")
		return
	end
	emit(flyingCallbacks, true)
	local ok, payout = pcall(runFlight, setup)
	if not ok then
		warn(`[FlightController] flight failed: {payout}`)
		payout = Remotes.Function("FinishRun"):InvokeServer({})
	end
	flying = false
	emit(flyingCallbacks, false)
	emit(resultCallbacks, payout)
end

function FlightController.Start()
	Remotes.Event("StartLaunch").OnClientEvent:Connect(function()
		FlightController.Launch()
	end)
end

return FlightController
