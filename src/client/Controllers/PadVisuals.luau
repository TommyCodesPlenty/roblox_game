--[[
	PadVisuals: the decoration rocket on each lobby pad (Workspace.LobbyArt "PadRocket<index>")
	hides while that pad's player is out flying their real rocket, and comes back when they land.
	(Auto-launch flights have no real rocket, so their pad rocket hides too while "away".)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local PadVisuals = {}

local function rocketFor(index: number): BasePart?
	local art = Workspace:FindFirstChild("LobbyArt")
	local rocket = art and art:FindFirstChild(`PadRocket{index}`, true)
	return if rocket and rocket:IsA("BasePart") then rocket else nil
end

local function onPadFlight(index: number, flying: boolean)
	local rocket = rocketFor(index)
	if rocket then
		rocket.Transparency = if flying then 1 else 0
	end
end

function PadVisuals.Start()
	Remotes.Event("PadFlight").OnClientEvent:Connect(onPadFlight)
end

return PadVisuals
