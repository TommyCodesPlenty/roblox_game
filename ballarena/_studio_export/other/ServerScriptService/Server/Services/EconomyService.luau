--[[
	EconomyService
	Passive income from the display case, cash in/out, offline earnings (25%). The only place cash changes.

	Design doc sections: Economy curve
	Design doc: https://claude.ai/artifact/7Tz5FH7x5PrTWbt6YkFV96

	STUB: not implemented yet. Keep Init/Start: the server bootstrap calls
	Init() on every module first, then Start().
]]

local EconomyService = {}

-- Set up state here. Do not talk to other modules yet.
function EconomyService.Init() end

-- Connect events and start loops here. Other modules are initialised by now.
function EconomyService.Start() end

return EconomyService
