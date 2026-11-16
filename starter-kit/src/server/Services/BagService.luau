-- BagService: the server side of Kit/Bag. Clients fire Net.Remotes.Equip(itemId, slot).
-- Owned items are data.items; equipped ids are data.bag. Use "" to empty a slot.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Kit.Net)
local Bag = require(ReplicatedStorage.Shared.Kit.Bag)
local T = require(ReplicatedStorage.Packages.T)
local DataService = require(script.Parent.DataService)

local BagService = {}

-- Items that can go in the bag. Defaults to the shop catalogue; point it at your own list.
BagService.Known = Config.Shop

function BagService.Get(player: Player): { string }
	local data = DataService.Get(player)
	if not data then
		return Bag.Empty(Config.Bag.Size)
	end
	return Bag.Validate(data.bag, data.items, BagService.Known, Config.Bag.Size)
end

function BagService.Init() end

function BagService.Start()
	DataService.Loaded:Connect(function(player)
		DataService.Update(player, function(data)
			data.bag = Bag.Fill(data.bag, data.items, BagService.Known, Config.Bag.Size, Config.Bag.Starters)
		end)
	end)
	Net.On("Equip", T.tuple(T.string, T.integer), function(player, itemId, slot)
		DataService.Update(player, function(data)
			local slots, reason = Bag.Change(data.bag, data.items, BagService.Known, Config.Bag.Size, itemId, slot)
			if slots then
				data.bag = slots
			else
				Net.Remotes.Toast:FireClient(player, reason, "bad")
			end
		end)
	end)
end

return BagService
