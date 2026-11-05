local Help=require("RCCHelp")
local TunerPanel={}
local UIUtils=require("UIUtils")
local Detector=require("TunerDetector")
local WindowStyle=require("RCCWindowStyle")
local samples,work={},{}
local function Update(state,enabled)
  reaper.gmem_attach("RCC_ANALYZER_TAP")
  local now=reaper.time_precise()
  reaper.gmem_write(41000,enabled and now or 0)
  if not enabled then state.tuner_result=nil; state.tuner_last_frequency=nil; return end
  if now-(state.tuner_last_update or 0)<0.1 then return end
  state.tuner_last_update=now
  local sequence=reaper.gmem_read(41002)
  if sequence==(state.tuner_sequence or -1) then
    if now-(state.tuner_signal_time or 0)>0.35 then state.tuner_result=nil end
    return
  end
  state.tuner_sequence=sequence; state.tuner_signal_time=now
  local count=math.min(1536,math.floor(reaper.gmem_read(41004)))
  if count<768 then state.tuner_result=nil; return end
  local write=math.floor(reaper.gmem_read(41003))
  for i=1,count do samples[i]=reaper.gmem_read(41200+(write-count+i-1)%2048) end
  for i=count+1,#samples do samples[i]=nil end
  local frequency,confidence=Detector.Detect(samples,reaper.gmem_read(41001),work)
  if frequency and confidence>=0.85 then
    local previous=state.tuner_last_frequency
    if previous and math.abs(12*math.log(frequency/previous)/math.log(2))<0.5 then frequency=previous*0.55+frequency*0.45 end
    state.tuner_last_frequency=frequency
    state.tuner_result=Detector.Note(frequency,state.tuner_a4 or 440,state.tuner_preset or 1)
    state.tuner_result.frequency=frequency
    state.tuner_result.confidence=confidence
  else state.tuner_result=nil; state.tuner_last_frequency=nil end
end
function TunerPanel.SetMode(state,mode)
  state.tuner_mode=mode
  state.tuner_enabled=mode~="off"
  if mode=="compact" then state.tuner_compact_visible=true end
  if mode=="off" then state.tuner_compact_visible=false end
  if mode=="full" then
    state.ui_collapsed_panels=state.ui_collapsed_panels or {}
    state.ui_collapsed_panels.tuner=false
  end
  if mode=="off" then
    state.tuner_result=nil; state.tuner_display=nil; state.tuner_last_frequency=nil
    reaper.gmem_attach("RCC_ANALYZER_TAP"); reaper.gmem_write(41000,0)
  end
end
function TunerPanel.HeaderLayout(x,width,title_w)
  local meter_w=math.max(28,math.min(112,width-title_w-122))
  local meter_x=x+width-4-meter_w
  return x+title_w+10,meter_x,meter_w,meter_x-6
