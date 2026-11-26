--[[
	FlightController: your flight, in full 3D, into the sky map above the lobby.

	  1. Take-off: the server builds your rocket on your pad with you strapped to it. The camera
	     circles it while the countdown runs (smoke, shaking pad), then LIFT OFF: the rocket
	     climbs off the pad and the camera swings in behind it.
	  2. Flying: steer with WASD / arrows, a gamepad stick or the touch thumbstick
	     (left/right turns, forward/back tips the nose). The rocket banks into turns and burns
	     fuel; grab fuel cans, coins, Stardust and boost rings, dodge hazards, and ram your
	     barrier with everyone else in the server.
	  3. Space (or the EJECT button) bails out any time. When fuel runs out you are thrown off
	     with a parachute: steer it onto an island or float back down to the lobby.

	The client moves the rocket (it owns its physics, so it feels instant); the server
	(FlightService) checks speed, height, fuel and every pickup, and pays out.

	Other controllers listen with OnFlying(cb(flying)), OnResult(cb(payout)), OnMessage(cb(text)).
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Game.Format)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sky = require(ReplicatedStorage.Shared.Game.Sky)
local Kit = require(script.Parent.Parent.UI.Kit)

local Layers = Config.Layers
local Look = Config.FlightLook
local C = Kit.Colors

local FlightController = {}

local player = Players.LocalPlayer

local TURN_RATE = 1.7 -- radians/s of heading at full stick
local PITCH_RATE = 1.3 -- radians/s of nose tip at full stick
local MAX_PITCH = math.rad(100) -- a little past level, to dive onto islands
local LIFTOFF_SECONDS = 1.8
local CAM_BACK = 40
local CAM_UP = 12
local PICKUP_SCALE = 2.2
local HAZARD_SCALE = 2
local VISIBLE_LAYERS = 1 -- pickups/hazards drawn for your layer and this many above/below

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

-- Models --------------------------------------------------------------------------------------

local function asset(name: string): BasePart?
	local folder = ReplicatedStorage:FindFirstChild("FlightAssets")
	local template = folder and folder:FindFirstChild(name)
	return if template and template:IsA("BasePart") then template else nil
end

-- A copy of a Blender asset with its longest side `size` studs (a ball if it is missing).
local function makePart(name: string, size: number, color: Color3?, tint: Color3?): BasePart
	local template = asset(name)
	local part: BasePart
	if template then
		part = template:Clone()
		local longest = math.max(part.Size.X, part.Size.Y, part.Size.Z)
		part.Size *= size / math.max(longest, 0.01)
		part:SetAttribute("BaseRotation", template.CFrame.Rotation)
		if tint and part:IsA("MeshPart") then
			part.Color = tint
			part.TextureID = ""
		end
	else
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * size * 0.7
		ball.Color = color or Color3.fromRGB(200, 200, 200)
		ball.Material = Enum.Material.SmoothPlastic
		ball:SetAttribute("BaseRotation", CFrame.identity)
		part = ball
	end
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- UI ------------------------------------------------------------------------------------------

type UI = {
	Gui: ScreenGui,
	Altitude: TextLabel,
	LayerName: TextLabel,
	Speed: TextLabel,
	FuelFill: Frame,
	Pickups: TextLabel,
	Center: TextLabel,
	Hint: TextLabel,
	Ram: TextLabel,
}

local function buildUI(): UI
	local gui = Instance.new("ScreenGui")
	gui.Name = "FlightUI"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5

	local top = Kit.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 44),
		Size = UDim2.fromOffset(420, 120),
	}, gui)
	local altitude = Kit.Label(top, "0 m", {
		Size = UDim2.new(1, 0, 0, 56),
		FontFace = Kit.Black,
	})
	Kit.Stroke(altitude, Color3.new(0, 0, 0), 3)
	local layerName = Kit.Label(top, "LAUNCH FIELD", {
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.new(1, 0, 0, 28),
		TextColor3 = C.Gold,
	})
	Kit.Stroke(layerName, Color3.new(0, 0, 0), 2)
	local speed = Kit.Label(top, "0 m/s", {
		Position = UDim2.fromOffset(0, 86),
		Size = UDim2.new(1, 0, 0, 22),
		TextColor3 = C.Dim,
	})
	Kit.Stroke(speed, Color3.new(0, 0, 0), 2)

	local fuelBack = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 24, 0.5, 0),
		Size = UDim2.fromOffset(34, 260),
		BackgroundColor3 = Color3.fromRGB(20, 22, 34),
		BackgroundTransparency = 0.2,
	}, gui)
	Kit.Corner(fuelBack, 12)
	Kit.Stroke(fuelBack, Color3.new(0, 0, 0), 2, true)
	local fuelFill = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.new(1, -8, 1, -8),
		BackgroundColor3 = Color3.fromRGB(255, 170, 40),
	}, fuelBack)
	Kit.Corner(fuelFill, 9)
	Kit.Label(fuelBack, "FUEL", {
		Position = UDim2.new(0, -8, 1, 6),
		Size = UDim2.new(1, 16, 0, 20),
	})

	local pickups = Kit.Label(gui, "", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 50),
		Size = UDim2.fromOffset(240, 60),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.Cash,
	})
	Kit.Stroke(pickups, Color3.new(0, 0, 0), 2)

	local center = Kit.Label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.38),
		Size = UDim2.fromOffset(700, 110),
		FontFace = Kit.Black,
		TextColor3 = C.Accent,
	})
	Kit.Stroke(center, Color3.new(0, 0, 0), 4)

	local ram = Kit.Label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 170),
		Size = UDim2.fromOffset(520, 36),
		TextColor3 = C.Red,
	})
	Kit.Stroke(ram, Color3.new(0, 0, 0), 2)

	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local hint = Kit.Label(
		gui,
		if touch
			then "Thumbstick: steer   ·   Jump: eject"
			else "W/S: tip the nose   ·   A/D: turn   ·   SPACE: eject",
		{
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -20),
			Size = UDim2.fromOffset(620, 24),
			TextColor3 = C.Dim,
		}
	)
	Kit.Stroke(hint, Color3.new(0, 0, 0), 2)

	gui.Parent = player:WaitForChild("PlayerGui")
	return {
		Gui = gui,
		Altitude = altitude,
		LayerName = layerName,
		Speed = speed,
		FuelFill = fuelFill,
		Pickups = pickups,
		Center = center,
		Hint = hint,
		Ram = ram,
	}
