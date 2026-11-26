--[[
	DevService: test commands for Studio play-tests only. Does nothing in live servers.

	Type in chat while play-testing in Studio:
		/cash 50000          add Cash
		/dust 500            add Stardust
		/lvl Engine 30       set an upgrade level (any id from Config/Upgrades)
		/layer 3             set your highest unlocked layer
		/rich                Engine 40, Fuel 40, Hull 20, Magnet 10, Stabilisers 10
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)

local DevService = {}

local function treeFor(id: string): string?
	local up = Config.Upgrades.ById[id]
	if not up then
		return nil
	end
	return if up.Tree == "Stardust" then "SUp" elseif up.Tree == "Cores" then "CUp" else "Up"
end

local function run(player: Player, message: string)
	local data = DataService.Get(player)
	if not data or string.sub(message, 1, 1) ~= "/" then
		return
	end
	local words = string.split(message, " ")
	local command = string.lower(words[1])
	if command == "/cash" then
		data.Cash += tonumber(words[2]) or 10000
	elseif command == "/dust" then
		data.Stardust += tonumber(words[2]) or 100
	elseif command == "/lvl" and words[2] then
		local tree = treeFor(words[2])
		if tree then
			data[tree][words[2]] = tonumber(words[3]) or 10
		end
	elseif command == "/layer" then
		data.Layer = math.clamp(tonumber(words[2]) or 1, 1, #Config.Layers.List)
	elseif command == "/rich" then
		data.Up.Engine = 40
		data.Up.Fuel = 40
		data.Up.Hull = 20
		data.Up.Magnet = 10
		data.Up.Stabilisers = 10
	else
		return
	end
	DataService.Changed(player)
	print(`[DevService] {player.Name}: {message}`)
end

function DevService.Start()
	if not RunService:IsStudio() then
		return
	end
	local function hook(player: Player)
		player.Chatted:Connect(function(message)
			run(player, message)
		end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, player in Players:GetPlayers() do
		hook(player)
	end
	_G.Dev = function(message: string)
		for _, player in Players:GetPlayers() do
			run(player, message)
		end
	end
end

return DevService