end
function TunerPanel.DrawHeader(ctx,state,x,y,small_font,small_font_size,band_right)
  local mode=state.tuner_mode or "off"
  local dl=reaper.ImGui_GetWindowDrawList(ctx)
  local color=mode~="off" and 0x5CFFB6FF or 0x8C94A0FF
  -- Rounded U-shaped fork, rather than a square three-pronged glyph.
  local cx=math.floor(x+9)+0.5
  local top=math.floor(y+4)+0.5
  reaper.ImGui_DrawList_AddLine(dl,cx-4,top,cx-4,top+6,color,1.7)
  reaper.ImGui_DrawList_AddLine(dl,cx+4,top,cx+4,top+6,color,1.7)
  local px,py=cx+4,top+6
  for i=1,12 do
    local a=math.pi*i/12
    local nx,ny=cx+math.cos(a)*4,top+6+math.sin(a)*4
    reaper.ImGui_DrawList_AddLine(dl,px,py,nx,ny,color,1.7)
    px,py=nx,ny
  end
  reaper.ImGui_DrawList_AddLine(dl,cx,top+10,cx,top+15,color,1.7)
  reaper.ImGui_SetCursorScreenPos(ctx,x,y+1)
  local clicked=reaper.ImGui_InvisibleButton(ctx,"##header_tuner",18,20)
  if clicked then
    if mode=="full" then
      state.tuner_compact_visible=not state.tuner_compact_visible
    else
      TunerPanel.SetMode(state,mode=="compact" and "off" or "compact")
    end
  end
  if reaper.ImGui_IsItemClicked(ctx,1) then TunerPanel.SetMode(state,mode=="full" and "off" or "full") end
  if reaper.ImGui_IsItemHovered(ctx) then
    Help.Show(ctx,"Left: show/hide compact readout only\nRight: full tuner first in Metering / completely off\nInput: monitor signal (MIX, one instrument)")
  end
  Help.DrawToggle(ctx,x+24,y,small_font,small_font_size)
  mode=state.tuner_mode or "off"
  Update(state,mode~="off" and state.tuner_enabled~=false)
  local view=Detector.UpdateDisplay(state,state.tuner_result,reaper.time_precise())
  if mode~="off" and state.tuner_compact_visible then
    local bx=math.floor(x+48)
    local br=math.max(bx+36,math.floor(band_right or bx+54))
    reaper.ImGui_DrawList_AddRectFilled(dl,bx,y+3,br,y+21,0x0D1319FF,4)
    reaper.ImGui_DrawList_AddRect(dl,bx+0.5,y+3.5,br-0.5,y+20.5,0x4A5B6966,4)
    local ready=view.valid and view.settled
    local green,muted=0x5CFFB6FF,0x414B56FF
    local left=ready and (view.in_tune or view.cents<0) and green or muted
    local right=ready and (view.in_tune or view.cents>0) and green or muted
    reaper.ImGui_DrawList_AddTriangleFilled(dl,bx+6,y+8,bx+6,y+16,bx+11,y+12,left)
    reaper.ImGui_DrawList_AddTriangleFilled(dl,br-6,y+8,br-6,y+16,br-11,y+12,right)
    UIUtils.CenterTextInRect(ctx,dl,bx+12,y+3,br-bx-24,18,view.valid and view.name or "--",
      view.in_tune and green or 0xDEE5EDFF,small_font,13)
  end
