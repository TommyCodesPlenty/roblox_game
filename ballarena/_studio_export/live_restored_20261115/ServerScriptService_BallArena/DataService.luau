--[[
	DataService: saves each player's owned ball ids and win / loss / draw totals with
	DataStoreService.

	Safe by design:
	  * Loading retries a few times. If it still fails (no internet, Roblox outage, or
	    Studio with "Enable Studio Access to API Services" off), the player plays with
	    starter balls in TEMPORARY mode and nothing is ever written for them, so their
	    real saved data can't be overwritten.
	  * Saves use UpdateAsync and only ADD this session's new results on top of whatever
	    is stored, so two servers (or a stale copy) can't wipe stats.
	  * Data is saved when a player leaves, every few minutes, and on server shutdown.

	Stored per player (key "u_<UserId>"):
	  { version = 1, ownedBalls = { "Default", "Heavy", "Gun" }, wins = 0, losses = 0, draws = 0 }
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local DataService = {}

local STORE_NAME = "BallArena_v1"
local LOAD_RETRIES = 3
local AUTOSAVE_SECONDS = 180

local config
local store: DataStore? = nil
local storeWarned = false
local sessions = {} -- [player] = session

type Session = {
	loaded: boolean, -- false while loading
	canSave: boolean, -- false in temporary mode
	ownedBalls: { string },
	stats: { wins: number, losses: number, draws: number }, -- totals shown to the player
	pending: { wins: number, losses: number, draws: number }, -- not yet saved
	newBalls: { [string]: boolean }, -- unlocked this session, not yet saved
}

local function defaultOwned(): { string }
	return table.clone(config.Inventory.StarterBalls)
end

local function getStore(): DataStore?
	if store then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
		return store
	end
	if not storeWarned then
		storeWarned = true
		warn(`[DataService] DataStores unavailable, playing without saving: {result}`)
	end
	return nil
end

local function key(player: Player): string
	return `u_{player.UserId}`
end

local function sanitizeOwned(list): { string }
	local owned, seen = {}, {}
	if type(list) == "table" then
		for _, id in list do
			if type(id) == "string" and config.Balls[id] and not seen[id] then
				seen[id] = true
				table.insert(owned, id)
			end
		end
	end
	for _, id in config.Inventory.StarterBalls do
		if not seen[id] then
			seen[id] = true
			table.insert(owned, id)
		end
	end
	return owned
end

local function updatePlayerAttributes(player: Player, session: Session)
	player:SetAttribute("Wins", session.stats.wins)
	player:SetAttribute("Losses", session.stats.losses)
	player:SetAttribute("Draws", session.stats.draws)
	player:SetAttribute("SaveMode", if session.canSave then "Saved" else "Temporary")
end

function DataService.Init(cfg)
	config = cfg
end

function DataService.Load(player: Player)
	local session: Session = {
		loaded = false,
		canSave = false,
		ownedBalls = defaultOwned(),
		stats = { wins = 0, losses = 0, draws = 0 },
		pending = { wins = 0, losses = 0, draws = 0 },
		newBalls = {},
	}
	sessions[player] = session

	local ds = getStore()
	-- Guest/test players in Studio have UserId <= 0: never save those
	if ds and player.UserId > 0 then
		local data, lastErr
		for attempt = 1, LOAD_RETRIES do
			local ok, result = pcall(function()
				return ds:GetAsync(key(player))
			end)
			if ok then
				data = result or false -- false = new player (nothing saved yet)
				break
			end
			lastErr = result
			if string.find(tostring(result), "StudioAccessToApisNotAllowed", 1, true) then
				break -- Studio with API access off: retrying won't help
			end
			if attempt < LOAD_RETRIES then
				task.wait(1.5 * attempt)
			end
			if sessions[player] ~= session then
				return -- left while loading
			end
		end
		if data ~= nil then
			if type(data) == "table" then
				session.ownedBalls = sanitizeOwned(data.ownedBalls)
				session.stats.wins = tonumber(data.wins) or 0
				session.stats.losses = tonumber(data.losses) or 0
				session.stats.draws = tonumber(data.draws) or 0
			end
			session.canSave = true
		else
			warn(`[DataService] could not load {player.Name}, temporary mode (no saving): {lastErr}`)
		end
	end
	if sessions[player] ~= session then
		return
	end
	session.loaded = true
	updatePlayerAttributes(player, session)
end

-- Owned ball ids (starter set while loading or in temporary mode).
function DataService.GetOwnedBalls(player: Player): { string }
	local session = sessions[player]
	if not session then
		return defaultOwned()
	end
	return table.clone(session.ownedBalls)
end

-- verdict: "win" | "loss" | "draw"
function DataService.RecordResult(player: Player, verdict: string)
	local session = sessions[player]
	if not session then
		return
	end
	local field = if verdict == "win" then "wins" elseif verdict == "loss" then "losses" else "draws"
	session.stats[field] += 1
	session.pending[field] += 1
	if player.Parent then
		updatePlayerAttributes(player, session)
	end
end

-- For future unlocks (not used by the prototype, which has no extra balls).
function DataService.GrantBall(player: Player, ballId: string)
	local session = sessions[player]
	if not session or not config.Balls[ballId] or table.find(session.ownedBalls, ballId) then
		return
	end
	table.insert(session.ownedBalls, ballId)
	session.newBalls[ballId] = true
end

local function save(player: Player, session: Session)
	if not session.canSave then
		return
	end
	local p = session.pending
	if p.wins == 0 and p.losses == 0 and p.draws == 0 and next(session.newBalls) == nil then
		return
	end
	local ds = getStore()
	if not ds then
		return
	end
	-- Snapshot what we are about to add, so results recorded during the save aren't lost
	local add = { wins = p.wins, losses = p.losses, draws = p.draws }
	local newBalls = table.clone(session.newBalls)
	local ok, err = pcall(function()
		ds:UpdateAsync(key(player), function(old)
			local data = if type(old) == "table" then old else {}
			data.version = 1
			local owned = sanitizeOwned(data.ownedBalls)
			for id in newBalls do
				if not table.find(owned, id) then
					table.insert(owned, id)
				end
			end
			data.ownedBalls = owned
			data.wins = (tonumber(data.wins) or 0) + add.wins
			data.losses = (tonumber(data.losses) or 0) + add.losses
			data.draws = (tonumber(data.draws) or 0) + add.draws
			return data
		end)
	end)
	if ok then
		p.wins -= add.wins
		p.losses -= add.losses
		p.draws -= add.draws
		for id in newBalls do
			session.newBalls[id] = nil
		end
	else
		warn(`[DataService] save failed for {player.Name}: {err}`)
	end
end

-- Call AFTER the match code has handled the leave (so a forfeit loss is included).
function DataService.Release(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	save(player, session)
end

function DataService.Start()
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			for player, session in sessions do
				task.spawn(save, player, session)
			end
		end
	end)
	game:BindToClose(function()
		if RunService:IsStudio() and not getStore() then
			return
		end
		local remaining = 0
		for player, session in sessions do
			remaining += 1
			task.spawn(function()
				save(player, session)
				remaining -= 1
			end)
		end
		local deadline = os.clock() + 25
		while remaining > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
	-- Players already present when the server script started (Studio play solo)
	for _, player in Players:GetPlayers() do
		if not sessions[player] then
			task.spawn(DataService.Load, player)
		end
	end
end

return DataService
