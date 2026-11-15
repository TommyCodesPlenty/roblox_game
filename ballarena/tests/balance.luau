--[[
	Balance report: every ball fights every other ball many times with random launch
	directions, using the real simulation and the real numbers in Config.

		lune run ballarena/tests/balance.luau            (40 fights per pair)
		lune run ballarena/tests/balance.luau 100        (more fights = steadier numbers)

	Read it like this:
	  score   share of fights won (a draw counts as half). 50% is perfectly fair.
	          Rarer balls may sit a little higher, but nothing should be near 0% or 100%.
	  time    average round length in seconds
	  aim     for shooters: share of shots that hit
	  worst / best   the matchup this ball loses / wins most
	It exits with an error if a ball is outside the limits at the bottom of this file,
	so run it after changing stats in Config/Balls.luau or Config/Combat.luau.
]]

local process = require("@lune/process")

local CombatSim = require("../src/shared/Sim/CombatSim")
local Config = {
	Balls = require("../src/shared/Config/Balls"),
	Combat = require("../src/shared/Config/Combat"),
	Timing = require("../src/shared/Config/Timing"),
}
local Abilities = {
	Gun = require("../src/shared/Sim/Abilities/Gun"),
	Verity = require("../src/shared/Sim/Abilities/Verity"),
	Zone = require("../src/shared/Sim/Abilities/Zone"),
	CR6 = require("../src/shared/Sim/Abilities/CR6"),
	Bat = require("../src/shared/Sim/Abilities/Bat"),
}

local TRIALS = tonumber(process.args[1]) or 40
local MIN_SCORE, MAX_SCORE = 0.3, 0.7 -- overall
local MIN_PAIR, MAX_PAIR = 0.1, 0.9 -- any single matchup
local MAX_AVG_TIME = 40 -- seconds

-- Minimal stand-in for Roblox's Random
local FakeRandom = {}
FakeRandom.__index = FakeRandom
function FakeRandom.new(seed)
	return setmetatable({ s = seed or 1 }, FakeRandom)
end
function FakeRandom:NextNumber(a, b)
	self.s = (self.s * 1103515245 + 12345) % 2147483648
	local u = self.s / 2147483648
	if a then
		return a + (b - a) * u
	end
	return u
end
function FakeRandom:NextInteger(a, b)
	return a + math.floor(self:NextNumber() * (b - a + 1))
end

local ids = {}
for id in Config.Balls do
	table.insert(ids, id)
end
table.sort(ids)

local stats = {}
for _, id in ids do
	stats[id] = { points = 0, n = 0, time = 0, shots = 0, hits = 0, pairs = {} }
end
local timeouts, fights = 0, 0
local steps = math.ceil(Config.Timing.Combat / Config.Combat.FixedStep)

for ia, idA in ids do
	for ib = ia + 1, #ids do
		local idB = ids[ib]
		local pointsA = 0
		for n = 1, TRIALS do
			local rng = FakeRandom.new(1000 + n * 7919 + ia * 101 + ib * 1009)
			for _ = 1, 5 do
				rng:NextNumber()
			end
			-- Two thirds of launches go anywhere; one third roughly at the opponent
			local angle1, angle2 = rng:NextNumber(-math.pi, math.pi), rng:NextNumber(-math.pi, math.pi)
			if n % 3 == 0 then
				angle1 = rng:NextNumber(-0.6, 0.6)
				angle2 = math.pi + rng:NextNumber(-0.6, 0.6)
			end
			local swap = n % 2 == 0
			local left, right = if swap then idB else idA, if swap then idA else idB
			local sim = CombatSim.new({
				combat = Config.Combat,
				abilities = Abilities,
				rng = rng,
				balls = {
					{ def = Config.Balls[left], dirX = math.cos(angle1), dirY = math.sin(angle1) },
					{ def = Config.Balls[right], dirX = math.cos(angle2), dirY = math.sin(angle2) },
				},
			})
			local sideId = { left, right }
			for _ = 1, steps do
				sim:Step(Config.Combat.FixedStep)
				for _, event in sim:DrainEvents() do
					if event.kind == "shot" then
						stats[sideId[event.side]].shots += 1
					elseif event.kind == "hit" and event.source == "projectile" then
						stats[sideId[3 - event.side]].hits += 1
					end
				end
				if sim.finished then
					break
				end
			end
			if not sim.finished then
				sim:ResolveTimeout()
				timeouts += 1
			end
			fights += 1
			local aSide = if swap then 2 else 1
			local a = if sim.outcome == "draw" then 0.5 elseif sim.outcome == aSide then 1 else 0
			pointsA += a
			for _, entry in { { idA, a }, { idB, 1 - a } } do
				local s = stats[entry[1]]
				s.points += entry[2]
				s.n += 1
				s.time += sim.time
			end
		end
		stats[idA].pairs[idB] = pointsA / TRIALS
		stats[idB].pairs[idA] = 1 - pointsA / TRIALS
	end
end

table.sort(ids, function(a, b)
	return stats[a].points / stats[a].n > stats[b].points / stats[b].n
end)
local problems = {}
print(
	string.format(
		"%-10s %-10s %6s %6s %5s   %-16s %-16s",
		"ball",
		"rarity",
		"score",
		"time",
		"aim",
		"worst matchup",
		"best matchup"
	)
)
local totalTime = 0
for _, id in ids do
	local s = stats[id]
	local score = s.points / s.n
	local worst, best
	for other, value in s.pairs do
		if not worst or value < s.pairs[worst] then
			worst = other
		end
		if not best or value > s.pairs[best] then
			best = other
		end
	end
	totalTime += s.time / s.n
	print(
		string.format(
			"%-10s %-10s %5.0f%% %5.1fs %5s   %-16s %-16s",
			id,
			Config.Balls[id].rarity,
			score * 100,
			s.time / s.n,
			if s.shots > 0 then string.format("%.0f%%", s.hits / s.shots * 100) else "-",
			string.format("%s %.0f%%", worst, s.pairs[worst] * 100),
			string.format("%s %.0f%%", best, s.pairs[best] * 100)
		)
	)
	if score < MIN_SCORE or score > MAX_SCORE then
		table.insert(problems, string.format("%s wins %.0f%% of its fights overall", id, score * 100))
	end
	if s.pairs[worst] < MIN_PAIR then
		table.insert(
			problems,
			string.format("%s only wins %.0f%% against %s", id, s.pairs[worst] * 100, worst)
		)
	end
	if s.pairs[best] > MAX_PAIR and s.pairs[best] < 1 - MIN_PAIR then
		table.insert(problems, string.format("%s wins %.0f%% against %s", id, s.pairs[best] * 100, best))
	end
end
local avgTime = totalTime / #ids
print(
	string.format(
		"\n%d fights, average round %.1fs, %.1f%% ended on the timer",
		fights,
		avgTime,
		timeouts / fights * 100
	)
)
if avgTime > MAX_AVG_TIME then
	table.insert(problems, string.format("rounds average %.1fs (limit %ds)", avgTime, MAX_AVG_TIME))
end
if #problems > 0 then
	print("\nOUT OF BALANCE:")
	for _, line in problems do
		print("  " .. line)
	end
	process.exit(1)
end
print("\nBalance is inside the limits.")
