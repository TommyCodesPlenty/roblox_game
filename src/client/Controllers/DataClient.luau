--[[
	DataClient
	The client's copy of the player's save and context (sent by DataService after every change),
	plus this server's barrier HP shares. Other controllers read it and listen for changes:

		local DataClient = require(script.Parent.DataClient)
		DataClient.OnChange(function(data, ctx) ... end)
		DataClient.Stats() -> the same Stats the server uses
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Stats = require(ReplicatedStorage.Shared.Game.Stats)

local DataClient = {}

DataClient.Data = nil :: any
DataClient.Ctx = { Passes = {}, Boosts = {} } :: any
DataClient.Barriers = {} :: { [number]: number }

local changeCallbacks = {}
local barrierCallbacks = {}

function DataClient.OnChange(callback)
	table.insert(changeCallbacks, callback)
	if DataClient.Data then
		task.spawn(callback, DataClient.Data, DataClient.Ctx)
	end
end

function DataClient.OnBarriers(callback)
	table.insert(barrierCallbacks, callback)
end

function DataClient.Stats()
	if not DataClient.Data then
		return nil
	end
	return Stats.Compute(DataClient.Data, DataClient.Ctx)
end

-- Waits until the first data arrives.
function DataClient.Wait()
	while not DataClient.Data do
		task.wait(0.1)
	end
	return DataClient.Data
end

function DataClient.Start()
	Remotes.Event("Data").OnClientEvent:Connect(function(data, ctx)
		DataClient.Data = data
		DataClient.Ctx = ctx or DataClient.Ctx
		for _, callback in changeCallbacks do
			task.spawn(callback, data, DataClient.Ctx)
		end
	end)
	Remotes.Event("Barriers").OnClientEvent:Connect(function(shares)
		local out = {}
		for key, value in shares do
			out[tonumber(key) :: number] = value
		end
		DataClient.Barriers = out
		for _, callback in barrierCallbacks do
			task.spawn(callback, out)
		end
	end)
end

return DataClient
