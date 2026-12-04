--[[
	Client bootstrap.
	Requires every ModuleScript in Controllers, calls Init() on all of them, then Start().
	You should not need to edit this file: add a new module to Controllers and it is picked up.
]]

local folder = script.Parent:WaitForChild("Controllers")
local modules = {}

for _, child in folder:GetChildren() do
	if child:IsA("ModuleScript") then
		local ok, result = pcall(require, child)
		if ok then
			modules[child.Name] = result
		else
			warn(`[Client] failed to load {child.Name}: {result}`)
		end
	end
end

for name, module in modules do
	if type(module.Init) == "function" then
		local ok, err = pcall(module.Init)
		if not ok then
			warn(`[Client] {name}.Init failed: {err}`)
		end
	end
end

for name, module in modules do
	if type(module.Start) == "function" then
		task.spawn(function()
			local ok, err = pcall(module.Start)
			if not ok then
				warn(`[Client] {name}.Start failed: {err}`)
			end
		end)
	end
end

print(`[Client] Rocket Incremental client started with {#folder:GetChildren()} modules`)
