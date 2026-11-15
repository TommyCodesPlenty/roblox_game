--[[
	Pure scoring helpers for a match (no Roblox APIs).
	Round outcome is 1, 2 or "draw". Draws award no points.
]]

local MatchRules = {}

-- Applies a round outcome to the score table { [1]=wins, [2]=wins }.
function MatchRules.ApplyRound(score: { number }, outcome: number | string)
	if outcome == 1 or outcome == 2 then
		score[outcome] += 1
	end
end

-- Returns (isOver, matchOutcome) where matchOutcome is 1, 2 or "draw".
function MatchRules.CheckMatchEnd(score: { number }, roundsPlayed: number, rules)
	if score[1] >= rules.WinsToWinMatch then
		return true, 1
	elseif score[2] >= rules.WinsToWinMatch then
		return true, 2
	elseif roundsPlayed >= rules.MaxRounds then
		if score[1] > score[2] then
			return true, 1
		elseif score[2] > score[1] then
			return true, 2
		end
		return true, "draw"
	end
	return false, nil
end

return MatchRules
