--[[
	FlightService
	Runs every flight on the server side.

	Manual flight (3D, into the sky map above the lobby, see Shared.Game.Sky):
	  1. Client calls Launch. The server puts the player on their pad, builds their rocket there
	     (Blender model for their Engine tier), straps the avatar to it and gives the client
	     physics ownership so steering feels instant. Everyone else sees it fly.
	  2. The client flies it. 10 times a second the server checks the rocket: not faster than the
	     player's stats allow, not above their barrier. It burns fuel, rams the barrier (live
	     damage to the shared HP) and checks pickup and hazard reports against the real positions.
	  3. When fuel runs out, the barrier fight ends, or the player ejects, the server pays out the
	     height reached and the pickups, and the player falls out with a parachute (IslandService).

	Auto-launch (Auto-Pilot or the gamepass): while on, the server flies bot runs back to back
	and pays Stats.AutoEfficiency of each. Manual launches are blocked while it is on.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Flight = require(ReplicatedStorage.Shared.Game.Flight)
local Layers = Config.Layers
local Progress = require(ReplicatedStorage.Shared.Game.Progress)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sky = require(ReplicatedStorage.Shared.Game.Sky)
local Stats = require(ReplicatedStorage.Shared.Game.Stats)
local BarrierService = require(script.Parent.BarrierService)
local DataService = require(script.Parent.DataService)

local Economy = Config.Economy
local Look = Config.FlightLook

local FlightService = {}

local ROCKET_SIZES = { 22, 25, 28, 31, 34 } -- studs tall, by tier
local CHECK_EVERY = 0.1
local SPEED_SLACK = 1.35 -- allowed speed over the stats (lag, boosts ending)

type Active = {
	Rocket: Model,
	Body: BasePart,
	Stats: any,
	CapMetres: number?,
	CapStuds: number,
	Fights: boolean,
	Layer: number,
	Fuel: number,
	Started: number,
	FlyFrom: number, -- os.clock() when the countdown ends
	LastPos: Vector3,
	LastCheck: number,
	MaxY: number,
	CoinCash: number,
	Coins: number,
	Dust: number,
	Tanks: number,
	Hits: number,
	Combos: number,
	LastRing: number,
	Combo: number,
	BoostUntil: number,
	ShieldUntil: number,
	LastHit: number,
	RamTime: number,
	RamPending: number,
	RamDamage: number,
	Rammed: boolean,
	Strikes: number,
	LastSync: number,
	Taken: { [number]: number },
	Ended: boolean,
}

local active: { [Player]: Active } = {}
local lastLaunch: { [Player]: number } = {}
local autoRunning: { [Player]: boolean } = {}
local taken: { [Player]: { [number]: number } } = {} -- pickups taken (respawn per player)
local padFlightRemote: RemoteEvent
local autoResultRemote: RemoteEvent
local notifyRemote: RemoteEvent
local startLaunchRemote: RemoteEvent
local stateRemote: RemoteEvent
local rocketsFolder: Folder

local endedCallbacks: { (Player, Vector3?) -> () } = {}

local function padIndex(player: Player): number?
	return player:GetAttribute("PadIndex")
end

local function padFlight(player: Player, flying: boolean)
	local index = padIndex(player)
	if index then
		padFlightRemote:FireAllClients(index, flying)
	end
end

local function findPad(player: Player): BasePart?
	local index = padIndex(player)
	local lobby = Workspace:FindFirstChild("Lobby")
	if not index or not lobby then
		return nil
	end
	for _, item in lobby:GetDescendants() do
		if item:IsA("BasePart") and item:GetAttribute("PadIndex") == index and item.Name == "Pad" then
			return item
		end
	end
	for _, item in lobby:GetDescendants() do
		if item:IsA("BasePart") and item:GetAttribute("PadIndex") == index then
			return item
		end
	end
	return nil
end

-- Applies a flight's result to the save. efficiency scales everything (auto-launch).
local function payOut(player: Player, data, stats, layerAtLaunch: number, result, efficiency: number)
	local cash = math.floor(result.Cash * efficiency)
	local dust = math.floor(result.Dust * stats.StardustMult * efficiency + 0.5)
	Progress.AddCash(data, cash)
	data.Stardust += dust
	data.Launches += 1
	local newRecord = result.Altitude > data.RecordAlt + 0.5
	data.BestAlt = math.max(data.BestAlt, result.Altitude)
	data.RecordAlt = math.max(data.RecordAlt, result.Altitude)
	data.BestRunCash = math.max(data.BestRunCash, math.floor(result.Cash))

	local damage = math.floor(result.Damage * efficiency)
	local broke = result.Broke == true
	if damage > 0 and data.Layer == layerAtLaunch then
		broke = BarrierService.Damage(player, layerAtLaunch, damage) or broke
	end
	DataService.Changed(player)
	return {
		Cash = cash,
		Dust = dust,
		Altitude = result.Altitude,
		NewRecord = newRecord,
		Damage = damage + (result.LiveDamage or 0),
		Broke = broke,
		Coins = result.Coins,
		Tanks = result.Tanks,
		Hits = result.Hits,
		Combos = result.Combos,
		Rammed = result.Rammed,
		Duration = result.Duration,
	}
end

-- Rocket --------------------------------------------------------------------------------------

local function rocketTemplate(tier: number): BasePart?
	local folder = ReplicatedStorage:FindFirstChild("FlightAssets")
	local look = Look.Rockets[tier] or Look.Rockets[1]
	local template = folder and folder:FindFirstChild(look.Asset)
	return if template and template:IsA("BasePart") then template else nil
end

local function addEffects(body: BasePart, height: number)
	local nozzle = Instance.new("Attachment")
	nozzle.Name = "Nozzle"
	nozzle.Parent = body
	-- the nozzle is at the bottom of the rocket (its world down when it stands on the pad)
	nozzle.Position = body.CFrame:PointToObjectSpace(body.Position - Vector3.new(0, height * 0.5, 0))

	local flame = Instance.new("ParticleEmitter")
	flame.Name = "Flame"
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"
	flame.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 90, 30))
	flame.LightEmission = 1
	flame.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 0.5) })
	flame.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	flame.Lifetime = NumberRange.new(0.25, 0.45)
	flame.Speed = NumberRange.new(25, 35)
	flame.SpreadAngle = Vector2.new(10, 10)
	flame.EmissionDirection = Enum.NormalId.Bottom
	flame.Rate = 0
	flame.Parent = nozzle

	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(240, 240, 240), Color3.fromRGB(180, 180, 190))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 12) })
	smoke.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(1.5, 2.5)
	smoke.Speed = NumberRange.new(4, 8)
	smoke.SpreadAngle = Vector2.new(25, 25)
	smoke.EmissionDirection = Enum.NormalId.Bottom
	smoke.Rate = 0
	smoke.Parent = nozzle

	local light = Instance.new("PointLight")
	light.Name = "Glow"
	light.Color = Color3.fromRGB(255, 160, 60)
	light.Range = 24
	light.Brightness = 0
	light.Parent = nozzle

	local a0 = Instance.new("Attachment")
	a0.Name = "TrailA"
	a0.Position = nozzle.Position + Vector3.new(1.2, 0, 0)
	a0.Parent = body
	local a1 = Instance.new("Attachment")
	a1.Name = "TrailB"
	a1.Position = nozzle.Position - Vector3.new(1.2, 0, 0)
	a1.Parent = body
	local trail = Instance.new("Trail")
	trail.Name = "Trail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 1.2
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
	trail.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 3) })
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Parent = body
end

