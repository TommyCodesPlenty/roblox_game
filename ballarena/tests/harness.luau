--[[
	A small fake Roblox for running Ball Arena's real server and client scripts in Lune.

	It loads the place file built by Rojo (BallArena.rbxl), runs ModuleScripts from their
	Source, and replaces the engine parts Lune doesn't have (players, characters, remotes,
	Heartbeat, DataStores, input) with simple fakes. Instances, properties, Enums and
	datatypes are Lune's real implementations, so a misspelled property name or a wrong
	value type in our code throws here just like in Studio.

	This does NOT replace testing in Studio: no physics, rendering, real networking or
	real input. It catches script errors and checks the server's game flow end to end.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Harness = {}

local Instance = roblox.Instance

---------------------------------------------------------------------------
-- Signals
---------------------------------------------------------------------------

local Signal = {}
Signal.__index = Signal
function Signal.new()
	return setmetatable({ handlers = {} }, Signal)
end
function Signal:Connect(fn)
	local handlers = self.handlers
	table.insert(handlers, fn)
	return {
		Disconnect = function()
			local i = table.find(handlers, fn)
			if i then
				table.remove(handlers, i)
			end
		end,
	}
end
function Signal:Fire(...)
	for _, fn in table.clone(self.handlers) do
		fn(...)
	end
end
function Signal:Wait()
	local thread = coroutine.running()
	local conn
	conn = self:Connect(function(...)
		conn.Disconnect()
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end
Harness.Signal = Signal

---------------------------------------------------------------------------
-- Shared engine fakes (one per world)
---------------------------------------------------------------------------

local implemented = false

function Harness.newWorld(opts)
	opts = opts or {}
	local world = {
		clock = 1000,
		log = {}, -- remote traffic: { dir, remote, player, args }
		remoteSignals = {}, -- [remoteName] = { OnServerEvent = Signal, OnClientEvent = Signal }
		heartbeat = Signal.new(),
		renderStepped = Signal.new(),
		bindToClose = {},
		players = {},
		playerAdded = Signal.new(),
		playerRemoving = Signal.new(),
		warnings = {},
		invokeHandlers = {}, -- [remoteFunctionName] = the server's OnServerInvoke
		soundsPlayed = {}, -- names of sounds played with SoundService:PlayLocalSound
		dataStore = opts.dataStore, -- fake store table or nil (= DataStores unavailable)
	}

	local place = roblox.deserializePlace(fs.readFile(opts.placePath or "BallArena.rbxl"))
	world.place = place
	local workspace = place:GetService("Workspace")
	world.workspace = workspace

	if not implemented then
		implemented = true
		-- Engine methods/properties Lune doesn't implement
		roblox.implementMethod("Instance", "WaitForChild", function(self, name, timeout)
			local child = self:FindFirstChild(name)
			if not child and timeout then
				return nil -- like Roblox: a timed-out wait gives nil
			end
			if not child then
				error(`WaitForChild: {name} not found under {self:GetFullName()}`)
			end
			return child
		end)
		-- Change signals exist but never fire by themselves here (no engine to fire them)
		local changeSignals = {}
		local function changeSignal(self, kind, name)
			local key = `{self:GetFullName()}|{kind}|{name}`
			changeSignals[key] = changeSignals[key] or Signal.new()
			return changeSignals[key]
		end
		Harness.changeSignal = changeSignal
		roblox.implementMethod("Instance", "GetPropertyChangedSignal", function(self, name)
			return changeSignal(self, "property", name)
		end)
		roblox.implementMethod("Instance", "GetAttributeChangedSignal", function(self, name)
			return changeSignal(self, "attribute", name)
		end)
		for _, event in { "ChildAdded", "ChildRemoved" } do
			roblox.implementProperty("Instance", event, function(self)
				return changeSignal(self, "event", event)
			end)
		end
		roblox.implementMethod("Sound", "Play", function(self)
			table.insert(Harness.current.soundsPlayed, self.Name)
		end)
		roblox.implementMethod("Sound", "Stop", function() end)
		roblox.implementProperty("BindableEvent", "Event", function(self)
			return changeSignal(self, "event", "Event")
		end)
		roblox.implementMethod("BindableEvent", "Fire", function(self, ...)
			changeSignal(self, "event", "Event"):Fire(...)
		end)
		roblox.implementMethod("SoundService", "PlayLocalSound", function(_, sound)
			table.insert(Harness.current.soundsPlayed, sound.Name)
		end)
		for _, className in { "Part", "SpawnLocation" } do
			roblox.implementProperty(className, "Position", function(self)
				return self.CFrame.Position
			end, function(self, value)
				self.CFrame = roblox.CFrame.new(value) * self.CFrame.Rotation
			end)
			roblox.implementProperty(className, "AssemblyLinearVelocity", function()
				return roblox.Vector3.zero
			end, function() end)
		end
		roblox.implementMethod("Model", "PivotTo", function(self, cf)
			local root = self:FindFirstChild("HumanoidRootPart")
			if root then
				root.CFrame = cf
				root.Position = cf.Position -- Lune stores Position separately from CFrame
			end
		end)
		roblox.implementMethod("Workspace", "GetServerTimeNow", function()
			return Harness.current.clock
		end)
		for _, className in { "RemoteEvent", "UnreliableRemoteEvent" } do
			local function sig(remote)
				local w = Harness.current
				local entry = w.remoteSignals[remote.Name]
				if not entry then
					entry = { OnServerEvent = Signal.new(), OnClientEvent = Signal.new() }
					w.remoteSignals[remote.Name] = entry
				end
				return entry
			end
			roblox.implementProperty(className, "OnServerEvent", function(self)
				return sig(self).OnServerEvent
			end)
			roblox.implementProperty(className, "OnClientEvent", function(self)
				return sig(self).OnClientEvent
			end)
			roblox.implementMethod(className, "FireClient", function(self, player, ...)
				table.insert(Harness.current.log, { "toClient", self.Name, player, table.pack(...) })
				if Harness.current.onFireClient then
					Harness.current.onFireClient(self.Name, player, ...)
				end
			end)
			roblox.implementMethod(className, "FireAllClients", function(self, ...)
				table.insert(Harness.current.log, { "toAll", self.Name, nil, table.pack(...) })
				if Harness.current.onFireAll then
					Harness.current.onFireAll(self.Name, ...)
				end
			end)
			roblox.implementMethod(className, "FireServer", function(self, ...)
				local w = Harness.current
				sig(self).OnServerEvent:Fire(w.localPlayer, ...)
			end)
		end
		-- RemoteFunctions: the server's handler is kept per world; a client call runs it directly
		roblox.implementProperty("RemoteFunction", "OnServerInvoke", function(self)
			return Harness.current.invokeHandlers[self.Name]
		end, function(self, fn)
			Harness.current.invokeHandlers[self.Name] = fn
		end)
		roblox.implementMethod("RemoteFunction", "InvokeServer", function(self, ...)
			local w = Harness.current
			local handler = w.invokeHandlers[self.Name]
			if w.onInvokeServer then
				return w.onInvokeServer(self.Name, ...)
			end
			assert(handler, "no OnServerInvoke for " .. self.Name)
			return handler(w.localPlayer, ...)
		end)
	end
	Harness.current = world

	-- Players service fake
	local Players = {
		PlayerAdded = world.playerAdded,
		PlayerRemoving = world.playerRemoving,
		LocalPlayer = nil,
	}
	function Players:GetUserThumbnailAsync(userId)
		return `rbxthumb://type=AvatarHeadShot&id={userId}&w=150&h=150`
	end
	function Players:GetPlayers()
		local list = {}
		for _, p in world.players do
			if p.Parent == Players then
				table.insert(list, p)
			end
		end
		return list
	end
	world.Players = Players

	local RunService = {
		Heartbeat = world.heartbeat,
		RenderStepped = world.renderStepped,
		isServer = true,
	}
	function RunService:IsServer()
		return self.isServer
	end
	function RunService:IsClient()
		return not self.isServer
	end
	function RunService:IsStudio()
		return true
	end
	function RunService:BindToRenderStep(_name, _priority, fn)
		world.renderStepped:Connect(fn)
	end
	function RunService:UnbindFromRenderStep() end
	world.RunService = RunService

	local DataStoreService = {}
	function DataStoreService:GetDataStore(_name)
		if not world.dataStore then
			error("You must publish this place to the web to access DataStore.")
		end
		return world.dataStore
	end

	local TweenService = {}
	function TweenService:Create()
		return { Play = function() end }
	end

	local UserInputService = {
		InputBegan = Signal.new(),
		InputChanged = Signal.new(),
		InputEnded = Signal.new(),
		TouchEnabled = opts.touch or false,
		MouseEnabled = not opts.touch,
	}
	function UserInputService:GetPropertyChangedSignal()
		return Signal.new()
	end
	function UserInputService:GetMouseLocation()
		return roblox.Vector2.new(400, 300)
	end

	local GuiService = {}
	function GuiService:GetGuiInset()
		return roblox.Vector2.new(0, 36), roblox.Vector2.zero
	end

	local HttpService = {}
	function HttpService:JSONEncode(value)
		return serde.encode("json", value)
	end
	function HttpService:JSONDecode(text)
		return serde.decode("json", text)
	end
	local guids = 0
	function HttpService:GenerateGUID()
		guids += 1
		return string.format("00000000-0000-0000-0000-%012d", guids)
	end

	local ProximityPromptService = { PromptTriggered = Signal.new() }
	local Debris = {}
	function Debris:AddItem() end

	local fakes = {
		HttpService = HttpService,
		ProximityPromptService = ProximityPromptService,
		Debris = Debris,
		Players = Players,
		RunService = RunService,
		DataStoreService = DataStoreService,
		TweenService = TweenService,
		UserInputService = UserInputService,
		GuiService = GuiService,
	}
	world.fakes = fakes

	local game = {}
	function game:GetService(name)
		return fakes[name] or place:GetService(name)
	end
	-- game.ReplicatedStorage, game.Workspace, ... work like GetService
	setmetatable(game, {
		__index = function(_, name)
			local ok, service = pcall(function()
				return fakes[name] or place:GetService(name)
			end)
			return if ok then service else nil
		end,
	})
	function game:BindToClose(fn)
		table.insert(world.bindToClose, fn)
	end
	world.game = game

	-- Our Random (Lune has none). Seeded for repeatable runs.
	local seed = opts.seed or 12345
	local Random = {}
	function Random.new()
		local r = { s = seed }
		seed += 1
		function r:NextNumber()
			self.s = (self.s * 1103515245 + 12345) % 2147483648
			return self.s / 2147483648
		end
		function r:NextInteger(a, b)
			return a + math.floor(self:NextNumber() * (b - a + 1))
		end
		return r
	end

	-- Lune has no layout engine, so new GUI objects get a fake on-screen size
	local WorldInstance = {
		new = function(className, parent)
			local inst = Instance.new(className)
			if inst:IsA("GuiObject") then
				inst.AbsolutePosition = roblox.Vector2.new(500, 600)
				inst.AbsoluteSize = roblox.Vector2.new(200, 60)
			elseif inst:IsA("LayerCollector") then
				inst.AbsoluteSize = roblox.Vector2.new(1280, 720)
			end
			if parent then
				inst.Parent = parent
			end
			return inst
		end,
	}

	local cache = {}
	local function env(scriptInstance)
		return {
			game = game,
			workspace = workspace,
			script = scriptInstance,
			require = function(target)
				return world.require(target)
			end,
			Instance = WorldInstance,
			ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
			Vector3 = roblox.Vector3,
			Vector2 = roblox.Vector2,
			CFrame = roblox.CFrame,
			Color3 = roblox.Color3,
			UDim = roblox.UDim,
			UDim2 = roblox.UDim2,
			Enum = roblox.Enum,
			TweenInfo = {
				new = function()
					return {}
				end,
			},
			ColorSequence = roblox.ColorSequence,
			NumberSequence = roblox.NumberSequence,
			NumberRange = roblox.NumberRange,
			Random = Random,
			task = task,
			warn = function(...)
				local parts = {}
				for i = 1, select("#", ...) do
					parts[i] = tostring(select(i, ...))
				end
				table.insert(world.warnings, table.concat(parts, " "))
				if opts.printWarnings then
					print("WARN", ...)
				end
			end,
			print = function(...)
				if opts.printOutput then
					print(...)
				end
			end,
		}
	end

	function world.require(moduleScript)
		local cacheKey = moduleScript:GetFullName()
		local cached = cache[cacheKey]
		if cached ~= nil then
			return cached
		end
		assert(moduleScript.ClassName == "ModuleScript", `require of non-module {moduleScript}`)
		local fn = luau.load(moduleScript.Source, {
			debugName = moduleScript:GetFullName(),
			environment = env(moduleScript),
		})
		local result = fn()
		cache[cacheKey] = result
		return result
	end

	function world.runScript(scriptInstance)
		local fn = luau.load(scriptInstance.Source, {
			debugName = scriptInstance:GetFullName(),
			environment = env(scriptInstance),
		})
		fn()
	end

	-- Steps fake time forward, firing Heartbeat every `frame` seconds.
	function world.advance(seconds, frame)
		frame = frame or (1 / 60)
		local steps = math.floor(seconds / frame + 0.5)
		for _ = 1, steps do
			world.clock += frame
			world.heartbeat:Fire(frame)
		end
	end

	-- Fake player with a simple character (HumanoidRootPart + Humanoid).
	function world.addPlayer(name, userId, spawnAt)
		local attributes = {}
		local player = {
			Name = name,
			DisplayName = name,
			UserId = userId,
			Parent = Players,
			CharacterAdded = Signal.new(),
		}
		local attributeSignals = {}
		function player:SetAttribute(k, v)
			local old = attributes[k]
			attributes[k] = v
			if old ~= v and attributeSignals[k] then
				attributeSignals[k]:Fire()
			end
		end
		function player:GetAttributeChangedSignal(k)
			attributeSignals[k] = attributeSignals[k] or Signal.new()
			return attributeSignals[k]
		end
		function player:FindFirstChild()
			return nil
		end
		player.CharacterRemoving = Signal.new()
		function player:GetAttribute(k)
			return attributes[k]
		end
		function player:WaitForChild(name2)
			if name2 == "PlayerGui" then
				return player.PlayerGui
			end
			error("no " .. name2)
		end
		player.PlayerGui = Instance.new("Folder")
		function player:LoadCharacter()
			if player.Character then
				player.Character:Destroy()
			end
			local character = Instance.new("Model")
			character.Name = name
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.Size = roblox.Vector3.new(2, 2, 1)
			root.CFrame = roblox.CFrame.new(spawnAt or roblox.Vector3.new(0, 3, 10))
			root.Position = root.CFrame.Position
			root.Parent = character
			local humanoid = Instance.new("Humanoid")
			humanoid.Health = 100
			humanoid.WalkSpeed = 16
			humanoid.JumpPower = 50
			humanoid.JumpHeight = 7.2
			humanoid.AutoRotate = true
			humanoid.Parent = character
			character.PrimaryPart = root
			character.Parent = workspace
			player.Character = character
			player.CharacterAdded:Fire(character)
			return character
		end
		table.insert(world.players, player)
		world.playerAdded:Fire(player)
		player:LoadCharacter()
		return player
	end

	function world.removePlayer(player)
		world.playerRemoving:Fire(player)
		player.Parent = nil
		if player.Character then
			player.Character:Destroy()
			player.Character = nil
		end
	end

	function world.moveTo(player, worldPos)
		local root = player.Character:FindFirstChild("HumanoidRootPart")
		root.CFrame = roblox.CFrame.new(worldPos)
		root.Position = worldPos
	end

	-- Lune keeps a part's Position separate from its CFrame and gives it no default, so
	-- scripts that read part.Position need it filled in after the world is built.
	function world.syncPositions(rootInstance)
		for _, d in rootInstance:GetDescendants() do
			if d:IsA("BasePart") then
				d.Position = d.CFrame.Position
			end
		end
	end

	-- Messages a player received on a remote, oldest first
	function world.received(player, remoteName)
		local out = {}
		for _, e in world.log do
			if
				(e[1] == "toClient" and e[3] == player and e[2] == remoteName)
				or (e[1] == "toAll" and e[2] == remoteName)
			then
				table.insert(out, e[4])
			end
		end
		return out
	end

	function world.lastState(player)
		local list = world.received(player, "MatchState")
		local last = list[#list]
		return last and last[1]
	end

	function world.request(player, ...)
		world.remoteSignals.Request.OnServerEvent:Fire(player, ...)
	end

	return world
end

-- In-memory DataStore with optional failure injection.
function Harness.fakeDataStore()
	local store = { data = {}, failGets = 0, failUpdates = 0, gets = 0, updates = 0 }
	function store:GetAsync(key)
		self.gets += 1
		if self.failGets > 0 then
			self.failGets -= 1
			error("simulated GetAsync failure")
		end
		local v = self.data[key]
		return v and table.clone(v)
	end
	function store:UpdateAsync(key, fn)
		self.updates += 1
		if self.failUpdates > 0 then
			self.failUpdates -= 1
			error("simulated UpdateAsync failure")
		end
		local old = self.data[key]
		local new = fn(old and table.clone(old))
		if new ~= nil then
			self.data[key] = new
		end
		return new
	end
	return store
end

return Harness
