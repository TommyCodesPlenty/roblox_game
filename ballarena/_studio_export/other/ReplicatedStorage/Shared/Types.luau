--[[
	Types shared by server and client. Fill in as systems are built.
]]

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic" | "Secret"

-- Inventory key format from the design doc: "catchId|size|mutation"
export type CatchKey = string

return {}
