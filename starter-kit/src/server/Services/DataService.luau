--[[
	DataService: loads, saves and shares each player's data with ProfileStore
	(session-locked, auto-saving, safe on shutdown). Clients read the fields listed in
	Config.Data.Replicate as Player attributes, and leaderstats show Config.Data.Leaderstats.

	  DataService.Get(player)              -> the data table, or nil while loading
	  DataService.Update(player, function(data) data.Coins += 10 end)
	  DataService.AddCoins(player, 10)
	  DataService.Loaded:Connect(function(player, data) end)
	  DataService.Changed:Connect(function(player, data) end)

	Always change data through Update so clients see the change.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Config = require(ReplicatedStorage.Shared.Config)

local DataService = {
	Loaded = Signal.new(),
	Changed = Signal.new(),
}

local store
local profiles: { [Player]: any } = {}

local function replicate(player: Player, data)
	for _, field in Config.Data.Replicate do
		local value = data[field]
		if type(value) == "table" then
			value = HttpService:JSONEncode(value)
		end
		player:SetAttribute(field, value)
	end
	local stats = player:FindFirstChild("leaderstats")
	if stats then
		for _, field in Config.Data.Leaderstats do
			local v = stats:FindFirstChild(field)
			if v then
				v.Value = data[field] or 0
			end
		end
	end
end

local function makeLeaderstats(player: Player)
	if #Config.Data.Leaderstats == 0 then
		return
	end
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	for _, field in Config.Data.Leaderstats do
		local v = Instance.new("IntValue")
		v.Name = field
		v.Parent = stats
	end
	stats.Parent = player
end

local function onPlayerAdded(player: Player)
	local profile = store:StartSessionAsync(`Player_{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if profile == nil then
		player:Kick("Your data couldn't load. Please rejoin.")
		return
	end
	profile:AddUserId(player.UserId) -- GDPR: lets Roblox erase this player's data on request
	profile:Reconcile() -- adds fields that are new in Config.Data.Template
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick("Your data was opened in another server. Please rejoin.")
	end)
	if player.Parent ~= Players then
		profile:EndSession()
		return
	end
	profiles[player] = profile
	makeLeaderstats(player)
	replicate(player, profile.Data)
	player:SetAttribute("DataLoaded", true)
	DataService.Loaded:Fire(player, profile.Data)
end

function DataService.Get(player: Player)
	local profile = profiles[player]
	return profile and profile.Data
end

-- Waits (up to `timeout` seconds) for the player's data. Returns nil if they left.
function DataService.Wait(player: Player, timeout: number?)
	local deadline = os.clock() + (timeout or 30)
	while not profiles[player] and player.Parent == Players and os.clock() < deadline do
		task.wait(0.1)
	end
	return DataService.Get(player)
end

function DataService.Update(player: Player, change: (any) -> ()): boolean
	local data = DataService.Get(player)
	if not data then
		return false
	end
	change(data)
	replicate(player, data)
	DataService.Changed:Fire(player, data)
	return true
end

function DataService.AddCoins(player: Player, amount: number): boolean
	return DataService.Update(player, function(data)
		data.Coins = math.max(0, (data.Coins or 0) + math.floor(amount))
	end)
end

function DataService.Init()
	store = ProfileStore.New(Config.Data.StoreName, Config.Data.Template)
	if RunService:IsStudio() and Config.Data.MockInStudio then
		store = store.Mock
		warn("[DataService] Studio: using throwaway data (Config.Data.MockInStudio)")
	end
end

function DataService.Start()
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		if profile then
			profiles[player] = nil
			profile:EndSession() -- saves and releases the session lock
		end
	end)
end

return DataService
