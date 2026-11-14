--[[
	CameraFX
	Camera follow of the net, shake (respects 'reduce camera shake' setting), zoom on reveals.

	Design doc sections: Polish & Animation Spec
	Design doc: https://claude.ai/artifact/7Tz5FH7x5PrTWbt6YkFV96

	STUB: not implemented yet. Keep Init/Start: the client bootstrap calls
	Init() on every module first, then Start().
]]

local CameraFX = {}

-- Set up state here. Do not talk to other modules yet.
function CameraFX.Init() end

-- Connect events and start loops here. Other modules are initialised by now.
function CameraFX.Start() end

return CameraFX
