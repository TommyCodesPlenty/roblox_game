--[[
	Analytics
	Thin wrapper around Roblox AnalyticsService so every system logs events the same way (funnels, economy, custom events).

	Design doc sections: Analytics
	Design doc: https://claude.ai/artifact/7Tz5FH7x5PrTWbt6YkFV96

	STUB: not implemented yet. Keep Init/Start: the server bootstrap calls
	Init() on every module first, then Start().
]]

local Analytics = {}

-- Set up state here. Do not talk to other modules yet.
function Analytics.Init() end

-- Connect events and start loops here. Other modules are initialised by now.
function Analytics.Start() end

return Analytics
