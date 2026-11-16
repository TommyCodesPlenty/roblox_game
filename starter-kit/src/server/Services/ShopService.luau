-- ShopService: the server side of Kit/Shop. Clients fire Net.Remotes.Buy(itemId).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Kit.Net)
local Shop = require(ReplicatedStorage.Shared.Kit.Shop)
local T = require(ReplicatedStorage.Packages.T)
local DataService = require(script.Parent.DataService)

local ShopService = {}

function ShopService.Buy(player: Player, itemId: string): (boolean, string?)
	local ok, reason = false, "Data not loaded."
	DataService.Update(player, function(data)
		ok, reason = Shop.Buy(Config.Shop, data, itemId)
	end)
	return ok, reason
end

function ShopService.Init() end

function ShopService.Start()
	Net.On("Buy", T.tuple(T.string), function(player, itemId)
		local ok, reason = ShopService.Buy(player, itemId)
		local name = Config.Shop[itemId] and Config.Shop[itemId].name or itemId
		Net.Remotes.Toast:FireClient(player, if ok then `Bought {name}!` else reason, if ok then "good" else "bad")
	end, 4)
end

return ShopService
