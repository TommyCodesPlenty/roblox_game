--[[
	Net: one place that declares every remote. The server creates them, clients wait
	for them. Pattern from Ball Arena's shared/Net.luau, plus argument checks and rate
	limits on everything the client sends.

	Declare remotes in Config/Remotes.luau:
	  { Buy = "RemoteEvent", Snapshot = "UnreliableRemoteEvent", GetOdds = "RemoteFunction" }

	Server:
	  local t = require(ReplicatedStorage.Packages.T)
	  Net.On("Buy", t.tuple(t.string), function(player, itemId) ... end)
	  Net.Remotes.Toast:FireClient(player, "Bought!")
	Client:
	  Net.Remotes.Buy:FireServer("SpeedCoil")
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RateLimit = require(script.Parent.RateLimit)
local REMOTES = require(script.Parent.Parent.Config.Remotes)

local FOLDER_NAME = "Remotes"

local Net = { Remotes = {} :: { [string]: any } }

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
	Net.Remotes[name] = folder:WaitForChild(name)
end

--[[
	Server only. Listens to a RemoteEvent or answers a RemoteFunction.
	`check` is a `t` checker for the arguments (or nil to accept anything).
	Calls over `perSecond` (default 8) are dropped silently.
]]
function Net.On(name: string, check: ((...any) -> (boolean, string?))?, handler: (Player, ...any) -> ...any, perSecond: number?)
	assert(RunService:IsServer(), "Net.On is server only")
	local remote = Net.Remotes[name]
	assert(remote, `Net: remote {name} is not declared in Config/Remotes`)
	local limit = RateLimit.new(perSecond or 8, (perSecond or 8) * 2)
	local function guarded(player: Player, ...)
		if not limit:Allow(player) then
			return nil
		end
		if check then
			local ok = check(...)
			if not ok then
				return nil
			end
		end
		return handler(player, ...)
	end
	if remote:IsA("RemoteFunction") then
		remote.OnServerInvoke = guarded
	else
		remote.OnServerEvent:Connect(guarded)
	end
end

return Net
