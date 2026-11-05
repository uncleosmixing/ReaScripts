local Panel={}
local Catalog=require("FXCatalog")
local UI=require("UIUtils")
local Help=require("RCCHelp")
local Capture=require("FXCapture")
local images={}
local function Hint(ctx,text)
  if reaper.ImGui_IsItemHovered(ctx) then Help.Show(ctx,text) end
end
local function Add(state,fx,target)
  local track=target or reaper.GetSelectedTrack(0,0)
  if not track then state.fx_status="Select a destination track first."; return end
  reaper.Undo_BeginBlock()
  local index=reaper.TrackFX_AddByName(track,fx.name,false,-1)
  reaper.Undo_EndBlock("RCC: add "..fx.title,-1)
  if index>=0 then reaper.TrackFX_Show(track,index,3) end
  state.fx_status=index>=0 and ("Added: "..fx.title) or ("Could not load: "..fx.title)
end
function Panel.UpdateDrag(ctx,state)
  local fx=state.fx_drag
  if not fx then return end
  if reaper.ImGui_IsKeyPressed(ctx,reaper.ImGui_Key_Escape()) then
    state.fx_drag=nil
    if reaper.TrackCtl_SetToolTip then reaper.TrackCtl_SetToolTip("",0,0,false) end
    return
  end
  local mx,my=reaper.GetMousePosition()
  local rect=state.fx_browser_rect
  local inside=rect and mx>=rect.x and mx<=rect.right and my>=rect.y and my<=rect.bottom
  local track=not inside and reaper.GetTrackFromPoint and reaper.GetTrackFromPoint(mx,my)
  if track and reaper.ValidatePtr2 and not reaper.ValidatePtr2(0,track,"MediaTrack*") then track=nil end
  local down=reaper.JS_Mouse_GetState and (reaper.JS_Mouse_GetState(1)&1)==1
    or (not reaper.JS_Mouse_GetState and reaper.ImGui_IsMouseDown(ctx,0))
  if not down then
    state.fx_drag=nil
    if reaper.TrackCtl_SetToolTip then reaper.TrackCtl_SetToolTip("",0,0,false) end
    if track then Add(state,fx,track) end
    return
  end
  if reaper.TrackCtl_SetToolTip then
    local label="Drop on a track: "..fx.title
    if track and reaper.GetTrackName then
      local _,name=reaper.GetTrackName(track)
      local number=reaper.GetMediaTrackInfo_Value and reaper.GetMediaTrackInfo_Value(track,"IP_TRACKNUMBER")
      local destination=(number and number>0) and (string.format("%02d",number).."  "..name) or name
      label="◀  "..destination.."\n     "..fx.title
    end
    reaper.TrackCtl_SetToolTip(label,mx+16,my-10,true)
  end
end
local function Image(ctx,fx)
  local key=Catalog.Key(fx)
  local path=reaper.GetExtState("RCC_FX_Images",key)
  local cached=images[key]
  if not cached or cached.path~=path or cached.ctx~=ctx then
    if cached and cached.image then pcall(reaper.ImGui_Detach,cached.ctx,cached.image) end
    cached={path=path,ctx=ctx}; images[key]=cached
    if path~="" then
      local ok,img=pcall(reaper.ImGui_CreateImage,path)
      if ok and img then cached.image=img; reaper.ImGui_Attach(ctx,img) end
    end
  end
  return cached.image
