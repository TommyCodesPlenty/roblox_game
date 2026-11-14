--[[
	RollService
	Server-only weighted rarity roll per layer (6 rarities + Secret), then size and mutation rolls, with the luck formula applied to Rare+ weights.

	Design doc sections: Catch list; Sizes, mutations and luck; Build plan week 1
	Design doc: https://claude.ai/artifact/7Tz5FH7x5PrTWbt6YkFV96

	STUB: not implemented yet. Keep Init/Start: the server bootstrap calls
	Init() on every module first, then Start().
]]

local RollService = {}

-- Set up state here. Do not talk to other modules yet.
function RollService.Init() end

-- Connect events and start loops here. Other modules are initialised by now.
function RollService.Start() end

return RollService