local ARM_MOTORS = { "RightShoulder", "LeftShoulder", "Right Shoulder", "Left Shoulder" }

local function poseRider(character: Model, up: boolean)
	for _, name in ARM_MOTORS do
		local motor = character:FindFirstChild(name, true)
		if motor and motor:IsA("Motor6D") then
			local original = motor:GetAttribute("OriginalC0")
			if original == nil then
				motor:SetAttribute("OriginalC0", motor.C0)
				original = motor.C0
			end
			motor.C0 = if up
				then (original :: CFrame) * CFrame.Angles(math.rad(150), 0, 0)
				else original :: CFrame
		end
	end
end

-- Builds the rocket standing on the pad with the player strapped to its back.
local function buildRocket(player: Player, character: Model, padTop: Vector3, tier: number): (Model, BasePart)
	local height = ROCKET_SIZES[tier] or ROCKET_SIZES[1]
	local model = Instance.new("Model")
	model.Name = `Rocket_{player.UserId}`
	local template = rocketTemplate(tier)
	local body: BasePart
	if template then
		body = template:Clone()
		local longest = math.max(body.Size.X, body.Size.Y, body.Size.Z)
		body.Size *= height / math.max(longest, 0.01)
		body:SetAttribute("BaseRotation", template.CFrame.Rotation)
	else
		local part = Instance.new("Part")
		part.Size = Vector3.new(5, height, 5)
		part.Color = Color3.fromRGB(235, 235, 240)
		part:SetAttribute("BaseRotation", CFrame.identity)
		body = part
	end
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.CanTouch = false
	body.CanQuery = false
	body.Massless = false
	local base = body:GetAttribute("BaseRotation") :: CFrame
	-- Stand it up on the pad, front (the side the rider is on) facing the lobby's middle.
	local toMiddle = Vector3.new(-padTop.X, 0, -padTop.Z)
	if toMiddle.Magnitude < 1 then
		toMiddle = Vector3.new(0, 0, -1)
	end
	local heading = toMiddle.Unit
	local up = Vector3.yAxis
	local back = -heading -- rocket +Z points away from where it heads, towards the chase camera
	local right = up:Cross(back)
	local frame = CFrame.fromMatrix(padTop + Vector3.new(0, height * 0.5 + 0.5, 0), right, up, back)
	body.CFrame = frame * base
	body.Parent = model
	model.PrimaryPart = body
	addEffects(body, height)

	-- Rider: on the camera side of the rocket, facing the camera, arms up.
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root and humanoid then
		humanoid.Sit = false
		humanoid.PlatformStand = true
		local width = math.min(body.Size.X, body.Size.Z)
		local riderFrame = frame
			* CFrame.new(0, height * 0.02, width * 0.5 + 0.8)
			* CFrame.Angles(0, math.pi, 0)
		character:PivotTo(riderFrame)
		local weld = Instance.new("WeldConstraint")
		weld.Name = "RocketWeld"
		weld.Part0 = body
		weld.Part1 = root
		weld.Parent = body
		poseRider(character, true)
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") then
				part.Massless = true
			end
		end
	end
	model.Parent = rocketsFolder
	-- Cancels gravity so the rocket floats wherever the pilot's client puts it.
	local attachment = Instance.new("Attachment")
	attachment.Name = "Lift"
	attachment.Parent = body
	local lift = Instance.new("VectorForce")
	lift.Name = "AntiGravity"
	lift.Attachment0 = attachment
	lift.RelativeTo = Enum.ActuatorRelativeTo.World
	lift.ApplyAtCenterOfMass = true
	lift.Force = Vector3.new(0, body:GetMass() * Workspace.Gravity, 0)
	lift.Parent = body
	body.Anchored = false
	pcall(function()
		body:SetNetworkOwner(player)
	end)
	return model, body
