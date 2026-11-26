--[[
	PadVisuals: when anyone launches (by hand or auto-launch), the rocket on their pad in the
	lobby lifts off with fire and climbs out of sight, then floats back down when they land.
	Uses Workspace.LobbyArt "PadRocket<index>" meshes from Blender; does nothing without them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local PadVisuals = {}

local homes: { [number]: CFrame } = {}
local effects: { [number]: Attachment } = {}
local versions: { [number]: number } = {}

local function rocketFor(index: number): BasePart?
	local art = Workspace:FindFirstChild("LobbyArt")
	local rocket = art and art:FindFirstChild(`PadRocket{index}`, true)
	return if rocket and rocket:IsA("BasePart") then rocket else nil
end

local function addFire(rocket: BasePart): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Parent = rocket
	attachment.WorldCFrame = CFrame.new(rocket.Position - Vector3.new(0, rocket.Size.Y * 0.45, 0))
	local fire = Instance.new("Fire")
	fire.Size = 8
	fire.Heat = 20
	fire.Color = Color3.fromRGB(255, 140, 40)
	fire.SecondaryColor = Color3.fromRGB(255, 230, 120)
	fire.Parent = attachment
	local smoke = Instance.new("Smoke")
	smoke.Size = 10
	smoke.RiseVelocity = -6
	smoke.Opacity = 0.25
	smoke.Parent = attachment
	return attachment
end

local function onPadFlight(index: number, flying: boolean)
	local rocket = rocketFor(index)
	if not rocket then
		return
	end
	homes[index] = homes[index] or rocket.CFrame
	local home = homes[index]
	versions[index] = (versions[index] or 0) + 1
	local version = versions[index]
	if effects[index] then
		effects[index]:Destroy()
		effects[index] = nil
	end

	if flying then
		rocket.CFrame = home
		rocket.Transparency = 0
		effects[index] = addFire(rocket)
		local climb = TweenService:Create(
			rocket,
			TweenInfo.new(6, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ CFrame = home + Vector3.new(0, 420, 0) }
		)
		climb:Play()
		climb.Completed:Connect(function()
			if versions[index] == version then
				rocket.Transparency = 1
			end
		end)
	else
		rocket.CFrame = home + Vector3.new(0, 90, 0)
		rocket.Transparency = 0
		TweenService
			:Create(
				rocket,
				TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
				{ CFrame = home }
			)
			:Play()
	end
end

function PadVisuals.Start()
	Remotes.Event("PadFlight").OnClientEvent:Connect(onPadFlight)
end

return PadVisuals
