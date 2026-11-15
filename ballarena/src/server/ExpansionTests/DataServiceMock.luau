local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local HttpService = game:GetService("HttpService")
local Economy = require(game.ReplicatedStorage.BallArena.Economy)
local Daily = require(game.ReplicatedStorage.BallArena.Daily)
local Loadout = require(game.ReplicatedStorage.BallArena.Loadout)
local random = Random.new()
local DataService = {}

local STORE_NAME = "BallArena_v1"
local LOAD_RETRIES = 1
local AUTOSAVE_SECONDS = 180

local config
local store = require(script.Parent.MockStore)
local storeWarned = false
local sessions = {} -- [player] = session

type Session = {
	loaded: boolean, -- false while loading
	canSave: boolean, -- false in temporary mode
	counts: { [string]: number },
	loadout: { string },
	loadoutDirty: boolean?,
	coins: number,
	bankedCoins: number,
	daily: { [string]: { played: number, won: number } },
	pendingDaily: { [string]: { played: number, won: number } },
	busy: boolean?,
	releasing: boolean?,
	stats: { wins: number, losses: number, draws: number }, -- totals shown to the player
	pending: { wins: number, losses: number, draws: number },
	pendingResults: { [string]: any },
	processedResults: { [string]: boolean }, -- not yet saved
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

local function amount(value)
	return if type(value) == "number" and value >= 0 and value < math.huge then math.floor(value) else 0
end

local function readCounts(data)
	local counts = {}
	if type(data.ballCounts) == "table" then
		for id, count in data.ballCounts do
			if type(id) == "string" and amount(count) > 0 then
				counts[id] = amount(count)
			end
		end
	elseif type(data.ownedBalls) == "table" then
		for _, id in data.ownedBalls do
			if type(id) == "string" then
				counts[id] = 1
			end
		end
	end
	for _, id in config.Inventory.StarterBalls do
		counts[id] = math.max(counts[id] or 0, 1)
	end
	return counts
end

local function syncCoins(session)
	local coins = session.bankedCoins
	for _, r in session.pendingResults do
		coins += r.coins
	end
	for day, delta in session.pendingDaily do
		local _, bonus = Daily.Advance(session.daily[day], delta)
		coins += bonus
	end
	session.coins = coins
end

local function updatePlayerAttributes(player: Player, session: Session)
	local day = Daily.Day()
	local key = tostring(day)
	local progress = Daily.Advance(session.daily[key], session.pendingDaily[key])
	progress.day = day
	player:SetAttribute("DailyGoals", HttpService:JSONEncode(progress))
	player:SetAttribute("BallInventory", HttpService:JSONEncode(session.counts))
	player:SetAttribute("BallLoadout", HttpService:JSONEncode(session.loadout))
	player:SetAttribute("InventoryReady", session.loaded)
	player:SetAttribute("Coins", session.coins)
	player:SetAttribute("Wins", session.stats.wins)
	player:SetAttribute("Losses", session.stats.losses)
	player:SetAttribute("Draws", session.stats.draws)
	player:SetAttribute("SaveMode", if session.canSave then "Saved" else "Temporary")
end

function DataService.Init(cfg)
	config = cfg
end

function DataService.Load(player: Player)
	if sessions[player] then
		return
	end
	local session: Session = {
		loaded = false,
		canSave = false,
		counts = readCounts({}),
		loadout = { "", "", "" },
		coins = 0,
		bankedCoins = 0,
		daily = {},
		pendingDaily = {},
		stats = { wins = 0, losses = 0, draws = 0 },
		pending = { wins = 0, losses = 0, draws = 0 },
		pendingResults = {},
		processedResults = {},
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
				session.counts = readCounts(data)
				if type(data.matchReceipts) == "table" then
					session.processedResults = table.clone(data.matchReceipts)
				end
				session.loadout = Loadout.Validate(
					data.loadout,
					session.counts,
					config.Balls,
					true,
					config.Inventory.StarterBalls
				)
				session.loadoutDirty = not Loadout.Equal(data.loadout, session.loadout)
				session.bankedCoins = amount(data.coins)
				if type(data.daily) == "table" then
					session.daily = data.daily
				end
				session.stats.wins += amount(data.wins)
				session.stats.losses += amount(data.losses)
				session.stats.draws += amount(data.draws)
			end
			session.canSave = true
		else
			warn(`[DataService] could not load {player.Name}, temporary mode (no saving): {lastErr}`)
		end
	end
	if sessions[player] ~= session then
		return
	end
	session.loadout =
		Loadout.Validate(session.loadout, session.counts, config.Balls, true, config.Inventory.StarterBalls)
	if session.canSave and session.loadoutDirty == nil then
		session.loadoutDirty = true
	end
	syncCoins(session)
	session.loaded = true
	updatePlayerAttributes(player, session)
end

-- Owned ball ids (starter set while loading or in temporary mode).
function DataService.GetOwnedBalls(player: Player): { string }
	local session = sessions[player]
	if not session then
		return defaultOwned()
	end
	local ids = {}
	for id in session.counts do
		if config.Balls[id] and session.counts[id] > 0 then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

-- verdict: "win" | "loss" | "draw"
function DataService.RecordResult(player: Player, verdict: string, reason: string?, resultId: string?)
	local session = sessions[player]
	if not session then
		return
	end
	if
		type(resultId) ~= "string"
		or resultId == ""
		or session.processedResults[resultId]
		or (verdict ~= "win" and verdict ~= "loss" and verdict ~= "draw")
	then
		return 0
	end
	session.processedResults[resultId] = true
	local earned = Economy.MatchReward(verdict)
	session.pendingResults[resultId] =
		{ verdict = verdict, coins = earned, reason = reason, day = tostring(Daily.Day()) }
	local field = if verdict == "win" then "wins" elseif verdict == "loss" then "losses" else "draws"
	session.stats[field] += 1
	session.pending[field] += 1
	if reason ~= "forfeit" then
		local day = tostring(Daily.Day())
		local progress = session.pendingDaily[day]
		if not progress then
			progress = { played = 0, won = 0 }
			session.pendingDaily[day] = progress
		end
		progress.played += 1
		if verdict == "win" then
			progress.won += 1
		end
	end
	syncCoins(session)
	if player.Parent and session.loaded then
		updatePlayerAttributes(player, session)
	end
	return earned
end

-- A paid roll and its inventory grant commit in the same UpdateAsync.
local function commit(player, session, reward, claim, equipped, poolId)
	if session.busy then
		return false, "Please wait for your data to sync."
	end
	local pending = session.pending
	local delta = table.clone(pending)
	local resultDelta = table.clone(session.pendingResults)
	local dailyDelta = {}
	for day, progress in session.pendingDaily do
		dailyDelta[day] = table.clone(progress)
	end
	if
		not reward
		and not claim
		and not equipped
		and not session.loadoutDirty
		and delta.wins == 0
		and delta.losses == 0
		and delta.draws == 0
	then
		return true
	end
	local requestedLoadout = equipped or (session.loadoutDirty and table.clone(session.loadout))
	session.busy = true
	local ok, data = pcall(function()
		return getStore():UpdateAsync(key(player), function(old)
			local record = if type(old) == "table" then old else {}
			local coins = amount(record.coins)
			local daily = if type(record.daily) == "table" then record.daily else {}
			record.matchReceipts = if type(record.matchReceipts) == "table" then record.matchReceipts else {}
			for id, r in resultDelta do
				if not record.matchReceipts[id] then
					local field = if r.verdict == "win"
						then "wins"
						elseif r.verdict == "loss" then "losses"
						else "draws"
					record[field] = amount(record[field]) + 1
					coins += r.coins
					record.matchReceipts[id] = os.time()
					if r.reason ~= "forfeit" then
						local progress, bonus = Daily.Advance(
							daily[r.day],
							{ played = 1, won = if r.verdict == "win" then 1 else 0 }
						)
						daily[r.day] = progress
						coins += bonus
					end
				end
			end
			-- Receipts cover overlapping servers/retries; session dedupe remains for the whole session.
			for id, time in record.matchReceipts do
				if type(time) ~= "number" or time < os.time() - 7 * 86400 then
					record.matchReceipts[id] = nil
				end
			end

			local minDay = Daily.Day() - 7
			for day in daily do
				if not tonumber(day) or tonumber(day) < minDay then
					daily[day] = nil
				end
			end
			record.daily = daily
			if reward and coins < Economy.GetCost(poolId) then
				return nil
			end
			local counts = readCounts(record)
			if reward then
				counts[reward] = (counts[reward] or 0) + 1
				coins -= Economy.RollCost
			end
			if claim then
				counts[claim] = math.max(counts[claim] or 0, 1)
			end
			if requestedLoadout then
				local validated = Loadout.Validate(requestedLoadout, counts, config.Balls, false)
				if not Loadout.Equal(validated, requestedLoadout) then
					return nil
				end
				record.loadout = validated
			elseif type(record.loadout) ~= "table" then
				record.loadout =
					Loadout.Validate(nil, counts, config.Balls, true, config.Inventory.StarterBalls)
			end
			record.version = 5
			record.wins = amount(record.wins)
			record.losses = amount(record.losses)
			record.draws = amount(record.draws)
			record.coins = coins
			record.ballCounts = counts
			record.ownedBalls = nil

			return record
		end)
	end)
	session.busy = false
	if not ok then
		warn(`[DataService] save failed for {player.Name}: {data}`)
		return false, "Data is unavailable. Try again shortly."
	end
	if not data then
		return false, "Your saved inventory changed. Rejoin and try again."
	end
	for id in resultDelta do
		session.pendingResults[id] = nil
	end
	for field, count in delta do
		pending[field] -= count
		session.stats[field] = data[field] + pending[field]
	end
	session.counts = readCounts(data)
	session.loadout = Loadout.Validate(data.loadout, session.counts, config.Balls, false)
	session.loadoutDirty = false
	session.bankedCoins = data.coins
	session.daily = data.daily
	for day, progress in dailyDelta do
		local remaining = session.pendingDaily[day]
		remaining.played -= progress.played
		remaining.won -= progress.won
		if remaining.played == 0 then
			session.pendingDaily[day] = nil
		end
	end
	syncCoins(session)
	if player.Parent then
		updatePlayerAttributes(player, session)
	end
	return true
end

function DataService.GetLoadout(player)
	local session = sessions[player]
	if not session or not session.loaded or session.releasing then
		return nil, "Your inventory is loading."
	end
	if session.busy then
		return nil, "Your inventory is syncing. Please wait."
	end
	local slots = Loadout.Validate(session.loadout, session.counts, config.Balls, false)
	if Loadout.Count(slots) ~= 3 then
		return nil, "Equip three distinct owned balls in your ball bag to enter an arena."
	end
	return slots
end
function DataService.SetLoadoutSlot(player, id, slot, canEdit)
	local session = sessions[player]
	if not session or not session.loaded or session.releasing then
		return false, "Your inventory is loading."
	end
	if not canEdit or not canEdit(player) then
		return false, "Your loadout is locked for this match."
	end
	if session.busy then
		return false, "Please wait for your inventory to sync."
	end
	local nextSlots, message = Loadout.Change(session.loadout, session.counts, config.Balls, id, slot)
	if not nextSlots then
		return false, message
	end
	if Loadout.Equal(nextSlots, session.loadout) then
		return true, "Already equipped."
	end
	if session.canSave then
		local ok, err = commit(player, session, nil, nil, nextSlots)
		return ok, if ok then "Loadout saved." else err
	end
	-- Temporary sessions never write to the saved record.
	session.loadout = nextSlots
	updatePlayerAttributes(player, session)
	return true, "Loadout updated for this session only."
end
function DataService.ClaimFree(player, id)
	local session = sessions[player]
	if type(id) ~= "string" or not config.Balls[id] or not config.Balls[id].freeClaim then
		return false, "Unavailable."
	end
	if not session or not session.loaded or session.releasing then
		return false, "Your inventory is loading."
	end
	if session.busy then
		return false, "Please wait for your data to sync."
	end
	if (session.counts[id] or 0) > 0 then
		return false, "Owned"
	end
	if not session.canSave then
		return false, "Saved data is unavailable. Rejoin to claim safely."
	end
	local ok, message = commit(player, session, nil, id)
	return ok, if ok then "Owned" else message
end
function DataService.Roll(player, poolId)
	poolId = poolId or "Normal"
	if not Economy.Pools[poolId] then
		return nil, "Choose a valid dispenser."
	end
	local session = sessions[player]
	if not session or not session.loaded or session.releasing then
		return nil, "Your inventory is loading."
	end
	if session.busy then
		return nil, "Please wait for your data to sync."
	end
	if session.coins < Economy.RollCost then
		return nil, `You need {Economy.RollCost} coins to dispense a ball.`
	end
	local id = Economy.Roll(config.Balls, random, poolId)
	if not id then
		return nil, "There are no balls in the dispenser."
	end
	if session.canSave then
		local ok, message = commit(player, session, id, nil, nil, poolId)
		if not ok then
			return nil, message
		end
	else
		if not RunService:IsStudio() then
			return nil, "Your saved data is unavailable. Rejoin to try again."
		end
		session.bankedCoins -= Economy.RollCost
		syncCoins(session)
		session.counts[id] = (session.counts[id] or 0) + 1
		updatePlayerAttributes(player, session)
	end
	return id
end

local function save(player, session)
	if not session.canSave then
		return
	end
	while session.busy do
		task.wait()
	end
	commit(player, session)
end

-- Call AFTER the match code has handled the leave (so a forfeit loss is included).
function DataService.Release(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	if session.releasing then
		return
	end
	session.releasing = true
	save(player, session)
	sessions[player] = nil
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
