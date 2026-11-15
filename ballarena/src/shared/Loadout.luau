-- Shared pure validation; empty slots are explicit strings for stable JSON and replication.
local L = { Size = 3 }
function L.Validate(slots, counts, balls, fill, starters)
	local result = { "", "", "" }
	local seen = {}
	if type(slots) == "table" then
		for i = 1, 3 do
			local id = slots[i]
			if type(id) == "string" and balls[id] and (counts[id] or 0) > 0 and not seen[id] then
				result[i] = id
				seen[id] = true
			end
		end
	end
	if fill then
		local candidates = {}
		for _, id in starters or {} do
			table.insert(candidates, id)
		end
		local rest = {}
		for id, count in counts do
			if type(id) == "string" and count > 0 and balls[id] then
				table.insert(rest, id)
			end
		end
		table.sort(rest)
		for _, id in rest do
			table.insert(candidates, id)
		end
		for _, id in candidates do
			if balls[id] and (counts[id] or 0) > 0 and not seen[id] then
				for i = 1, 3 do
					if result[i] == "" then
						result[i] = id
						seen[id] = true
						break
					end
				end
			end
		end
	end
	return result
end
function L.Count(slots)
	local n = 0
	for i = 1, 3 do
		if type(slots[i]) == "string" and slots[i] ~= "" then
			n += 1
		end
	end
	return n
end
function L.Equal(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for _, t in { a, b } do
		for k in t do
			if type(k) ~= "number" or k % 1 ~= 0 or k < 1 or k > 3 then
				return false
			end
		end
	end
	for i = 1, 3 do
		if a[i] ~= b[i] then
			return false
		end
	end
	return true
end
function L.Change(slots, counts, balls, id, slot)
	if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > 3 then
		return nil, "Choose slot 1, 2 or 3."
	end
	if type(id) ~= "string" or #id > 64 then
		return nil, "Invalid ball."
	end
	if id ~= "" and (not balls[id] or (counts[id] or 0) <= 0) then
		return nil, "You can only equip an owned ball."
	end
	local result = L.Validate(slots, counts, balls, false)
	for i = 1, 3 do
		if i ~= slot and id ~= "" and result[i] == id then
			return nil, "That ball is already equipped."
		end
	end
	result[slot] = id
	return result
end
return table.freeze(L)
