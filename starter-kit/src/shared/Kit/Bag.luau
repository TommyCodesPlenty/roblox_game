--[[
	Bag: a fixed number of equip slots (Ball Arena's 3-ball loadout, now any size).
	Pure Luau. Empty slots are "" so the array stays the same length in JSON and
	replication.

	  owned = { [itemId] = count }     known = { [itemId] = definition }
	  Bag.Validate(slots, owned, known, size)       -> clean slots, drops bad/duplicate ids
	  Bag.Fill(slots, owned, known, size, starters) -> fills empty slots from what you own
	  Bag.Change(slots, owned, known, size, id, i)  -> new slots, or nil + reason
]]

local Bag = {}

local function isOwned(id, owned, known)
	return type(id) == "string" and id ~= "" and known[id] ~= nil and (owned[id] or 0) > 0
end

function Bag.Empty(size: number): { string }
	return table.create(size, "")
end

function Bag.Validate(slots, owned, known, size: number): { string }
	local result = Bag.Empty(size)
	local seen = {}
	if type(slots) == "table" then
		for i = 1, size do
			local id = slots[i]
			if isOwned(id, owned, known) and not seen[id] then
				result[i] = id
				seen[id] = true
			end
		end
	end
	return result
end

function Bag.Fill(slots, owned, known, size: number, starters: { string }?): { string }
	local result = Bag.Validate(slots, owned, known, size)
	local seen = {}
	for _, id in result do
		seen[id] = true
	end
	local candidates = table.clone(starters or {})
	local rest = {}
	for id in owned do
		table.insert(rest, id)
	end
	table.sort(rest)
	table.move(rest, 1, #rest, #candidates + 1, candidates)
	for _, id in candidates do
		if isOwned(id, owned, known) and not seen[id] then
			local free = table.find(result, "")
			if not free then
				break
			end
			result[free] = id
			seen[id] = true
		end
	end
	return result
end

function Bag.Count(slots): number
	local n = 0
	for _, id in slots do
		if id ~= "" then
			n += 1
		end
	end
	return n
end

function Bag.Change(slots, owned, known, size: number, id: any, slot: any): ({ string }?, string?)
	if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > size then
		return nil, `Choose a slot from 1 to {size}.`
	end
	if type(id) ~= "string" or #id > 64 then
		return nil, "Invalid item."
	end
	if id ~= "" and not isOwned(id, owned, known) then
		return nil, "You can only equip something you own."
	end
	local result = Bag.Validate(slots, owned, known, size)
	if id ~= "" then
		local other = table.find(result, id)
		if other and other ~= slot then
			return nil, "That is already equipped."
		end
	end
	result[slot] = id
	return result
end

return table.freeze(Bag)
