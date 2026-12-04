--[[
	BarrierService
	The 8 layer barriers are this server's shared bosses. Each has one HP pool that every player
	fighting it chips away at (FlightService calls Damage after each flight). When a barrier
	breaks, every player in the server whose next barrier it was moves up a layer, and the barrier
	comes back at full HP for the next group.

	Clients get { [layer] = share of HP left } through the "Barriers" remote and show the bar for
	their own barrier (HUD and the lobby's Barrier billboard).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)

local Layers = Config.Layers

local BarrierService = {}

local hp: { [number]: number } = {}
local barriersRemote: RemoteEvent
local bannerRemote: RemoteEvent
local notifyRemote: RemoteEvent
local pendingBroadcast = false

local function shares(): { [string]: number }
	-- String keys so the table survives the remote (mixed number keys can be dropped).
	local out = {}
	for index, layer in Layers.List do
		out[tostring(index)] = hp[index] / layer.BarrierHP
	end
	return out
end

local function broadcast()
	if pendingBroadcast then
		return
	end
	pendingBroadcast = true
	task.delay(0.3, function()
		pendingBroadcast = false
		barriersRemote:FireAllClients(shares())
	end)
end

local function formatName(layer)
	return string.upper(layer.Barrier)
end

local function breakBarrier(index: number, breaker: Player)
	local layer = Layers.Get(index)
	hp[index] = layer.BarrierHP
	local nextLayer = Layers.List[index + 1]
	for _, player in Players:GetPlayers() do
		local data = DataService.Get(player)
		if data and data.Layer == index then
			data.Layer += 1
			if data.Layer > Layers.Count and not data.Completed then
				data.Completed = true
			end
			DataService.Push(player)
			if nextLayer then
				bannerRemote:FireClient(player, {
					Title = `{formatName(layer)} DOWN!`,
					Subtitle = `New layer: {nextLayer.Name}`,
					Color = nextLayer.Accent,
				})
			else
				bannerRemote:FireClient(player, {
					Title = "EARTH SKY COMPLETE!",
					Subtitle = "You broke the Meteor King. The Moon is next...",
					Color = layer.Accent,
				})
			end
		end
	end
	notifyRemote:FireAllClients(`{breaker.DisplayName}'s crew broke the {layer.Barrier}!`)
end

-- Deals damage to a barrier. Returns true if this broke it.
function BarrierService.Damage(player: Player, index: number, amount: number): boolean
	if amount <= 0 or not hp[index] then
		return false
	end
	hp[index] -= amount
	local broke = false
	if hp[index] <= 0 then
		breakBarrier(index, player)
		broke = true
	end
	broadcast()
	return broke
end

function BarrierService.Share(index: number): number
	local layer = Layers.List[index]
	return if layer then hp[index] / layer.BarrierHP else 0
end

function BarrierService.Init()
	barriersRemote = Remotes.Event("Barriers")
	bannerRemote = Remotes.Event("Banner")
	notifyRemote = Remotes.Event("Notify")
	for index, layer in Layers.List do
		hp[index] = layer.BarrierHP
	end
end

function BarrierService.Start()
	Players.PlayerAdded:Connect(function(player)
		task.wait(2)
		if player.Parent then
			barriersRemote:FireClient(player, shares())
		end
	end)
	for _, player in Players:GetPlayers() do
		barriersRemote:FireClient(player, shares())
	end
end

return BarrierService