end

local function flash(ui: UI, text: string, color: Color3?, seconds: number?)
	ui.Center.Text = text
	ui.Center.TextColor3 = color or C.Accent
	ui.Center.TextTransparency = 0
	Kit.Pop(ui.Center)
	local stamp = os.clock()
	ui.Center:SetAttribute("Stamp", stamp)
	task.delay(seconds or 1.2, function()
		if ui.Center:GetAttribute("Stamp") == stamp then
			Kit.Tween(ui.Center, 0.3, { TextTransparency = 1 })
		end
	end)
end

-- The flight ----------------------------------------------------------------------------------

type Shown = { Part: BasePart, Base: CFrame, Spin: number, Data: any }

type Flight = {
	Setup: any,
	Rocket: Model,
	Body: BasePart,
	Base: CFrame,
	Start: number,
	Pos: Vector3,
	Yaw: number,
	Pitch: number,
	Bank: number,
	Fuel: number,
	Speed: number,
	BoostUntil: number,
	ShieldUntil: number,
	SlowUntil: number,
	LastHit: number,
	Shake: number,
	CapStuds: number,
	Cap: number?,
	Fights: boolean,
	GateText: string?,
	Layer: number,
	Coins: number,
	Dust: number,
	RamTime: number,
	Taken: { [number]: number },
	Pickups: { [number]: Shown },
	Hazards: { [number]: Shown },
	ShownLayer: number,
	Folder: Folder,
	UI: UI,
	Ended: boolean,
	Connections: { RBXScriptConnection },
}

local current: Flight? = nil
local controls = nil

