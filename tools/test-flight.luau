--[[
	Checks that a flight played the client's way (touch decided by rocket position at each slot)
	pays exactly what the server pays when it replays the reported ids.

	Usage: lune run tools/test-flight
]]

local loader = require("./lib/loader")
local roblox = require("@lune/roblox") :: any

local globals: { [string]: any } = { print = print, warn = print }
for key, value in roblox do
	globals[key] = value
end
loader.setGlobals(globals)

local Flight = loader.require("src/shared/Game/Flight.luau")
local Progress = loader.require("src/shared/Game/Progress.luau")
local Stats = loader.require("src/shared/Game/Stats.luau")

local failures = 0
for trial = 1, 60 do
	local data = Progress.NewData()
	data.Up.Engine = trial % 40
	data.Up.Fuel = trial % 30
	data.Up.Hull = trial % 12
	data.Layer = 1 + trial % 6
	local stats = Stats.Compute(data)
	local run = Flight.Generate(1000 + trial)
	local cap = Progress.Cap(data)
	local fights = Progress.CanFight(data)

	-- Client side: a wobbly rocket position, touch by distance, record ids.
	local state = Flight.NewState(run, stats, cap, fights)
	local ids = {}
	local x = 0.5
	while not state.Done do
		x = 0.5 + 0.4 * math.sin(state.T * (0.7 + trial * 0.01))
		Flight.Step(state, function(event)
			local hit = math.abs(x - event.X) <= (if event.Cat == "P" then stats.Magnet + 0.035 else 0.06)
			if hit then
				ids[event.Id] = true
			end
			return hit
		end)
	end
	local client = Flight.Result(state)
	local server = Flight.Simulate(run, stats, cap, fights, ids)
	if client.Cash ~= server.Cash or client.Altitude ~= server.Altitude or client.Damage ~= server.Damage then
		failures += 1
		print(`trial {trial}: client {client.Cash}/{client.Altitude} server {server.Cash}/{server.Altitude}`)
	end
end
print(if failures == 0 then "test-flight: all 60 flights match" else `test-flight: {failures} mismatches`)
