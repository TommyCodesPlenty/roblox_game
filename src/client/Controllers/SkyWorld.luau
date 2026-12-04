--[[
	SkyWorld: how the sky map looks for you, flying or not.

	  - Your barrier: the lobby's barrier disc moves up to the ceiling that blocks YOU (the top of
	    your highest unlocked layer), coloured for that layer, with its Blender boss hanging under
	    it. Broken barriers are gone, so from the lobby you see your next goal overhead.
	  - Clouds: Blender clouds drift in the lower layers (thick in the Cloud Sea).
	  - The sky gets darker and the air thinner the higher the camera goes, until space is black.
	  - Island rewards (discoveries and chests) pop up as banners.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Game.Format)
local Progress = require(ReplicatedStorage.Shared.Game.Progress)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sky = require(ReplicatedStorage.Shared.Game.Sky)
local DataClient = require(script.Parent.DataClient)
local HUD = require(script.Parent.HUD)

local Layers = Config.Layers

local SkyWorld = {}

local BOSS_SIZE = 110
local DISC_SIZE = 2040 -- parts can be at most 2048 studs

local folder: Folder
local boss: BasePart? = nil
local bossLayer = 0
local shownCap = -1

local function asset(name: string): BasePart?
	local assets = ReplicatedStorage:FindFirstChild("FlightAssets")
	local template = assets and assets:FindFirstChild(name)
	return if template and template:IsA("BasePart") then template else nil
end

local function lobbyBarrier(): BasePart?
	local lobby = Workspace:FindFirstChild("Lobby")
	local barrier = lobby and lobby:FindFirstChild("Barrier")
	return if barrier and barrier:IsA("BasePart") then barrier else nil
end

local function placeBarrier(data)
	local cap = Progress.Cap(data)
	local barrier = lobbyBarrier()
	if cap == shownCap and boss and barrier then
		return
	end
	shownCap = cap or math.huge
	local layer = Layers.Get(data.Layer)
	if barrier then
		if cap then
			local y = Sky.CeilingStuds(cap)
			barrier.Size = Vector3.new(6, DISC_SIZE, DISC_SIZE)
			barrier.CFrame = CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90))
			barrier.Color = layer.Accent:Lerp(Color3.new(1, 1, 1), 0.5)
			barrier.Transparency = 0.25
			local billboard = barrier:FindFirstChild("BarrierBillboard") :: BillboardGui?
			if billboard then
				billboard.MaxDistance = 6000
				billboard.Size = UDim2.fromOffset(460, 110)
				billboard.StudsOffsetWorldSpace = Vector3.new(0, -BOSS_SIZE * 0.9, 0)
			end
		else
			barrier.Transparency = 1
			local billboard = barrier:FindFirstChild("BarrierBillboard") :: BillboardGui?
			if billboard then
				billboard.Enabled = false
			end
		end
	end
	if bossLayer ~= data.Layer or not boss then
		bossLayer = data.Layer
		if boss then
			boss:Destroy()
			boss = nil
		end
		if cap then
			local template = asset(`Boss_{data.Layer}`)
			if template then
				local part = template:Clone()
				local longest = math.max(part.Size.X, part.Size.Y, part.Size.Z)
				part.Size *= BOSS_SIZE / math.max(longest, 0.01)
				part:SetAttribute("BaseRotation", template.CFrame.Rotation)
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.Name = "Boss"
				part.Parent = folder
				boss = part
			end
		end
	end
end

-- Clouds --------------------------------------------------------------------------------------

local function addClouds()
	local template = asset("Deco_Cloud")
	local rand = Random.new(99)
	local function cloud(position: Vector3, size: number)
		local part: BasePart
		if template then
			part = template:Clone()
			local longest = math.max(part.Size.X, part.Size.Y, part.Size.Z)
			part.Size *= size / math.max(longest, 0.01)
			part.CFrame = CFrame.new(position)
				* CFrame.Angles(0, rand:NextNumber() * 6.28, 0)
				* template.CFrame.Rotation
		else
			local ball = Instance.new("Part")
			ball.Shape = Enum.PartType.Ball
			ball.Size = Vector3.new(size, size * 0.4, size)
			ball.Color = Color3.new(1, 1, 1)
			ball.CFrame = CFrame.new(position)
			part = ball
		end
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 0.1
		part.Parent = folder
	end
	local plan = { [1] = 30, [2] = 120, [3] = 50, [4] = 40 }
	for layer, count in plan do
		local lo, hi = Sky.Band(layer)
		for _ = 1, count do
			local a = rand:NextNumber() * math.pi * 2
			local r = 120 + rand:NextNumber() * (Sky.MapRadius + 300)
			local y = if layer == 2
				then lo + 30 + rand:NextNumber() * 160 -- the Cloud Sea's floor
				else lo + 60 + rand:NextNumber() * (hi - lo - 120)
			cloud(Vector3.new(math.cos(a) * r, y, math.sin(a) * r), 40 + rand:NextNumber() * 70)
		end
	end
