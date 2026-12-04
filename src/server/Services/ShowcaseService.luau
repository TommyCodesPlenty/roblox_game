--[[
	ShowcaseService
	Every few minutes the giant rocket in the middle of the complex launches for the whole server:
	a "NEXT LAUNCH" board counts down over the mount, everyone gets T-10 ... LIFTOFF toasts, then
	the rocket climbs out of sight with fire and smoke and a new one appears on the mount.

	It uses Workspace.LobbyArt's "ShowcaseRocket" mesh (from Blender). Without it, it does nothing.
	Timings are in Shared.Config.Lobby.Showcase.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local S = Config.Lobby.Showcase

local ShowcaseService = {}

local notifyRemote: RemoteEvent
local countdownLabel: TextLabel?

local function findRocket(): BasePart?
	local art = Workspace:FindFirstChild("LobbyArt")
	local rocket = art and art:FindFirstChild("ShowcaseRocket", true)
	if rocket and rocket:IsA("BasePart") then
		return rocket
	end
	return nil
end

local function buildCountdownBoard()
	local anchor = Instance.new("Part")
	anchor.Name = "LaunchCountdown"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.new(Config.Lobby.Center + Vector3.new(0, S.CountdownHeight, 0))
	anchor.Parent = Workspace:FindFirstChild("Lobby") or Workspace

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.new(46, 0, 12, 0) -- studs
	billboard.MaxDistance = 1500
	billboard.LightInfluence = 0
	billboard.Parent = anchor

	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.FontFace = Font.fromEnum(Enum.Font.GothamBlack)
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 220, 80)
	text.Text = "NEXT LAUNCH"
	text.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Parent = text
	countdownLabel = text
end

local function setBoard(text: string)
	if countdownLabel then
		countdownLabel.Text = text
	end
end

-- Fire, smoke and light under the rocket, plus a smoke cloud on the mount.
local function addEngineEffects(rocket: BasePart): { Instance }
	local made = {}
	local bottom = Instance.new("Attachment")
	bottom.Name = "EngineFX"
	bottom.Position = Vector3.new(0, -rocket.Size.Y / 2, 0)
	bottom.Parent = rocket
	table.insert(made, bottom)

	for _, size in { 18, 26 } do
		local fire = Instance.new("Fire")
		fire.Size = size
		fire.Heat = 25
		fire.Color = Color3.fromRGB(255, 140, 40)
		fire.SecondaryColor = Color3.fromRGB(255, 230, 120)
		fire.Parent = bottom
	end
	local smoke = Instance.new("Smoke")
	smoke.Size = 30
	smoke.RiseVelocity = -10
	smoke.Opacity = 0.35
	smoke.Color = Color3.fromRGB(230, 230, 230)
	smoke.Parent = bottom
	local light = Instance.new("PointLight")
	light.Brightness = 6
	light.Range = 60
	light.Color = Color3.fromRGB(255, 170, 80)
	light.Parent = bottom
	return made
end

local function launch(rocket: BasePart, home: CFrame)
	local made = addEngineEffects(rocket)
	notifyRemote:FireAllClients("LIFTOFF!")
	setBoard("LIFTOFF!")

	local climb = TweenService:Create(
		rocket,
		TweenInfo.new(S.FlightSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ CFrame = home + Vector3.new(0, S.FlightHeight, 0) }
	)
	climb:Play()
	climb.Completed:Wait()

	rocket.Transparency = 1
	for _, item in made do
		item:Destroy()
	end
	setBoard("Next rocket rolling out...")
	task.wait(S.ResetSeconds)

	rocket.CFrame = home
	TweenService:Create(rocket, TweenInfo.new(2), { Transparency = 0 }):Play()
end

local function formatTime(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function runLoop(rocket: BasePart)
	local home = rocket.CFrame
	while true do
		for left = S.IntervalSeconds, 1, -1 do
			setBoard(`NEXT LAUNCH {formatTime(left)}`)
			if left <= S.AnnounceSeconds then
				notifyRemote:FireAllClients(`Showcase launch in {left}...`)
			end
			task.wait(1)
		end
		launch(rocket, home)
	end
end

function ShowcaseService.Init()
	notifyRemote = Remotes.Event("Notify")
end

function ShowcaseService.Start()
	local rocket = findRocket()
	if not rocket then
		warn("[ShowcaseService] no ShowcaseRocket in Workspace.LobbyArt, so no showcase launches")
		return
	end
	rocket.Anchored = true
	rocket.CanCollide = false
	buildCountdownBoard()
	task.spawn(runLoop, rocket)
end

return ShowcaseService
