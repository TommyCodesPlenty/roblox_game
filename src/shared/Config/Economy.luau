--[[
	Numbers for everything around the flights: rebirth, scans, auto-launch, offline earnings,
	daily streak, codes, sky events and gamepasses. Tuned with tools/sim-economy.luau.
]]

local Economy = {}

-- Rebirth: needs the barrier of layer RebirthLayer(rebirths) broken, i.e. that layer + 1 unlocked.
-- Cores = floor(CoreScale * (cash earned this run / CoreDivisor) ^ CorePower), at least 1.
Economy.Rebirth = {
	FirstLayer = 4, -- first rebirth: break the Thunderhead (layer 4)
	MaxLayer = 8,
	CoreDivisor = 1e6,
	CorePower = 0.15,
	CoreScale = 3,
	CashBonusPerCore = 0.03, -- every Core ever earned: +3% Cash, forever
}

function Economy.RebirthLayer(rebirths: number): number
	return math.min(Economy.Rebirth.FirstLayer + rebirths, Economy.Rebirth.MaxLayer)
end

function Economy.CoresFor(cashThisRun: number): number
	local R = Economy.Rebirth
	return math.max(1, math.floor(R.CoreScale * (math.max(cashThisRun, 0) / R.CoreDivisor) ^ R.CorePower))
end

-- Radar scans: cost scales with your best flight so they stay a real choice.
Economy.Scan = {
	UnlockLayer = 2,
	MinCost = 100,
	CostOfBestRun = 0.25, -- one scan costs 25% of your best flight's Cash this run
	Cooldown = 1.5,
}

-- Auto-launch: a flight every (FlightSeconds) that pays Efficiency of a bot-played run.
Economy.Auto = {
	BaseEfficiency = 0.45,
	PerLevel = 0.05,
	ExtraSecondsBetween = 4,
	BotPickupShare = 0.35,
}

-- Passive and offline Cash: share of your best flight per minute.
Economy.Passive = {
	OnlinePerMinute = 0.08,
	OfflinePerMinute = 0.05,
	OfflineCapHours = 8,
	MinAwayMinutes = 5,
}

-- Daily login streak: free scans, with a big day 7.
Economy.Daily = {
	{ Scans = 1 },
	{ Scans = 2 },
	{ Scans = 2, Boost = "Cash", Minutes = 10 },
	{ Scans = 3 },
	{ Scans = 3, Boost = "Luck", Minutes = 15 },
	{ Scans = 4 },
	{ Scans = 6, Boost = "Cash", Minutes = 30, Stardust = 50 },
}

-- Timed boosts (codes, daily rewards, dev products): multiplier while active.
Economy.Boosts = {
	Cash = 2,
	Luck = 2,
	Stardust = 2,
}

-- Codes: each player can redeem a code once.
Economy.Codes = {
	LIFTOFF = { Boost = "Luck", Minutes = 30, Text = "30 min of 2x relic luck!" },
	ROCKET = { Boost = "Cash", Minutes = 20, Text = "20 min of 2x Cash!" },
	STARDUST = { Stardust = 25, Text = "+25 Stardust!" },
}

-- Sky events: every Period seconds, Duration seconds of a server-wide bonus.
Economy.SkyEvents = {
	Period = 20 * 60,
	Duration = 3 * 60,
	List = {
		{
			Name = "Meteor Shower",
			Stat = "Stardust",
			Mult = 3,
			Text = "METEOR SHOWER! 3x Stardust for 3 minutes",
		},
		{ Name = "Golden Hour", Stat = "Cash", Mult = 2, Text = "GOLDEN HOUR! 2x Cash for 3 minutes" },
		{
			Name = "Aurora Night",
			Stat = "Luck",
			Mult = 3,
			Text = "AURORA NIGHT! 3x relic luck for 3 minutes",
		},
	},
}

-- Gamepasses: set Id to the real gamepass id after creating it on the Creator Dashboard.
-- With Id 0 the pass shows as "coming soon" in the Store and gives nothing.
Economy.Passes = {
	{
		Key = "ScanAnywhere",
		Id = 0,
		Price = 39,
		Name = "Pocket Radar",
		Desc = "Scan from anywhere with the HUD button",
	},
	{
		Key = "DoubleStardust",
		Id = 0,
		Price = 99,
		Name = "2x Stardust",
		Desc = "Double Stardust from flights",
	},
	{
		Key = "DoubleCash",
		Id = 0,
		Price = 249,
		Name = "2x Cash",
		Desc = "Double Cash from flights and passive income",
	},
	{ Key = "AutoLaunch", Id = 0, Price = 299, Name = "Auto-Launch", Desc = "Auto-launch from minute one" },
	{ Key = "UltraLucky", Id = 0, Price = 399, Name = "Ultra Lucky", Desc = "+50% relic luck" },
	{
		Key = "RelicMaster",
		Id = 0,
		Price = 599,
		Name = "Relic Master",
		Desc = "Scans roll twice, keep the rarer",
	},
	{ Key = "PrismaticHunter", Id = 0, Price = 749, Name = "Prismatic Hunter", Desc = "2x Prismatic chance" },
}

-- Global leaderboard (OrderedDataStore) refresh time.
Economy.LeaderboardRefresh = 120

return Economy
