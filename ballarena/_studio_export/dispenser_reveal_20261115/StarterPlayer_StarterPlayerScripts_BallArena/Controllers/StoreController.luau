local Players=game:GetService("Players")
local PPS=game:GetService("ProximityPromptService")
local UIS=game:GetService("UserInputService")
local RunService=game:GetService("RunService")
local State=require(script.Parent.State)
local Catalogue=require(game.ReplicatedStorage.BallArena.StoreCatalogue)
local Http=game:GetService('HttpService')
local Visuals=require(game.ReplicatedStorage.BallArena.BallVisuals)
local Store={}
local started=false
local player=Players.LocalPlayer
local cyan=Color3.fromRGB(85,225,255)
local panel=Color3.fromRGB(18,24,43)
local muted=Color3.fromRGB(165,185,210)
local function make(class,props,parent)
 local v=Instance.new(class);for k,x in props do v[k]=x end;v.Parent=parent;return v
end
local function round(v)
 make("UICorner",{CornerRadius=UDim.new(0,12)},v)
end
local function text(parent,name,value,pos,size,font)
 local t=make("TextLabel",{Name=name,Text=value,Position=pos,Size=size,BackgroundTransparency=1,TextColor3=Color3.new(1,1,1),TextScaled=true,TextWrapped=true,Font=font or Enum.Font.GothamBold},parent)
 make("UITextSizeConstraint",{MaxTextSize=24,MinTextSize=10},t);return t
end
local function button(parent,name,value,pos,size)
 local b=make("TextButton",{Name=name,Text=value,Position=pos,Size=size,BackgroundColor3=Color3.fromRGB(36,48,72),TextColor3=Color3.new(1,1,1),TextScaled=true,Font=Enum.Font.FredokaOne,AutoButtonColor=false},parent)
 round(b);make("UITextSizeConstraint",{MaxTextSize=23,MinTextSize=12},b)
 local function normal() b.BackgroundColor3=if b:GetAttribute("Selected") then Color3.fromRGB(36,118,145) else Color3.fromRGB(36,48,72) end
 b.MouseEnter:Connect(function() b.BackgroundColor3=Color3.fromRGB(52,96,120) end)
 b.MouseLeave:Connect(normal)
 b.MouseButton1Down:Connect(function() b.BackgroundColor3=Color3.fromRGB(28,140,167) end)
 b.MouseButton1Up:Connect(normal)
 b:GetAttributeChangedSignal("Selected"):Connect(normal)
 return b
