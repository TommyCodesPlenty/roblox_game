--[[
	Shop: pure purchase rules for anything bought with in-game currency.
	The server calls Shop.Buy on the player's saved data; the client calls Shop.Check
	only to grey out buttons. Never trust the client for prices.

	Catalogue (Config/Shop.luau):
	  { [itemId] = { name = "Speed Coil", price = 250, currency = "Coins",
	                 unique = true,        -- can only own one
	                 max = 99 } }          -- or a stack limit

	Data needs: data[currency] (number) and data.items ({ [itemId] = count }).
]]

local Shop = {}

function Shop.Check(catalogue, data, itemId: any): (boolean, string?)
	if type(itemId) ~= "string" then
		return false, "Unknown item."
	end
	local item = catalogue[itemId]
	if not item then
		return false, "Unknown item."
	end
	local currency = item.currency or "Coins"
	local owned = (data.items and data.items[itemId]) or 0
	if item.unique and owned > 0 then
		return false, "Already owned."
	end
	if item.max and owned >= item.max then
		return false, "You can't carry more."
	end
	if (data[currency] or 0) < item.price then
		return false, `Not enough {currency}.`
	end
	return true
end

-- Changes `data` in place. Returns (ok, reasonOrNil).
function Shop.Buy(catalogue, data, itemId: any): (boolean, string?)
	local ok, reason = Shop.Check(catalogue, data, itemId)
	if not ok then
		return false, reason
	end
	local item = catalogue[itemId]
	local currency = item.currency or "Coins"
	data[currency] -= item.price
	data.items = data.items or {}
	data.items[itemId] = (data.items[itemId] or 0) + 1
	return true
end

-- Items sorted by price, then name, for building a shop window.
function Shop.List(catalogue): { any }
	local list = {}
	for id, item in catalogue do
		table.insert(list, { id = id, name = item.name or id, price = item.price, item = item })
	end
	table.sort(list, function(a, b)
		if a.price ~= b.price then
			return a.price < b.price
		end
		return a.name < b.name
	end)
	return list
end

return table.freeze(Shop)
