--[[
	DailyService: the server side of Kit/Daily. Call Record from your game code:
	  DailyService.Record(player, { played = 1, won = if won then 1 else 0 })
	Rewards are added to Coins the moment a goal is reached, once per day.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Daily = require(ReplicatedStorage.Shared.Kit.Daily)
local Net = require(ReplicatedStorage.Shared.Kit.Net)
local DataService = require(script.Parent.DataService)

local DailyService = {}
DailyService.Goals = Daily.new(Config.Daily.Goals)

function DailyService.Record(player: Player, delta: { [string]: number })
	local reward = 0
	DataService.Update(player, function(data)
		local key = DailyService.Goals:Key()
		-- Keep only today's entry so the saved table never grows
		local previous = data.daily[key]
		local progress
		progress, reward = DailyService.Goals:Advance(previous, delta)
		data.daily = { [key] = progress }
		data.Coins += reward
	end)
	if reward > 0 then
		Net.Remotes.Toast:FireClient(player, `Daily goal done! +{reward} coins`, "reward")
	end
end

function DailyService.Init() end
function DailyService.Start() end

return DailyService
