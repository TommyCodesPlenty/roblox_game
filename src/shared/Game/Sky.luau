--[[
	Sky: the 3D sky map above the lobby (layout in Config/SkyMap.json, shared with Blender).

	Each layer is a band of studs stacked above the lobby. Inside a band, height maps linearly to the
	layer's metres (Config/Layers), so the economy keeps counting in metres while you fly in studs.

	The rocket climbs Stats.Speed metres per second when flying straight up. In studs that is
	Speed * StudsPerMetre(layer). The flight speed is kept between MinSpeed and MaxSpeed so it always
	feels good; to keep the metres per fuel the same, fuel burns faster when the speed is raised
	(an underpowered rocket in a high layer) and slower when it is lowered.

	Pickups and hazards are the same for everyone: built from a fixed seed per layer.
]]

local Config = require(script.Parent.Parent.Config)

local Layers = Config.Layers
local Map = Config.SkyMap

local Sky = {}

Sky.MapRadius = Map.MapRadius
Sky.MinSpeed = 28
Sky.MaxSpeed = 230
Sky.MaxDrain = 8
Sky.BoostMult = 1.6
Sky.TakeoffSeconds = 3 -- countdown on the pad (no fuel used)
Sky.MaxFlightSeconds = 300
Sky.PickupRespawn = 60
Sky.CeilingGap = 4 -- the rocket stops this far under a barrier

local bands: { { number } } = Map.Bands

