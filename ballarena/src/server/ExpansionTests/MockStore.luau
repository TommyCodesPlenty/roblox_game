local M = { records = {}, fail = false }
function M:GetAsync(key)
	if self.fail then
		error("load failure")
	end
	return self.records[key]
end
function M:UpdateAsync(key, fn)
	if self.delay then
		task.wait(self.delay)
	end
	if self.fail then
		error("save failure")
	end
	local r = fn(self.records[key])
	if r then
		self.records[key] = r
	end
	return r
end
return M
