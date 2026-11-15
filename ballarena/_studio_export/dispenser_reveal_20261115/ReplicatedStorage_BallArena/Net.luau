--[[
	Net: the remotes Ball Arena uses. The server creates them; clients wait for them.

	Server -> client
	  MatchState     (reliable)    the match state for that player only (private offers / aim)
	  Snapshot       (unreliable)  combat positions/health for the 2 players in a match, 20/s
	  LobbySnapshot  (unreliable)  simplified positions of ongoing matches for everyone, ~6/s

	Client -> server
	  Request        (reliable)    ("Select", matchId, round, ballId)
	                               ("Aim",    matchId, round, x, y)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "BallArenaNet"
local REMOTES = {
	MatchState = "RemoteEvent",
	Request = "RemoteEvent",
	Snapshot = "UnreliableRemoteEvent",
	LobbySnapshot = "UnreliableRemoteEvent",
}

local Net = {}

local folder: Folder
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME) :: Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	for name, className in REMOTES do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new(className)
			remote.Name = name
			remote.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

for name in REMOTES do
	Net[name] = folder:WaitForChild(name)
end

return Net
