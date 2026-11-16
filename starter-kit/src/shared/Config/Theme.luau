--[[
	Theme: the bright cartoon colour palette, as RGB 0-255. The world, the arenas and
	every menu read their colours from here, so changing one value restyles the game.
	Everything is SmoothPlastic: no dark or neon panels.
]]

return {
	-- World
	Grass = { 106, 214, 92 },
	GrassDark = { 78, 186, 78 },
	Sand = { 255, 226, 150 },
	Path = { 255, 240, 196 },
	Dirt = { 196, 140, 88 },
	Water = { 88, 208, 246 },
	Wood = { 214, 150, 86 },
	WoodDark = { 168, 108, 60 },
	Leaf = { 70, 196, 96 },
	LeafLight = { 136, 226, 104 },
	Cloud = { 255, 255, 255 },
	Stone = { 226, 232, 244 },
	-- Arena
	Field = { 236, 248, 255 }, -- the playfield background
	FieldLine = { 178, 214, 240 },
	-- Candy colours
	Red = { 255, 86, 96 },
	Orange = { 255, 160, 54 },
	Yellow = { 255, 221, 51 },
	Green = { 88, 214, 80 },
	Blue = { 56, 152, 255 },
	Purple = { 168, 110, 255 },
	Pink = { 255, 128, 196 },
	White = { 255, 255, 255 },
	-- Menus
	Outline = { 22, 30, 72 }, -- thick dark outlines on buttons, panels and text
	Panel = { 62, 150, 255 }, -- window background
	PanelDark = { 38, 108, 226 }, -- cards and quiet buttons inside a window
	PanelDeep = { 26, 78, 180 }, -- wells: bar tracks, list backgrounds
	Ink = { 255, 255, 255 }, -- text (always drawn with a dark outline)
	InkSoft = { 216, 236, 255 },
	Highlight = { 255, 221, 51 }, -- titles, numbers, selected things
	Action = { 88, 214, 80 }, -- the main button in a window
	Danger = { 255, 86, 96 },
	-- One frame colour per arena, repeating
	ArenaAccents = {
		{ 255, 86, 96 },
		{ 255, 160, 54 },
		{ 255, 221, 51 },
		{ 88, 214, 80 },
		{ 56, 152, 255 },
		{ 168, 110, 255 },
		{ 255, 128, 196 },
	},
}
