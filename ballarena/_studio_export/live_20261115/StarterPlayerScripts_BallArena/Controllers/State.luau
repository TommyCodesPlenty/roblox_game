--[[
	State: the client's copy of "what match am I in and what phase is it".
	Filled only from server messages; other controllers read it and listen for changes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("BallArena")
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local State = {}

State.Config = Config
State.match = nil -- latest "State" message from the server, or nil in the lobby
State.snapshots = {} -- recent combat snapshots for the current round (oldest first)

local changedListeners = {}
local snapshotListeners = {}

function State.OnChanged(fn)
	table.insert(changedListeners, fn)
end

function State.OnSnapshot(fn)
	table.insert(snapshotListeners, fn)
end

local function fire(list, ...)
	for _, fn in list do
		task.spawn(fn, ...)
	end
end

function State.InMatch(): boolean
	return State.match ~= nil
end

function State.Origin(): CFrame?
	local m = State.match
	return m and Config.Layout.GetOrigin(m.arenaId)
end

function State.Now(): number
	return Workspace:GetServerTimeNow()
end

function State.TimeLeft(): number
	local m = State.match
	if not m then
		return 0
	end
	return math.max(0, m.endsAt - State.Now())
end

function State.Start()
	Net.MatchState.OnClientEvent:Connect(function(msg)
		if type(msg) ~= "table" then
			return
		end
		local old = State.match
		if msg.type == "State" then
			local newRound = not old or old.matchId ~= msg.matchId or old.round ~= msg.round
			if newRound then
				table.clear(State.snapshots)
			end
			State.match = msg
			fire(changedListeners, msg, old)
		elseif msg.type == "MatchEnded" then
			if old and old.matchId == msg.matchId then
				State.match = nil
				table.clear(State.snapshots)
				fire(changedListeners, nil, old)
			end
		end
	end)
	Net.Snapshot.OnClientEvent:Connect(function(snap)
		local m = State.match
		if type(snap) ~= "table" or not m or snap.m ~= m.matchId then
			return
		end
		local list = State.snapshots
		local last = list[#list]
		if last and snap.st <= last.st then
			return -- out of order (unreliable channel)
		end
		table.insert(list, snap)
		while #list > 30 do
			table.remove(list, 1)
		end
		fire(snapshotListeners, snap)
	end)
end

return State
