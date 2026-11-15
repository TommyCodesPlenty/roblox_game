local LobbyExtension={}
function LobbyExtension.Build(root)
 local old=root:FindFirstChild("HowToPlay");if old then old:Destroy() end
 local spawn=root:FindFirstChild("LobbySpawn")
 if spawn then spawn.CFrame=CFrame.new(0,0.5,20);spawn.Transparency=1 end
 local model=Instance.new("Model");model.Name="MainLobby";model.Parent=root
 local dark=Color3.fromRGB(20,26,48)
 local cyan=Color3.fromRGB(85,225,255)
 local function part(name,size,pos,color,material)
  local p=Instance.new("Part");p.Name=name;p.Anchored=true;p.Size=size;p.Position=pos;p.Color=color or dark;p.Material=material or Enum.Material.SmoothPlastic;p.Parent=model;return p
 end
 local function sign(name,text,size,cf,color)
  local p=part(name,size,cf.Position,dark);p.CFrame=cf
  local g=Instance.new("SurfaceGui");g.Face=Enum.NormalId.Front;g.SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud;g.PixelsPerStud=30;g.LightInfluence=0;g.Parent=p
  local t=Instance.new("TextLabel");t.BackgroundTransparency=1;t.Size=UDim2.fromScale(1,1);t.Font=Enum.Font.FredokaOne;t.TextScaled=true;t.TextColor3=color or cyan;t.Text=text;t.Parent=g
  return p
 end
 -- Two continuous promenades and ten short approaches, clear of join pads.
 for _,z in {-24,24} do
  part("Promenade",Vector3.new(440,0.12,10),Vector3.new(0,0.07,z),Color3.fromRGB(52,64,94))
  for _,edge in {-1,1} do local p=part("PathEdge",Vector3.new(440,0.08,0.15),Vector3.new(0,0.15,z+edge*5),cyan,Enum.Material.Neon);p.CanCollide=false end
 end
 for i=1,10 do
  local origin=require(game.ReplicatedStorage.BallArena.Config).Layout.GetOrigin(i)
  local center=origin:PointToWorldSpace(Vector3.new(0,-origin.Y,0))
  local z=if i<=5 then -32 else 32
  part("ArenaApproach"..i,Vector3.new(12,0.12,16),Vector3.new(center.X,0.07,z),Color3.fromRGB(52,64,94))
 end
 for _,x in {-25,25} do part("Crosswalk",Vector3.new(10,0.12,48),Vector3.new(x,0.07,0),Color3.fromRGB(52,64,94)) end
 part("ArrivalPlaza",Vector3.new(42,0.1,12),Vector3.new(0,0.06,18),Color3.fromRGB(52,64,94))
 -- Open-front boutique; doorway is 16 studs wide.
 part("ShopFloor",Vector3.new(38,0.3,22),Vector3.new(0,0.15,-6))
 part("ShopBack",Vector3.new(38,15,1),Vector3.new(0,7.5,-17))
 for _,x in {-18.5,18.5} do part("ShopWall",Vector3.new(1,15,22),Vector3.new(x,7.5,-6)) end
 for _,x in {-13,13} do part("ShopFrontWing",Vector3.new(10,12,1),Vector3.new(x,6,5)) end
 part("ShopRoof",Vector3.new(40,1,24),Vector3.new(0,15,-6))
 part("ShopTrim",Vector3.new(40,0.3,0.3),Vector3.new(0,14.5,6),cyan,Enum.Material.Neon)
 sign("StoreSign","BALL STORE",Vector3.new(28,4,0.4),CFrame.new(0,12,5.6)*CFrame.Angles(0,math.pi,0))
 sign("ComingSoon","FOUR NEW BALLS\nCLAIM FREE",Vector3.new(20,5,0.3),CFrame.new(0,8,-16.3)*CFrame.Angles(0,math.pi,0))
 local counter=part("StoreInteraction",Vector3.new(14,3,3),Vector3.new(0,1.8,-9),Color3.fromRGB(42,59,88))
 part("CounterTrim",Vector3.new(14,0.15,3.1),Vector3.new(0,3.4,-9),cyan,Enum.Material.Neon)
 local prompt=Instance.new("ProximityPrompt");prompt.Name="OpenBallStore";prompt.ActionText="Browse store";prompt.ObjectText="Ball Store";prompt.MaxActivationDistance=10;prompt.HoldDuration=0;prompt.RequiresLineOfSight=false;prompt.Parent=counter
 local area=part("ShopArea",Vector3.new(38,18,28),Vector3.new(0,8,-4));area.Transparency=1;area.CanCollide=false;area.CanTouch=false;area.CanQuery=false
 for _,x in {-33,33} do
  sign("ArenaDirections","ARENAS 1–5  ↑\n↓  ARENAS 6–10",Vector3.new(14,5,0.4),CFrame.new(x,6,8)*CFrame.Angles(0,math.pi,0))
 end
 for _,x in {-68,68,-138,138} do
  for _,z in {-10,10} do
   part("BenchSeat",Vector3.new(12,0.6,3),Vector3.new(x,2,z),Color3.fromRGB(70,85,115))
   part("BenchBack",Vector3.new(12,3,0.5),Vector3.new(x,3,z+(if z<0 then -1.3 else 1.3)))
   for _,dx in {-4,4} do part("BenchLeg",Vector3.new(0.6,2,2),Vector3.new(x+dx,1,z)) end
  end
 end
 for _,x in {-210,-105,105,210} do
  for _,z in {-15,15} do
   part("Planter",Vector3.new(5,2,5),Vector3.new(x,1,z))
   local plant=part("Topiary",Vector3.new(4,5,4),Vector3.new(x,4,z),Color3.fromRGB(62,165,139));plant.Shape=Enum.PartType.Ball
   local lamp=part("LobbyLamp",Vector3.new(0.5,7,0.5),Vector3.new(x+5,3.5,z))
   local cap=part("LampGlow",Vector3.new(2,0.4,2),Vector3.new(x+5,7,z),cyan,Enum.Material.Neon)
   local light=Instance.new("PointLight");light.Color=cyan;light.Brightness=1;light.Range=16;light.Parent=cap
  end
 end
 for _,x in {-11,11} do
  local fixture=part("ShopCeilingLight",Vector3.new(5,0.2,3),Vector3.new(x,14.3,-6),Color3.fromRGB(180,230,255),Enum.Material.Neon)
  local light=Instance.new("PointLight");light.Color=Color3.fromRGB(180,215,255);light.Brightness=1.5;light.Range=24;light.Parent=fixture
 end
 sign("QuickStart","HOW TO PLAY\nStand on a green pad to join\nPick a ball, aim, then watch it fight",Vector3.new(16,5,0.4),CFrame.new(-12,4,13)*CFrame.Angles(0,math.pi,0))
 require(script.Parent.Dispenser).Build(model)
 return model
end
return LobbyExtension
