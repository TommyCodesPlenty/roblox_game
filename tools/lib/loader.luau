--[[
	Lets Lune run our Roblox modules that use `require(script.Parent.X)`.
	Each module gets a fake `script` whose .Parent and children map to files under src/.

	Usage:
		local loader = require("./lib/loader")
		local Flight = loader.require("src/shared/Game/Flight.luau", { roblox globals... })
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local loader = {}

local cache: { [string]: any } = {}

-- Instance paths in the place and the src/ folders they come from (see default.project.json).
loader.instanceRoots = {
	["ReplicatedStorage.Shared"] = "src/shared",
	["ServerScriptService.Server"] = "src/server",
}
local baseEnv: { [string]: any } = {}

function loader.setGlobals(globals: { [string]: any })
	for key, value in globals do
		baseEnv[key] = value
	end
end

local function isDir(path: string): boolean
	return fs.isDir(path)
end

-- Resolves a virtual instance path ("src/shared/Game") to a module file.
local function moduleFile(path: string): string?
	if fs.isFile(path .. ".luau") then
		return path .. ".luau"
	end
	if fs.isFile(path .. ".json") then
		return path .. ".json"
	end
	if isDir(path) and fs.isFile(path .. "/init.luau") then
		return path .. "/init.luau"
	end
	return nil
end

local makeProxy

-- path: the instance's virtual path (directory or file without extension).
makeProxy = function(path: string)
	return setmetatable({ __path = path }, {
		__index = function(_, key)
			if key == "Parent" then
				local parent = string.match(path, "^(.*)/[^/]+$")
				return makeProxy(parent or "")
			end
			if key == "Name" then
				return string.match(path, "([^/]+)$")
			end
			return makeProxy(path .. "/" .. key)
		end,
	})
end

function loader.require(file: string): any
	if cache[file] ~= nil then
		return cache[file]
	end
	if string.sub(file, -5) == ".json" then
		cache[file] = require("@lune/serde").decode("json", fs.readFile(file))
		return cache[file]
	end
	-- The virtual path of this module: init.luau stands for its folder.
	local virtual = string.gsub(file, "%.luau$", "")
	virtual = string.gsub(virtual, "/init$", "")
	local env: { [string]: any } = {}
	for key, value in baseEnv do
		env[key] = value
	end
	env.script = makeProxy(virtual)
	env.require = function(target)
		if type(target) == "table" and rawget(target, "__path") then
			local resolved = moduleFile(rawget(target, "__path"))
			assert(resolved, `loader: no module at {rawget(target, "__path")}`)
			return loader.require(resolved)
		end
		if type(target) == "userdata" or type(target) == "table" then
			-- A real Instance from a place file: map its path to src/.
			local full = target:GetFullName()
			for prefix, dir in loader.instanceRoots do
				if string.sub(full, 1, #prefix) == prefix then
					local rest = string.gsub(string.sub(full, #prefix + 1), "%.", "/")
					local resolved = moduleFile(dir .. rest)
					assert(resolved, `loader: no module for {full}`)
					return loader.require(resolved)
				end
			end
			error(`loader: cannot map {full}`)
		end
		return require(target)
	end
	local chunk = luau.load(fs.readFile(file), { debugName = file, environment = env })
	local result = chunk()
	cache[file] = result
	return result
end

return loader
