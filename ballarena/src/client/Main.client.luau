--[[
	Ball Arena client entry point. Starts each controller once, in order.
	StarterPlayerScripts keep running across respawns, so match state survives a reset.
]]

local controllers = script.Parent:WaitForChild("Controllers")
local order = {
	"State",
	"CameraController",
	"RenderController",
	"AimController",
	"UIController",
	"StoreController",
	"EconomyUI",
	"InventoryController",
}

for _, name in order do
	local ok, err = pcall(function()
		require(controllers:WaitForChild(name)).Start()
	end)
	if not ok then
		warn(`[BallArena] {name} failed to start: {err}`)
	end
end

print("[BallArena] client started")
