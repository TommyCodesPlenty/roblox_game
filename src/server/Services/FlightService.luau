--[[
	FlightService
	Runs every flight on the server side.

	Manual flight:
	  1. Client calls Launch. The server picks a seed, snapshots the player's stats and barrier,
	     and returns them. The client rebuilds the same run with Flight.Generate(seed).
	  2. Client plays it in 3D and calls FinishRun with the ids of the slots it touched.
	  3. The server replays the run with Flight.Simulate (same rules, same steps) and pays out:
	     Cash, Stardust, records and barrier damage. A finish that comes back faster than the
	     run could take is paid as a run with no pickups.

	Auto-launch (Auto-Pilot or the gamepass): while on, the server flies bot runs back to back
	and pays Stats.AutoEfficiency of each. Manual launches are blocked while it is on.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Flight = require(ReplicatedStorage.Shared.Game.Flight)
local Progress = require(ReplicatedStorage.Shared.Game.Progress)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BarrierService = require(script.Parent.BarrierService)
local DataService = require(script.Parent.DataService)

local Economy = Config.Economy

local FlightService = {}

type Active = {
	Run: Flight.Run,
	Stats: any,
	Cap: number,
	Fights: boolean,
	Layer: number,
	Started: number,
}

local active: { [Player]: Active } = {}
local lastLaunch: { [Player]: number } = {}
local autoRunning: { [Player]: boolean } = {}
local padFlightRemote: RemoteEvent
local autoResultRemote: RemoteEvent
local notifyRemote: RemoteEvent
local startLaunchRemote: RemoteEvent

local function padIndex(player: Player): number?
	return player:GetAttribute("PadIndex")
end

local function padFlight(player: Player, flying: boolean)
	local index = padIndex(player)
	if index then
		padFlightRemote:FireAllClients(index, flying)
	end
end

local function newSeed(): number
	return math.random(1, 2 ^ 30)
end

-- Applies a flight's result to the save. efficiency scales everything (auto-launch).
local function payOut(player: Player, data, stats, layerAtLaunch: number, result, efficiency: number)
	local cash = math.floor(result.Cash * efficiency)
	local dust = math.floor(result.Dust * stats.StardustMult * efficiency + 0.5)
	Progress.AddCash(data, cash)
	data.Stardust += dust
	data.Launches += 1
	local newRecord = result.Altitude > data.RecordAlt + 0.5
	data.BestAlt = math.max(data.BestAlt, result.Altitude)
	data.RecordAlt = math.max(data.RecordAlt, result.Altitude)
	data.BestRunCash = math.max(data.BestRunCash, math.floor(result.Cash))

	local damage = math.floor(result.Damage * efficiency)
	local broke = false
	-- Only damage the barrier the player was fighting when they launched (it may have broken
	-- during the flight; then the damage is simply not needed any more).
	if damage > 0 and data.Layer == layerAtLaunch then
		broke = BarrierService.Damage(player, layerAtLaunch, damage)
	end
	DataService.Changed(player)
	return {
		Cash = cash,
		Dust = dust,
		Altitude = result.Altitude,
		NewRecord = newRecord,
		Damage = damage,
		Broke = broke,
		Coins = result.Coins,
		Tanks = result.Tanks,
		Hits = result.Hits,
		Combos = result.Combos,
		Rammed = result.Rammed,
		Duration = result.Duration,
	}
end

local function launch(player: Player)
	local data = DataService.Get(player)
	if not data then
		return { Ok = false, Message = "Loading your save..." }
	end
	if active[player] then
		return { Ok = false, Message = "You are already flying!" }
	end
	if data.AutoLaunch then
		return { Ok = false, Message = "Turn auto-launch off to fly yourself" }
	end
	local now = os.clock()
	if now - (lastLaunch[player] or 0) < 1 then
		return { Ok = false, Message = "Refuelling..." }
	end
	lastLaunch[player] = now

	local stats = DataService.Stats(player)
	local fights, gateText = Progress.CanFight(data)
	local entry: Active = {
		Run = Flight.Generate(newSeed()),
		Stats = stats,
		Cap = Progress.Cap(data),
		Fights = fights,
		Layer = data.Layer,
		Started = now,
	}
	active[player] = entry
	padFlight(player, true)

	-- If the client never reports back, close the run.
	task.delay(Flight.MaxTime + 60, function()
		if active[player] == entry then
			active[player] = nil
			padFlight(player, false)
		end
	end)

	return {
		Ok = true,
		Seed = entry.Run.Seed,
		Stats = stats,
		Cap = entry.Cap,
		Fights = fights,
		GateText = gateText,
		Layer = data.Layer,
		Record = data.RecordAlt,
		BarrierShare = BarrierService.Share(data.Layer),
		RunId = HttpService:GenerateGUID(false),
	}
end

local function finishRun(player: Player, touched: any)
	local entry = active[player]
	if not entry then
		return { Ok = false }
	end
	active[player] = nil
	padFlight(player, false)

	local data = DataService.Get(player)
	if not data then
		return { Ok = false }
	end

	-- Only trust a list of numbers, and only ids that exist in this run.
	local set: { [number]: boolean } = {}
	if type(touched) == "table" then
		local count = 0
		for _, id in touched do
			count += 1
			if count > 3000 then
				break
			end
			if type(id) == "number" and id == id and id >= 1 and id <= #entry.Run.Events then
				set[math.floor(id)] = true
			end
		end
	end

	local result = Flight.Simulate(entry.Run, entry.Stats, entry.Cap, entry.Fights, set)
	local elapsed = os.clock() - entry.Started
	if elapsed < result.Duration * 0.8 - 2 then
		-- Came back too fast for the pickups it claims: pay the plain flight only.
		result = Flight.Simulate(entry.Run, entry.Stats, entry.Cap, entry.Fights, {})
		if elapsed < result.Duration * 0.5 - 2 then
			return { Ok = false, Message = "Flight not counted" }
		end
	end

	local payout = payOut(player, data, entry.Stats, entry.Layer, result, 1)
	payout.Ok = true
	return payout
end

-- One auto-launch flight; returns how long it took.
local function autoFlight(player: Player): number
	local data = DataService.Get(player)
	local stats = DataService.Stats(player)
	if not data or not stats or stats.AutoEfficiency <= 0 then
		return 5
	end
	local fights = Progress.CanFight(data)
	local run = Flight.Generate(newSeed())
	local layer = data.Layer
	local result = Flight.BotRun(run, stats, Progress.Cap(data), fights, Economy.Auto.BotPickupShare, 0.15)
	padFlight(player, true)
	task.wait(math.min(result.Duration, 25))
	padFlight(player, false)
	if not player.Parent or not data.AutoLaunch then
		return 1
	end
	local payout = payOut(player, data, stats, layer, result, math.min(stats.AutoEfficiency, 1))
	autoResultRemote:FireClient(player, payout)
	return Economy.Auto.ExtraSecondsBetween
end

local function autoLoop(player: Player)
	if autoRunning[player] then
		return
	end
	autoRunning[player] = true
	while player.Parent do
		local data = DataService.Get(player)
		if not data or not data.AutoLaunch then
			break
		end
		task.wait(autoFlight(player))
	end
	autoRunning[player] = nil
end

local function setAutoLaunch(player: Player, on: any)
	local data = DataService.Get(player)
	local stats = DataService.Stats(player)
	if not data or not stats then
		return false, "Loading..."
	end
	on = on == true
	if on and stats.AutoEfficiency <= 0 then
		return false, "Unlock Auto-Pilot in the Workshop (Stardust) first"
	end
	if on and active[player] then
		return false, "Land first!"
	end
	data.AutoLaunch = on
	DataService.Changed(player)
	if on then
		task.spawn(autoLoop, player)
	end
	return true, if on then "Auto-launch on" else "Auto-launch off"
end

-- Lets PadService start a flight from the pad prompt: tells the client to launch.
function FlightService.RequestLaunch(player: Player)
	local data = DataService.Get(player)
	if data and data.AutoLaunch then
		notifyRemote:FireClient(player, "Auto-launch is on: your rocket is flying by itself")
		return
	end
	-- The client starts the flight (it owns the 3D view), so just ask it to.
	startLaunchRemote:FireClient(player)
end

function FlightService.IsFlying(player: Player): boolean
	return active[player] ~= nil
end

function FlightService.Init()
	padFlightRemote = Remotes.Event("PadFlight")
	autoResultRemote = Remotes.Event("AutoResult")
	notifyRemote = Remotes.Event("Notify")
	startLaunchRemote = Remotes.Event("StartLaunch")

	Remotes.Function("Launch").OnServerInvoke = launch
	Remotes.Function("FinishRun").OnServerInvoke = finishRun
	Remotes.Function("SetAutoLaunch").OnServerInvoke = setAutoLaunch
end

function FlightService.Start()
	DataService.OnLoaded(function(player, data)
		if data.AutoLaunch then
			task.wait(3)
			task.spawn(autoLoop, player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		active[player] = nil
		lastLaunch[player] = nil
	end)
end

return FlightService
