--[[
	All tuning numbers live in these modules. Shared by server and client.
]]

return table.freeze({
	Lobby = require(script.Lobby),
	Layers = require(script.Layers),
	Upgrades = require(script.Upgrades),
	Relics = require(script.Relics),
	Economy = require(script.Economy),
	FlightLook = require(script.FlightLook),
	SkyMap = require(script.SkyMap),
})
