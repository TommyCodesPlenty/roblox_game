--[[
	ThrowController
	Hold to charge, ping-pong meter (1/s), Perfect band and hot spots, release -> sends the throw request. Plays the throw animation.

	Design doc sections: Core loop; Skill and engagement
	Design doc: https://claude.ai/artifact/7Tz5FH7x5PrTWbt6YkFV96

	STUB: not implemented yet. Keep Init/Start: the client bootstrap calls
	Init() on every module first, then Start().
]]

local ThrowController = {}

-- Set up state here. Do not talk to other modules yet.
function ThrowController.Init() end

-- Connect events and start loops here. Other modules are initialised by now.
function ThrowController.Start() end

return ThrowController