local function moveVector(): Vector3
	if not controls then
		local ok, module = pcall(function()
			return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: ModuleScript)
		end)
		if ok and module then
			controls = (module :: any):GetControls()
		end
	end
	if controls then
		local ok, v = pcall(function()
			return controls:GetMoveVector()
		end)
		if ok then
			return v
		end
	end
	return Vector3.zero
end

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function isTaken(f: Flight, id: number): boolean
	local at = f.Taken[id]
	return at ~= nil and serverNow() - at < Sky.PickupRespawn
end

local PICKUP_COLORS = {
	Fuel = Color3.fromRGB(230, 60, 50),
	Golden = Color3.fromRGB(255, 210, 60),
	Coin = Color3.fromRGB(255, 215, 60),
	Ring = Color3.fromRGB(0, 220, 255),
	Dust = Color3.fromRGB(200, 140, 255),
}

-- Draws the pickups and hazards of the layers around the rocket (rebuilt when the layer changes).
local function showLayers(f: Flight, layer: number)
	f.ShownLayer = layer
	for _, shown in f.Pickups do
		shown.Part:Destroy()
	end
	for _, shown in f.Hazards do
		shown.Part:Destroy()
	end
	f.Pickups = {}
	f.Hazards = {}
	for _, pickup in Sky.Pickups do
		if math.abs(pickup.Layer - layer) <= VISIBLE_LAYERS then
			local look = Look.Pickups[pickup.Kind]
			local part = makePart(
				if look then look.Asset else "Pickup_Coin",
				(if look then look.Size else 4) * PICKUP_SCALE,
				PICKUP_COLORS[pickup.Kind]
			)
			local base = part:GetAttribute("BaseRotation") :: CFrame
			part.CFrame = CFrame.new(pickup.Position) * base
			part.Transparency = if isTaken(f, pickup.Id) then 1 else 0
			part.Parent = f.Folder
			f.Pickups[pickup.Id] = { Part = part, Base = base, Spin = math.random() * 6, Data = pickup }
		end
	end
	for _, hazard in Sky.Hazards do
		if math.abs(hazard.Layer - layer) <= VISIBLE_LAYERS then
			local look = Look.Hazards[hazard.Kind]
			local part = makePart(
				if look then look.Asset else "Hazard_Bird",
				(if look then look.Size else 6) * HAZARD_SCALE,
				Color3.fromRGB(90, 90, 100),
				if look then look.Tint else nil
			)
			part.Parent = f.Folder
			f.Hazards[hazard.Id] = {
				Part = part,
				Base = part:GetAttribute("BaseRotation") :: CFrame,
				Spin = 0,
				Data = hazard,
			}
		end
	end
end

local function noseVectors(yaw: number, pitch: number): (Vector3, Vector3, Vector3)
	local heading = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
	local nose = Vector3.yAxis * math.cos(pitch) + heading * math.sin(pitch)
	local belly = heading * math.cos(pitch) - Vector3.yAxis * math.sin(pitch)
	return nose, belly, heading
end

local function rocketFrame(f: Flight): CFrame
	local nose, belly = noseVectors(f.Yaw, f.Pitch)
	local back = -belly
	local right = nose:Cross(back)
	local frame = CFrame.fromMatrix(f.Pos, right, nose, back)
	local wobble = math.sin(os.clock() * 2.2) * 0.06
	return frame * CFrame.Angles(0, f.Bank + wobble, 0) * f.Base
end

local function setEffects(f: Flight, thrust: number, boosting: boolean)
	local nozzle = f.Body:FindFirstChild("Nozzle")
	if not nozzle then
		return
	end
	local flame = nozzle:FindFirstChild("Flame") :: ParticleEmitter?
	local smoke = nozzle:FindFirstChild("Smoke") :: ParticleEmitter?
	local glow = nozzle:FindFirstChild("Glow") :: PointLight?
	local trail = f.Body:FindFirstChild("Trail") :: Trail?
	if flame then
		flame.Rate = 140 * thrust * (if boosting then 2 else 1)
		local s = if boosting then 6 else 4
		flame.Size =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, s), NumberSequenceKeypoint.new(1, 0.5) })
	end
	if smoke then
		smoke.Rate = 30 * thrust
	end
	if glow then
		glow.Brightness = 3 * thrust
	end
	if trail then
		trail.Enabled = thrust > 0.5
	end
