--[[
	Bakes the lobby into a place file, so it shows in Studio without pressing Play.

	Usage (from the repo root):
		rojo build default.project.json -o RocketIncremental.rbxl
		lune run tools/bake-lobby RocketIncremental.rbxl

	It runs LobbyBuilder.Init() against the place with Lune and saves the result.
	At runtime LobbyBuilder sees the saved Workspace.Lobby and uses it as it is.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local placePath = process.args[1] or "RocketIncremental.rbxl"
local game = roblox.deserializePlace(fs.readFile(placePath))

-- Roblox's Random is not in Lune; a small seeded stand-in is enough for cloud placement.
local Random = {}
function Random.new(seed: number)
	local state = (seed or 1) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	local rng = {}
	function rng.NextNumber(_self, min: number, max: number): number
		state = (state * 16807) % 2147483647
		local unit = (state - 1) / 2147483646
		return min + (max - min) * unit
	end
	return rng
end

local env: { [string]: any } = {}

local function loadModule(path: string, scriptRequire: (any) -> any): any
	env.require = scriptRequire
	local chunk = luau.load(fs.readFile(path), { debugName = path, environment = env })
	return chunk()
end

-- Shared.Config requires its child modules through `script.<Name>`.
local configScript = setmetatable({}, {
	__index = function(_, name)
		return name
	end,
})

for key, value in roblox do
	env[key] = value
end
env.game = game
env.workspace = game:GetService("Workspace")
env.Random = Random
env.print = print
env.warn = print
env.script = configScript

local lobbyConfig = loadModule("src/shared/Config/Lobby.luau", function() end)
local config = loadModule("src/shared/Config/init.luau", function(name)
	assert(name == "Lobby", `bake-lobby does not know config module {name}; add it here`)
	return lobbyConfig
end)

local builder = loadModule("src/server/Services/LobbyBuilder.luau", function()
	return config
end)
builder.Init()

fs.writeFile(placePath, roblox.serializePlace(game))
print(`Baked the lobby into {placePath}`)
