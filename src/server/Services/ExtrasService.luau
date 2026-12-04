--[[
	ExtrasService: everything that brings players back and rewards time spent.
	  - Gamepasses: checks ownership on join and after a purchase (ids in Config.Economy.Passes).
	  - Offline earnings: a share of your best flight per minute away, up to 8 hours.
	  - Passive income: a smaller share every minute while online.
	  - Daily streak: free scans (and boosts) for logging in on following days.
	  - Codes: RedeemCode remote.
	  - Sky events: every 20 minutes, 3 minutes of a server-wide bonus (same time in every server).
	  - Global leaderboard: best altitude ever, shown on the lobby's "Highest flights" sign.
]]

local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Progress = require(ReplicatedStorage.Shared.Game.Progress)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)

local Economy = Config.Economy

local ExtrasService = {}

local popupRemote: RemoteEvent
local bannerRemote: RemoteEvent
local notifyRemote: RemoteEvent
local currentEvent = nil

local function today(): number
	return os.time() // 86400
end

local function format(n: number): string
	local units = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx" }
	local i = 1
	while n >= 1000 and i < #units do
		n /= 1000
		i += 1
	end
	return if i == 1 then tostring(math.floor(n)) else string.format("%.2f%s", n, units[i])
end

local function addBoost(data, stat: string, minutes: number)
	local now = os.time()
	local from = math.max(data.Boosts[stat] or 0, now)
	data.Boosts[stat] = from + minutes * 60
end

-- Gamepasses -------------------------------------------------------------------------------

local function refreshPasses(player: Player)
	local ctx = DataService.Context(player)
	for _, pass in Economy.Passes do
		if pass.Id ~= 0 and not ctx.Passes[pass.Key] then
			local ok, owns =
				pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.Id)
			if ok and owns then
				ctx.Passes[pass.Key] = true
			end
		end
	end
	DataService.Changed(player)
end

-- Join rewards ----------------------------------------------------------------------------

local function offlineEarnings(player: Player, data)
	local P = Economy.Passive
	if data.LastOnline <= 0 or data.BestRunCash <= 0 then
		return nil
	end
	local away = (os.time() - data.LastOnline) / 60
	if away < P.MinAwayMinutes then
		return nil
	end
	local minutes = math.min(away, P.OfflineCapHours * 60)
	local stats = DataService.Stats(player)
	local mult = if stats and DataService.Context(player).Passes.DoubleCash then 2 else 1
	local cash = math.floor(data.BestRunCash * P.OfflinePerMinute * minutes * mult)
	Progress.AddCash(data, cash)
	return { Minutes = math.floor(minutes), Cash = cash }
end

