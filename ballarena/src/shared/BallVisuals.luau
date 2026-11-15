local V={}
local function part(parent,name,size,color,shape)
 local p=Instance.new("Part");p.Name=name;p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false
 p.Size=size;p.Color=color;p.Material=Enum.Material.SmoothPlastic
 if shape then p.Shape=shape end
 p.Parent=parent;return p
end
function V.Create(parent,def,r)
 local model=Instance.new("Model");model.Name=def.id.."Details";model.Parent=parent
 local out={model=model,items={},phase=1}
 local black=Color3.fromRGB(18,14,12);local white=Color3.fromRGB(255,246,216);local z=r+.06
 local function add(name,x,y,sx,sy,color,phase,angle,depth)
  local p=part(model,name,Vector3.new(sx,sy,depth or .13),color)
  out.items[#out.items+1]={p=p,cf=CFrame.new(x,y,z+#out.items*.012)*CFrame.Angles(0,0,angle or 0),phase=phase}
  return p
 end
 local function eye(x,y,sx,sy,phase,color)
  local p=add("Eye",x,y,sx,sy,color or black,phase,0,.2);local mesh=Instance.new("SpecialMesh");mesh.MeshType=Enum.MeshType.Sphere;mesh.Parent=p
 end
 local function line(x1,y1,x2,y2,width,color,phase)
  add("FaceLine",(x1+x2)/2,(y1+y2)/2,math.sqrt((x2-x1)^2+(y2-y1)^2),width,color,phase,math.atan2(y2-y1,x2-x1))
 end
 if def.id=="SixSeven" then
  local plate=add("NumberPlate",0,0,r*1.5,r*1.2,black)
  local cyan=Color3.fromRGB(110,240,255)
  local segments={
   top={-.19,.40,.19,.40}, middle={-.19,0,.19,0}, bottom={-.19,-.40,.19,-.40},
   upperLeft={-.19,.40,-.19,0}, lowerLeft={-.19,0,-.19,-.40},
   upperRight={.19,.40,.19,0}, lowerRight={.19,0,.19,-.40},
  }
  for _,digit in {{x=-.34,keys={"top","upperLeft","middle","lowerLeft","lowerRight","bottom"}},
   {x=.34,keys={"top","upperRight","lowerRight"}}} do
   for _,key in digit.keys do
    local s=segments[key]
    line((digit.x+s[1])*r,s[2]*r,(digit.x+s[3])*r,s[4]*r,r*.10,cyan)
   end
  end
  for _,x in {-1,1} do add("DigitStripe",x*r*.65,r*.65,r*.18,r*.35,white,nil,x*.3) end
 elseif def.id=="Doge" then
  for _,x in {-1,1} do
   add("Ear",x*r*.53,r*.60,r*.43,r*.53,Color3.fromRGB(118,76,35),nil,x*-.30)
   eye(x*r*.30,r*.17,r*.18,r*.23,nil,black)
   eye(x*r*.27,r*.21,r*.055,r*.06,nil,white)
  end
  eye(0,-r*.25,r*1.05,r*.65,nil,Color3.fromRGB(255,224,162))
  eye(0,-r*.10,r*.27,r*.17,nil,black)
  line(0,-r*.18,0,-r*.37,r*.045,black)
  line(-r*.27,-r*.38,0,-r*.44,r*.045,black)
  line(0,-r*.44,r*.27,-r*.34,r*.045,black)
 elseif def.id=="Troll" then
  for _,x in {-1,1} do
   line(x*r*.25-r*.15,r*.25,x*r*.25+r*.16,r*.30,r*.08,black)
   line(x*r*.25-r*.18,r*.45,x*r*.25+r*.15,r*.38,r*.09,black)
  end
  add("Grin",0,-r*.24,r*1.3,r*.55,black,nil,.10)
  add("Teeth",0,-r*.23,r*1.16,r*.35,white,nil,.10)
  for i=-3,3 do line(i*r*.15,-r*.43,i*r*.15,-r*.03,r*.035,black) end
 elseif def.id=="Verity" then
  for phase=1,3 do
   eye(-r*.32,r*.25,r*.18,r*.35,phase);eye(r*.32,r*.25,r*.18,r*.35,phase)
   if phase==1 then
    for i=0,15 do local x1=-.68+i*.085;local x2=x1+.085;line(x1*r,(-.58+.65*x1*x1)*r,x2*r,(-.58+.65*x2*x2)*r,r*.07,black,phase) end
   elseif phase==2 then line(-r*.65,-r*.35,r*.65,-r*.42,r*.07,black,phase)
   else
    eye(0,-r*.42,r*1.5,r*.85,phase)
    for i=-4,4 do
     local x=i*r*.14;local y=-r*.32+math.abs(i)*r*.025
     local tooth=add("Tooth",x,y,r*.105,r*.23,white,phase);local mesh=Instance.new("SpecialMesh");mesh.MeshType=Enum.MeshType.Sphere;mesh.Parent=tooth
     local t=add("Tooth",x,-r*.59+math.abs(i)*r*.027,r*.105,r*.20,white,phase);local mesh=Instance.new("SpecialMesh");mesh.MeshType=Enum.MeshType.Sphere;mesh.Parent=t
    end
    line(-r*.46,r*.52,-r*.2,r*.42,r*.1,black,phase);line(r*.2,r*.42,r*.46,r*.52,r*.1,black,phase)
   end
  end
 elseif def.id=="Tung" then
  for _,x in {-r*.36,r*.36} do
   eye(x,r*.29,r*.63,r*.78,nil,black);eye(x,r*.29,r*.49,r*.63,nil,white);eye(x,r*.27,r*.31,r*.43)
   line(x-r*.27,r*.85,x+r*.23,r*.75,r*.13,black)
  end
  line(-r*.48,-r*.34,0,-r*.55,r*.16,black);line(0,-r*.55,r*.48,-r*.31,r*.16,black)
  for i=-3,3 do line(i*r*.25,-r*.85,i*r*.25+r*.035,r*.8,r*.025,Color3.fromRGB(111,63,27)) end
  local bat=part(model,"WoodenBat",Vector3.new(def.ability.length,def.ability.radius*2,def.ability.radius*2),Color3.fromRGB(155,91,37));bat.Material=Enum.Material.Wood
  out.bat=bat
 elseif def.id=="CR6" then
  add("OriginalJersey",0,-r*.25,r*1.6,r*.9,Color3.fromRGB(35,110,210))
  local plate=add("Number6",0,-r*.25,r*.65,r*.68,white)
  local gui=Instance.new("SurfaceGui");gui.Face=Enum.NormalId.Back;gui.CanvasSize=Vector2.new(100,100);gui.Parent=plate
  local t=Instance.new("TextLabel");t.Size=UDim2.fromScale(1,1);t.BackgroundTransparency=1;t.Text="6";t.TextColor3=black;t.Font=Enum.Font.GothamBlack;t.TextScaled=true;t.Parent=gui
  for _,x in {-r*.58,r*.58} do add("FootballBoot",x,-r*.95,r*.65,r*.4,black,nil,0,r*.6) end
 elseif def.ability and def.ability.type=="Zone" then
  for i=-1,1 do add("ZoneGrid",i*r*.4,0,r*.035,r*1.5,white) add("ZoneGrid",0,i*r*.4,r*1.5,r*.035,white) end
 else
  local color=Color3.fromRGB(table.unpack(def.visual.color))
  local accent=color:Lerp(Color3.new(1,1,1),.55)
  if def.id=="Heavy" or def.id=="Bastion" then
   for _,x in {-1,1} do
    add("ArmorPlate",x*r*.45,0,r*.5,r*1.3,black,nil,x*.15)
    for _,y in {-1,1} do eye(x*r*.45,y*r*.45,r*.13,r*.13,nil,accent) end
   end
   add("Core",0,0,r*.35,r*.85,accent)
  elseif def.id=="Supernova" then
   for i=0,9 do
    local angle=i*math.pi/5
    local p=add("NovaRay",math.cos(angle)*r*.55,math.sin(angle)*r*.55,r*.55,r*.12,accent,nil,angle)
    p.Material=Enum.Material.Neon
   end
   eye(0,0,r*.65,r*.65,nil,white)
  elseif def.id=="Spark" or def.id=="Ember" then
   for i=-1,1 do
    line(i*r*.4-r*.18,r*.55,i*r*.4+r*.12,0,r*.12,white)
    line(i*r*.4+r*.12,0,i*r*.4-r*.12,-r*.55,r*.12,white)
   end
  elseif def.id=="Bankshot" or def.id=="Ricochet" then
   for i=-1,1 do
    line(-r*.45,i*r*.4-r*.18,0,i*r*.4+r*.12,r*.13,accent)
    line(0,i*r*.4+r*.12,r*.45,i*r*.4-r*.18,r*.13,accent)
   end
  else
   for _,x in {-1,1} do
    add("Visor",x*r*.30,r*.18,r*.40,r*.17,black)
   end
   add("CoreStripe",0,-r*.25,r*.8,r*.13,accent)
  end
 end
 return out
end
function V.Update(v,cf,state,origin,time)
 local phase=if type(state)=="number" and v.model.Name=="VerityDetails" then state else 1
 for _,item in v.items do
  item.p.CFrame=cf*item.cf
  item.p.Transparency=if item.phase and item.phase~=phase then 1 else 0
  if item.p.Name=="FootballBoot" and type(state)=="table" and state.kick then item.p.CFrame*=CFrame.new(state.kick*.7,state.kick*.4,0) end
 end
 if phase~=v.phase and v.items[1] then
  v.phase=phase
  local light=Instance.new("PointLight");light.Color=Color3.fromRGB(255,230,40);light.Range=15;light.Brightness=5;light.Parent=v.items[1].p
  game:GetService("Debris"):AddItem(light,.3)
 end
 if v.bat then
  local g=type(state)=="table" and state or {3,0,3+v.bat.Size.X,0}
  v.bat.Size=Vector3.new(math.sqrt((g[3]-g[1])^2+(g[4]-g[2])^2),v.bat.Size.Y,v.bat.Size.Z)
  local base=origin or cf
  v.bat.CFrame=base*CFrame.new((g[1]+g[3])/2,(g[2]+g[4])/2,.3)*CFrame.Angles(0,0,math.atan2(g[4]-g[2],g[3]-g[1]))
 end
end
function V.Preview(view,def)
 for _,c in view:GetChildren() do if c:IsA("Camera") or c:IsA("WorldModel") or c:IsA("BasePart") then c:Destroy() end end
 local world=Instance.new("WorldModel");world.Parent=view
 local r=2;local body=part(world,"Body",Vector3.one*r*2,Color3.fromRGB(table.unpack(def.visual.color)),Enum.PartType.Ball);body.Material=Enum.Material[def.visual.material]
 local details=V.Create(world,def,r);V.Update(details,CFrame.new(),nil)
 if details.bat then details.bat.Size=Vector3.new(3,.4,.4);details.bat.CFrame=CFrame.new(2,-1,0)*CFrame.Angles(0,0,-.7) end
 local cam=Instance.new("Camera");cam.CFrame=CFrame.lookAt(Vector3.new(0,0,def.id=="Tung" and 10 or 7),Vector3.zero);cam.Parent=view;view.CurrentCamera=cam
end
return V