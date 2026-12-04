--[[
	Number formatting for the UI: 1234 -> "1.23K", 5e12 -> "5.00T", metres -> "12.3 km".
]]

local Format = {}

local UNITS = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

function Format.Number(n: number): string
	if n ~= n then
		return "0"
	end
	local negative = n < 0
	n = math.abs(n)
	local i = 1
	while n >= 1000 and i < #UNITS do
		n /= 1000
		i += 1
	end
	local text
	if i == 1 then
		text = tostring(math.floor(n))
	elseif n >= 100 then
		text = string.format("%.0f%s", n, UNITS[i])
	elseif n >= 10 then
		text = string.format("%.1f%s", n, UNITS[i])
	else
		text = string.format("%.2f%s", n, UNITS[i])
	end
	return if negative then "-" .. text else text
end

function Format.Altitude(metres: number): string
	if metres < 1000 then
		return `{math.floor(metres)} m`
	elseif metres < 1e6 then
		return string.format("%.2f km", metres / 1000)
	end
	return string.format("%.2f Mm", metres / 1e6)
end

function Format.Time(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	if seconds >= 3600 then
		return string.format("%d:%02d:%02d", seconds // 3600, (seconds % 3600) // 60, seconds % 60)
	end
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

return Format
