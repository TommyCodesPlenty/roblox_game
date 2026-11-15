--[[
	Ball Arena server entry point. Wires the services together in a fixed order.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("BallArena"):WaitForChild("Config"))
local DataService = require(script.Parent.DataService)
local ArenaService = require(script.Parent.ArenaService)

DataService.Init(Config)
ArenaService.Init()

local function onPlayerAdded(player: Player)
	task.spawn(DataService.Load, player)
	player.CharacterAdded:Connect(function(character)
		ArenaService.OnCharacterAdded(player, character)
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player)
	-- Order matters: the match records a forfeit first, then the data is saved.
	ArenaService.HandleLeave(player)
	DataService.Release(player)
end)

DataService.Start()
ArenaService.Start()

print(`[BallArena] server started: {Config.Layout.ArenaCount} arenas`)