end
function Store.Start()
 if started then return end;started=true
 local pg=player:WaitForChild("PlayerGui")
 local previous=pg:FindFirstChild("BallStoreUI");if previous then return end
 local gui=make("ScreenGui",{Name="BallStoreUI",ResetOnSpawn=false,Enabled=false,DisplayOrder=50,ZIndexBehavior=Enum.ZIndexBehavior.Sibling},pg)
 local shade=make("TextButton",{Name="Backdrop",Text="",AutoButtonColor=false,Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(),BackgroundTransparency=0.28},gui)
 local window=make("Frame",{Name="Window",AnchorPoint=Vector2.new(0.5,0.5),Position=UDim2.fromScale(0.5,0.5),Size=UDim2.fromScale(0.9,0.86),BackgroundColor3=panel,ClipsDescendants=true},gui);round(window)
 make("UISizeConstraint",{MaxSize=Vector2.new(1040,760)},window)
 make("UIStroke",{Color=cyan,Thickness=2,Transparency=0.2},window)
 text(window,"Title","Ball Store",UDim2.new(0.04,0,0,12),UDim2.new(0.7,0,0,40),Enum.Font.FredokaOne)
 local close=button(window,"Close","×",UDim2.new(1,-56,0,10),UDim2.fromOffset(44,44))
 local tabs={}
 local activeTab="All"
 for i,name in {"All","Balls","Skins"} do
  tabs[name]=button(window,name,name,UDim2.new(0.04+(i-1)*0.3,0,0,64),UDim2.new(0.28,0,0,44))
 end
 local grid=make("ScrollingFrame",{Name="ProductGrid",Position=UDim2.new(0.04,0,0,120),Size=UDim2.new(0.92,0,1,-136),BackgroundColor3=Color3.fromRGB(24,33,54),BorderSizePixel=0,ScrollBarThickness=5,ScrollBarImageColor3=cyan,AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new()},window);round(grid)
 local cards=make("Frame",{Name="Cards",Size=UDim2.new(1,-16,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,Position=UDim2.fromOffset(8,8)},grid)
 local layout=make("UIGridLayout",{CellPadding=UDim2.fromOffset(12,12),CellSize=UDim2.fromOffset(180,140),SortOrder=Enum.SortOrder.LayoutOrder},cards)
 local empty=text(grid,"EmptyState","New balls coming soon!",UDim2.fromScale(0.08,0.24),UDim2.fromScale(0.84,0.25),Enum.Font.FredokaOne)
 empty.TextColor3=cyan
 local hint=text(grid,"EmptyHint","Check back for new balls and skins.",UDim2.fromScale(0.1,0.51),UDim2.fromScale(0.8,0.13));hint.TextColor3=muted
 local details=make("ScrollingFrame",{Name="ProductDetails",Visible=false,Position=UDim2.new(0.61,0,0,120),Size=UDim2.new(0.35,0,1,-136),BackgroundColor3=Color3.fromRGB(28,40,61),BorderSizePixel=0,AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new(),ScrollBarThickness=4},window);round(details)
 local detailContent=make("Frame",{Size=UDim2.new(1,-16,0,550),Position=UDim2.fromOffset(8,8),BackgroundTransparency=1},details)
 local preview=make("ViewportFrame",{Name="Preview",Size=UDim2.new(1,0,0,130),BackgroundColor3=panel},detailContent);round(preview)
 local fields={}
 for i,name in {"Name","Description","Health","ImpactDamage","Ability","Price"} do
  fields[name]=text(detailContent,name,"",UDim2.fromOffset(0,140+(i-1)*48),UDim2.new(1,0,0,40))
 end
 local action=button(detailContent,"Action","",UDim2.fromOffset(0,440),UDim2.new(1,0,0,44))
 action.Visible=false;action.Active=false;action.Selectable=false
 local selectedItem,busy
 local remote=game.ReplicatedStorage.BallArena:WaitForChild("ClaimBall")
 local function owned(id)
  local ok,counts=pcall(Http.JSONDecode,Http,player:GetAttribute("BallInventory") or "{}")
  return ok and (counts[id] or 0)>0
 end
 local function refreshAction()
  if not selectedItem then return end
  local has=owned(selectedItem.id)
  action.Text=if has then "Owned" elseif busy then "Claiming…" else "Claim"
  action.Active=not has and not busy;action.Selectable=action.Active
 end
 action.Activated:Connect(function()
  if busy or not selectedItem or owned(selectedItem.id) then return end
  busy=true;refreshAction()
  local ok,success,message=pcall(remote.InvokeServer,remote,selectedItem.id)
  busy=false
  refreshAction()
  if not ok or not success then fields.Price.Text=if ok then message or "Try again." else "Store unavailable." end
 end)
 player:GetAttributeChangedSignal("BallInventory"):Connect(refreshAction)
 local function clearSelection()
  details.Visible=false;action.Visible=false;grid.Size=UDim2.new(0.92,0,1,-136)
 end
 local function selectItem(item)
  selectedItem=item
  details.Visible=true;grid.Size=UDim2.new(0.54,0,1,-136)
  fields.Name.Text=item.name or item.id
  fields.Description.Text=item.description or ""
  fields.Health.Text="Health: "..tostring(item.health or "—")
  fields.ImpactDamage.Text="Impact damage: "..tostring(item.impactDamage or "—")
  fields.Ability.Text="Ability: "..tostring(item.ability or "None")
  fields.Price.Text=item.price and ("Price: "..tostring(item.price)) or ""
  local state=Catalogue.States[item.state] and item.state or "unavailable"
  refreshAction()
  action.Visible=true
  for _,v in preview:GetChildren() do if v:IsA("WorldModel") or v:IsA("Camera") then v:Destroy() end end
  Visuals.Preview(preview,State.Config.Balls[item.id])
 end
 local function render()
  clearSelection()
  for _,v in cards:GetChildren() do if v:IsA("GuiObject") then v:Destroy() end end
  local count=0
  for _,item in Catalogue.Items do
   if activeTab=="All" or item.category==activeTab then
    count+=1
    local card=button(cards,item.id,item.name or item.id,UDim2.new(),UDim2.fromOffset(180,140));card.LayoutOrder=count
    card.Activated:Connect(function()
     for _,v in cards:GetChildren() do if v:IsA("TextButton") then v:SetAttribute("Selected",v==card) end end
     selectItem(item)
    end)
   end
  end
  empty.Visible=count==0;hint.Visible=count==0
  for name,b in tabs do b:SetAttribute("Selected",name==activeTab) end
 end
 local function inArea()
  local root=workspace:FindFirstChild("BallArena")
  local lobby=root and root:FindFirstChild("MainLobby")
  local area=lobby and lobby:FindFirstChild("ShopArea")
  local c=player.Character;local hrp=c and c:FindFirstChild("HumanoidRootPart")
  local hum=c and c:FindFirstChildOfClass("Humanoid")
  if not area or not hrp or not hum or hum.Health<=0 then return false end
  local p=area.CFrame:PointToObjectSpace(hrp.Position)
  return math.abs(p.X)<=area.Size.X/2 and math.abs(p.Y)<=area.Size.Y/2 and math.abs(p.Z)<=area.Size.Z/2
 end
 local function closeStore() gui.Enabled=false;clearSelection() end
 close.Activated:Connect(closeStore);shade.Activated:Connect(closeStore)
 for name,b in tabs do b.Activated:Connect(function() activeTab=name;render() end) end
 PPS.PromptTriggered:Connect(function(prompt,triggerPlayer)
  if triggerPlayer and triggerPlayer~=player then return end
  if prompt.Name~="OpenBallStore" or State.InMatch() or not inArea() then return end
  activeTab="All";render();gui.Enabled=true
 end)
 State.OnChanged(function(match) if match then closeStore() end end)
 player.CharacterAdded:Connect(closeStore)
 player.CharacterRemoving:Connect(closeStore)
 UIS.InputBegan:Connect(function(input,processed)
  if not processed and input.KeyCode==Enum.KeyCode.Escape and gui.Enabled then closeStore() end
 end)
 local elapsed=0
 RunService.Heartbeat:Connect(function(dt)
  elapsed+=dt;if elapsed<0.15 then return end;elapsed=0
  if gui.Enabled and (State.InMatch() or not inArea()) then closeStore() end
  local root=workspace:FindFirstChild("BallArena");local lobby=root and root:FindFirstChild("MainLobby")
  local counter=lobby and lobby:FindFirstChild("StoreInteraction")
  local prompt=counter and counter:FindFirstChild("OpenBallStore")
  if prompt then prompt.Enabled=not State.InMatch() and not gui.Enabled end
  local width=grid.AbsoluteSize.X-28
  local columns=math.max(1,math.floor((width+12)/172))
  layout.CellSize=UDim2.fromOffset(math.max(100,(width-(columns-1)*12)/columns),140)
 end)
 render()
end
return Store
