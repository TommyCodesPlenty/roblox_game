--[[
	UpgradeService
	Buying upgrades (Workshop and Core Reactor) and rebirth. The rules are in Shared.Game.Progress;
	this just checks the request, applies it and tells the player.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Progress = require(ReplicatedStorage.Shared.Game.Progress)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)

local UpgradeService = {}

local bannerRemote: RemoteEvent
local busy: { [Player]: boolean } = {}

local function buyUpgrade(player: Player, id: any, amount: any)
	if type(id) ~= "string" or not Config.Upgrades.ById[id] then
		return false, "Unknown upgrade"
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Loading..."
	end
	-- amount: 1, or "max" to buy as many as you can afford (up to 200 at once).
	local wanted = if amount == "max" then 200 else 1
	local bought = 0
	local reason = nil
	for _ = 1, wanted do
		local ok, why = Progress.Buy(data, id)
		if not ok then
			reason = why
			break
		end
		bought += 1
	end
	if bought == 0 then
		return false, reason or "Can't buy that"
	end
	DataService.Changed(player)
	return true, if bought > 1 then `+{bought} levels` else nil
end

local function rebirth(player: Player)
	if busy[player] then
		return false, "Busy"
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Loading..."
	end
	busy[player] = true
	local wasAuto = data.AutoLaunch
	local ok, result = Progress.Rebirth(data)
	busy[player] = nil
	if not ok then
		return false, result
	end
	data.AutoLaunch = wasAuto
	DataService.Push(player)
	bannerRemote:FireClient(player, {
		Title = `REBIRTH {data.Rebirths}!`,
		Subtitle = `+{result} Cores. Your rocket feels lighter...`,
		Color = Color3.fromRGB(255, 120, 220),
	})
	return true, `+{result} Cores`
end

function UpgradeService.Init()
	bannerRemote = Remotes.Event("Banner")
	Remotes.Function("BuyUpgrade").OnServerInvoke = buyUpgrade
	Remotes.Function("Rebirth").OnServerInvoke = rebirth
end

return UpgradeService