end

-- Light by height -----------------------------------------------------------------------------

local base = {}

local function saveLighting()
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	base = {
		ClockTime = Lighting.ClockTime,
		Ambient = Lighting.OutdoorAmbient,
		Density = atmosphere and atmosphere.Density or 0.3,
		Haze = atmosphere and atmosphere.Haze or 1,
	}
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if not sky then
		sky = Instance.new("Sky")
		sky.Parent = Lighting
	end
	sky.StarCount = 3000
end

local function updateLighting()
	local y = Workspace.CurrentCamera.CFrame.Position.Y
	local space = math.clamp((y - 3200) / 3600, 0, 1)
	local thin = math.clamp(y / 4500, 0, 1)
	Lighting.ClockTime = base.ClockTime + (19.8 - base.ClockTime) * space
	Lighting.OutdoorAmbient = base.Ambient:Lerp(Color3.fromRGB(90, 90, 130), space)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		atmosphere.Density = base.Density * (1 - thin * 0.85)
		atmosphere.Haze = base.Haze * (1 - thin)
	end
end

-- Chests --------------------------------------------------------------------------------------

local CHEST_SECONDS = 15 * 60 -- same as IslandService

-- Hides the Open prompt on chests you already emptied, until they refill.
local function updateChests(data)
	local islands = Workspace:FindFirstChild("SkyIslands")
	if not islands or not data or not data.Chests then
		return
	end
	local now = Workspace:GetServerTimeNow()
	for _, island in Sky.Islands do
		local chest = islands:FindFirstChild(`Chest_{island.Id}`)
		local prompt = chest and chest:FindFirstChildWhichIsA("ProximityPrompt")
		if prompt then
			local last = data.Chests[island.Id] or 0
			prompt.Enabled = now - last >= CHEST_SECONDS
		end
	end
end

-- Public --------------------------------------------------------------------------------------

function SkyWorld.Init()
	folder = Instance.new("Folder")
	folder.Name = "SkyLocal"
	folder.Parent = Workspace
end

function SkyWorld.Start()
	saveLighting()
	addClouds()
	local latest = nil
	DataClient.OnChange(function(data)
		latest = data
		placeBarrier(data)
		updateChests(data)
	end)
	task.spawn(function()
		while true do
			task.wait(5)
			updateChests(latest)
		end
	end)
	local spin = 0
	RunService.RenderStepped:Connect(function(dt)
		updateLighting()
		if boss and shownCap > 0 and shownCap < math.huge then
			spin += dt * 0.15
			local y = Sky.CeilingStuds(shownCap)
			local baseRot = boss:GetAttribute("BaseRotation") :: CFrame
			boss.CFrame = CFrame.new(0, y - BOSS_SIZE * 0.45 + math.sin(spin * 3) * 4, 0)
				* CFrame.Angles(0, spin, 0)
				* baseRot
		end
	end)
	Remotes.Event("Island").OnClientEvent:Connect(function(info)
		if info.Kind == "Chest" then
			local text = `+{Format.Number(info.Cash)} Cash`
			if info.Dust > 0 then
				text ..= `  +{info.Dust} Stardust`
			end
			HUD.Banner({ Title = "SKY CHEST!", Subtitle = text, Color = Color3.fromRGB(255, 200, 80) })
		elseif info.Kind == "Discovered" and info.Relic then
			task.delay(2.5, function()
				HUD.Banner({
					Title = "RELIC FOUND!",
					Subtitle = `{info.Relic}  ·  {info.Found}/{info.Total} islands`,
					Color = Color3.fromRGB(255, 120, 220),
				})
			end)
		end
	end)
end

return SkyWorld