end

local function releaseRider(player: Player, entry: Active)
	local character = player.Character
	local weld = entry.Body:FindFirstChild("RocketWeld")
	if weld then
		weld:Destroy()
	end
	if character then
		poseRider(character, false)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") then
				part.Massless = false
			end
		end
		if humanoid then
			humanoid.PlatformStand = false
			humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		end
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local v = entry.Body.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X * 0.3, 40, v.Z * 0.3)
		end
	end
	-- the empty rocket tumbles away and disappears
	local body = entry.Body
	pcall(function()
		body:SetNetworkOwner(nil)
	end)
	body.CanCollide = false
	local flame = body:FindFirstChild("Flame", true) :: ParticleEmitter?
	if flame then
		flame.Rate = 0
	end
	local lift = body:FindFirstChild("AntiGravity")
	if lift then
		lift:Destroy()
	end
	body.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 6
	task.delay(4, function()
		entry.Rocket:Destroy()
	end)
end

-- Flights -------------------------------------------------------------------------------------

local function metresByLayer(altitude: number): number
	local cash = 0
	local from = 0
	while from < altitude - 0.001 do
		local layer = Layers.At(from)
		local part = math.min(altitude, layer.Top) - from
		if part <= 0 then
			break
		end
		cash += part * layer.CashPerMetre
		from += part
	end
	return cash
