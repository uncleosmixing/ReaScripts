local Photo = {}
local slots={}
local load_error
function Photo.GetError() return load_error end
function Photo.Draw(ctx,path,x,y,size,slot,opaque)
  slot=slot or "model"
  local saved=slots[slot] or {}
  local active_path,image,active_ctx=saved.path,saved.image,saved.ctx
  local dl=reaper.ImGui_GetWindowDrawList(ctx)
  -- Dark artwork needs a light neutral plate; product cutouts keep smoked RCC.
  local plate=slot=="brand" and 0xB7C5BFFF or (opaque and 0xF5F5F5FF or 0x1C2329FF)
  reaper.ImGui_DrawList_AddRectFilled(dl,x,y,x+size,y+size,plate,6)
  reaper.ImGui_DrawList_AddRect(dl,x,y,x+size,y+size,0x71877D44,6)
  if active_path~=path or active_ctx~=ctx then
    if image and active_ctx and reaper.ImGui_Detach then pcall(reaper.ImGui_Detach,active_ctx,image) end
    active_path,image,active_ctx,load_error=path,nil,ctx,nil
    if path and reaper.ImGui_CreateImage then
      local ok,result=pcall(reaper.ImGui_CreateImage,path)
      if ok then
        image=result
        if reaper.ImGui_Attach then reaper.ImGui_Attach(ctx,image) end
      else load_error=tostring(result) end
    end
  end
  slots[slot]={path=active_path,image=image,ctx=active_ctx}
  if image then
    local padding=slot=="brand" and 10 or 6
    local w,h=size-padding*2,size-padding*2
    if reaper.ImGui_Image_GetSize then
      local iw,ih=reaper.ImGui_Image_GetSize(image)
      local scale=math.min(w/iw,h/ih); w,h=iw*scale,ih*scale
    end
    local ix,iy=math.floor(x+(size-w)/2+0.5),math.floor(y+(size-h)/2+0.5)
    reaper.ImGui_DrawList_AddImage(dl,image,ix,iy,ix+math.floor(w+0.5),iy+math.floor(h+0.5))
  else
    local cx,cy=x+size/2,y+size*0.48
    local radius=size*0.28
    local lx,ly
    for i=0,24 do
      local angle=math.pi+math.pi*i/24
      local px,py=cx+math.cos(angle)*radius,cy+math.sin(angle)*radius
      if lx then reaper.ImGui_DrawList_AddLine(dl,lx,ly,px,py,0x5CFFB688,3) end
      lx,ly=px,py
    end
    reaper.ImGui_DrawList_AddRectFilled(dl,cx-radius-4,cy-2,cx-radius+7,cy+size*0.25,0x5CFFB688,4)
    reaper.ImGui_DrawList_AddRectFilled(dl,cx+radius-7,cy-2,cx+radius+4,cy+size*0.25,0x5CFFB688,4)
  end
end
return Photo
