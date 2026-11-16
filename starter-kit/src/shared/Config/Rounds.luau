-- The round loop: wait in the lobby, play a round, show results, repeat.
return {
	Enabled = true,
	MinPlayers = 1, -- set to 2 for multiplayer-only games
	Intermission = 15, -- seconds in the lobby before a round
	RoundLength = 60, -- seconds per round
	Results = 5, -- seconds on the results screen
	CoinsForPlaying = 10,
	CoinsForWinning = 40,
}
