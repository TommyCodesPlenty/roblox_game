--[[
	DataService
	Loads, saves and replicates every player's progress (the shape is in Shared.Game.Progress).

	  - Load on join with a session lock, so two servers never write the same save.
	  - Autosave every 60 s, save on leave and on server shutdown.
	  - After any change, call DataService.Changed(player): the client gets the new data (batched).
	  - In Studio without "Enable Studio Access to API Services", saves stay in memory only.

	Other services:
		DataService.Get(player) -> data table or nil (not loaded yet)
		DataService.Context(player) -> { Passes, Boosts } for Shared.Game.Stats
		DataService.Stats(player) -> Stats for this player right now
		DataService.OnLoaded(callback(player, data, isNew))
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Progress = require(ReplicatedStorage.Shared.Game.Progress)
local Stats = require(ReplicatedStorage.Shared.Game.Stats)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local DataService = {}

local STORE_NAME = "PlayerData_v1"
local AUTOSAVE_SECONDS = 60
local LOCK_STALE_SECONDS = 30 * 60
local LOAD_RETRIES = 6

local store: DataStore? = nil
local loaded: { [Player]: any } = {}
local dirty: { [Player]: boolean } = {}
local contexts: { [Player]: any } = {}
local loadedCallbacks = {}
local dataRemote: RemoteEvent

local function keyFor(player: Player): string
	return `u_{player.UserId}`
end

-- Extra multipliers that are not in the save: passes and active boosts. Other services fill
-- Passes (ExtrasService) and the sky event multipliers.
function DataService.Context(player: Player)
	local ctx = contexts[player]
	if not ctx then
		ctx = { Passes = {}, Boosts = {}, Event = nil }
		contexts[player] = ctx
	end
	local data = loaded[player]
	local boosts = {}
	local now = os.time()
	if data then
		for stat, ends in data.Boosts do
			if ends > now then
				boosts[stat] = 2
			end
		end
	end
	local event = ctx.Event
	if event and event.Ends > now then
		boosts[event.Stat] = (boosts[event.Stat] or 1) * event.Mult
	end
	ctx.Boosts = boosts
	return ctx
end

function DataService.Get(player: Player)
	return loaded[player]
end

function DataService.Stats(player: Player)
	local data = loaded[player]
	return if data then Stats.Compute(data, DataService.Context(player)) else nil
end

function DataService.OnLoaded(callback)
	table.insert(loadedCallbacks, callback)
	for player, data in loaded do
		task.spawn(callback, player, data, false)
	end
end

function DataService.Changed(player: Player)
	dirty[player] = true
end

-- Sends the data right away (used after big events so the UI updates before a banner).
function DataService.Push(player: Player)
	local data = loaded[player]
	if not data then
		return
	end
	dirty[player] = false
	local ctx = DataService.Context(player)
	dataRemote:FireClient(player, data, { Passes = ctx.Passes, Boosts = ctx.Boosts, Event = ctx.Event })
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		(leaderstats :: any).Record.Value = math.floor(data.RecordAlt);
		(leaderstats :: any).Rebirths.Value = data.Rebirths
	end
end

local function retry<T>(label: string, fn: () -> T): (boolean, T?)
	for attempt = 1, 3 do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn(`[DataService] {label} failed (try {attempt}): {result}`)
		task.wait(attempt * 2)
	end
	return false, nil
end

-- Loads with a session lock. Returns data, isNew.
local function load(player: Player): (any?, boolean)
	if not store then
		return Progress.NewData(), true
	end
	local key = keyFor(player)
	for attempt = 1, LOAD_RETRIES do
		local result = nil
		local isNew = false
		local blocked = false
		local ok, err = pcall(function()
			(store :: DataStore):UpdateAsync(key, function(saved)
				saved = saved or {}
				local lock = saved.Lock
				local now = os.time()
				if
					lock
					and lock.Job ~= game.JobId
					and now - (lock.Time or 0) < LOCK_STALE_SECONDS
					and attempt < LOAD_RETRIES
				then
					blocked = true
					return nil -- another server still has it: leave it alone and try again
				end
				isNew = saved.Data == nil
				result = Progress.Reconcile(saved.Data or Progress.NewData())
				saved.Data = result
				saved.Lock = { Job = game.JobId, Time = now }
				return saved
			end)
		end)
		if ok and not blocked and result then
			return result, isNew
		end
		if not ok then
			warn(`[DataService] load failed for {player.Name}: {err}`)
		end
		task.wait(5)
	end
	return nil, false
end

local function save(player: Player, release: boolean)
	local data = loaded[player]
	if not data or not store then
		return
	end
	data.LastOnline = os.time()
	retry(`save {player.Name}`, function()
		(store :: DataStore):UpdateAsync(keyFor(player), function(saved)
			saved = saved or {}
			if saved.Lock and saved.Lock.Job ~= game.JobId then
				return nil -- someone else took the save over; do not overwrite it
			end
			saved.Data = data
			saved.Lock = if release then nil else { Job = game.JobId, Time = os.time() }
			return saved
		end)
	end)
end

local function addLeaderstats(player: Player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local record = Instance.new("IntValue")
	record.Name = "Record"
	record.Parent = leaderstats
	local rebirths = Instance.new("IntValue")
	rebirths.Name = "Rebirths"
	rebirths.Parent = leaderstats
	leaderstats.Parent = player
end

local function onPlayerAdded(player: Player)
	addLeaderstats(player)
	local data, isNew = load(player)
	if not player.Parent then
		return
	end
	if not data then
		player:Kick("Your save could not be loaded. Please rejoin in a minute.")
		return
	end
	loaded[player] = data
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, data, isNew)
	end
	DataService.Push(player)
end

local function onPlayerRemoving(player: Player)
	if loaded[player] then
		save(player, true)
	end
	loaded[player] = nil
	dirty[player] = nil
	contexts[player] = nil
end

function DataService.Init()
	dataRemote = Remotes.Event("Data")
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
		-- In Studio, test that saving is allowed at all; otherwise keep saves in memory.
		if RunService:IsStudio() then
			local works = pcall(function()
				(store :: DataStore):GetAsync("__studio_check")
			end)
			if not works then
				warn(
					"[DataService] DataStores are off in Studio (Game Settings > Security), so progress is not saved"
				)
				store = nil
			end
		end
	else
		warn(`[DataService] no DataStore: {result}`)
	end
end

function DataService.Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	-- Send changes to clients at most 5 times a second.
	task.spawn(function()
		while true do
			task.wait(0.2)
			for player, isDirty in dirty do
				if isDirty then
					DataService.Push(player)
				end
			end
		end
	end)

	-- Play time and autosave.
	task.spawn(function()
		local elapsed = 0
		while true do
			task.wait(1)
			elapsed += 1
			for _, data in loaded do
				data.PlaySeconds += 1
			end
			if elapsed % AUTOSAVE_SECONDS == 0 then
				for player in loaded do
					task.spawn(save, player, false)
				end
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in loaded do
			pending += 1
			task.spawn(function()
				save(player, true)
				pending -= 1
			end)
		end
		local waited = 0
		while pending > 0 and waited < 25 do
			task.wait(0.5)
			waited += 0.5
		end
	end)
end

return DataService