end
function TunerPanel.Draw(ctx,state,small_font,small_font_size)
  local api=UIUtils.GetDrawApi()
  if not api then return end
  reaper.ImGui_PushFont(ctx,small_font,small_font_size or 10)
  local x,y=reaper.ImGui_GetCursorScreenPos(ctx)
  local width=reaper.ImGui_GetContentRegionAvail(ctx)
  local height,_,anim=UIUtils.GetCollapsiblePanelHeight(state,"tuner",144,22)
  local right=x+width
  local dl=api.get_draw_list(ctx)
  UIUtils.DrawInstrumentPanel(dl,api,x,y,right,y+height,6)
  UIUtils.DrawCollapsibleModuleLabel(ctx,dl,api,x,y,"GUITAR TUNER","tuner",state,small_font,small_font_size)
  local function center(text,bx,by,bw,bh,color,size)
    UIUtils.CenterTextInRect(ctx,dl,bx,by,bw,bh,text,color,small_font,size or small_font_size or 10)
  end
  reaper.ImGui_SetCursorScreenPos(ctx,right-42,y+2)
  if UIUtils.PremiumMonitorButton(ctx,"ON##tuner",34,18,state.tuner_enabled) then
    state.tuner_enabled=not state.tuner_enabled
  end
  if reaper.ImGui_IsItemHovered and reaper.ImGui_IsItemHovered(ctx) then
    Help.Show(ctx,"Monitor signal: use MIX and one guitar input. No tracks are created, muted or disarmed.")
  end
  local active=state.tuner_enabled and anim>0.96
  if not state.tuner_mode then Update(state,active) end
  local view=Detector.UpdateDisplay(state,state.tuner_result,reaper.time_precise())
  if UIUtils.BeginAnimatedPanelBodyClip(ctx,x,y,right,y+height,anim) then
    local valid=view.valid
    local ready=valid and view.settled
    local cents=valid and view.cents or 0
    local green,dim,muted,amber=0x5CFFB6FF,0x8C94A0FF,0x343D47FF,0xD4B16CFF
    local color=ready and (view.in_tune and green or 0xD8DEE5FF) or dim
    local cx=x+width/2
    center(valid and view.name or "--",cx-44,y+25,88,36,color,32)
    -- Arrows point towards the note: raise flat strings, lower sharp strings.
    local lc=ready and (view.in_tune and green or (cents<0 and amber or muted)) or muted
    local rc=ready and (view.in_tune and green or (cents>0 and amber or muted)) or muted
    reaper.ImGui_DrawList_AddTriangleFilled(dl,cx-68,y+35,cx-68,y+51,cx-57,y+43,lc)
    reaper.ImGui_DrawList_AddTriangleFilled(dl,cx+68,y+35,cx+68,y+51,cx+57,y+43,rc)
    local badge_w=math.min(82,(width-32)/3)
    reaper.ImGui_DrawList_AddRectFilled(dl,x+8,y+68,x+8+badge_w,y+86,0x151B21FF,4)
    reaper.ImGui_DrawList_AddRectFilled(dl,right-8-badge_w,y+68,right-8,y+86,0x151B21FF,4)
    center(valid and string.format("%.2f Hz",view.frequency) or "-- Hz",x+8,y+68,badge_w,18,dim)
    center(ready and string.format("%+.1f ct",cents) or "-- ct",right-8-badge_w,y+68,badge_w,18,ready and (view.in_tune and green or amber) or dim)
    local status=not active and "OFF" or (not valid and "LISTEN" or (not ready and "ATTACK" or (view.in_tune and "IN TUNE" or "TUNE")))
    center(status,x+8+badge_w,y+68,width-16-2*badge_w,18,view.in_tune and green or dim)
    local left,rr,gy=x+14,right-14,y+99
    local mid=(left+rr)/2
    api.line(dl,left,gy,rr,gy,0x2B343EFF,1)
    for tick=-50,50,10 do
      local tx=left+(tick+50)/100*(rr-left)
      api.line(dl,tx,gy-3,tx,gy+3,tick==0 and 0x5CFFB688 or 0x46515EFF,tick==0 and 2 or 1)
    end
    if ready then
      local pos=left+(math.max(-50,math.min(50,cents))+50)/100*(rr-left)
      local bar_color=view.in_tune and green or amber
      reaper.ImGui_DrawList_AddRectFilled(dl,math.min(mid,pos),gy-2,math.max(mid,pos)+1,gy+2,bar_color,2)
      api.line(dl,pos,gy-5,pos,gy+5,bar_color,2)
    end
    reaper.ImGui_SetCursorScreenPos(ctx,x+8,y+116)
    state.tuner_preset=state.tuner_preset or 1
    if UIUtils.PremiumMonitorButton(ctx,Detector.presets[state.tuner_preset].name.."##tuner_preset",88,18,false) then
      state.tuner_preset=state.tuner_preset%#Detector.presets+1
      state.tuner_last_frequency=nil; state.tuner_display=nil
    end
    reaper.ImGui_SetCursorScreenPos(ctx,right-94,y+116)
    if UIUtils.PremiumMonitorButton(ctx,string.format("A4 %.1f",state.tuner_a4 or 440).."##tuner_calibrate",86,18,false) then
      reaper.ImGui_OpenPopup(ctx,"##tuner_calibration")
    end
    UIUtils.EndAnimatedPanelBodyClip(ctx,true)
  end
  -- Calibration is an RCC popup, never a default blue native slider.
  local colors,vars=WindowStyle.Push(ctx)
  if reaper.ImGui_BeginPopup(ctx,"##tuner_calibration") then
    reaper.ImGui_TextDisabled(ctx,"REFERENCE PITCH / A4")
    local calibration=state.tuner_a4 or 440
    reaper.ImGui_Text(ctx,string.format("%.1f Hz",calibration))
    local function step(label,amount)
      if UIUtils.PremiumMonitorButton(ctx,label,48,18,false) then
        state.tuner_a4=math.max(430,math.min(450,calibration+amount))
        state.tuner_display=nil
      end
    end
    step("-1",-1); reaper.ImGui_SameLine(ctx); step("-0.1",-0.1)
    reaper.ImGui_SameLine(ctx); step("+0.1",0.1); reaper.ImGui_SameLine(ctx); step("+1",1)
    if UIUtils.PremiumMonitorButton(ctx,"RESET 440 Hz",216,18,false) then state.tuner_a4=440; state.tuner_display=nil end
    reaper.ImGui_EndPopup(ctx)
  end
  WindowStyle.Pop(ctx,colors,vars)
  reaper.ImGui_SetCursorScreenPos(ctx,x,y)
  reaper.ImGui_Dummy(ctx,width,height)
  reaper.ImGui_PopFont(ctx)
end
return TunerPanel
