--[[
	Daily goals: "finish 3 rounds", "win 2 matches"... reset every UTC day.
	Pure Luau; built from Ball Arena's shared/Daily.luau, now for any goal list.

	  local daily = Daily.new(Config.Daily.Goals)
	  local progress, reward = daily:Advance(data.daily[daily:Key()], { played = 1 })

	Goals: { { field = "played", target = 3, reward = 100, text = "Finish three rounds" } }
	A goal pays once per day: Advance only counts the thresholds crossed by this delta.
]]

export type Goal = { field: string, target: number, reward: number, text: string }

local Daily = {}
Daily.__index = Daily

function Daily.new(goals: { Goal })
	local fields = {}
	for _, goal in goals do
		fields[goal.field] = true
	end
	return setmetatable({ Goals = goals, Fields = fields }, Daily)
end

-- Day number since 1970 (UTC). Pass `now` in tests.
function Daily.Day(_self, now: number?): number
	return math.floor((now or os.time()) / 86400)
end

-- The key to store a day's progress under, e.g. data.daily["20408"].
function Daily.Key(self, now: number?): string
	return tostring(self:Day(now))
end

local function count(record, field): number
	local n = type(record) == "table" and record[field]
	return if type(n) == "number" and n >= 0 and n < math.huge then math.floor(n) else 0
end

-- Returns (newProgress, rewardEarnedNow).
function Daily.Advance(self, previous, delta)
	local nextProgress = {}
	for field in self.Fields do
		nextProgress[field] = count(previous, field) + count(delta, field)
	end
	local reward = 0
	for _, goal in self.Goals do
		if count(previous, goal.field) < goal.target and nextProgress[goal.field] >= goal.target then
			reward += goal.reward
		end
	end
	return nextProgress, reward
end

-- For UI: each goal with its current count and whether it is done.
function Daily.Status(self, progress)
	local list = {}
	for i, goal in self.Goals do
		local have = count(progress, goal.field)
		list[i] = {
			text = goal.text,
			reward = goal.reward,
			have = math.min(have, goal.target),
			target = goal.target,
			done = have >= goal.target,
		}
	end
	return list
end

return Daily
