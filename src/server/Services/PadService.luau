--[[
	PadService
	Gives every player their own launch pad while they are in the server.
	  - On join: claims the first free pad, lights its ring and shows "<name>'s rocket" above it.
	  - On spawn: puts the player next to their pad, facing the rocket.
	  - On leave: frees the pad again.
	  - Launch prompt: only the owner can launch. Flights come in the next step, so for now it
	    just tells the player that.
	  - Station prompts (Workshop, Relic Museum, Core Reactor, Store): show a "coming soon" note.

	Other systems can read which pad a player has with player:GetAttribute("PadIndex").
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local PadService = {}

type PadInfo = {
	Index: number,
	Pad: BasePart,
	Ring: BasePart?,
	Label: TextLabel?,
	Owner: Player?,
}

local pads: { PadInfo } = {}
local padByPlayer: { [Player]: PadInfo } = {}
local notifyRemote: RemoteEvent

local function notify(player: Player, text: string)
	notifyRemote:FireClient(player, text)
end

local function setOwner(info: PadInfo, owner: Player?)
	info.Owner = owner
	if info.Ring then
		info.Ring.Color = if owner then Config.Lobby.Colors.PadOwned else Config.Lobby.Colors.PadFree
	end
	if info.Label then
		info.Label.Text = if owner then `{owner.DisplayName}'s rocket` else "Free pad"
	end
end

-- Where a player stands on their pad: on the side facing the island's middle, looking at the rocket.
local function standingSpot(info: PadInfo): CFrame
	local padPosition = info.Pad.Position
	local center = Config.Lobby.Center
	local outward = Vector3.new(padPosition.X - center.X, 0, padPosition.Z - center.Z)
	outward = if outward.Magnitude > 0.01 then outward.Unit else Vector3.new(0, 0, 1)
	local feet = padPosition - outward * (Config.Lobby.PadRadius - 2.5)
	local standAt = feet + Vector3.new(0, 4, 0)
	return CFrame.lookAt(standAt, Vector3.new(padPosition.X, standAt.Y, padPosition.Z))
end

local function moveToPad(player: Player, character: Model)
	local info = padByPlayer[player]
	if not info then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root then
		return
	end
	-- Wait a moment so Roblox's own spawn positioning does not undo ours.
	task.wait(0.1)
	if character.Parent and padByPlayer[player] == info then
		character:PivotTo(standingSpot(info))
	end
end

local function onPlayerAdded(player: Player)
	for _, info in pads do
		if info.Owner == nil then
			setOwner(info, player)
			padByPlayer[player] = info
			player:SetAttribute("PadIndex", info.Index)
			break
		end
	end
	if not padByPlayer[player] then
		warn(`[PadService] no free pad for {player.Name}; set the server size to {#pads} players`)
	end

	player.CharacterAdded:Connect(function(character)
		moveToPad(player, character)
	end)
	if player.Character then
		task.spawn(moveToPad, player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	local info = padByPlayer[player]
	if info then
		setOwner(info, nil)
		padByPlayer[player] = nil
	end
end

local function onLaunchPrompt(info: PadInfo, player: Player)
	if info.Owner ~= player then
		local ownerName = if info.Owner then info.Owner.DisplayName else "nobody"
		notify(player, `This pad belongs to {ownerName}. Yours has the blue ring.`)
		return
	end
	-- The flight (the 2D minigame) plugs in here next.
	notify(player, "3, 2, 1... flights arrive in the next update!")
end

local function registerPad(pad: Instance)
	if not pad:IsA("BasePart") then
		return
	end
	local model = pad.Parent
	local billboard = pad:FindFirstChild("OwnerBillboard")
	local info: PadInfo = {
		Index = pad:GetAttribute("PadIndex") or (#pads + 1),
		Pad = pad,
		Ring = if model then model:FindFirstChild("Ring") :: BasePart? else nil,
		Label = if billboard then billboard:FindFirstChild("OwnerLabel") :: TextLabel? else nil,
		Owner = nil,
	}
	table.insert(pads, info)

	local prompt = pad:FindFirstChild("LaunchPrompt", true)
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Triggered:Connect(function(player)
			onLaunchPrompt(info, player)
		end)
	end
end

local function registerStation(prompt: Instance)
	if not prompt:IsA("ProximityPrompt") then
		return
	end
	prompt.Triggered:Connect(function(player)
		local title = prompt:GetAttribute("StationTitle") or prompt.ObjectText
		-- Each station's screen plugs in here later (StationId says which one).
		notify(player, `{title} opens soon!`)
	end)
end

function PadService.Init()
	notifyRemote = Remotes.Event("Notify")
end

function PadService.Start()
	-- LobbyBuilder has built (or found) the lobby during Init, so the tags exist now.
	for _, pad in CollectionService:GetTagged("LaunchPad") do
		registerPad(pad)
	end
	table.sort(pads, function(a, b)
		return a.Index < b.Index
	end)
	for _, prompt in CollectionService:GetTagged("Station") do
		registerStation(prompt)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return PadService
