-- Loads every ModuleScript in Services: first all Init() (set-up, no yielding),
-- then all Start() (connect events, start loops). Add a service by adding a file.
local services = {}
for _, module in script.Parent.Services:GetChildren() do
	if module:IsA("ModuleScript") then
		services[module.Name] = require(module)
	end
end
for name, service in services do
	if service.Init then
		debug.setmemorycategory(name)
		service.Init()
	end
end
for name, service in services do
	if service.Start then
		task.spawn(function()
			debug.setmemorycategory(name)
			service.Start()
		end)
	end
end
print("[Server] started", #script.Parent.Services:GetChildren(), "services")
