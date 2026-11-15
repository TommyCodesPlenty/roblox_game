--[[
	Where the lobby and the 10 arenas are in the world. Server and client both
	use this, so they always agree on each arena's origin.

	Arena-local axes (same in every arena):
	  +X = right on screen, +Y = up, +Z = towards the camera / lobby.
	The playfield sits in the local X/Y plane at Z = 0, centred on the origin.
]]

local Combat = require(script.Parent.Combat)

local Layout = {}

Layout.ArenaCount = 10
Layout.ArenasPerRow = 5
Layout.ArenaSpacing = 92 -- studs between arena centres along a row
Layout.RowDistance = 70 -- studs from the lobby centre to each row of arenas
Layout.FieldBottomHeight = 6 -- studs from the floor to the bottom wall of a playfield

-- Arena-local positions (relative to the arena origin)
local floorY = -(Combat.FieldHeight / 2 + Layout.FieldBottomHeight)
Layout.FloorY = floorY
Layout.PadRadius = 4
Layout.PadPositions = table.freeze({
	Vector3.new(-9, floorY, 30),
	Vector3.new(9, floorY, 30),
})
-- Where participants stand during a match: beside the screen, out of the way
local besideField = Combat.FieldWidth / 2 + 8
Layout.ViewingPositions = table.freeze({
	Vector3.new(-besideField, floorY, 14),
	Vector3.new(besideField, floorY, 14),
})
-- Where participants are placed after a match: in the lobby, clear of the pads
Layout.ExitPositions = table.freeze({
	Vector3.new(-18, floorY, 46),
	Vector3.new(18, floorY, 46),
})
Layout.SignPosition = Vector3.new(0, Combat.FieldHeight / 2 + 6, -1)

-- Returns the world CFrame of arena `index` (1..ArenaCount).
function Layout.GetOrigin(index: number): CFrame
	local row = (index - 1) // Layout.ArenasPerRow -- 0 or 1
	local column = (index - 1) % Layout.ArenasPerRow -- 0..4
	local x = (column - (Layout.ArenasPerRow - 1) / 2) * Layout.ArenaSpacing
	local y = -floorY
	if row == 0 then
		-- North row, facing south (+Z) towards the lobby
		return CFrame.new(x, y, -Layout.RowDistance)
	else
		-- South row, turned around to face north towards the lobby
		return CFrame.new(-x, y, Layout.RowDistance) * CFrame.Angles(0, math.pi, 0)
	end
end

-- Arena-local X/Y (simulation space) -> world position
function Layout.ToWorld(origin: CFrame, x: number, y: number, z: number?): Vector3
	return origin:PointToWorldSpace(Vector3.new(x, y, z or 0))
end

return Layout