end

local function endFlight(player: Player, reason: string)
	local entry = active[player]
	if not entry or entry.Ended then
		return
	end
	entry.Ended = true
	active[player] = nil
	padFlight(player, false)

	local data = DataService.Get(player)
	local altitude = Sky.Metres(entry.MaxY)
	if entry.CapMetres then
		altitude = math.min(altitude, entry.CapMetres)
	end
	local cash = (metresByLayer(altitude) + entry.CoinCash) * entry.Stats.CashMult
	local result = {
		Altitude = altitude,
		Duration = os.clock() - entry.FlyFrom,
		Cash = math.floor(cash),
		Dust = entry.Dust,
		Rammed = entry.Rammed,
		Damage = 0,
		LiveDamage = entry.RamDamage,
		Coins = entry.Coins,
		Tanks = entry.Tanks,
		Hits = entry.Hits,
		Combos = entry.Combos,
		Broke = false,
	}
	local payout = nil
	if data then
		-- flush the last bit of ram damage
		if entry.RamPending >= 1 and data.Layer == entry.Layer then
			result.Broke = BarrierService.Damage(player, entry.Layer, math.floor(entry.RamPending))
			result.LiveDamage += math.floor(entry.RamPending)
		end
		if entry.Strikes >= 6 then
			payout = { Ok = false, Message = "Flight not counted" }
		else
			payout = payOut(player, data, entry.Stats, entry.Layer, result, 1)
			payout.Ok = true
		end
	end
	local position = entry.Body.Position
	releaseRider(player, entry)
	stateRemote:FireClient(player, { Ended = true, Reason = reason, Payout = payout })
	for _, callback in endedCallbacks do
		task.spawn(callback, player, position)
	end
end

local function launch(player: Player)
	local data = DataService.Get(player)
	if not data then
		return { Ok = false, Message = "Loading your save..." }
	end
	if active[player] then
		return { Ok = false, Message = "You are already flying!" }
	end
	if data.AutoLaunch then
		return { Ok = false, Message = "Turn auto-launch off to fly yourself" }
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return { Ok = false, Message = "Respawning..." }
	end
	local now = os.clock()
	if now - (lastLaunch[player] or 0) < 2 then
		return { Ok = false, Message = "Refuelling..." }
	end
	lastLaunch[player] = now

	local pad = findPad(player)
	local padTop = if pad then pad.Position + Vector3.new(0, pad.Size.Y * 0.5, 0) else Vector3.new(0, 2, 120)
	-- take off any parachute first
	for _, item in character:GetDescendants() do
		if item.Name == "ParachuteRig" then
			item:Destroy()
		end
	end

	local stats = DataService.Stats(player)
	local fights, gateText = Progress.CanFight(data)
	local capMetres = Progress.Cap(data)
	local tier = Stats.RocketTier(data)
	local rocket, body = buildRocket(player, character, padTop, tier)

	local entry: Active = {
		Rocket = rocket,
		Body = body,
		Stats = stats,
		CapMetres = capMetres,
		CapStuds = Sky.CeilingStuds(capMetres),
		Fights = fights,
		Layer = data.Layer,
		Fuel = stats.FuelMax,
		Started = now,
		FlyFrom = now + Sky.TakeoffSeconds,
		LastPos = body.Position,
		LastCheck = now,
		MaxY = 0,
		CoinCash = 0,
		Coins = 0,
		Dust = 0,
		Tanks = 0,
		Hits = 0,
		Combos = 0,
		LastRing = -100,
		Combo = 0,
		BoostUntil = 0,
		ShieldUntil = 0,
		LastHit = 0,
		RamTime = 0,
		RamPending = 0,
		RamDamage = 0,
		Rammed = false,
		Strikes = 0,
		LastSync = 0,
		Taken = taken[player] or {},
		Ended = false,
	}
	taken[player] = entry.Taken
	active[player] = entry
	padFlight(player, true)

	local takenNow = {}
	local clock = Workspace:GetServerTimeNow()
	for id, at in entry.Taken do
		if clock - at < Sky.PickupRespawn then
			takenNow[id] = at
		end
	end

	return {
		Ok = true,
		Stats = stats,
		Cap = capMetres,
		CapStuds = entry.CapStuds,
		Fights = fights,
		GateText = gateText,
		Layer = data.Layer,
		Record = data.RecordAlt,
		Tier = tier,
		Rocket = rocket,
		Countdown = Sky.TakeoffSeconds,
		Taken = takenNow,
		BarrierShare = BarrierService.Share(data.Layer),
	}
