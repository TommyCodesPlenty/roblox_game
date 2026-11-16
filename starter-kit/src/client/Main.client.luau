-- Loads every ModuleScript in Controllers, calls Init() on all, then Start() on all.
local controllers = {}
for _, module in script.Parent.Controllers:GetChildren() do
	if module:IsA("ModuleScript") then
		controllers[module.Name] = require(module)
	end
end
for _, controller in controllers do
	if controller.Init then
		controller.Init()
	end
end
for _, controller in controllers do
	if controller.Start then
		task.spawn(controller.Start)
	end
end