end

local function endLocal(f: Flight, info)
	if f.Ended then
		return
	end
	f.Ended = true
	setEffects(f, 0, false)
	local reason = info and info.Reason
	local text = if reason == "Fuel"
		then "OUT OF FUEL!"
		elseif reason == "Barrier" then "BARRIER FIGHT OVER!"
		elseif reason == "Eject" then "EJECT!"
		elseif reason == "Speed" then "FLIGHT STOPPED"
		else "FLIGHT OVER"
	flash(f.UI, text, if reason == "Eject" then C.Gold else C.Red, 1.4)
	for _, connection in f.Connections do
		connection:Disconnect()
	end
	ContextActionService:UnbindAction("RocketEject")
	task.delay(0.6, function()
		local camera = Workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Custom
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
		camera.FieldOfView = 70
	end)
	task.delay(1.6, function()
		f.UI.Gui:Destroy()
		f.Folder:Destroy()
		flying = false
		current = nil
		emit(flyingCallbacks, false)
		local payout = info and info.Payout
		if payout and payout.Ok then
			emit(resultCallbacks, payout)
		elseif payout and payout.Message then
			emit(messageCallbacks, payout.Message)
		end
	end)
end

local function onState(info)
	local f = current
	if not f or type(info) ~= "table" then
		return
	end
	if info.Ended then
		endLocal(f, info)
		return
	end
	if info.Fuel then
		f.Fuel = info.Fuel
	end
	f.Coins = info.Coins or f.Coins
	f.Dust = info.Dust or f.Dust
	f.RamTime = info.RamTime or f.RamTime
	if info.ShieldLeft and info.ShieldLeft > 0 then
		f.ShieldUntil = math.max(f.ShieldUntil, os.clock() + info.ShieldLeft)
	end
	if info.CapStuds then
		f.CapStuds = info.CapStuds
		f.Cap = info.Cap
		f.Fights = info.Fights
		f.GateText = info.GateText
		f.Layer = info.Layer or f.Layer
		flash(f.UI, "BARRIER BROKEN! KEEP CLIMBING!", C.Gold, 2.5)
		f.Shake = 2
	end
end

local function collect(f: Flight, shown: Shown)
	local pickup = shown.Data
	f.Taken[pickup.Id] = serverNow()
	shown.Part.Transparency = 1
	Remotes.Event("FlightAction"):FireServer("Claim", pickup.Id)
	local kind = pickup.Kind
	if kind == "Ring" then
		f.BoostUntil = os.clock() + 2
		flash(f.UI, "BOOST!", C.Accent, 0.6)
		Workspace.CurrentCamera.FieldOfView += 8
	elseif kind == "Fuel" then
		flash(f.UI, "+FUEL", C.Green, 0.5)
	elseif kind == "Golden" then
		f.ShieldUntil = os.clock() + 5
		flash(f.UI, "GOLDEN FUEL! SHIELD!", C.Gold, 1)
	end
end

local function hit(f: Flight, shown: Shown, now: number)
	if now - f.LastHit < 0.8 then
		return
	end
	f.LastHit = now
	if now < f.ShieldUntil then
		return
	end
	f.SlowUntil = now + 0.8
	f.Shake = 1.5
	Remotes.Event("FlightAction"):FireServer("Hit", shown.Data.Id)
	flash(f.UI, "OUCH!", C.Red, 0.5)
	-- knock the rocket away from the hazard
	local away = (f.Pos - shown.Part.Position)
	if away.Magnitude > 0.1 then
		f.Pos += away.Unit * 8
	end
end

