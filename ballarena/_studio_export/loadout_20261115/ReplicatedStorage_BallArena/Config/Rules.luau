--[[
	Match scoring rules.
]]

return table.freeze({
	WinsToWinMatch = 2, -- first to 2 round wins
	MaxRounds = 5, -- after 5 rounds compare round wins (draws give no points)
	OffersPerRound = 3, -- ball cards offered each round (fewer if the player owns fewer)
})
