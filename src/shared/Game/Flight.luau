--[[
	Flight: the rules of one flight, shared by server and client.

	The server makes a run with Flight.Generate (a list of timed pickup and hazard "slots"),
	sends it to the client, and keeps a copy. The client plays it in 3D (FlightController): the
	rocket climbs, the player steers left/right, and each slot reaches the rocket at time T.
	Whether the rocket touched a slot is decided by the client and reported back as two lists
	of ids. The server then replays the same run with Flight.Simulate using those ids, so height,
	Cash, Stardust and barrier damage are always computed on the server. A client can at best
	report a perfect run, never more than the run allows.

	Time advances in fixed steps of DT, so client and server get the same numbers.
]]

local Config = require(script.Parent.Parent.Config)
local Layers = Config.Layers

local Flight = {}

Flight.DT = 0.05
Flight.MaxTime = 150 -- seconds; no run lasts longer
Flight.TravelTime = 2.4 -- seconds a slot takes from the top of the view to the rocket
Flight.RampTime = 2.5 -- seconds to reach full thrust after liftoff
Flight.BoostTime = 2
Flight.BoostMult = 1.8
Flight.SlowTime = 0.8
Flight.SlowMult = 0.55
Flight.ShieldTime = 3
Flight.FuelTankShare = 0.12
Flight.ComboWindow = 4
Flight.BossTime = 20 -- the longest a barrier fight lasts
Flight.BossFuelDrain = 2 -- fuel burns this much faster while fighting

export type Event = {
	Id: number,
	T: number, -- time it reaches the rocket
	X: number, -- 0..1 across the lane
	Cat: string, -- "P" pickup or "H" hazard
	R: number, -- 0..1, picks the kind
	D: number, -- 0..1, slot is live when D < the layer's density
}

export type Run = {
	Seed: number,
	Events: { Event },
}

-- Small deterministic random generator (same results in Roblox and Lune).
local function newRng(seed: number)
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

function Flight.Generate(seed: number): Run
	local rand = newRng(seed)
	local events: { Event } = {}
	local nextId = 0
	local function add(t, cat)
		nextId += 1
		table.insert(events, {
			Id = nextId,
			T = math.floor(t * 100) / 100,
			X = math.floor((0.08 + rand() * 0.84) * 1000) / 1000,
			Cat = cat,
			R = math.floor(rand() * 10000) / 10000,
			D = math.floor(rand() * 10000) / 10000,
		})
	end
	local t = 2.2
	while t < Flight.MaxTime do
		add(t, "H")
		t += 0.6 + rand() * 0.7
	end
	t = 1.2
	while t < Flight.MaxTime do
		add(t, "P")
		t += 0.4 + rand() * 0.45
	end
	table.sort(events, function(a, b)
		return a.T < b.T
	end)
	return { Seed = seed, Events = events }
end

function Flight.PickupKind(event: Event, layerIndex: number): string
	local r = event.R
	if r < 0.008 then
		return "Golden"
	elseif r < 0.25 then
		return "Fuel"
	elseif r < 0.39 then
		return "Ring"
	elseif r < 0.52 and layerIndex >= 3 then
		return "Dust"
	end
	return "Coin"
end

