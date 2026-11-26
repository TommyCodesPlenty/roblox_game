--[[
	IslandService: the floating islands of the sky map (Shared.Game.Sky, Blender art in
	Workspace.SkyArt) and getting down from the sky.

	  - Landing on an island for the first time pays a discovery reward. Secret islands pay more
	    and give a relic from their layer, and the whole server hears about it.
	  - Every island has a chest that refills every CHEST_MINUTES for each player.
	  - Parachutes: when a flight ends, and whenever someone falls fast (jumping off an island),
	    a parachute opens: slow fall, faster air steering. It packs away on landing.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Flight = require(ReplicatedStorage.Shared.Game.Flight)
local Format = require(ReplicatedStorage.Shared.Game.Format)
local Progress = require(ReplicatedStorage.Shared.Game.Progress)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sky = require(ReplicatedStorage.Shared.Game.Sky)
local DataService = require(script.Parent.DataService)
local FlightService = require(script.Parent.FlightService)

local Layers = Config.Layers
local Relics = Config.Relics

local IslandService = {}

local CHEST_MINUTES = 15
local DISCOVER_COINS = 30 -- first visit = this many of the layer's coins
local CHEST_COINS = 12
local SECRET_MULT = 3
local FALL_SPEED = 16 -- studs/s under a parachute
local AIR_WALKSPEED = 30

local islandRemote: RemoteEvent
local notifyRemote: RemoteEvent
local bannerRemote: RemoteEvent
local rng = Random.new()

local function coinValue(layer: number): number
	return Flight.CoinValue(Layers.Get(layer))
end

-- Parachutes ----------------------------------------------------------------------------------

local function parachuteTemplate(): BasePart?
	local folder = ReplicatedStorage:FindFirstChild("FlightAssets")
	local template = folder and folder:FindFirstChild("Deco_Parachute")
	return if template and template:IsA("BasePart") then template else nil
end

local function hasParachute(character: Model): boolean
	return character:FindFirstChild("ParachuteRig") ~= nil
end

local function removeParachute(character: Model)
	local rig = character:FindFirstChild("ParachuteRig")
	if rig then
		rig:Destroy()
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = humanoid:GetAttribute("GroundSpeed") or 16
	end
end

function IslandService.DeployParachute(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not root or not humanoid or hasParachute(character) then
		return
	end
	-- Stand the player upright first (they may come off a tilted rocket).
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		flat = Vector3.new(0, 0, -1)
	end
	root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
	root.AssemblyAngularVelocity = Vector3.zero
	local rig = Instance.new("Folder")
	rig.Name = "ParachuteRig"
	rig.Parent = character

	local template = parachuteTemplate()
	local canopy: BasePart
	if template then
		canopy = template:Clone()
		local longest = math.max(canopy.Size.X, canopy.Size.Y, canopy.Size.Z)
		canopy.Size *= 13 / math.max(longest, 0.01)
		canopy.CFrame = CFrame.new(root.Position + Vector3.new(0, 3, 0)) * template.CFrame.Rotation
	else
		local part = Instance.new("Part")
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.new(12, 4, 12)
		part.Color = Color3.fromRGB(230, 60, 50)
		part.CFrame = CFrame.new(root.Position + Vector3.new(0, 9, 0))
		canopy = part
	end
	canopy.Name = "Canopy"
	canopy.Anchored = false
	canopy.CanCollide = false
	canopy.CanQuery = false
	canopy.CanTouch = false
	canopy.Massless = true
	canopy.Parent = rig
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = canopy
	weld.Parent = canopy

	-- Slow, steady fall: a velocity limit along the vertical only.
	local attachment = Instance.new("Attachment")
	attachment.Name = "ParachuteAttachment"
	attachment.Parent = root
	local limit = Instance.new("LinearVelocity")
	limit.Name = "ParachuteFall"
	limit.Attachment0 = attachment
	limit.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
	limit.LineDirection = Vector3.yAxis
	limit.LineVelocity = -FALL_SPEED
	limit.MaxForce = 60000
	limit.RelativeTo = Enum.ActuatorRelativeTo.World
	limit.Parent = rig
	-- the attachment lives on the root; clean it with the rig
	rig.Destroying:Connect(function()
		attachment:Destroy()
	end)

	if humanoid:GetAttribute("GroundSpeed") == nil then
		humanoid:SetAttribute("GroundSpeed", humanoid.WalkSpeed)
	end
	humanoid.WalkSpeed = AIR_WALKSPEED
end

local function watchFalls()
	while true do
		task.wait(0.25)
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if character and root and humanoid and not FlightService.IsFlying(player) then
				if hasParachute(character) then
					local landed = humanoid.FloorMaterial ~= Enum.Material.Air
					if landed and root.AssemblyLinearVelocity.Y > -4 then
						removeParachute(character)
					end
				elseif root.AssemblyLinearVelocity.Y < -55 and root.Position.Y > 40 then
					IslandService.DeployParachute(player)
				end
			end
		end
	end
end

-- Rewards -------------------------------------------------------------------------------------

local function giveRelic(player: Player, data, layer: number): string
	local stats = DataService.Stats(player)
	local luck = (stats and stats.Luck or 1) * 3 -- secret islands roll lucky
	local id, prismatic = Progress.RollRelic(layer, luck, 2, function()
		return rng:NextNumber()
	end)
	data.Relics[id] = (data.Relics[id] or 0) + 1
	if prismatic then
		data.Prismatic[id] = (data.Prismatic[id] or 0) + 1
	end
	return (if prismatic then "PRISMATIC " else "") .. Relics.Name(id)
end

local function discover(player: Player, data, island: Sky.Island)
	data.Islands[island.Id] = true
	local stats = DataService.Stats(player)
	local mult = (stats and stats.CashMult or 1) * (if island.Secret then SECRET_MULT else 1)
	local cash = math.floor(coinValue(island.Layer) * DISCOVER_COINS * mult)
	local dust = island.Layer * 2 * (if island.Secret then 5 else 1)
	Progress.AddCash(data, cash)
	data.Stardust += dust
	local relic = if island.Secret then giveRelic(player, data, island.Layer) else nil
	DataService.Changed(player)

	local found = 0
	for _ in data.Islands do
		found += 1
	end
	islandRemote:FireClient(player, {
		Kind = "Discovered",
		Id = island.Id,
		Name = island.Name,
		Secret = island.Secret,
		Cash = cash,
		Dust = dust,
		Relic = relic,
		Found = found,
		Total = #Sky.Islands,
	})
	bannerRemote:FireClient(player, {
		Title = if island.Secret then "SECRET ISLAND!" else "ISLAND DISCOVERED",
		Subtitle = `{island.Name}  +{Format.Number(cash)} Cash`,
		Color = if island.Secret then Color3.fromRGB(255, 220, 90) else Color3.fromRGB(120, 230, 255),
	})
	if island.Secret then
		notifyRemote:FireAllClients(`{player.DisplayName} found the secret island {island.Name}!`)
	end
end

local function openChest(player: Player, island: Sky.Island)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local now = os.time()
	local last = data.Chests[island.Id] or 0
	local wait = last + CHEST_MINUTES * 60 - now
	if wait > 0 then
		notifyRemote:FireClient(player, `This chest refills in {Format.Time(wait)}`)
		return
	end
	data.Chests[island.Id] = now
	local stats = DataService.Stats(player)
	local mult = (stats and stats.CashMult or 1) * (if island.Secret then SECRET_MULT else 1)
	local cash = math.floor(coinValue(island.Layer) * CHEST_COINS * mult * (0.8 + rng:NextNumber() * 0.4))
	local dust = if island.Layer >= 2 then rng:NextInteger(1, island.Layer) else 0
	Progress.AddCash(data, cash)
	data.Stardust += dust
	DataService.Changed(player)
	islandRemote:FireClient(player, {
		Kind = "Chest",
		Id = island.Id,
		Name = island.Name,
		Cash = cash,
		Dust = dust,
		Refill = CHEST_MINUTES * 60,
	})
end

local function watchLandings()
	while true do
		task.wait(0.5)
		for _, player in Players:GetPlayers() do
			local data = DataService.Get(player)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if data and root and not FlightService.IsFlying(player) then
				local pos = root.Position
				for _, island in Sky.Islands do
					local dy = pos.Y - island.Y
					if dy > -2 and dy < 14 and not data.Islands[island.Id] then
						local flat = Vector2.new(pos.X - island.X, pos.Z - island.Z).Magnitude
						if flat < island.Radius then
							discover(player, data, island)
						end
					end
				end
			end
		end
	end
end

-- World pieces --------------------------------------------------------------------------------

local function chestTemplate(): BasePart?
	local folder = ReplicatedStorage:FindFirstChild("SkyProps")
	local template = folder and folder:FindFirstChild("Prop_Chest")
	return if template and template:IsA("BasePart") then template else nil
end

local function buildIslandPieces()
	local folder = Workspace:FindFirstChild("SkyIslands")
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "SkyIslands"
	folder.Parent = Workspace
	local template = chestTemplate()
	for _, island in Sky.Islands do
		local spot = Sky.ChestSpot(island)
		local facing = CFrame.lookAt(spot, Vector3.new(island.X, spot.Y, island.Z))
		local chest: BasePart
		if template then
			chest = template:Clone()
			local longest = math.max(chest.Size.X, chest.Size.Y, chest.Size.Z)
			chest.Size *= 7 / math.max(longest, 0.01)
			-- template front faces +Z: turn it to face the island's middle
			chest.CFrame = facing * CFrame.Angles(0, math.pi, 0) * template.CFrame.Rotation
			chest.Position = spot + Vector3.new(0, chest.Size.Y * 0.5, 0)
		else
			local part = Instance.new("Part")
			part.Size = Vector3.new(6, 4, 4)
			part.Color = Color3.fromRGB(150, 100, 50)
			part.CFrame = facing + Vector3.new(0, 2, 0)
			chest = part
		end
		chest.Name = `Chest_{island.Id}`
		chest.Anchored = true
		chest.Parent = folder
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Open"
		prompt.ObjectText = "Sky chest"
		prompt.HoldDuration = 0.4
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = chest
		prompt.Triggered:Connect(function(player)
			openChest(player, island)
		end)

		-- Name sign over normal islands (secret ones stay unmarked).
		if not island.Secret then
			local anchor = Instance.new("Part")
			anchor.Name = `Sign_{island.Id}`
			anchor.Anchored = true
			anchor.CanCollide = false
			anchor.CanQuery = false
			anchor.CanTouch = false
			anchor.Transparency = 1
			anchor.Size = Vector3.one
			anchor.Position = Sky.IslandTop(island) + Vector3.new(0, 30, 0)
			anchor.Parent = folder
			local gui = Instance.new("BillboardGui")
			gui.Size = UDim2.fromOffset(260, 50)
			gui.MaxDistance = 500
			gui.LightInfluence = 0
			gui.Parent = anchor
			local text = Instance.new("TextLabel")
			text.BackgroundTransparency = 1
			text.Size = UDim2.fromScale(1, 1)
			text.Font = Enum.Font.GothamBlack
			text.TextScaled = true
			text.TextColor3 = Color3.new(1, 1, 1)
			text.TextStrokeTransparency = 0.3
			text.Text = island.Name
			text.Parent = gui
		end
	end
end

local function setUpIslandCollision()
	local art = Workspace:FindFirstChild("SkyArt")
	if not art then
		warn(
			"[IslandService] Workspace.SkyArt is missing: import SkyArt.glb and run SetupSkyArt (see README)"
		)
		return
	end
	for _, part in art:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
		end
	end
end

function IslandService.Init()
	islandRemote = Remotes.Event("Island")
	notifyRemote = Remotes.Event("Notify")
	bannerRemote = Remotes.Event("Banner")
end

function IslandService.Start()
	setUpIslandCollision()
	buildIslandPieces()
	FlightService.OnEnded(function(player)
		task.wait(0.15)
		IslandService.DeployParachute(player)
	end)
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function(character)
			local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
			if humanoid then
				humanoid:SetAttribute("GroundSpeed", humanoid.WalkSpeed)
			end
		end)
	end)
	task.spawn(watchFalls)
	task.spawn(watchLandings)
end

return IslandService
