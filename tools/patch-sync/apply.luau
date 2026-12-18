-- Studio side of the patch sync (Edit datamodel, through the Studio MCP's execute_luau): Studio
-- refuses web requests from that code, so src/ goes in as text. Run this once per Studio
-- session; then, for each sync, fill _G.P with mkpatch.py's output and `return _G.applyPatch()`.
-- Every entry is checked (what Studio holds, what it becomes, that it compiles) before anything is
-- replaced: either all of it goes in or none.
_G.fnv=function(s) local h=0x811c9dc5 for i=1,#s do h=bit32.bxor(h,s:byte(i)) local lo=bit32.band(h,0xffff) local hi=bit32.rshift(h,16) h=(lo*0x0193+ bit32.lshift(bit32.band(lo*0x0100+hi*0x0193,0xffff),16))%4294967296 end return h end
_G.find=function(path) local o=game for _,n in string.split(path,".") do if o==game then o=game:GetService(n) else o=o:FindFirstChild(n) end if not o then return nil end end return o end
_G.applyPatch=function()
  local built={} local bad={}
  for k,e in _G.P do
    local cls,base,len,h,ops=e[1],e[2],e[3],e[4],e[5]
    local old=_G.find(k) local src=""
    if base then
      if not old or #old.Source~=base[1] or _G.fnv(old.Source)~=base[2] then table.insert(bad,k.." base differs") continue end
      local L={} local pos=1 local s=old.Source
      while pos<=#s do local e2=string.find(s,"\n",pos,true) if not e2 then table.insert(L,string.sub(s,pos)) break end table.insert(L,string.sub(s,pos,e2)) pos=e2+1 end
      local out={} for _,op in ops do if type(op)=="table" then for i=op[1],op[2] do table.insert(out,L[i]) end else table.insert(out,op) end end
      src=table.concat(out)
    else if old then table.insert(bad,k.." exists already") continue end src=ops[1] end
    if #src~=len or _G.fnv(src)~=h then table.insert(bad,string.format("%s target differs %d/%d",k,#src,len)) continue end
    local f,err=loadstring(src) if not f then table.insert(bad,k.." compile: "..tostring(err)) continue end
    built[k]={cls,src,old}
  end
  if #bad>0 then return "NOT applied:\n"..table.concat(bad,"\n") end
  local n=0
  for k,b in built do
    local parts=string.split(k,".") local name=table.remove(parts) local parent=_G.find(table.concat(parts,"."))
    local s=Instance.new(b[1]) s.Name=name s.Source=b[2]
    if b[3] then for _,c in b[3]:GetChildren() do c.Parent=s end for a,v in b[3]:GetAttributes() do s:SetAttribute(a,v) end b[3].Parent=nil end
    s.Parent=parent n+=1
  end
  return "applied "..n
end