function Flight.HazardKind(event: Event, layerIndex: number): string
	local hazards = Layers.Get(layerIndex).Hazards
	return hazards[1 + math.floor(event.R * #hazards) % #hazards]
end

function Flight.IsLive(event: Event, layerIndex: number): boolean
	local layer = Layers.Get(layerIndex)
	local density = if event.Cat == "H" then layer.HazardDensity else layer.PickupDensity
	return event.D < density
end

export type State = {
	Run: Run,
	Stats: any,
	Cap: number?, -- altitude of the barrier that stops this rocket (nil: none)
	Fights: boolean,
	T: number,
	Alt: number,
	Fuel: number,
	BoostUntil: number,
	SlowUntil: number,
	ShieldUntil: number,
	LastRing: number,
	Combo: number,
	Combos: number,
	Coins: number,
	CoinCash: number,
	Dust: number,
	Hits: number,
	Tanks: number,
	Metres: { number }, -- metres climbed in each layer
	NextEvent: number,
	Done: boolean,
	Rammed: boolean, -- reached the barrier (the boss fight)
	Damage: number, -- barrier damage dealt so far (before any gate)
	RammedAt: number,
	Speed: number, -- current speed (for effects)
}

-- cap: altitude of the barrier that stops this rocket. fights: true when the rocket can damage
-- it (gate met and not the edge of the world); the run then becomes a boss fight at the cap.
function Flight.NewState(run: Run, stats, cap: number?, fights: boolean?): State
	return {
		Fights = fights == true,
		Run = run,
		Stats = stats,
		Cap = cap,
		T = 0,
		Alt = 0,
		Fuel = stats.FuelMax,
		BoostUntil = -1,
		SlowUntil = -1,
		ShieldUntil = -1,
		LastRing = -100,
		Combo = 0,
		Combos = 0,
		Coins = 0,
		CoinCash = 0,
		Dust = 0,
		Hits = 0,
		Tanks = 0,
		Metres = {},
		NextEvent = 1,
		Done = false,
		Rammed = false,
		Damage = 0,
		RammedAt = -1,
		Speed = 0,
	}
end

-- touched(event, kind) -> boolean: did the rocket touch this slot?
-- onEvent(event, kind, touched) is optional, for effects on the client.
function Flight.Step(
	state: State,
	touched: (Event, string) -> boolean,
	onEvent: ((Event, string, boolean) -> ())?
)
	if state.Done then
		return
	end
	local stats = state.Stats
	local dt = Flight.DT
	local t = state.T + dt
	state.T = t

	local layer = Layers.At(math.max(state.Alt - 0.01, 0))
	local ramp = math.min(1, 0.3 + 0.7 * t / Flight.RampTime)
	local speed = stats.Speed * ramp
	if t < state.BoostUntil then
		speed *= Flight.BoostMult
	end
	if t < state.SlowUntil then
		speed *= Flight.SlowMult
	end
	state.Speed = speed

	local climb = if state.Rammed then 0 else speed * dt
	local newAlt = state.Alt + climb
	if state.Cap and newAlt >= state.Cap then
		climb = math.max(state.Cap - state.Alt, 0)
		newAlt = state.Cap
		if not state.Rammed then
			state.Rammed = true
			state.RammedAt = t
		end
	end
	if state.Rammed and state.Fights then
		-- Boss fight: the rocket stays at the barrier and keeps ramming it while fuel lasts.
		local power = if t < state.BoostUntil then 2 else 1
		state.Damage += stats.RamDamage * power * dt
	end
	-- Split this step's metres between the layers it crosses.
	local from = state.Alt
	while climb > 0 do
		local here = Layers.At(from)
		local part = math.min(climb, here.Top - from)
		if part <= 0 then
			part = climb
		end
		state.Metres[here.Index] = (state.Metres[here.Index] or 0) + part
		from += part
		climb -= part
	end
	state.Alt = newAlt
	state.Fuel -= if state.Rammed and state.Fights then dt * Flight.BossFuelDrain else dt

	-- Slots that reach the rocket during this step.
	local events = state.Run.Events
	while state.NextEvent <= #events and events[state.NextEvent].T <= t do
		local event = events[state.NextEvent]
		state.NextEvent += 1
		local layerIndex = layer.Index
		if Flight.IsLive(event, layerIndex) then
			local kind = if event.Cat == "P"
				then Flight.PickupKind(event, layerIndex)
				elseif state.Rammed then "Boss"
				else Flight.HazardKind(event, layerIndex)
			local hit = touched(event, kind)
			if hit then
				if event.Cat == "P" then
					if kind == "Fuel" then
						state.Fuel =
							math.min(stats.FuelMax, state.Fuel + stats.FuelMax * Flight.FuelTankShare)
						state.Tanks += 1
					elseif kind == "Golden" then
						state.Fuel = stats.FuelMax
						state.ShieldUntil = t + Flight.ShieldTime
						state.Tanks += 1
					elseif kind == "Ring" then
						state.BoostUntil = t + Flight.BoostTime
						if t - state.LastRing <= Flight.ComboWindow then
							state.Combo += 1
						else
							state.Combo = 1
						end
						state.LastRing = t
						if state.Combo % 3 == 0 then
							state.Combos += 1
							state.CoinCash += Flight.CoinValue(layer) * 4
						end
					elseif kind == "Dust" then
						state.Dust += 1
					else
						state.Coins += 1
						state.CoinCash += Flight.CoinValue(layer)
					end
				elseif t >= state.ShieldUntil then
					state.Fuel -= stats.HitLoss * layer.HitMult
					state.SlowUntil = t + Flight.SlowTime
					state.Hits += 1
				else
					hit = false
				end
			end
			if onEvent then
				onEvent(event, kind, hit)
			end
		end
	end

	local stopAtBarrier = state.Rammed and (not state.Fights or t - state.RammedAt >= Flight.BossTime)
	if stopAtBarrier or state.Fuel <= 0 or t >= Flight.MaxTime then
		state.Fuel = math.max(state.Fuel, 0)
		state.Done = true
	end
end

-- Cash for one coin in a layer (before the player's Cash multiplier).
function Flight.CoinValue(layer): number
	return (layer.Top - layer.Bottom) * layer.CashPerMetre * 0.02
end

export type Result = {
	Altitude: number,
	Duration: number,
	Cash: number,
	Dust: number, -- raw clouds collected (multipliers applied by the server)
	Rammed: boolean,
	Damage: number, -- barrier damage dealt (0 if the barrier's gate is not met)
	Coins: number,
	Tanks: number,
	Hits: number,
	Combos: number,
	TopLayer: number,
}

function Flight.Result(state: State): Result
	local cash = state.CoinCash
	for index, metres in state.Metres do
		cash += metres * Layers.Get(index).CashPerMetre
	end
	cash *= state.Stats.CashMult
	return {
		Altitude = state.Alt,
		Duration = state.T,
		Cash = math.floor(cash),
		Dust = state.Dust,
		Rammed = state.Rammed,
		Damage = math.floor(state.Damage),
		Coins = state.Coins,
		Tanks = state.Tanks,
		Hits = state.Hits,
		Combos = state.Combos,
		TopLayer = Layers.At(math.max(state.Alt - 0.01, 0)).Index,
	}
end

-- Replays a whole run from the ids the client reported (server side).
function Flight.Simulate(
	run: Run,
	stats,
	cap: number?,
	fights: boolean,
	touchedIds: { [number]: boolean }
): Result
	local state = Flight.NewState(run, stats, cap, fights)
	local function touched(event)
		return touchedIds[event.Id] == true
	end
	while not state.Done do
		Flight.Step(state, touched)
	end
	return Flight.Result(state)
end

-- A bot run for auto-launch and the simulator: touches a share of pickups and dodges hazards
-- except a share of them.
function Flight.BotRun(
	run: Run,
	stats,
	cap: number?,
	fights: boolean,
	pickupShare: number,
	hitShare: number
): Result
	local state = Flight.NewState(run, stats, cap, fights)
	local function touched(event)
		local roll = (event.X * 7919 + event.R * 104729) % 1
		if event.Cat == "P" then
			return roll < pickupShare
		end
		return roll < hitShare
	end
	while not state.Done do
		Flight.Step(state, touched)
	end
	return Flight.Result(state)
end

return Flight
