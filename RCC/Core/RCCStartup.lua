local Startup={}
local first="-- BEGIN RCC AUTOSTART"
local last="-- END RCC AUTOSTART"
local function Read(path)
  local file=io.open(path,"rb")
  if not file then return "" end
  local text=file:read("*a"); file:close(); return text
end
function Startup.WithoutHook(text)
  local a=text:find(first,1,true)
  if not a then return text end
  local b=text:find(last,a,true)
  if not b then return nil end
  return text:sub(1,a-1)..text:sub(b+#last):gsub("^\r?\n","",1)
end
function Startup.Path() return reaper.GetResourcePath().."/Scripts/__startup.lua" end
function Startup.Enabled() return Read(Startup.Path()):find(first,1,true)~=nil end
function Startup.Set(enabled,script)
  local path=Startup.Path()
  local old=Read(path)
  local text=Startup.WithoutHook(old)
  if not text then return false,"Incomplete RCC startup block. Existing startup file was not changed." end
  if enabled then
    local hook=first.."\nlocal function rcc_startup_launch()\n"
      .."  local stamp=tonumber(reaper.GetExtState('RCC_Runtime','heartbeat'))\n"
      .."  if stamp and reaper.time_precise()-stamp<2 then return end\n"
      .."  local id=reaper.AddRemoveReaScript(true,0,"..string.format("%q",script)..",true)\n"
      .."  if id and id>0 then reaper.Main_OnCommand(id,0) end\n"
      .."end\nreaper.defer(rcc_startup_launch)\n"..last.."\n"
    text=text..(text~="" and "\n" or "")..hook
  end
  if text==old then return true end
  if old~="" then
    local backup=io.open(path..".rcc-backup","wb")
    if not backup then return false,"Cannot back up REAPER startup script." end
    local ok=backup:write(old); backup:close()
    if not ok then return false,"Cannot write startup backup." end
  end
  local file,err=io.open(path,"wb")
  if not file then return false,err end
  local ok=file:write(text); file:close()
  if not ok then return false,"Could not save startup script. Backup: "..path..".rcc-backup" end
  return true
end
-- Session-only heartbeat protects both native startup and SWS startup actions.
function Startup.Acquire(toggle)
  local now=reaper.time_precise()
  local heartbeat=tonumber(reaper.GetExtState("RCC_Runtime","heartbeat"))
  if heartbeat and now-heartbeat>=0 and now-heartbeat<2 then
    if toggle then reaper.SetExtState("RCC_Runtime","close_requested","1",false) end
    return false
  end
  reaper.SetExtState("RCC_Runtime","close_requested","",false)
  Startup.Pulse()
  return true
end
function Startup.CloseRequested()
  return reaper.GetExtState("RCC_Runtime","close_requested")=="1"
end
function Startup.Pulse()
  reaper.SetExtState("RCC_Runtime","heartbeat",tostring(reaper.time_precise()),false)
end
return Startup
