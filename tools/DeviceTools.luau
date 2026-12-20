-- Play-test helper for checking screens at real device sizes. In Edit, make a ModuleScript named
-- DeviceTools_TEMP in ReplicatedStorage with this source (remove it before saving the place), set
-- ServerStorage.RestaurantariaSaveBackend = "memory", and Play. Client: T.go("ipad", "title")
-- switches the simulated device and lists layout faults; T.many({ keys }, title); T.waitFor(path,
-- seconds). Server: T.steps(ServerStorage.RestaurantariaDebug) plays a pizza's steps.
local T={}
local RunService=game:GetService("RunService")
-- server side: steps of a pizza through the real actions
function T.steps(d)
 local S=game.ReplicatedStorage.Shared
 local MD,PF,Cfg,Rec=require(S.MakeDough),require(S.PrepFood),require(S.Config),require(S.Recipes)
 local H={log={}}
 function H.act(a,t) local r=tostring(d:Invoke("act",{a,t})) if r~="ok" then table.insert(H.log,a..":"..r) end return r end
 function H.flour(id) local reach=Cfg.Make.flourReach for _,y in {-0.45,0,0.45} do local s=MD.flourSampler() local pts={} local half=math.sqrt(reach*reach-y*y)-1e-6 for i=0,40 do for _,p in s.feed({x=-half+2*half*i/40,y=y}) do table.insert(pts,p) end end H.act("flour",{pizzaId=id,points=pts}) end end
 function H.place(id) H.act("placeDough",{pizzaId=id}) end
 function H.roll(id,from,to) for k,deg in {90,0,90} do if k>=from and k<=to then local a=math.rad(deg) H.act("rollDough",{pizzaId=id,x1=-1.2*math.cos(a),y1=-1.2*math.sin(a),x2=1.2*math.cos(a),y2=1.2*math.sin(a)}) end end end
 function H.sauce(id) for k=0,2 do local a=math.pi/2+k*2*math.pi/3 H.act("pourSauce",{pizzaId=id,x=0.4*math.cos(a),y=0.4*math.sin(a)}) end for _,r in {0.3,0.5,0.7} do local pts={} for i=0,40 do local a=2*math.pi*i/40 table.insert(pts,{x=r*math.cos(a),y=r*math.sin(a)}) end H.act("spreadSauce",{pizzaId=id,points=pts}) end end
 function H.cheese(id,n) for i=1,n or PF.SAUCE_CELLS do local c=PF.centroids[i] H.act("addCheese",{pizzaId=id,newStroke=true,points={{x=c.x,y=c.y}}}) end end
 function H.cuts(id,n,from) for k=(from or 0),n-1 do local a=math.rad(k*180/n) H.act("cut",{pizzaId=id,path={{x=math.cos(a)*1.05,y=math.sin(a)*1.05},{x=-math.cos(a)*1.05,y=-math.sin(a)*1.05}}}) end end
 return H