end

local function sync(player: Player, entry: Active, extra: { [string]: any }?)
	local message = {
		Fuel = entry.Fuel,
		Coins = entry.Coins,
		Dust = entry.Dust,
		CoinCash = entry.CoinCash,
		BoostLeft = math.max(entry.BoostUntil - os.clock(), 0),
		ShieldLeft = math.max(entry.ShieldUntil - os.clock(), 0),
		RamTime = entry.RamTime,
	}
	if extra then
		for k, v in extra do
			message[k] = v
		end
	end
	stateRemote:FireClient(player, message)
end

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function onAction(player: Player, action: any, arg: any)
	local entry = active[player]
	if not entry or entry.Ended then
		return
	end
	local now = os.clock()
	if action == "Eject" then
		if now >= entry.FlyFrom + 0.5 then
			endFlight(player, "Eject")
		end
	elseif action == "Claim" and type(arg) == "number" then
		local pickup = Sky.PickupById[arg]
		if not pickup then
			return
		end
		local clock = serverNow()
		if clock - (entry.Taken[pickup.Id] or -1e9) < Sky.PickupRespawn then
			return
		end
		-- the rocket must really be there (allow for what happened since the last physics update)
		local speed = Sky.Speed(entry.Stats, entry.Body.Position.Y, true)
		if (entry.Body.Position - pickup.Position).Magnitude > Sky.PickupRadius + 20 + speed * 0.35 then
			return
		end
		entry.Taken[pickup.Id] = clock
		local layer = Layers.Get(pickup.Layer)
		local kind = pickup.Kind
		if kind == "Fuel" then
			entry.Fuel =
				math.min(entry.Stats.FuelMax, entry.Fuel + entry.Stats.FuelMax * Flight.FuelTankShare)
			entry.Tanks += 1
		elseif kind == "Golden" then
			entry.Fuel = entry.Stats.FuelMax
			entry.ShieldUntil = now + Flight.ShieldTime + 2
			entry.Tanks += 1
		elseif kind == "Ring" then
			entry.BoostUntil = now + Flight.BoostTime
			if now - entry.LastRing <= Flight.ComboWindow then
				entry.Combo += 1
			else
				entry.Combo = 1
			end
			entry.LastRing = now
			if entry.Combo % 3 == 0 then
				entry.Combos += 1
				entry.CoinCash += Flight.CoinValue(layer) * 4
			end
		elseif kind == "Dust" then
			entry.Dust += 1
		else
			entry.Coins += 1
			entry.CoinCash += Flight.CoinValue(layer)
		end
		sync(player, entry, { Claimed = pickup.Id })
	elseif action == "Hit" and type(arg) == "number" then
		local hazard = Sky.HazardById[arg]
		if not hazard or now - entry.LastHit < 0.8 or now < entry.ShieldUntil then
			return
		end
		local at = Sky.HazardPosition(hazard, serverNow())
		if (entry.Body.Position - at).Magnitude > Sky.HazardRadius(hazard) + 60 then
			return
		end
		entry.LastHit = now
		entry.Hits += 1
		entry.Fuel -= entry.Stats.HitLoss * Layers.Get(hazard.Layer).HitMult
		sync(player, entry, { Hit = hazard.Id })
	end
end

