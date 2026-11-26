--[[
	Remotes: one place that creates (server) or finds (client) every RemoteEvent / RemoteFunction,
	so names are never typed twice. Add a name to the lists below when a system needs one.

	Usage:
		local Remotes = require(ReplicatedStorage.Shared.Remotes)
		Remotes.Event("Notify"):FireClient(player, "Hello")

	Rule: the client only sends what the player did (steering, button presses).
	The server decides every result (height, pickups, cash).
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EVENTS = {
	"Notify", -- server -> client: short message shown as a toast (LobbyUI)
	"Data", -- server -> client: the player's whole save + context, after every change
	"Barriers", -- server -> all: { [layer] = hp share 0..1 } of this server's barriers
	"Banner", -- server -> client: big centre text (new layer, rebirth, server events)
	"AutoResult", -- server -> client: an auto-launch flight's payout
	"Popup", -- server -> client: a reward window (daily streak, offline earnings)
	"PadFlight", -- server -> all: a pad's rocket lifts off / lands (pad index, flying)
	"StartLaunch", -- server -> client: the player used their pad's Launch prompt
	"OpenMenu", -- server -> client: the player used a station prompt (menu name)
	"FlightState", -- server -> client: fuel, totals, new barrier, and the end of a flight
	"FlightAction", -- client -> server: ("Eject") / ("Claim", pickup id) / ("Hit", hazard id)
	"Island", -- server -> client: discovered an island / opened a chest (reward info)
}
local FUNCTIONS = {
	"Launch", -- client -> server: start a flight from your pad; returns the flight setup
	"GoHome", -- () -> ok: back to your pad (when not flying)
	"BuyUpgrade", -- (upgrade id, amount) -> ok, message
	"Scan", -- (layer) -> relic result
	"Rebirth", -- () -> ok, message
	"RedeemCode", -- (code) -> ok, message
	"SetAutoLaunch", -- (on) -> ok, message
}

local FOLDER_NAME = "Remotes"
local Remotes = {}

local function getFolder(): Folder
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = FOLDER_NAME
			folder.Parent = ReplicatedStorage
		end
		for _, name in EVENTS do
			if not folder:FindFirstChild(name) then
				local remote = Instance.new("RemoteEvent")
				remote.Name = name
				remote.Parent = folder
			end
		end
		for _, name in FUNCTIONS do
			if not folder:FindFirstChild(name) then
				local remote = Instance.new("RemoteFunction")
				remote.Name = name
				remote.Parent = folder
			end
		end
		return folder
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

function Remotes.Event(name: string): RemoteEvent
	return getFolder():WaitForChild(name) :: RemoteEvent
end

function Remotes.Function(name: string): RemoteFunction
	return getFolder():WaitForChild(name) :: RemoteFunction
end

return Remotes
