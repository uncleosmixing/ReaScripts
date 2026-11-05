local Catalog={}
local function Technical(value)
  local s=value:lower()
  return s:match("^%d") or s:find("->",1,true) or s=="mono" or s=="stereo"
    or s=="surround" or s=="beta" or s=="alpha" or s:find("range",1,true)
end
function Catalog.Parse(name,ident,developer,category)
  local format=name:match("^([^:]+):") or "FX"
  local vendor=developer
  local title=name:gsub("^[^:]+:%s*","")
  local instrument=format:lower():match("i$")~=nil
    or (category or ""):lower():find("instrument",1,true)~=nil
    or name:find("!!!VSTi",1,true)~=nil
  if not vendor and format~="JS" then
    local tail=title
    while true do
      local before,value=tail:match("^(.-)%s*%(([^()]*)%)%s*$")
      if not value then break end
      tail=before
      if not Technical(value) then vendor=value; title=before; break end
    end
  end
  vendor=vendor and vendor:match("^%s*(.-)%s*$") or "Other"
  if vendor=="" or Technical(vendor) then vendor="Other" end
  return {name=name,ident=ident or name,title=title,vendor=vendor,format=format,instrument=instrument}
end
local function Metadata()
  local developers,categories={},{}
  local path=reaper.GetResourcePath and reaper.GetResourcePath()
  local file=path and io.open(path.."/reaper-fxtags.ini","r")
  if not file then return developers,categories end
  local section
  for line in file:lines() do
    if line:match("^%[") then section=line:match("^%[(.-)%]")
    else
      local key,value=line:match("^(.-)=(.*)$")
      if key and section=="developer" then developers[key:lower()]=value
      elseif key and section=="category" then categories[key:lower()]=value end
    end
  end
  file:close()
  return developers,categories
end
function Catalog.Scan()
  local list={}
  local developers,categories=Metadata()
  if not reaper.EnumInstalledFX then return list end
  local i=0
  while true do
    local ok,name,ident=reaper.EnumInstalledFX(i)
    if not ok then break end
    local key=(ident or ""):lower():gsub("^.-[\\/]","")
    local fx=Catalog.Parse(name,ident,developers[key] or developers[(ident or ""):lower()],categories[key])
    if not fx.instrument then list[#list+1]=fx end
    i=i+1
  end
  table.sort(list,function(a,b)
    if a.vendor~=b.vendor then return a.vendor:lower()<b.vendor:lower() end
    return a.name:lower()<b.name:lower()
  end)
  return list
end
function Catalog.Filter(list,query)
  local groups,order={},{}
  query=(query or ""):lower()
  for _,fx in ipairs(list) do
    if query=="" or fx.name:lower():find(query,1,true) then
      if not groups[fx.vendor] then groups[fx.vendor]={}; order[#order+1]=fx.vendor end
      groups[fx.vendor][#groups[fx.vendor]+1]=fx
    end
  end
  return groups,order
end
function Catalog.Key(fx)
  local hash=2166136261
  for i=1,#fx.name do hash=((hash ~ fx.name:byte(i))*16777619)&0xffffffff end
  return string.format("%08x",hash)
end
return Catalog