end
local DEV={small={"iphone_7","ActualResolution"},notch={"iphone_17_pro","ActualResolution"},a06={"samsung_galaxy_a06","ActualResolution"},ipad={"ipad_6th_generation","FitToWindow"},ipadpro={"ipad_pro_M5_13in","FitToWindow"},ipad10={"ipad_10th_generation","FitToWindow"},tab={"xiaomi_redmi_pad_se","FitToWindow"},laptop={"average_windows","FitToWindow"},desk={"hd_1080","FitToWindow"},s25={"samsung_galaxy_s25_ultra","ActualResolution"}}
function T.waitFor(path,t) local o=game.Players.LocalPlayer.PlayerGui.Restaurantaria local t0=os.clock() while os.clock()-t0<(t or 12) do local x=o for _,p in string.split(path,".") do x=x and x:FindFirstChild(p) end if x and (not x:IsA("GuiObject") or x.Visible) then return true end task.wait(0.05) end return false end
function T.audit(title)
 local GuiService=game:GetService("GuiService") local pg=game.Players.LocalPlayer.PlayerGui
 local inset=GuiService:GetGuiInset() local full=GuiService:GetInsetArea(Enum.ScreenInsets.None) local dev=GuiService:GetInsetArea(Enum.ScreenInsets.DeviceSafeInsets)
 local lo0,hi0=dev.Min,dev.Max
 local summary=pg.Restaurantaria:FindFirstChild("Root") and pg.Restaurantaria.Root:FindFirstChild("Summary")
 local modal=summary and summary.Visible and (summary:FindFirstChild("LevelUp") or summary:FindFirstChild("Shop") or summary) or nil
 local function shown(o) local p=o while p and p~=pg do if p:IsA("GuiObject") and not p.Visible then return false elseif p:IsA("LayerCollector") and not p.Enabled then return false elseif p:IsA("CanvasGroup") and p.GroupTransparency>0.95 then return false end p=p.Parent end return true end
 local function scaleAbove(o) local k=1 local p=o while p and p~=pg do local s=p:FindFirstChildOfClass("UIScale") if s then k*=s.Scale end p=p.Parent end return k end
 local function path(o) return (o:GetFullName():gsub("^.-PlayerGui%.",""):gsub("^Restaurantaria%.Root%.","")) end
 local function clip(o) local lo,hi=full.Min,full.Max local p=o.Parent while p and p~=pg do if p:IsA("GuiObject") and (p.ClipsDescendants or p:IsA("CanvasGroup")) then lo,hi=lo:Max(p.AbsolutePosition),hi:Min(p.AbsolutePosition+p.AbsoluteSize) end p=p.Parent end return lo,hi end
 local texts,inputs,F={},{},{} local function fault(k,t) F[k]=F[k] or {} table.insert(F[k],t) end
 local function n2(v) return string.format("%d,%d",math.round(v.X),math.round(v.Y)) end
 for _,d in pg:GetDescendants() do
  if not d:IsA("GuiObject") or d:FindFirstAncestorWhichIsA("SurfaceGui") or d:FindFirstAncestor("RestaurantariaDevDiagnostics") or d:FindFirstAncestor("Freecam") or d.Name=="Pencil" or d:GetAttribute("AuditSkip") then continue end
  if modal and not d:IsDescendantOf(modal) then continue end
  local isText=(d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text~="" and d.TextTransparency<0.95
  local isInput=d:IsA("GuiButton") and d.Active
  if not (isText or isInput) or not shown(d) then continue end
  local a,s=d.AbsolutePosition,d.AbsoluteSize local lo,hi=clip(d)
  if s.X<=0 or (s.Y<=0 and not isText) or a.X>=hi.X or a.Y>=hi.Y or a.X+s.X<=lo.X or a.Y+s.Y<=lo.Y then continue end
  if isText then
   local b=d.TextBounds local k=scaleAbove(d)
   local x0=if d.TextXAlignment==Enum.TextXAlignment.Left then a.X elseif d.TextXAlignment==Enum.TextXAlignment.Right then a.X+s.X-b.X else a.X+(s.X-b.X)/2
   local y0=if d.TextYAlignment==Enum.TextYAlignment.Top then a.Y elseif d.TextYAlignment==Enum.TextYAlignment.Bottom then a.Y+s.Y-b.Y else a.Y+(s.Y-b.Y)/2
   local size=d.TextSize*k if d.TextScaled then size=b.Y end
   local label=string.format("%q %.1fpx at %s in %dx%d %s",d.Text:gsub("\n","/"):sub(1,44),size,n2(Vector2.new(x0,y0)),s.X,s.Y,path(d))
   if size<13.9 then fault("text under 14",label) elseif size<15.9 then fault("text 14-16",label) end
   if not d.TextFits then fault("text does not fit",label) end
   if x0<lo.X-1 or y0<lo.Y-1 or x0+b.X>hi.X+1 or y0+b.Y>hi.Y+1 then fault("text clipped or off screen",label) elseif x0<lo0.X-1 or x0+b.X>hi0.X+1 or y0+b.Y>hi0.Y+1 then fault("text outside safe area",label) end
   table.insert(texts,{o=d,a=Vector2.new(x0,y0),b=Vector2.new(x0+b.X,y0+b.Y),label=string.format("%q %s",d.Text:gsub("\n","/"):sub(1,30),path(d))})
  end
  if isInput and not (s.X>=(full.Max.X-full.Min.X)*0.8 and s.Y>=(full.Max.Y-full.Min.Y)*0.6) then
   local row=string.format("%dx%d at %s %s",s.X,s.Y,n2(a),path(d))
   if math.min(s.X,s.Y)<47.5 then fault("touch area under 48",row) end
   if a.X<lo0.X-1 or a.X+s.X>hi0.X+1 or a.Y+s.Y>hi0.Y+1 then fault("control outside safe area",row) end
   table.insert(inputs,{o=d,a=a,b=a+s,label=row})
  end
 end
 local function over(p,q,sl) return math.min(p.b.X,q.b.X)-math.max(p.a.X,q.a.X)>sl and math.min(p.b.Y,q.b.Y)-math.max(p.a.Y,q.a.Y)>sl end
 for i=1,#texts do for j=i+1,#texts do if over(texts[i],texts[j],2) then fault("texts over each other",texts[i].label.."  <>  "..texts[j].label) end end end
 for i=1,#inputs do for j=i+1,#inputs do if over(inputs[i],inputs[j],2) and not inputs[i].o:IsDescendantOf(inputs[j].o) and not inputs[j].o:IsDescendantOf(inputs[i].o) then fault("controls over each other",inputs[i].label.."  <>  "..inputs[j].label) end end end
 local lines={string.format("== %s | screen %s safe %s..%s | texts %d inputs %d",title or "",n2(full.Max-full.Min),n2(lo0-full.Min),n2(hi0-full.Min),#texts,#inputs)}
 for k,rows in F do table.insert(lines,string.format("%s: %d",k,#rows)) for i,r in rows do if i<=10 then table.insert(lines,"   "..r) end end end
 return table.concat(lines,"\n")
end
function T.go(key,title)
 local svc=game:GetService("StudioDeviceSimulatorService") local d=DEV[key]
 if svc:GetDeviceAsync()~=d[1] then svc:SetDeviceAsync(d[1]) task.wait(0.15) svc:SetScalingModeAsync(Enum.DeviceSimulatorScalingMode[d[2]]) end
 task.wait(1.1) return T.audit(key.." "..(title or ""))
end
function T.many(keys,title) local out={} for _,k in keys do table.insert(out,T.go(k,title)) end return table.concat(out,"\n") end
return T
