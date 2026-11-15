local L={}
function L.Build(root)
 local model=Instance.new("Model");model.Name="MainLobby";model.Parent=root
 local spawn=root:FindFirstChild("LobbySpawn");if spawn then spawn.CFrame=CFrame.new(0,.5,20);spawn.Transparency=1 end
 local function part(name,size,pos,color)
  local p=Instance.new("Part");p.Name=name;p.Anchored=true;p.Size=size;p.Position=pos;p.Color=color;p.Material=Enum.Material.SmoothPlastic;p.TopSurface=Enum.SurfaceType.Smooth;p.BottomSurface=Enum.SurfaceType.Smooth;p.Parent=model;return p
 end
 -- One ground surface is built by ArenaBuilder. No coplanar walkway overlays.
 local holders=Instance.new("Folder");holders.Name="Dispensers";holders.Parent=model
 local D=require(script.Parent.Dispenser)
 D.Build(holders,"Brainrot",Vector3.new(-9,0,-3))
 D.Build(holders,"Normal",Vector3.new(9,0,-3))
 for _,x in {-68,68,-138,138} do
  for _,z in {-10,10} do
   part("BenchSeat",Vector3.new(12,.6,3),Vector3.new(x,2,z),Color3.fromRGB(70,85,115))
   part("BenchBack",Vector3.new(12,3,.5),Vector3.new(x,3,z+(if z<0 then -1.3 else 1.3)),Color3.fromRGB(45,57,76))
   for _,dx in {-4,4} do part("BenchLeg",Vector3.new(.6,2,2),Vector3.new(x+dx,1,z),Color3.fromRGB(45,57,76)) end
  end
 end
 for _,x in {-210,-105,105,210} do for _,z in {-15,15} do
  part("Planter",Vector3.new(5,2,5),Vector3.new(x,1,z),Color3.fromRGB(40,50,65))
  local plant=part("Topiary",Vector3.new(4,5,4),Vector3.new(x,4,z),Color3.fromRGB(62,135,108));plant.Shape=Enum.PartType.Ball
  part("LobbyLamp",Vector3.new(.5,7,.5),Vector3.new(x+5,3.5,z),Color3.fromRGB(55,66,80))
  local cap=part("LampCap",Vector3.new(2,.4,2),Vector3.new(x+5,7,z),Color3.fromRGB(190,205,215))
  local light=Instance.new("PointLight");light.Color=Color3.fromRGB(215,230,255);light.Brightness=.45;light.Range=10;light.Parent=cap
 end end
 return model
end
return L