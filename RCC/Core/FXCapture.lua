local Capture={}
local Catalog=require("FXCatalog")
function Capture.Cancel() end
local function Matches(track,index,fx)
  if reaper.TrackFX_GetNamedConfigParm then
    local ok,ident=reaper.TrackFX_GetNamedConfigParm(track,index,"fx_ident")
    if ok and ident==fx.ident then return true end
  end
  local _,name=reaper.TrackFX_GetFXName(track,index,"")
  return name==fx.name
end
function Capture.Find(fx)
  local tracks={}
  local selected=reaper.GetSelectedTrack(0,0)
  if selected then tracks[#tracks+1]=selected end
  for n=0,reaper.CountTracks(0)-1 do
    local track=reaper.GetTrack(0,n)
    if track~=selected then tracks[#tracks+1]=track end
  end
  if reaper.GetMasterTrack then tracks[#tracks+1]=reaper.GetMasterTrack(0) end
  for _,track in ipairs(tracks) do
    for i=0,reaper.TrackFX_GetCount(track)-1 do
      if Matches(track,i,fx) then
        local hwnd=reaper.TrackFX_GetFloatingWindow(track,i)
        if hwnd then return hwnd end
        if reaper.TrackFX_GetChainVisible and reaper.TrackFX_GetChainVisible(track)==i
            and reaper.CF_GetTrackFXChain and reaper.JS_Window_FindChildByID then
          local chain=reaper.CF_GetTrackFXChain(track)
          if chain then
            local child=reaper.JS_Window_FindChildByID(chain,1076)
            if child then return child end
          end
        end
      end
    end
  end
end
function Capture.Take(fx)
  for _,name in ipairs({"JS_Window_GetClientRect","JS_GDI_GetClientDC","JS_GDI_ReleaseDC",
      "JS_GDI_Blit","JS_LICE_CreateBitmap","JS_LICE_GetDC","JS_LICE_WritePNG","JS_LICE_DestroyBitmap"}) do
    if not reaper[name] then return false,"Screenshot capture requires js_ReaScriptAPI." end
  end
  local hwnd=Capture.Find(fx)
  if not hwnd then return false,"Open this plugin on a track first (floating window or FX chain)." end
  local ok,l,t,r,b=reaper.JS_Window_GetClientRect(hwnd)
  local w,h=(r or 0)-(l or 0),(b or 0)-(t or 0)
  if not ok or w<=0 or h<=0 or w>8192 or h>8192 then return false,"Invalid plugin window size." end
  local dir=reaper.GetResourcePath().."/Data/RCC/FX Screenshots"
  reaper.RecursiveCreateDirectory(dir,0)
  local path=dir.."/"..Catalog.Key(fx).."_"..string.format("%.0f",reaper.time_precise()*1000000)..".png"
  local bmp,dc
  local success,result=pcall(function()
    bmp=reaper.JS_LICE_CreateBitmap(true,w,h)
    if not bmp then error("Bitmap allocation failed") end
    dc=reaper.JS_GDI_GetClientDC(hwnd)
    if not dc then error("Plugin window capture failed") end
    reaper.JS_GDI_Blit(reaper.JS_LICE_GetDC(bmp),0,0,dc,0,0,w,h,"SRCCOPY")
    return reaper.JS_LICE_WritePNG(path,bmp,false)
  end)
  if dc then reaper.JS_GDI_ReleaseDC(hwnd,dc) end
  if bmp then reaper.JS_LICE_DestroyBitmap(bmp) end
  if not success or not result then return false,"Could not save the screenshot. Keep the plugin window visible." end
  reaper.SetExtState("RCC_FX_Images",Catalog.Key(fx),path,true)
  return true,"Screenshot updated."
end
return Capture
