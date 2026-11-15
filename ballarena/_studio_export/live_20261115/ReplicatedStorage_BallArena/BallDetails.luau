local Details = {}
local function part(parent, name, size, color)
	local p = Instance.new("Part")
	p.Name, p.Size, p.Color = name, size, color
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
	p.Parent = parent
	return p
end
function Details.Create(parent, def, radius)
	local self = {items = {}, zones = {}, def = def, parent = parent, radius = radius}
	local dark, cream = Color3.fromRGB(20,18,25), Color3.fromRGB(255,239,195)
	local r = radius
	local function add(name,x,y,w,h,color,angle)
		local p = part(parent,name,Vector3.new(w*r,h*r,.12),color)
		table.insert(self.items,{part=p,offset=CFrame.new(x*r,y*r,r+.2+#self.items*.015)*CFrame.Angles(0,0,angle or 0)})
		return p
	end
	if def.id == "SixSeven" then
		add("Display",0,0,1.5,1.2,dark)
		local segments = {
			top={0,.4,.4,.10}, middle={0,0,.4,.10}, bottom={0,-.4,.4,.10},
			ul={-.2,.2,.10,.4}, ll={-.2,-.2,.10,.4}, ur={.2,.2,.10,.4}, lr={.2,-.2,.10,.4},
		}
		for _,digit in {{x=-.34,keys={"top","ul","middle","ll","lr","bottom"}},{x=.34,keys={"top","ur","lr"}}} do
			for _,key in digit.keys do
				local s=segments[key]
				add("Digit",digit.x+s[1],s[2],s[3],s[4],Color3.fromRGB(105,240,255))
			end
		end
	elseif def.id == "Doge" then
		for _,x in {-1,1} do
			add("Ear",x*.53,.6,.4,.5,Color3.fromRGB(120,76,30),-x*.3)
			add("Eye",x*.3,.15,.15,.2,dark)
		end
		add("Muzzle",0,-.25,1,.55,cream)
		add("Nose",0,-.12,.23,.15,dark)
		add("Smile",0,-.4,.5,.06,dark)
	elseif def.id == "Troll" or def.id == "Verity" or def.id == "Tung" then
		for _,x in {-1,1} do
			add("Eye",x*.3,.25,.18,.25,dark)
			add("Brow",x*.3,.5,.35,.09,dark,-x*.2)
		end
		self.mouth=add("Grin",0,-.3,1.2,.4,dark)
		if def.id == "Troll" then
			for i=-3,3 do add("Tooth",i*.15,-.3,.1,.28,cream) end
		end
	elseif def.id == "CR6" then
		add("Jersey",0,-.3,1.4,.8,Color3.fromRGB(35,110,210))
		for _,x in {-1,1} do add("Boot",x*.5,-.8,.5,.3,dark) end
	end
	if def.ability and def.ability.type == "Bat" then
		self.bat=part(parent,"WoodenBat",Vector3.new(def.ability.length,1,1),Color3.fromRGB(155,91,37))
		self.bat.Material=Enum.Material.Wood
	end
	return self
end
function Details.Update(self, cf, state, origin)
	for _,item in self.items do item.part.CFrame=cf*item.offset end
	if self.def.id=="Verity" and self.mouth then
		local phase=if type(state)=="number" then state else 1
		self.mouth.Size=Vector3.new(self.radius*1.2,self.radius*(if phase==2 then .08 elseif phase==3 then .65 else .25),.12)
	end
	if self.bat then
		local g=type(state)=="table" and state
		if g and g[4] and origin then
			self.bat.Size=Vector3.new(math.sqrt((g[3]-g[1])^2+(g[4]-g[2])^2),1,1)
			self.bat.CFrame=origin*CFrame.new((g[1]+g[3])/2,(g[2]+g[4])/2,.3)*CFrame.Angles(0,0,math.atan2(g[4]-g[2],g[3]-g[1]))
		else self.bat.CFrame=cf*CFrame.new(self.radius+2,0,0) end
	end
	local zones=type(state)=="table" and state.zones or {}
	for i,zone in zones do
		if not origin then break end
		local p=self.zones[i]
		if not p then
			p=part(self.parent,"DamageZone",Vector3.one,Color3.fromRGB(table.unpack(self.def.visual.accent)))
			p.Transparency=.85
			local outline=Instance.new("SelectionBox");outline.Adornee=p;outline.SurfaceTransparency=1;outline.Color3=p.Color;outline.LineThickness=.03;outline.Parent=p
			self.zones[i]=p
		end
		p.Size=Vector3.new(zone.x2-zone.x1,zone.y2-zone.y1,.04)
		p.CFrame=origin*CFrame.new((zone.x1+zone.x2)/2,(zone.y1+zone.y2)/2,-3)
	end
	for i=#self.zones,#zones+1,-1 do self.zones[i]:Destroy();self.zones[i]=nil end
end
return Details