function Sky.Band(layer: number): (number, number)
	local band = bands[math.clamp(layer, 1, #bands)]
	return band[1], band[2]
end

function Sky.LayerAtStuds(y: number): number
	for i, band in bands do
		if y < band[2] then
			return i
		end
	end
	return #bands
end

-- Studs above the lobby -> altitude in metres.
function Sky.Metres(y: number): number
	if y <= 0 then
		return 0
	end
	local i = Sky.LayerAtStuds(y)
	local lo, hi = Sky.Band(i)
	local layer = Layers.Get(i)
	local t = math.clamp((y - lo) / (hi - lo), 0, 1)
	return layer.Bottom + t * (layer.Top - layer.Bottom)
end

-- Altitude in metres -> studs above the lobby.
function Sky.Studs(metres: number): number
	if metres <= 0 then
		return 0
	end
	local layer = Layers.At(math.max(metres - 0.01, 0))
	local lo, hi = Sky.Band(layer.Index)
	local t = math.clamp((metres - layer.Bottom) / (layer.Top - layer.Bottom), 0, 1)
	return lo + t * (hi - lo)
end

function Sky.StudsPerMetre(layer: number): number
	local lo, hi = Sky.Band(layer)
	local info = Layers.Get(layer)
	return (hi - lo) / (info.Top - info.Bottom)
end

-- Flight speed in studs/s at height y, and how fast fuel burns (1 = one second per second).
function Sky.Speed(stats, y: number, boosting: boolean): (number, number)
	local layer = Sky.LayerAtStuds(math.max(y, 0))
	local natural = stats.Speed * Sky.StudsPerMetre(layer)
	local speed = math.clamp(natural, Sky.MinSpeed, Sky.MaxSpeed)
	local drain = math.clamp(speed / math.max(natural, 0.001), 0, Sky.MaxDrain)
	if boosting then
		speed *= Sky.BoostMult
	end
	return speed, drain
end

-- Where a barrier ceiling sits (studs) for a cap in metres.
function Sky.CeilingStuds(capMetres: number?): number
	if not capMetres then
		return math.huge
	end
	return Sky.Studs(capMetres)
end

-- Islands -------------------------------------------------------------------------------------

export type Island = {
	Id: string,
	Name: string,
	Layer: number,
	Theme: string,
	X: number,
	Y: number,
	Z: number,
	Radius: number,
	Secret: boolean,
	Seed: number,
}

Sky.Islands = Map.Islands :: { Island }
Sky.IslandById = {} :: { [string]: Island }
for _, island in Sky.Islands do
	Sky.IslandById[island.Id] = island
end

function Sky.IslandTop(island: Island): Vector3
	return Vector3.new(island.X, island.Y, island.Z)
end

-- The chest sits on the island's +X side (Blender keeps that spot clear).
function Sky.ChestSpot(island: Island): Vector3
	return Vector3.new(island.X + island.Radius * 0.35, island.Y, island.Z)
end

-- Pickups and hazards -------------------------------------------------------------------------

export type Pickup = { Id: number, Kind: string, Layer: number, Position: Vector3 }
export type Hazard = {
	Id: number,
	Kind: string,
	Layer: number,
	Center: Vector3,
	Radius: number,
	Speed: number, -- radians per second around the centre
	Phase: number,
	Bob: number,
}

local function lcg(seed: number)
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local function spotIn(rand, layer: number, margin: number): Vector3
	local lo, hi = Sky.Band(layer)
	local a = rand() * math.pi * 2
	-- more spots near the middle, where the pads are
	local r = (rand() ^ 0.8) * (Sky.MapRadius - 120)
	local y = lo + margin + rand() * (hi - lo - margin * 2)
	return Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
end

local pickups: { Pickup } = {}
local pickupById: { [number]: Pickup } = {}
local hazards: { Hazard } = {}
local hazardById: { [number]: Hazard } = {}

local function addPickup(kind: string, layer: number, position: Vector3)
	local id = #pickups + 1
	local p = { Id = id, Kind = kind, Layer = layer, Position = position }
	table.insert(pickups, p)
	pickupById[id] = p
end

for layer = 1, #bands do
	local rand = lcg(7000 + layer * 131)
	local lo, hi = Sky.Band(layer)
	local count = math.floor((hi - lo) / 700 * 110)
	for _ = 1, count do
		local roll = rand()
		local kind = if roll < 0.2 then "Fuel" elseif roll < 0.32 and layer >= 3 then "Dust" else "Coin"
		addPickup(kind, layer, spotIn(rand, layer, 30))
	end
	-- Boost ring trails: a curve of 6 rings going up.
	for _ = 1, 7 do
		local start = spotIn(rand, layer, 60)
		local heading = rand() * math.pi * 2
		local dir = Vector3.new(math.cos(heading), 0, math.sin(heading))
		for k = 0, 5 do
			local p = start + dir * (k * 22) + Vector3.new(0, k * 34, 0)
			if p.Y < hi - 20 then
				addPickup("Ring", layer, p)
			end
		end
	end
	for _ = 1, 3 do
		addPickup("Golden", layer, spotIn(rand, layer, 60))
	end
	-- Coins around every island so flying there pays.
	for _, island in Sky.Islands do
		if island.Layer == layer then
			for k = 1, 8 do
				local a = k / 8 * math.pi * 2
				local r = island.Radius + 18
				addPickup(
					"Coin",
					layer,
					Vector3.new(island.X + math.cos(a) * r, island.Y + 14, island.Z + math.sin(a) * r)
				)
			end
		end
	end

	local kinds = Layers.Get(layer).Hazards
	local hazardCount = 10 + layer * 2
	for _ = 1, hazardCount do
		local id = #hazards + 1
		local h = {
			Id = id,
			Kind = kinds[math.floor(rand() * #kinds) + 1],
			Layer = layer,
			Center = spotIn(rand, layer, 50),
			Radius = 25 + rand() * 90,
			Speed = (0.15 + rand() * 0.35) * (if rand() < 0.5 then -1 else 1),
			Phase = rand() * math.pi * 2,
			Bob = 4 + rand() * 10,
		}
		table.insert(hazards, h)
		hazardById[id] = h
	end
end

-- Launch column: coins straight above the pads so the very first flight finds some.
do
	local rand = lcg(4242)
	for _ = 1, 40 do
		local a = rand() * math.pi * 2
		local r = 70 + rand() * 120
		addPickup("Coin", 1, Vector3.new(math.cos(a) * r, 40 + rand() * 360, math.sin(a) * r))
	end
end

Sky.Pickups = pickups
Sky.PickupById = pickupById
Sky.Hazards = hazards
Sky.HazardById = hazardById

function Sky.HazardPosition(h: Hazard, t: number): Vector3
	local a = h.Phase + t * h.Speed
	return h.Center
		+ Vector3.new(math.cos(a) * h.Radius, math.sin(t * 1.3 + h.Phase) * h.Bob, math.sin(a) * h.Radius)
end

-- Hit radius of a hazard (studs), from its look size.
function Sky.HazardRadius(h: Hazard): number
	local look = Config.FlightLook.Hazards[h.Kind]
	return if look then look.Size * 0.55 * 2 else 6
end

Sky.PickupRadius = 9 -- how close the rocket must get (studs)

return Sky