-- Watches every rocket 10 times a second.
local function check(player: Player, entry: Active, now: number)
	local body = entry.Body
	if not body.Parent or not player.Character or entry.Ended then
		endFlight(player, "Lost")
		return
	end
	local dt = now - entry.LastCheck
	entry.LastCheck = now
	local pos = body.Position
	local flying = now >= entry.FlyFrom

	-- Speed check (studs moved since the last good check).
	-- (the client boosts the moment it touches a ring, before its claim arrives)
	local speed = Sky.Speed(entry.Stats, pos.Y, true)
	local allowed = if flying then speed * SPEED_SLACK * dt + 12 else 8
	local moved = (pos - entry.LastPos).Magnitude
	if moved > allowed then
		entry.Strikes += 1
		body.CFrame = body.CFrame - pos + entry.LastPos
		pos = entry.LastPos
		if entry.Strikes >= 6 then
			endFlight(player, "Speed")
			return
		end
	else
		entry.LastPos = pos
	end

	-- Ceiling: the barrier.
	if pos.Y > entry.CapStuds - Sky.CeilingGap + 6 then
		local fixed = Vector3.new(pos.X, entry.CapStuds - Sky.CeilingGap - 1, pos.Z)
		body.CFrame = body.CFrame - pos + fixed
		pos = fixed
		entry.LastPos = fixed
	end
	entry.MaxY = math.max(entry.MaxY, math.min(pos.Y, entry.CapStuds))

	if not flying then
		return
	end

	local ramming = pos.Y >= entry.CapStuds - Sky.CeilingGap - 8
	local _, drain = Sky.Speed(entry.Stats, pos.Y, false)
	if ramming then
		entry.Rammed = true
		if entry.Fights then
			entry.RamTime += dt
			local power = if now < entry.BoostUntil then 2 else 1
			entry.RamPending += entry.Stats.RamDamage * power * dt
			drain *= Flight.BossFuelDrain
			if
				entry.RamPending >= 1
				and (
					entry.RamPending >= 50
					or math.floor(entry.RamTime * 2) ~= math.floor((entry.RamTime - dt) * 2)
				)
			then
				local dealt = math.floor(entry.RamPending)
				entry.RamPending -= dealt
				entry.RamDamage += dealt
				local data = DataService.Get(player)
				if data and data.Layer == entry.Layer then
					local broke = BarrierService.Damage(player, entry.Layer, dealt)
					if broke or data.Layer ~= entry.Layer then
						-- Through! The next barrier is the new ceiling.
						entry.Layer = data.Layer
						entry.CapMetres = Progress.Cap(data)
						entry.CapStuds = Sky.CeilingStuds(entry.CapMetres)
						local fights, gateText = Progress.CanFight(data)
						entry.Fights = fights
						entry.RamTime = 0
						sync(player, entry, {
							Cap = entry.CapMetres,
							CapStuds = entry.CapStuds,
							Fights = fights,
							GateText = gateText,
							Layer = entry.Layer,
						})
					end
				end
			end
			if entry.RamTime >= Flight.BossTime then
				endFlight(player, "Barrier")
				return
			end
		end
	end
	entry.Fuel -= dt * drain
	if entry.Fuel <= 0 then
		entry.Fuel = 0
		endFlight(player, "Fuel")
		return
	end
	if now - entry.Started > Sky.MaxFlightSeconds then
		endFlight(player, "Time")
		return
	end
	if now - entry.LastSync > 0.5 then
		entry.LastSync = now
		sync(player, entry)
	end
end

-- Auto-launch ---------------------------------------------------------------------------------

local function newSeed(): number
	return math.random(1, 2 ^ 30)
end

local function autoFlight(player: Player): number
	local data = DataService.Get(player)
	local stats = DataService.Stats(player)
	if not data or not stats or stats.AutoEfficiency <= 0 then
		return 5
	end
	local fights = Progress.CanFight(data)
	local run = Flight.Generate(newSeed())
	local layer = data.Layer
	local result = Flight.BotRun(run, stats, Progress.Cap(data), fights, Economy.Auto.BotPickupShare, 0.15)
	padFlight(player, true)
	task.wait(math.min(result.Duration, 25))
	padFlight(player, false)
	if not player.Parent or not data.AutoLaunch then
		return 1
	end
	local payout = payOut(player, data, stats, layer, result, math.min(stats.AutoEfficiency, 1))
	autoResultRemote:FireClient(player, payout)
	return Economy.Auto.ExtraSecondsBetween
