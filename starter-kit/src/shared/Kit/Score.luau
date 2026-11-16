--[[
	Score: best-of-N match scoring (Ball Arena's MatchRules, now for any number of sides).
	Pure Luau.

	  local score = Score.new({ "Blue", "Red" })
	  Score.ApplyRound(score, "Blue")          -- or "draw"
	  local over, winner = Score.CheckEnd(score, roundsPlayed, { WinsNeeded = 2, MaxRounds = 5 })
	  -- winner is a side, "draw", or nil while the match goes on
]]

local Score = {}

function Score.new(sides: { string }): { [string]: number }
	local score = {}
	for _, side in sides do
		score[side] = 0
	end
	return score
end

function Score.ApplyRound(score, outcome: string)
	if score[outcome] ~= nil then
		score[outcome] += 1
	end
end

function Score.Leader(score): string?
	local best, bestSide, tie = -1, nil, false
	for side, wins in score do
		if wins > best then
			best, bestSide, tie = wins, side, false
		elseif wins == best then
			tie = true
		end
	end
	return if tie then nil else bestSide
end

function Score.CheckEnd(score, roundsPlayed: number, rules): (boolean, string?)
	for side, wins in score do
		if wins >= rules.WinsNeeded then
			return true, side
		end
	end
	if roundsPlayed >= rules.MaxRounds then
		return true, Score.Leader(score) or "draw"
	end
	return false, nil
end

return table.freeze(Score)