local function step(f: Flight, dt: number)
	local now = os.clock()
	local t = now - f.Start
	local camera = Workspace.CurrentCamera
	local countdown = f.Setup.Countdown or Sky.TakeoffSeconds
	local stats = f.Setup.Stats
	local nose, belly, heading = noseVectors(f.Yaw, f.Pitch)
	local boosting = now < f.BoostUntil
	local thrust = 0
	local shakeAmount = 0

	if t < countdown then
		-- Countdown on the pad.
		local left = math.ceil(countdown - t)
		if f.UI.Center:GetAttribute("Count") ~= left then
			f.UI.Center:SetAttribute("Count", left)
			flash(f.UI, tostring(left), C.Gold, 0.7)
		end
		thrust = 0.15 + 0.35 * (t / countdown)
		shakeAmount = 0.15 + 0.35 * (t / countdown)
		local nozzle = f.Body:FindFirstChild("Nozzle")
		local smoke = nozzle and nozzle:FindFirstChild("Smoke") :: ParticleEmitter?
		setEffects(f, thrust, false)
		if smoke then
			smoke.Rate = 60 + 80 * (t / countdown)
		end
		-- camera circles the rocket from low down
		local a = math.rad(200) + t * 0.45
		local around = Vector3.new(math.sin(a), 0, math.cos(a))
		local focus = f.Pos + Vector3.new(0, 4, 0)
		local camPos = focus + around * (46 - t * 4) + Vector3.new(0, 6 + t * 2, 0)
		camera.CFrame = CFrame.lookAt(camPos, focus + Vector3.new(0, 6, 0))
	else
		local flightT = t - countdown
		if f.UI.Center:GetAttribute("Count") ~= 0 then
			f.UI.Center:SetAttribute("Count", 0)
			flash(f.UI, "LIFT OFF!", C.Gold, 1.2)
			f.Shake = 1.2
		end
		local speed, drain = Sky.Speed(stats, f.Pos.Y, boosting)
		if now < f.SlowUntil then
			speed *= 0.55
		end
		local ramp = math.clamp(flightT / LIFTOFF_SECONDS, 0, 1)
		speed *= 0.15 + 0.85 * ramp * ramp

		-- Steering (after the rocket clears the pad).
		if flightT > LIFTOFF_SECONDS * 0.6 then
			local move = moveVector()
			local turn = -move.X
			local tip = -move.Z
			f.Yaw += turn * TURN_RATE * dt
			f.Pitch = math.clamp(f.Pitch + tip * PITCH_RATE * dt, 0, MAX_PITCH)
			f.Bank += ((-turn * 0.6) - f.Bank) * math.min(1, dt * 5)
		end
		nose, belly, heading = noseVectors(f.Yaw, f.Pitch)

		local newPos = f.Pos + nose * speed * dt
		-- Bumping into islands or the lobby: bounce off.
		local params = RaycastParams.new()
		local hitList = {}
		for _, name in { "SkyArt", "LobbyArt" } do
			local folder = Workspace:FindFirstChild(name)
			if folder then
				table.insert(hitList, folder)
			end
		end
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = hitList
		local reach = speed * dt + 10
		local result = if flightT > LIFTOFF_SECONDS
			then Workspace:Raycast(f.Pos, nose * reach, params)
			else nil
		if result then
			newPos = result.Position + result.Normal * 12
			if result.Normal.Y > 0.5 then
				f.Pitch = math.max(f.Pitch * 0.3, 0) -- hit a top: nose up
			else
				f.Yaw += math.pi
				f.Pitch *= 0.6
			end
			f.Shake = 1
		end
		-- The barrier ceiling.
		local ceiling = f.CapStuds - Sky.CeilingGap
		local ramming = false
		if newPos.Y >= ceiling then
			newPos = Vector3.new(newPos.X, ceiling, newPos.Z)
			ramming = true
			shakeAmount = 0.6
		end
		-- The edge of the map: turn back in.
		local flat = Vector2.new(newPos.X, newPos.Z)
		if flat.Magnitude > Sky.MapRadius then
			flat = flat.Unit * Sky.MapRadius
			newPos = Vector3.new(flat.X, newPos.Y, flat.Y)
			local toMiddle = math.atan2(-flat.X, -flat.Y)
			f.Yaw += math.atan2(math.sin(toMiddle - f.Yaw), math.cos(toMiddle - f.Yaw)) * math.min(1, dt * 3)
		end
		if flightT > LIFTOFF_SECONDS and newPos.Y < 10 then
			newPos = Vector3.new(newPos.X, 10, newPos.Z)
			f.Pitch = math.max(f.Pitch - dt * 2, 0)
		end
		f.Pos = newPos
		f.Speed = speed

		local burn = drain * (if ramming and f.Fights then 2 else 1)
		f.Fuel = math.max(f.Fuel - dt * burn, 0)
		thrust = if f.Fuel > 0 then 1 else 0
		setEffects(f, thrust, boosting)

		-- UI for ramming
		if ramming then
			if f.Fights then
				f.UI.Ram.Text = `RAMMING THE BARRIER!  {math.max(0, math.ceil(20 - f.RamTime))}s`
			else
				f.UI.Ram.Text = f.GateText or "This barrier is locked"
			end
		else
			f.UI.Ram.Text = ""
		end

		-- Chase camera: behind (on the heading's far side) and a bit above, looking ahead.
		local blend = math.clamp((flightT - 0.6) / 1.2, 0, 1)
		local chasePos = f.Pos - heading * CAM_BACK + Vector3.new(0, CAM_UP, 0) - nose * 10
		local chaseLook = f.Pos + nose * 25
		local padCam = camera.CFrame.Position
		local camPos = padCam:Lerp(chasePos, if blend >= 1 then math.min(1, dt * 6) else blend * 0.2)
		camera.CFrame = CFrame.lookAt(camPos, chaseLook)
		local targetFov = 70 + (if boosting then 14 else 0) + math.clamp(speed / Sky.MaxSpeed, 0, 1) * 10
		camera.FieldOfView += (targetFov - camera.FieldOfView) * math.min(1, dt * 3)
	end

	-- Shake
	f.Shake = math.max(f.Shake - dt * 2, 0)
	local amount = shakeAmount + f.Shake
	if amount > 0 then
		local r = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * amount
		camera.CFrame *= CFrame.new(r)
	end

	-- Move the rocket (with a rumble while on the pad).
	local rumble = if t < countdown
		then Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 0.25 * (t / countdown)
		else Vector3.zero
	f.Body.CFrame = rocketFrame(f) + rumble
	f.Body.AssemblyLinearVelocity = if t < countdown then Vector3.zero else nose * f.Speed
	f.Body.AssemblyAngularVelocity = Vector3.zero

	-- Pickups and hazards
	local layer = Sky.LayerAtStuds(f.Pos.Y)
	if layer ~= f.ShownLayer then
		showLayers(f, layer)
	end
	if t >= countdown then
		local reach = Sky.PickupRadius + f.Speed * dt
		for _, shown in f.Pickups do
			local p = shown.Data.Position
			if (p - f.Pos).Magnitude < 450 then
				if isTaken(f, shown.Data.Id) then
					shown.Part.Transparency = 1
				else
					if shown.Part.Transparency > 0.5 then
						shown.Part.Transparency = 0
					end
					shown.Spin += dt * 2
					shown.Part.CFrame = CFrame.new(p + Vector3.new(0, math.sin(shown.Spin) * 1.2, 0))
						* CFrame.Angles(0, shown.Spin, 0)
						* shown.Base
					if (p - f.Pos).Magnitude < reach then
						collect(f, shown)
					end
				end
			end
		end
		local clock = serverNow()
		for _, shown in f.Hazards do
			local h = shown.Data
			local at = Sky.HazardPosition(h, clock)
			local ahead = Sky.HazardPosition(h, clock + 0.1)
			local dir = ahead - at
			local facing = if dir.Magnitude > 0.01
				then CFrame.lookAt(at, at + Vector3.new(dir.X, 0, dir.Z))
				else CFrame.new(at)
			shown.Part.CFrame = facing * shown.Base
			if (at - f.Pos).Magnitude < Sky.HazardRadius(h) + 4 then
				hit(f, shown, now)
			end
		end
	end

	-- HUD
	local metres = Sky.Metres(f.Pos.Y)
	f.UI.Altitude.Text = Format.Altitude(metres)
	f.UI.LayerName.Text = string.upper(Layers.Get(layer).Name)
	f.UI.Speed.Text = `{Format.Number(stats.Speed * (if boosting then Sky.BoostMult else 1))} m/s`
	local share = math.clamp(f.Fuel / stats.FuelMax, 0, 1)
	f.UI.FuelFill.Size = UDim2.new(1, -8, share, -8)
	f.UI.FuelFill.BackgroundColor3 = if share < 0.25 then C.Red else Color3.fromRGB(255, 170, 40)
	f.UI.Pickups.Text = `$ {f.Coins} coins\n* {f.Dust} stardust`
end

-- Public --------------------------------------------------------------------------------------

function FlightController.Launch()
	if flying then
		return
	end
	flying = true
	local setup = Remotes.Function("Launch"):InvokeServer()
	if not setup or not setup.Ok then
		flying = false
		emit(messageCallbacks, setup and setup.Message or "Can't launch right now")
		return
	end
	local rocket = setup.Rocket :: Model
	local body = rocket and rocket:WaitForChild("Body", 5) :: BasePart?
	if not body then
		flying = false
		emit(messageCallbacks, "Your rocket got lost. Try again!")
		return
	end
	emit(flyingCallbacks, true)

	local base = body:GetAttribute("BaseRotation") :: CFrame? or CFrame.identity
	local frame = body.CFrame * base:Inverse()
	local back = frame.ZVector
	local heading = Vector3.new(-back.X, 0, -back.Z)
	if heading.Magnitude < 0.01 then
		heading = Vector3.new(0, 0, -1)
	end
	heading = heading.Unit

	local folder = Instance.new("Folder")
	folder.Name = "FlightLocal"
	folder.Parent = Workspace

	local f: Flight = {
		Setup = setup,
		Rocket = rocket,
		Body = body,
		Base = base,
		Start = os.clock(),
		Pos = frame.Position,
		Yaw = math.atan2(heading.X, heading.Z),
		Pitch = 0,
		Bank = 0,
		Fuel = setup.Stats.FuelMax,
		Speed = 0,
		BoostUntil = 0,
		ShieldUntil = 0,
		SlowUntil = 0,
		LastHit = 0,
		Shake = 0,
		CapStuds = setup.CapStuds,
		Cap = setup.Cap,
		Fights = setup.Fights,
		GateText = setup.GateText,
		Layer = setup.Layer,
		Coins = 0,
		Dust = 0,
		RamTime = 0,
		Taken = setup.Taken or {},
		Pickups = {},
		Hazards = {},
		ShownLayer = 0,
		Folder = folder,
		UI = buildUI(),
		Ended = false,
		Connections = {},
	}
	current = f

	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable

	ContextActionService:BindAction("RocketEject", function(_, state)
		if
			state == Enum.UserInputState.Begin
			and current == f
			and os.clock() - f.Start > f.Setup.Countdown + 0.6
		then
			Remotes.Event("FlightAction"):FireServer("Eject")
		end
		return Enum.ContextActionResult.Sink
	end, true, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
	ContextActionService:SetTitle("RocketEject", "EJECT")
	ContextActionService:SetPosition("RocketEject", UDim2.new(1, -150, 1, -150))

	table.insert(
		f.Connections,
		RunService.RenderStepped:Connect(function(dt)
			if current == f and not f.Ended and f.Body.Parent then
				step(f, math.min(dt, 0.1))
			end
		end)
	)
end

function FlightController.Init() end

function FlightController.Start()
	Remotes.Event("FlightState").OnClientEvent:Connect(onState)
	Remotes.Event("StartLaunch").OnClientEvent:Connect(function()
		FlightController.Launch()
	end)
end

return FlightController
