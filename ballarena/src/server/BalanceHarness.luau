local H = {}
local Shared = game.ReplicatedStorage.BallArena
local Sim = require(Shared.Sim.CombatSim)
local Abilities = require(Shared.Sim.Abilities)
local Config = require(Shared.Config)
H.Ids = { "Default", "Heavy", "Gun", "Verity", "Zone", "CR6", "Tung" }
function H.Run(trials, seed, overrides)
	local defs = {}
	for id, d in Config.Balls do
		defs[id] = table.clone(d)
		if d.ability then
			defs[id].ability = table.clone(d.ability)
		end
	end
	if overrides then
		for id, changes in overrides do
			for k, v in changes do
				if k == "ability" then
					for a, b in v do
						defs[id].ability[a] = b
					end
				else
					defs[id][k] = v
				end
			end
		end
	end
	local report = { trials = trials, seed = seed, pairs = {}, overall = {} }
	for _, id in H.Ids do
		report.overall[id] = { wins = 0, losses = 0, draws = 0, time = 0, n = 0 }
	end
	for ia, idA in H.Ids do
		for ib = ia, #H.Ids do
			local idB = H.Ids[ib]
			local row = { a = idA, b = idB, wins = 0, losses = 0, draws = 0, time = 0 }
			for n = 1, trials do
				local rng = Random.new(seed + n * 7919 + ia * 101 + ib * 1009)
				local angleA = rng:NextNumber(-math.pi, math.pi)
				local angleB = rng:NextNumber(-math.pi, math.pi)
				-- Include near direct launches as well as full-circle directions.
				if n % 3 == 0 then
					angleA = rng:NextNumber(-0.6, 0.6)
					angleB = math.pi + rng:NextNumber(-0.6, 0.6)
				end
				local swap = n % 2 == 0
				local left = swap and idB or idA
				local right = swap and idA or idB
				local sim = Sim.new({
					combat = Config.Combat,
					abilities = Abilities,
					rng = rng,
					balls = {
						{ def = defs[left], dirX = math.cos(angleA), dirY = math.sin(angleA) },
						{ def = defs[right], dirX = math.cos(angleB), dirY = math.sin(angleB) },
					},
				})
				for step = 1, math.ceil(Config.Timing.Combat / Config.Combat.FixedStep) do
					sim:Step(Config.Combat.FixedStep)
					sim:DrainEvents()
					if sim.finished then
						break
					end
				end
				if not sim.finished then
					sim:ResolveTimeout()
				end
				local aSide = swap and 2 or 1
				local field = if sim.outcome == "draw"
					then "draws"
					elseif sim.outcome == aSide then "wins"
					else "losses"
				row[field] += 1
				row.time += sim.time
				for _, entry in
					{
						{ idA, field },
						{
							idB,
							if field == "wins" then "losses" elseif field == "losses" then "wins" else "draws",
						},
					}
				do
					local o = report.overall[entry[1]]
					local weight = if idA == idB then 0.5 else 1
					o[entry[2]] += weight
					o.n += weight
					o.time += sim.time * weight
				end
				if n % 8 == 0 then
					task.wait()
				end
			end
			row.avgDuration = row.time / trials
			table.insert(report.pairs, row)
		end
	end
	for _, o in report.overall do
		o.score = (o.wins + o.draws / 2) / o.n
		o.avgDuration = o.time / o.n
	end
	return report
end
return H