local function dailyReward(data)
	local day = today()
	local daily = data.Daily
	if daily.Day == day then
		return nil
	end
	daily.Streak = if daily.Day == day - 1 then daily.Streak + 1 else 1
	daily.Day = day
	local index = ((daily.Streak - 1) % #Economy.Daily) + 1
	local reward = Economy.Daily[index]
	data.FreeScans += reward.Scans or 0
	data.Stardust += reward.Stardust or 0
	if reward.Boost then
		addBoost(data, reward.Boost, reward.Minutes)
	end
	return { Streak = daily.Streak, Day = index, Reward = reward }
end

local function onLoaded(player: Player, data, isNew: boolean)
	task.spawn(refreshPasses, player)
	local offline = if isNew then nil else offlineEarnings(player, data)
	local daily = dailyReward(data)
	DataService.Changed(player)
	if offline or daily then
		task.wait(2)
		if player.Parent then
			popupRemote:FireClient(player, {
				Offline = offline,
				Daily = daily,
			})
		end
	end
	if currentEvent then
		DataService.Context(player).Event = currentEvent
	end
end

-- Codes -----------------------------------------------------------------------------------

local function redeemCode(player: Player, code: any)
	local data = DataService.Get(player)
	if not data or type(code) ~= "string" then
		return false, "Try again"
	end
	code = string.upper(string.gsub(code, "%s", ""))
	local info = Economy.Codes[code]
	if not info then
		return false, "That code doesn't exist (or expired)"
	end
	if data.Codes[code] then
		return false, "You already used that code"
	end
	data.Codes[code] = true
	if info.Boost then
		addBoost(data, info.Boost, info.Minutes)
	end
	if info.Stardust then
		data.Stardust += info.Stardust
	end
	DataService.Changed(player)
	return true, info.Text
end

-- Sky events ------------------------------------------------------------------------------

local function eventNow()
	local E = Economy.SkyEvents
	local now = os.time()
	local cycle = now // E.Period
	local into = now % E.Period
	if into >= E.Duration then
		return nil
	end
	local info = E.List[(cycle % #E.List) + 1]
	return {
		Name = info.Name,
		Stat = info.Stat,
		Mult = info.Mult,
		Text = info.Text,
		Ends = now - into + E.Duration,
	}
end

local function skyEventLoop()
	while true do
		local event = eventNow()
		local changed = (event and event.Name) ~= (currentEvent and currentEvent.Name)
		currentEvent = event
		if changed then
			for _, player in Players:GetPlayers() do
				DataService.Context(player).Event = event
				DataService.Changed(player)
			end
			if event then
				bannerRemote:FireAllClients({
					Title = string.upper(event.Name),
					Subtitle = event.Text,
					Color = Color3.fromRGB(255, 210, 90),
				})
			end
		end
		task.wait(5)
	end
end

-- Passive income --------------------------------------------------------------------------

local function passiveLoop()
	while true do
		task.wait(60)
		for _, player in Players:GetPlayers() do
			local data = DataService.Get(player)
			if data and data.BestRunCash > 0 then
				local mult = if DataService.Context(player).Passes.DoubleCash then 2 else 1
				local cash = math.floor(data.BestRunCash * Economy.Passive.OnlinePerMinute * mult)
				if cash > 0 then
					Progress.AddCash(data, cash)
					DataService.Changed(player)
				end
			end
		end
	end
end

-- Global leaderboard ----------------------------------------------------------------------

local function findLeaderboardBody(): TextLabel?
	local lobby = Workspace:FindFirstChild("Lobby")
	local sign = lobby and lobby:FindFirstChild("Leaderboard", true)
	local body = sign and sign:FindFirstChild("Body", true)
	return if body and body:IsA("TextLabel") then body else nil
end

local function leaderboardLoop()
	local ok, board = pcall(function()
		return DataStoreService:GetOrderedDataStore("BestAltitude_v1")
	end)
	if not ok then
		return
	end
	while true do
		-- Write everyone's record, then read the top 10.
		for _, player in Players:GetPlayers() do
			local data = DataService.Get(player)
			if data and data.RecordAlt > 0 then
				pcall(function()
					board:SetAsync(tostring(player.UserId), math.floor(data.RecordAlt))
				end)
			end
		end
		local okPage, pages = pcall(function()
			return board:GetSortedAsync(false, 10)
		end)
		local body = findLeaderboardBody()
		if okPage and pages and body then
			local lines = {}
			for rank, entry in pages:GetCurrentPage() do
				local name = "?"
				pcall(function()
					name = Players:GetNameFromUserIdAsync(tonumber(entry.key) :: number)
				end)
				table.insert(lines, `{rank}. {name}  {format(entry.value)} m`)
			end
			if #lines > 0 then
				body.Text = table.concat(lines, "\n")
				body.TextScaled = true
			end
		end
		task.wait(Economy.LeaderboardRefresh)
	end
end

function ExtrasService.Init()
	popupRemote = Remotes.Event("Popup")
	bannerRemote = Remotes.Event("Banner")
	notifyRemote = Remotes.Event("Notify")
	Remotes.Function("RedeemCode").OnServerInvoke = redeemCode
end

function ExtrasService.Start()
	DataService.OnLoaded(onLoaded)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if purchased then
			for _, pass in Economy.Passes do
				if pass.Id == passId then
					DataService.Context(player).Passes[pass.Key] = true
					DataService.Changed(player)
					notifyRemote:FireClient(player, `Thanks! {pass.Name} is active.`)
				end
			end
		end
	end)
	task.spawn(skyEventLoop)
	task.spawn(passiveLoop)
	task.spawn(leaderboardLoop)
end

return ExtrasService