end

local function autoLoop(player: Player)
	if autoRunning[player] then
		return
	end
	autoRunning[player] = true
	while player.Parent do
		local data = DataService.Get(player)
		if not data or not data.AutoLaunch then
			break
		end
		task.wait(autoFlight(player))
	end
	autoRunning[player] = nil
end

local function setAutoLaunch(player: Player, on: any)
	local data = DataService.Get(player)
	local stats = DataService.Stats(player)
	if not data or not stats then
		return false, "Loading..."
	end
	on = on == true
	if on and stats.AutoEfficiency <= 0 then
		return false, "Unlock Auto-Pilot in the Workshop (Stardust) first"
	end
	if on and active[player] then
		return false, "Land first!"
	end
	data.AutoLaunch = on
	DataService.Changed(player)
	if on then
		task.spawn(autoLoop, player)
	end
	return true, if on then "Auto-launch on" else "Auto-launch off"
end

local function goHome(player: Player)
	if active[player] then
		return false, "Eject first (Space)"
	end
	local character = player.Character
	local pad = findPad(player)
	if not character or not pad then
		return false, "No pad"
	end
	for _, item in character:GetDescendants() do
		if item.Name == "ParachuteRig" then
			item:Destroy()
		end
	end
	local spot = pad.Position + Vector3.new(0, pad.Size.Y * 0.5 + 3.5, 0)
	local toMiddle = Vector3.new(-spot.X, 0, -spot.Z)
	character:PivotTo(CFrame.lookAt(spot - toMiddle.Unit * 14, spot - toMiddle.Unit * 14 + toMiddle))
	return true, "Back at your pad"
end

-- Public --------------------------------------------------------------------------------------

-- Lets PadService start a flight from the pad prompt: tells the client to launch.
function FlightService.RequestLaunch(player: Player)
	local data = DataService.Get(player)
	if data and data.AutoLaunch then
		notifyRemote:FireClient(player, "Auto-launch is on: your rocket is flying by itself")
		return
	end
	startLaunchRemote:FireClient(player)
end

function FlightService.IsFlying(player: Player): boolean
	return active[player] ~= nil
end

-- callback(player, position) after a flight ends and the player falls out (IslandService).
function FlightService.OnEnded(callback: (Player, Vector3?) -> ())
	table.insert(endedCallbacks, callback)
end

function FlightService.Init()
	padFlightRemote = Remotes.Event("PadFlight")
	autoResultRemote = Remotes.Event("AutoResult")
	notifyRemote = Remotes.Event("Notify")
	startLaunchRemote = Remotes.Event("StartLaunch")
	stateRemote = Remotes.Event("FlightState")

	rocketsFolder = Workspace:FindFirstChild("Rockets") :: Folder
	if not rocketsFolder then
		rocketsFolder = Instance.new("Folder")
		rocketsFolder.Name = "Rockets"
		rocketsFolder.Parent = Workspace
	end

	Remotes.Function("Launch").OnServerInvoke = launch
	Remotes.Function("SetAutoLaunch").OnServerInvoke = setAutoLaunch
	Remotes.Function("GoHome").OnServerInvoke = goHome
	Remotes.Event("FlightAction").OnServerEvent:Connect(onAction)
end

function FlightService.Start()
	DataService.OnLoaded(function(player, data)
		if data.AutoLaunch then
			task.wait(3)
			task.spawn(autoLoop, player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local entry = active[player]
		if entry then
			active[player] = nil
			entry.Rocket:Destroy()
		end
		lastLaunch[player] = nil
		taken[player] = nil
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < CHECK_EVERY then
			return
		end
		acc = 0
		local now = os.clock()
		for player, entry in active do
			check(player, entry, now)
		end
	end)
	-- Dying mid-flight ends it.
	Players.PlayerAdded:Connect(function(player)
		player.CharacterRemoving:Connect(function()
			if active[player] then
				endFlight(player, "Lost")
			end
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterRemoving:Connect(function()
			if active[player] then
				endFlight(player, "Lost")
			end
		end)
	end
end

return FlightService
