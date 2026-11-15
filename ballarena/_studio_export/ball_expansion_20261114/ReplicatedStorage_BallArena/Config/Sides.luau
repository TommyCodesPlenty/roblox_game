--[[
	Side colours. The left player is always Blue and the right player always Red: their
	ball outline, their half of the playfield, and their HUD panel use this colour.
]]

return table.freeze({
	Colors = table.freeze({
		table.freeze({ 60, 150, 255 }), -- side 1 (left)
		table.freeze({ 255, 75, 85 }), -- side 2 (right)
	}),
	Names = table.freeze({ "Blue", "Red" }),
})
