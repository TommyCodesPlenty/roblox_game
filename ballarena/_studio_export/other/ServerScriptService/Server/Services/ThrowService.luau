--[[
	ThrowService
	Validates every throw from the client: charge %, Perfect window, hot spot hit, rate limit. Computes final Power -> layer/band and starts the 3 s net flight.

	Design doc sections: Core loop; Anti-exploit; Skill and engagement (hot spots); Build plan week 1
	Design doc: https://claude.ai/artifact/7Tz5FH7x5PrTWbt6YkFV96

	STUB: not implemented yet. Keep Init/Start: the server bootstrap calls
	Init() on every module first, then Start().
]]

local ThrowService = {}

-- Set up state here. Do not talk to other modules yet.
function ThrowService.Init() end

-- Connect events and start loops here. Other modules are initialised by now.
function ThrowService.Start() end

return ThrowService
