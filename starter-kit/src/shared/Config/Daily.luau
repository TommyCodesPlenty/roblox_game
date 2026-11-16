-- Daily goals. `field` is a counter the game adds to through DailyService.Record.
return {
	Goals = {
		{ field = "played", target = 1, reward = 50, text = "Finish a round" },
		{ field = "played", target = 3, reward = 100, text = "Finish three rounds" },
		{ field = "won", target = 2, reward = 150, text = "Win two rounds" },
	},
}