end
function Panel.Draw(ctx,state)
  local wx,wy=reaper.ImGui_GetWindowPos(ctx)
  local ww,wh=reaper.ImGui_GetWindowSize(ctx)
  state.fx_browser_rect={x=wx,y=wy,right=wx+ww,bottom=wy+wh}
  state.fx_catalog=state.fx_catalog or Catalog.Scan()
  state.fx_open=state.fx_open or {}
  local width,height=reaper.ImGui_GetContentRegionAvail(ctx)
  local theme=UI.Theme()
  reaper.ImGui_PushStyleVar(ctx,reaper.ImGui_StyleVar_FrameRounding(),4)
  reaper.ImGui_PushStyleVar(ctx,reaper.ImGui_StyleVar_FramePadding(),8,3)
  reaper.ImGui_PushStyleVar(ctx,reaper.ImGui_StyleVar_ItemSpacing(),6,6)
  local refresh_size=reaper.ImGui_GetFrameHeight(ctx)
  reaper.ImGui_SetNextItemWidth(ctx,math.max(1,width-refresh_size-6))
  reaper.ImGui_PushStyleColor(ctx,reaper.ImGui_Col_FrameBg(),theme.panel_bg)
  reaper.ImGui_PushStyleColor(ctx,reaper.ImGui_Col_FrameBgHovered(),theme.panel_bg)
  reaper.ImGui_PushStyleColor(ctx,reaper.ImGui_Col_FrameBgActive(),theme.panel_bg)
  local changed,query=reaper.ImGui_InputText(ctx,"##fx_search",state.fx_query or "")
  reaper.ImGui_PopStyleColor(ctx,3)
  if changed then state.fx_query=query end
  Hint(ctx,"Search installed effects by name, manufacturer or format.")
  reaper.ImGui_SameLine(ctx,nil,6)
  local rx,ry=reaper.ImGui_GetCursorScreenPos(ctx)
  if reaper.ImGui_InvisibleButton(ctx,"##fx_refresh",refresh_size,refresh_size) then state.fx_catalog=Catalog.Scan() end
  local dl=reaper.ImGui_GetWindowDrawList(ctx)
  local hovered=reaper.ImGui_IsItemHovered(ctx)
  local color=hovered and theme.accent or theme.text_dim
  reaper.ImGui_DrawList_AddRectFilled(dl,rx,ry,rx+refresh_size,ry+refresh_size,hovered and theme.button_hover or theme.panel_bg,4)
  local cx,cy=rx+refresh_size/2,ry+refresh_size/2
  reaper.ImGui_DrawList_PathArcTo(dl,cx,cy,6,0.25,5.5,32)
  reaper.ImGui_DrawList_PathStroke(dl,color,0,1.5)
  reaper.ImGui_DrawList_AddTriangleFilled(dl,cx+7,cy-6,cx+7,cy-1,cx+2,cy-3,color)
  Hint(ctx,"Refresh the list of installed REAPER effects.")
  local groups,order=Catalog.Filter(state.fx_catalog,state.fx_query)
  local child_h=math.max(40,height-60)
  reaper.ImGui_PushStyleColor(ctx,reaper.ImGui_Col_ChildBg(),0x00000000)
  reaper.ImGui_PushStyleVar(ctx,reaper.ImGui_StyleVar_WindowPadding(),0,0)
  if reaper.ImGui_BeginChild(ctx,"##fx_cards",0,child_h,0,0) then
    if #order==0 then reaper.ImGui_TextDisabled(ctx,"No matching effects") end
    for _,vendor in ipairs(order) do
      local x,y=reaper.ImGui_GetCursorScreenPos(ctx)
      local w=reaper.ImGui_GetContentRegionAvail(ctx)
      local dl=reaper.ImGui_GetWindowDrawList(ctx)
      local open=state.fx_open[vendor] or (state.fx_query or "")~=""
      if UI.BrowserDisclosure(ctx,"##fx_vendor_"..vendor,vendor,w,open) then state.fx_open[vendor]=not open end
      if open then
        for _,fx in ipairs(groups[vendor]) do
          x,y=reaper.ImGui_GetCursorScreenPos(ctx)
          local card_x=x+12
          local card_w=w-12
          local preview_h=96
          local card_h=preview_h+32
          local img=reaper.ImGui_IsRectVisible(ctx,w,card_h) and Image(ctx,fx)
          -- Artwork sits directly on the RCC background, without a tile plate.
          if img then
            local iw,ih=reaper.ImGui_Image_GetSize(img)
            local scale=math.min(math.min(card_w-16,240)/iw,(preview_h-8)/ih)
            local dw,dh=iw*scale,ih*scale
            local ix=math.floor(card_x+(card_w-dw)/2+0.5)
            local iy=math.floor(y+4+(preview_h-dh)/2+0.5)
            reaper.ImGui_DrawList_AddImage(dl,img,ix,iy,ix+dw,iy+dh)
          else
            UI.CenterTextInRect(ctx,dl,card_x,y+8,card_w,preview_h-8,"FX",0xA3B1A9FF)
          end
          local label=fx.title
          while #label>3 and UI.TextWidth(ctx,label)>card_w-48 do label=label:sub(1,-2) end
          -- The camera occupies the edge, not the label's centering axis.
          UI.CenterTextInRect(ctx,dl,card_x,y+preview_h+4,card_w,20,label,0xC9D4CEFF)
          reaper.ImGui_InvisibleButton(ctx,"##fx_card_"..Catalog.Key(fx),w-32,card_h)
          if reaper.ImGui_IsItemActive(ctx) and reaper.ImGui_IsMouseDragging(ctx,0,6) then
            state.fx_drag=state.fx_drag or fx
          end
          Hint(ctx,fx.name.."\nDrag onto a track to add the effect.\nDouble-click: add to selected track.\nRight-click: artwork and insertion options.")
          if reaper.ImGui_IsItemHovered(ctx) and reaper.ImGui_IsMouseDoubleClicked(ctx,0) then Add(state,fx) end
          if reaper.ImGui_BeginPopupContextItem(ctx,"##fx_menu_"..Catalog.Key(fx)) then
            if reaper.ImGui_MenuItem(ctx,"Add to selected track") then Add(state,fx) end
            if reaper.ImGui_MenuItem(ctx,"Capture plugin screenshot...") then
              local _,message=Capture.Take(fx)
              state.fx_status=message
            end
            if reaper.ImGui_MenuItem(ctx,"Choose screenshot...") then
              local ok,path=reaper.GetUserFileNameForRead("","Plugin screenshot","")
              if ok then reaper.SetExtState("RCC_FX_Images",Catalog.Key(fx),path,true) end
            end
            if reaper.ImGui_MenuItem(ctx,"Remove screenshot") then reaper.SetExtState("RCC_FX_Images",Catalog.Key(fx),"",true) end
            reaper.ImGui_EndPopup(ctx)
          end
          local after_x,after_y=reaper.ImGui_GetCursorScreenPos(ctx)
          local camera_x,camera_y=x+w-28,y+preview_h+4
          reaper.ImGui_SetCursorScreenPos(ctx,camera_x,camera_y)
          local camera_clicked=reaper.ImGui_InvisibleButton(ctx,"##fx_camera_"..Catalog.Key(fx),24,20)
          local color=reaper.ImGui_IsItemHovered(ctx) and theme.accent or theme.text_dim
          reaper.ImGui_DrawList_AddRect(dl,camera_x+4,camera_y+6,camera_x+20,camera_y+16,color,2,nil,1.3)
          reaper.ImGui_DrawList_AddCircle(dl,camera_x+12,camera_y+11,3,color,24,1.3)
          reaper.ImGui_DrawList_AddLine(dl,camera_x+8,camera_y+4,camera_x+14,camera_y+4,color,1.3)
          Hint(ctx,"Capture this plugin's already open window in one click.")
          if camera_clicked then
            local ok,message=Capture.Take(fx)
            state.fx_status=message
            if not ok then reaper.ShowMessageBox(message,"RCC FX Screenshot",0) end
          end
          reaper.ImGui_SetCursorScreenPos(ctx,after_x,after_y)
          -- Register the restored layout position even when filtering leaves
          -- this as the last card in the child window.
          reaper.ImGui_Dummy(ctx,0,0)
        end
      end
    end
  end
  reaper.ImGui_EndChild(ctx)
  reaper.ImGui_PopStyleVar(ctx)
  reaper.ImGui_PopStyleColor(ctx)
  reaper.ImGui_TextDisabled(ctx,state.fx_status or "Double-click an effect to add it to the selected track.")
  reaper.ImGui_PopStyleVar(ctx,3)
end
return Panel
