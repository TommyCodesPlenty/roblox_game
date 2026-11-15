-- Inventory presentation uses confirmed BallInventory / BallLoadout server attributes.
local Players=game:GetService("Players")
local Http=game:GetService("HttpService")
local UIS=game:GetService("UserInputService")
local State=require(script.Parent.State)
local Shared=game.ReplicatedStorage.BallArena
local Stats=require(Shared.BallStats)
local Visuals=require(Shared.BallVisuals)
local Rules=require(Shared.Loadout)
local Inventory={}
local started=false
local ink=Color3.fromRGB(18,23,42)
local slate=Color3.fromRGB(36,45,72)
local cyan=Color3.fromRGB(101,236,255)
local violet=Color3.fromRGB(121,82,224)
local muted=Color3.fromRGB(177,191,222)
local white=Color3.fromRGB(243,248,255)
local function make(class,parent,props)
 local o=Instance.new(class);for k,v in props do o[k]=v end;o.Parent=parent;return o
end
local function round(p,r) make("UICorner",p,{CornerRadius=UDim.new(0,r or 12)}) end
local function label(p,name,value,size)
 return make("TextLabel",p,{Name=name,Text=value,Size=size,BackgroundTransparency=1,TextColor3=white,Font=Enum.Font.GothamBold,TextSize=16,TextWrapped=true})
end
local function button(p,name,value)
 local b=make("TextButton",p,{Name=name,Text=value,BackgroundColor3=slate,TextColor3=white,Font=Enum.Font.GothamBold,TextSize=15,TextWrapped=true,BorderSizePixel=0,AutoButtonColor=true})
 round(b);return b
end
local function decode(value)
 local ok,t=pcall(Http.JSONDecode,Http,value or "{}");return if ok and type(t)=="table" then t else {}
