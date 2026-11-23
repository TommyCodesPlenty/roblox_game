--[[
	Config: the only place game numbers live. Tuning after a playtest means editing
	files in this folder, never the services.
	Usage: local Config = require(ReplicatedStorage.Shared.Config)
]]

return table.freeze({
	Lobby = require(script.Lobby),
})
