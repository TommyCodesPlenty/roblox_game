--[[
	Phase lengths in seconds. Selection and aiming end early once both players confirm.
]]

return table.freeze({
	ReadyCountdown = 3, -- both pads filled -> match starts
	Selection = 12, -- pick a ball
	Aiming = 8, -- choose a launch direction
	LaunchCountdown = 3, -- 3, 2, 1, GO
	Combat = 60, -- max round length
	RoundResult = 4,
	MatchResult = 6,
})