end
function Inventory.Start()
 if started then return end;started=true
 local player=Players.LocalPlayer
 local pg=player:WaitForChild("PlayerGui")
 if pg:FindFirstChild("BallInventoryUI") then return end
 local balls=State.Config.Balls
 local remote=Shared:WaitForChild("SetLoadoutSlot")
 local gui=make("ScreenGui",pg,{Name="BallInventoryUI",ResetOnSpawn=false,DisplayOrder=60,ScreenInsets=Enum.ScreenInsets.DeviceSafeInsets,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
 gui:SetAttribute("Open",false)
 local bag=button(gui,"BallBag","")
 bag.AnchorPoint=Vector2.new(0,.5);bag.Position=UDim2.new(0,12,.38,0);bag.Size=UDim2.fromOffset(60,66)
 make("UIStroke",bag,{Color=cyan,Thickness=2})
 local handle=make("Frame",bag,{Position=UDim2.fromOffset(21,8),Size=UDim2.fromOffset(18,15),BackgroundTransparency=1});round(handle,6)
 make("UIStroke",handle,{Color=white,Thickness=2})
 local sack=make("Frame",bag,{Position=UDim2.fromOffset(12,20),Size=UDim2.fromOffset(36,29),BackgroundColor3=violet,BorderSizePixel=0});round(sack,8)
 for i=1,3 do local dot=make("Frame",sack,{Position=UDim2.fromOffset(4+(i-1)*10,9),Size=UDim2.fromOffset(8,8),BackgroundColor3=cyan,BorderSizePixel=0});round(dot,8) end
 local bagText=label(bag,"Caption","BAG",UDim2.new(1,0,0,16));bagText.Position=UDim2.fromOffset(0,49);bagText.TextSize=11
 local warning=label(gui,"LoadoutWarning","",UDim2.fromOffset(210,65));warning.Position=UDim2.new(0,82,.38,-32);warning.TextColor3=cyan
 local shade=make("TextButton",gui,{Name="Backdrop",Text="",Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(),BackgroundTransparency=.28,AutoButtonColor=false,Visible=false})
 local panel=make("Frame",shade,{Name="Panel",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(.94,.92),BackgroundColor3=ink,Active=true})
 round(panel,16);make("UISizeConstraint",panel,{MaxSize=Vector2.new(1040,730)});make("UIStroke",panel,{Color=cyan,Thickness=2})
 local heading=label(panel,"Title","Ball Bag",UDim2.new(1,-90,0,40));heading.Position=UDim2.fromOffset(16,5);heading.TextSize=24;heading.TextXAlignment=Enum.TextXAlignment.Left
 local close=button(panel,"Close","×");close.Position=UDim2.new(1,-52,0,6);close.Size=UDim2.fromOffset(44,44);close.TextSize=26
 local slotFrame=make("Frame",panel,{Name="LoadoutSlots",Position=UDim2.fromOffset(12,49),Size=UDim2.new(1,-24,0,76),BackgroundTransparency=1})
 local slots={}
 for i=1,3 do
  local cell=make("Frame",slotFrame,{Name="Slot"..i,Position=UDim2.new((i-1)/3,4,0,0),Size=UDim2.new(1/3,-8,1,0),BackgroundTransparency=1})
  local select=button(cell,"Select","");select.Size=UDim2.new(1,0,1,0);select.TextSize=14
  local border=make("UIStroke",select,{Color=violet,Thickness=2})
  local clear=button(cell,"Unequip","×");clear.Position=UDim2.new(1,-44,0,0);clear.Size=UDim2.fromOffset(44,44);clear.BackgroundTransparency=1;clear.TextSize=22
  slots[i]={select=select,clear=clear,border=border}
 end
 local count=label(panel,"EquippedCount","",UDim2.new(1,-24,0,30));count.Position=UDim2.fromOffset(12,130);count.TextSize=14;count.TextColor3=cyan
 local grid=make("ScrollingFrame",panel,{Name="OwnedGrid",Position=UDim2.fromOffset(12,168),Size=UDim2.new(.64,-18,1,-180),BackgroundTransparency=1,BorderSizePixel=0,AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new(),ScrollBarThickness=5,ScrollBarImageColor3=cyan})
 local layout=make("UIGridLayout",grid,{CellPadding=UDim2.fromOffset(9,9),CellSize=UDim2.fromOffset(130,140),SortOrder=Enum.SortOrder.LayoutOrder})
 local detail=make("ScrollingFrame",panel,{Name="Details",Position=UDim2.new(.64,0,0,168),Size=UDim2.new(.36,-12,1,-180),BackgroundColor3=slate,BorderSizePixel=0,AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new(),ScrollBarThickness=4})
 round(detail)
 local content=make("Frame",detail,{Name="Content",Position=UDim2.fromOffset(10,8),Size=UDim2.new(1,-20,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1})
 make("UIListLayout",content,{Padding=UDim.new(0,8),SortOrder=Enum.SortOrder.LayoutOrder})
 local preview=make("ViewportFrame",content,{Name="Preview",LayoutOrder=1,Size=UDim2.new(1,0,0,120),BackgroundTransparency=1,Ambient=Color3.fromRGB(200,200,210),LightDirection=Vector3.new(-1,-1,-1)})
 local title=label(content,"BallName","Select an owned ball",UDim2.new(1,0,0,30));title.LayoutOrder=2
 local stats=label(content,"Stats","",UDim2.new(1,0,0,0));stats.AutomaticSize=Enum.AutomaticSize.Y;stats.LayoutOrder=4;stats.TextSize=15;stats.TextColor3=muted
 local equip=button(content,"EquipAction","");equip.Size=UDim2.new(1,0,0,44);equip.LayoutOrder=3;equip.BackgroundColor3=violet
 local feedback=label(content,"Feedback","",UDim2.new(1,0,0,0));feedback.AutomaticSize=Enum.AutomaticSize.Y;feedback.LayoutOrder=5;feedback.TextColor3=cyan;feedback.TextSize=14
 local counts,loadout={},{"","",""}
 local selected,previewId,signature=nil,nil,nil
 local cards={}
 local busy,replacing=false,false
 local render
 local function locked() return State.InMatch() or player:GetAttribute("LoadoutLocked")==true end
 local function setOpen(open)
  if open and locked() then return end
  if open then
   local shop=pg:FindFirstChild("BallStoreUI");if shop then shop.Enabled=false end
   local economy=pg:FindFirstChild("BallEconomyUI");if economy and economy:FindFirstChild("Backdrop") then economy.Backdrop.Visible=false end
  end
  shade.Visible=open;gui:SetAttribute("Open",open);replacing=false
  if render then render() end
 end
 local function change(id,slot)
  if busy or locked() then return end
  busy=true;feedback.Text="Saving…";render()
  local ok,success,message=pcall(remote.InvokeServer,remote,id,slot)
  busy=false;replacing=false
  feedback.Text=if ok then message or (success and "Loadout updated." or "Please try again.") else "Inventory unavailable. Please try again."
  render()
 end
 local function selectBall(id)
  selected=id;replacing=false;feedback.Text="";render()
 end
 local function resize()
  local small=panel.AbsoluteSize.X<620
  local short=panel.AbsoluteSize.Y<440
  preview.Visible=not small and not short
  for i=1,3 do slots[i].clear.Visible=not small and loadout[i]~="" and not replacing end
  slotFrame.Size=UDim2.new(1,-24,0,if short then 62 else 76)
  count.Position=UDim2.fromOffset(12,if short then 114 else 130)
  local top=if short then 148 else 168
  if small then
   local bottom=if short then 112 else 182
   grid.Position=UDim2.fromOffset(12,top);grid.Size=UDim2.new(1,-24,1,-top-bottom-20)
   detail.Position=UDim2.new(0,12,1,-bottom-10);detail.Size=UDim2.new(1,-24,0,bottom)
   preview.Size=UDim2.new(1,0,0,60)
  else
   grid.Position=UDim2.fromOffset(12,top);grid.Size=UDim2.new(.64,-18,1,-top-12)
   detail.Position=UDim2.new(.64,0,0,top);detail.Size=UDim2.new(.36,-12,1,-top-12)
   preview.Size=UDim2.new(1,0,0,if short then 60 else 120)
  end
  local width=math.max(100,grid.AbsoluteSize.X-8)
  local columns=math.max(2,math.floor((width+9)/130))
  layout.CellSize=UDim2.fromOffset(math.floor((width-(columns-1)*9)/columns),if short then 102 else 138)
 end
 render=function()
  counts=decode(player:GetAttribute("BallInventory"))
  loadout=Rules.Validate(decode(player:GetAttribute("BallLoadout")),counts,balls,false)
  local n=Rules.Count(loadout);local ready=player:GetAttribute("InventoryReady")==true
  local blocked=locked()
  local shop=pg:FindFirstChild("BallStoreUI")
  local economy=pg:FindFirstChild("BallEconomyUI");local other=economy and economy:FindFirstChild("Backdrop") and economy.Backdrop.Visible
  bag.Visible=not blocked and not shade.Visible and not (shop and shop.Enabled) and not other
  warning.Visible=bag.Visible and ready and n<3
  warning.Text=player:GetAttribute("LoadoutMessage") or ""
  if warning.Text=="" then warning.Text="Equip three distinct balls to join an arena ("..n.."/3)." end
  count.Text=if not ready then "Loading inventory…" elseif replacing then "Choose the slot to replace with "..balls[selected].displayName else "ARENA LOADOUT · "..n.."/3 equipped"..(if n<3 then " · Complete all three slots to play" else "")
  for i=1,3 do
   local id=loadout[i];local def=balls[id]
   slots[i].select.Text="SLOT "..i.."\n"..(if def then def.displayName else "Empty")
   slots[i].select.Active=not busy
   slots[i].clear.Visible=def~=nil and not replacing
   slots[i].clear.Active=not busy and not blocked
   slots[i].border.Color=if replacing then cyan else violet
  end
  local ids={} for id,c in counts do if balls[id] and type(c)=="number" and c>0 then table.insert(ids,id) end end table.sort(ids)
  local sig=table.concat(ids,",")
  if sig~=signature then
   signature=sig
   for _,card in cards do card.button:Destroy() end;table.clear(cards)
   for i,id in ids do
    local def=balls[id]
    local card=button(grid,id,"");card.LayoutOrder=i
    local view=make("ViewportFrame",card,{Name="Preview",Position=UDim2.fromScale(.1,.02),Size=UDim2.fromScale(.8,.62),BackgroundTransparency=1,Ambient=Color3.fromRGB(200,200,210)})
    Visuals.Preview(view,def)
    local name=label(card,"BallName",def.displayName,UDim2.fromScale(.94,.23));name.Position=UDim2.fromScale(.03,.63);name.TextSize=14
    local badge=label(card,"Equipped","",UDim2.fromScale(1,.13));badge.Position=UDim2.fromScale(0,.86);badge.TextSize=11;badge.TextColor3=cyan
    local border=make("UIStroke",card,{Color=cyan,Thickness=2,Transparency=1})
    cards[id]={button=card,badge=badge,border=border}
    card.Activated:Connect(function() selectBall(id) end)
   end
   if not selected or not counts[selected] then selected=ids[1] end
  end
  for id,card in cards do
   local slot=table.find(loadout,id)
   card.badge.Text=if slot then "EQUIPPED · SLOT "..slot else ""
   card.border.Transparency=if slot or id==selected then 0 else 1
   card.border.Color=if id==selected then white else cyan
   card.button.BackgroundColor3=if slot then Color3.fromRGB(43,61,97) else slate
  end
  local def=selected and balls[selected]
  title.Text=if def then def.displayName else "Select an owned ball"
  stats.Text=if def then Stats.Summary(def) else "Your owned balls appear here when your inventory finishes loading."
  if def and selected~=previewId then previewId=selected;Visuals.Preview(preview,def) end
  local equipped=selected and table.find(loadout,selected)
  equip.Visible=def~=nil
  equip.Text=if busy then "Saving…" elseif equipped then "Unequip slot "..equipped elseif n<3 then "Equip in slot "..table.find(loadout,"") elseif replacing then "Tap a slot above to replace" else "Choose slot to replace"
  equip.Active=ready and not busy and not blocked
  if player:GetAttribute("SaveMode")=="Temporary" and feedback.Text=="" then feedback.Text="Temporary session: loadout changes will not be saved." end
  resize()
 end
 for i=1,3 do
  slots[i].select.Activated:Connect(function()
   if replacing and selected then change(selected,i)
   elseif loadout[i]~="" then selectBall(loadout[i]) end
  end)
  slots[i].clear.Activated:Connect(function() change("",i) end)
 end
 equip.Activated:Connect(function()
  if busy or not selected or locked() then return end
  local slot=table.find(loadout,selected)
  if slot then change("",slot)
  else
   local empty=table.find(loadout,"")
   if empty then change(selected,empty) else replacing=true;render() end
  end
 end)
 bag.Activated:Connect(function() setOpen(true) end)
 close.Activated:Connect(function() setOpen(false) end)
 shade.Activated:Connect(function() setOpen(false) end)
 panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
 UIS.InputBegan:Connect(function(input,processed) if not processed and input.KeyCode==Enum.KeyCode.Escape and shade.Visible then setOpen(false) end end)
 for _,attr in {"BallInventory","BallLoadout","InventoryReady","SaveMode","LoadoutMessage"} do player:GetAttributeChangedSignal(attr):Connect(render) end
 player:GetAttributeChangedSignal("LoadoutLocked"):Connect(function() if locked() then setOpen(false) else render() end end)
 State.OnChanged(function(m) if m then setOpen(false) else render() end end)
 player.CharacterAdded:Connect(function() setOpen(false) end)
 player.CharacterRemoving:Connect(function() setOpen(false) end)
 local function watch(child)
  if child.Name=="BallStoreUI" then child:GetPropertyChangedSignal("Enabled"):Connect(function() if child.Enabled then setOpen(false) else render() end end)
  elseif child.Name=="BallEconomyUI" then
   local backdrop=child:WaitForChild("Backdrop",5)
   if backdrop then backdrop:GetPropertyChangedSignal("Visible"):Connect(function() if backdrop.Visible then setOpen(false) else render() end end) end
  end
 end
 pg.ChildAdded:Connect(watch);for _,child in pg:GetChildren() do watch(child) end
 render()
end
return Inventory