--[[
	EventService
	Server events every 12 min (UTC aligned), 2 min long: Golden Hour / layer events rotation, Saturday Sky Festival. Exposes the current event luck multiplier.

	Design doc sections: Server events
	Design doc: https://claude.ai/artifact/7Tz5FH7x5PrTWbt6YkFV96

	STUB: not implemented yet. Keep Init/Start: the server bootstrap calls
	Init() on every module first, then Start().
]]

local EventService = {}

-- Set up state here. Do not talk to other modules yet.
function EventService.Init() end

-- Connect events and start loops here. Other modules are initialised by now.
function EventService.Start() end

return EventService
