local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.BallArena
local Economy = require(Shared.Economy)
local Config = require(Shared.Config)
local Dispenser = {}

function Dispenser.Build(parent,poolId,origin)
 poolId=poolId or "Normal"
 local definition=Economy.Pools[poolId]
	local model = Instance.new("Model")
	model.Name = poolId
 model:SetAttribute("PoolId",poolId)
	model.Parent = parent
	origin=origin or Vector3.new(poolId=="Brainrot" and -9 or 9,0,-3)
	local navy = Color3.fromRGB(23, 28, 51)
	local cyan = Color3.fromRGB(84, 239, 255)
	local violet = Color3.fromRGB(170, 105, 255)

	local function part(name, position, size, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Position = origin + position
		p.Size = size
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Parent = model
		return p
	end

	part("Platform", Vector3.new(0, .25, 1), Vector3.new(13, .5, 10), navy)
	part("Cabinet", Vector3.new(0, 2.6, 0), Vector3.new(8, 4.7, 5), navy)
	part("Trim", Vector3.new(0, 4.9, 0), Vector3.new(8.3, .25, 5.3), cyan, Enum.Material.SmoothPlastic)
	part("Crown", Vector3.new(0, 10.2, 0), Vector3.new(8.1, .35, 5.3), violet, Enum.Material.SmoothPlastic)
	for _, x in {-3.8, 3.8} do
		for _, z in {-2.4, 2.4} do
			part("LightRail", Vector3.new(x, 7.55, z), Vector3.new(.25, 5.2, .25), cyan, Enum.Material.SmoothPlastic)
		end
	end
	local glass = part("CapsuleChamber", Vector3.new(0, 7.55, 0), Vector3.new(7.8, 5.1, 4.9), cyan, Enum.Material.Glass)
	glass.Transparency = .58
	local ids = Economy.GetPool(Config.Balls,poolId)
	for i, id in ids do
		local color = Color3.fromRGB(table.unpack(Config.Balls[id].visual.color))
		local angle = (i - 1) / #ids * math.pi * 2
		local capsule = part(id, Vector3.new(math.cos(angle) * 2.15, 7.55 + math.sin(angle) * .65, math.sin(angle) * 1.25), Vector3.one * 1.65, color, Enum.Material.SmoothPlastic)
		capsule.Shape = Enum.PartType.Ball
		capsule.CanCollide = false
	end
	local light = Instance.new("PointLight")
	light.Color = cyan
	light.Range = 9
	light.Brightness = .4
	light.Parent = glass

	local panel = part("Console", Vector3.new(0, 3.1, 2.65), Vector3.new(6.5, 2.6, .4), Color3.fromRGB(45, 33, 79))
	part("Chute", Vector3.new(0, 1.05, 2.57), Vector3.new(2.8, .8, .3), Color3.fromRGB(9, 13, 26))
	local sign = Instance.new("SurfaceGui")
	sign.Face = Enum.NormalId.Back
	sign.LightInfluence = 0
	sign.Parent = panel
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 1)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = cyan
	title.Text = definition.name.."\n"..(if Economy.GetCost(poolId)==0 then "FREE · TESTING" else Economy.GetCost(poolId).." COINS")
	title.Parent = sign
	local header=part("DispenserLabel",Vector3.new(0,12,0),Vector3.new(12,2.3,.3),navy)
 header.CanCollide=false
 local hg=Instance.new("SurfaceGui");hg.Face=Enum.NormalId.Back;hg.LightInfluence=0;hg.CanvasSize=Vector2.new(600,120);hg.Parent=header
 local ht=Instance.new("TextLabel");ht.Size=UDim2.fromScale(1,1);ht.BackgroundTransparency=1;ht.Font=Enum.Font.FredokaOne;ht.TextScaled=true;ht.TextColor3=Color3.fromRGB(210,230,250);ht.Text=definition.name;ht.Parent=hg
 local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "OpenBallDispenser"
	prompt.ObjectText = definition.name
 prompt:SetAttribute("PoolId",poolId)
	prompt.ActionText = "View prizes"
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = panel
	model.PrimaryPart = panel
	return model
end

return Dispenser
