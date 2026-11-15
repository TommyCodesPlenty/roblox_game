--[[
	Theme: the Neon Arcade colour palette, as RGB 0-255. The lobby, the arenas and the
	menus all read their colours from here, so changing one value restyles the game.
]]

return {
	Void = { 6, 9, 20 }, -- the darkest background
	Panel = { 13, 18, 48 }, -- floors and big surfaces
	PanelLight = { 26, 34, 78 }, -- raised trims
	Screen = { 8, 12, 30 }, -- the playfield
	Grid = { 30, 46, 110 }, -- lines on the playfield and the floor
	Cyan = { 25, 224, 255 }, -- main glow
	Magenta = { 255, 62, 165 }, -- second glow
	Gold = { 255, 210, 62 }, -- highlights and wins
	Violet = { 124, 92, 255 },
	Green = { 70, 235, 140 }, -- "free" pads and confirm buttons
	Ink = { 234, 242, 255 }, -- text
	InkSoft = { 150, 165, 205 }, -- secondary text
	-- One glow colour per arena, repeating
	ArenaAccents = {
		{ 25, 224, 255 },
		{ 255, 62, 165 },
		{ 255, 210, 62 },
		{ 124, 92, 255 },
		{ 70, 235, 140 },
	},
}
