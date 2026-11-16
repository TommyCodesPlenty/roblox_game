--[[
	Saved player data. Every new player starts with a copy of Template; existing players
	get any new fields added automatically (ProfileStore's Reconcile), so you can add
	fields here at any time. Never rename or remove a field from a live game without
	a migration.
]]

return {
	-- Change the store name to wipe everyone's data (e.g. before launch).
	StoreName = "PlayerData_v1",
	-- In Studio, play with throwaway data (no API access or published place needed).
	MockInStudio = true,

	Template = {
		Coins = 0,
		Wins = 0,
		Played = 0,
		items = {}, -- { [itemId] = count }
		bag = {}, -- equipped item ids, one per slot
		daily = {}, -- { [dayKey] = { played = n, won = n } }
	},

	-- Copied to Player attributes so clients (and leaderstats) can read them.
	-- Numbers and strings as they are; tables as JSON.
	Replicate = { "Coins", "Wins", "Played", "items", "bag", "daily" },
	Leaderstats = { "Coins", "Wins" },
}
