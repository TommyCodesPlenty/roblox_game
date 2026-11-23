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
}
local FUNCTIONS = {
	-- "BuyUpgrade", "Rebirth", (added when those systems are built)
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
