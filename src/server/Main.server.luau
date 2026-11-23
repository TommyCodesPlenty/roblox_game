--[[
	Server bootstrap.
	Requires every ModuleScript in Services, calls Init() on all of them, then Start().
	You should not need to edit this file: add a new module to Services and it is picked up.
]]

local folder = script.Parent:WaitForChild("Services")
local modules = {}

for _, child in folder:GetChildren() do
	if child:IsA("ModuleScript") then
		local ok, result = pcall(require, child)
		if ok then
			modules[child.Name] = result
		else
			warn(`[Server] failed to load {child.Name}: {result}`)
		end
	end
end

for name, module in modules do
	if type(module.Init) == "function" then
		local ok, err = pcall(module.Init)
		if not ok then
			warn(`[Server] {name}.Init failed: {err}`)
		end
	end
end

for name, module in modules do
	if type(module.Start) == "function" then
		task.spawn(function()
			local ok, err = pcall(module.Start)
			if not ok then
				warn(`[Server] {name}.Start failed: {err}`)
			end
		end)
	end
end

print(`[Server] Rocket Incremental server started with {#folder:GetChildren()} modules`)
