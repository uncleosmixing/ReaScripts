-- @description Room Control Center (RCC)
-- @author Uncle Os (uncleosmixing)
-- @version 2.0.1
-- @changelog
--   + Fix cursor extent on startup/collapsed monitor and clipped child lifecycle.
--   + Respect saved/docked window geometry; prevent tiny dock overflows.
--   + Sample and FX browsers, plugin screenshots and track drag-and-drop.
--   + MIX/REF comparison, integrated loudness, tuner and AutoEq profile browser.
--   + Native startup, toolbar toggle, shared tooltips and UI/performance improvements.
--   + Enhanced ReaPack metadata tags for better searchability (RCC, Room Control Center, uncleosmixing)
-- @link https://github.com/uncleosmixing/ReaScripts
-- @about
--   # Room Control Center (RCC)
--
--   Dockable monitoring, metering, reference playback and headphone correction
--   control center for REAPER.
--
--   Keywords: RCC, Room Control Center, uncleosmixing, Uncle Os, Monitoring, Metering.
--
--   Requires ReaImGui.

local script_dir = debug.getinfo(1, "S").source:match("@?(.*[\\/])") or ""
local script_file = debug.getinfo(1,"S").source:gsub("^@","")
package.path = script_dir .. "?.lua;"
  .. script_dir .. "Shared/?.lua;"
  .. script_dir .. "../Shared/?.lua;"
  .. script_dir .. "UI/?.lua;"
  .. script_dir .. "Core/?.lua;"
  .. package.path

local RCCModule = require("RCCModule")
RCCModule.ReloadAll()

local MonitorPanel = require("MonitorPanel")
local MonitorManager = require("MonitorManager")
local UIUtils = require("UIUtils")
local SampleBrowserPanel = require("SampleBrowserPanel")
local FXBrowserPanel = require("FXBrowserPanel")
local FXCapture = require("FXCapture")
local CpuMonitor = require("CpuMonitor")
local TunerPanel = require("TunerPanel")
local Help = require("RCCHelp")
local Startup = require("RCCStartup")

if not reaper.ImGui_CreateContext then
  reaper.ShowMessageBox("Room Control Center requires ReaImGui.", "RCC", 0)
  return
end

local _,_,action_section,action_command=reaper.get_action_context()
if not Startup.Acquire(action_command and action_command>0) then return end
local ctx = reaper.ImGui_CreateContext("RCC")
local font_size = 15
local font = reaper.ImGui_CreateFont("sans-serif", font_size)
reaper.ImGui_Attach(ctx, font)
local small_font_size = 10
local small_font = reaper.ImGui_CreateFont("sans-serif", small_font_size)
reaper.ImGui_Attach(ctx, small_font)

local state = MonitorManager.CreateState()
state.active_tab = state.active_tab or "metering"
-- Native toolbar toggle: a second invocation stops this deferred UI script.
-- Monitoring FX remain installed and keep their current settings.
if reaper.set_action_options then reaper.set_action_options(5) end
reaper.atexit(function()
  SampleBrowserPanel.Stop(state)
  FXCapture.Cancel()
  reaper.SetExtState("RCC_Runtime","heartbeat","",false)
  reaper.SetExtState("RCC_Runtime","close_requested","",false)
  if reaper.set_action_options then reaper.set_action_options(8) end
end)
local function SetInitialWindowSize()
  -- Docked and previously saved sizes belong to the ReaImGui/REAPER host.
  -- Repeated Cond_Always resizing to the primary work-area edge can fight
  -- host docking, especially with secondary monitors and fractional scaling.
  if reaper.ImGui_SetNextWindowSize and reaper.ImGui_Cond_FirstUseEver then
    reaper.ImGui_SetNextWindowSize(ctx, 300, 720, reaper.ImGui_Cond_FirstUseEver())
  end
end

local function SetDockingPreference()
  if not reaper.ImGui_SetNextWindowDockID then
    return
  end

  local dock_id = reaper.GetExtState("RCC", "dock_id")
  dock_id = tonumber(dock_id)
  if dock_id and dock_id ~= 0 then
    reaper.ImGui_SetNextWindowDockID(ctx, dock_id, reaper.ImGui_Cond_FirstUseEver())
  end
end

local function RememberDockID()
  if not reaper.ImGui_GetWindowDockID then
    return
  end

  local dock_id = reaper.ImGui_GetWindowDockID(ctx)
  if dock_id and dock_id ~= 0 then
    reaper.SetExtState("RCC", "dock_id", tostring(dock_id), true)
  end
end

local TAB_DEFS = {
  { id = "metering", label = "Metering" },
  { id = "sample", label = "Sample" },
  { id = "fx", label = "FX" },
}

local function DrawAppTitle(ctx)
  local draw_list = reaper.ImGui_GetWindowDrawList(ctx)
  local x, y = reaper.ImGui_GetCursorScreenPos(ctx)
  local width = reaper.ImGui_GetContentRegionAvail(ctx)
  local height = 24
  local right = x + width
  local bottom = y + height

  local title = "RCC"
  local text_h = 14
  if reaper.ImGui_CalcTextSize then
    local _, measured_h = reaper.ImGui_CalcTextSize(ctx, title)
    text_h = measured_h or text_h
  end

  reaper.ImGui_DrawList_AddLine(draw_list, x, bottom - 1, right, bottom - 1, 0xFFFFFF22, 1.0)
  reaper.ImGui_DrawList_AddLine(draw_list, x, bottom, right, bottom, 0x00000066, 1.0)
  reaper.ImGui_DrawList_AddText(
    draw_list,
    x + 4,
    math.floor(y + (height - text_h) * 0.5 - 1 + 0.5),
    UIUtils.STYLE.text,
    title
  )

  local title_w = reaper.ImGui_CalcTextSize(ctx, title)
  reaper.ImGui_SetCursorScreenPos(ctx,x+4,y)
  reaper.ImGui_InvisibleButton(ctx,"##rcc_settings",title_w,24)
  if reaper.ImGui_BeginPopupContextItem(ctx,"##rcc_startup_settings") then
    local enabled=Startup.Enabled()
    if reaper.ImGui_MenuItem(ctx,"Run RCC on REAPER startup",nil,enabled) then
      local ok,err=Startup.Set(not enabled,script_file)
      if not ok then reaper.ShowMessageBox(err,"RCC startup",0) end
    end
    reaper.ImGui_EndPopup(ctx)
  end
  local tuner_x,meter_x,meter_w,band_right=TunerPanel.HeaderLayout(x,width,title_w)
  TunerPanel.DrawHeader(ctx,state,tuner_x,y,small_font,small_font_size,band_right)
  if meter_w >= 28 then
    CpuMonitor.Draw(ctx, draw_list, meter_x, y + 6, meter_w, 11)
  end
  reaper.ImGui_SetCursorScreenPos(ctx, x, y + height)
  reaper.ImGui_Dummy(ctx, 0, 0) -- register cursor extent before a clipped frame can end
end

local function DrawTabBar(ctx, state)
  local draw_list = reaper.ImGui_GetWindowDrawList(ctx)
  local x, y = reaper.ImGui_GetCursorScreenPos(ctx)
  local width = reaper.ImGui_GetContentRegionAvail(ctx)
  local tab_h = 24
  local pad_x = 4
  local gap = 2
  local corner_r = 4
  local text_pad = 16

  local tab_w = 44
  local tabs_w = #TAB_DEFS * tab_w + math.max(0,#TAB_DEFS-1) * gap
  local cx = x + math.max(0,math.floor((width-tabs_w)*0.5+0.5))
  local theme = UIUtils.Theme()

  -- suppress focus rectangle on invisible buttons
  if reaper.ImGui_PushStyleColor then
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Border(), 0x00000000)
  end

  for _, tab in ipairs(TAB_DEFS) do
    local active = state.active_tab == tab.id

    local tw = tab_w

    -- hover detection
    reaper.ImGui_SetCursorScreenPos(ctx, cx, y)
    if reaper.ImGui_InvisibleButton(ctx, "##tab_" .. tab.id, tw, tab_h) then
      state.active_tab = tab.id
    end
    if reaper.ImGui_IsItemHovered(ctx) then Help.Show(ctx,tab.label) end

    local hovered = reaper.ImGui_IsItemHovered(ctx)

    if active then
      reaper.ImGui_DrawList_AddRectFilled(draw_list, cx, y, cx + tw, y + tab_h, theme.button_active, corner_r)
      reaper.ImGui_DrawList_AddRect(draw_list, cx, y, cx + tw, y + tab_h, theme.button_active_border, corner_r, nil, 1.0)
    end

    local text_col = active and theme.accent or (hovered and theme.text or theme.text_dim)

    UIUtils.DrawTabIcon(draw_list,tab.id,cx+tw/2,y+tab_h/2,text_col)

    cx = cx + tw + gap
  end

  if reaper.ImGui_PopStyleColor then
    reaper.ImGui_PopStyleColor(ctx, 1)
  end

  reaper.ImGui_SetCursorScreenPos(ctx, x, y + tab_h + 4)
  reaper.ImGui_Dummy(ctx, 0, 0) -- register cursor extent before a clipped frame can end
end

local function HandleGlobalReaperShortcuts()
  local item_active = reaper.ImGui_IsAnyItemActive and reaper.ImGui_IsAnyItemActive(ctx)
  if item_active then return end

  local mods = reaper.ImGui_GetKeyMods and reaper.ImGui_GetKeyMods(ctx) or 0
  local ctrl_flag = reaper.ImGui_Mod_Ctrl and reaper.ImGui_Mod_Ctrl() or 0
  local shift_flag = reaper.ImGui_Mod_Shift and reaper.ImGui_Mod_Shift() or 0
  local ctrl = ctrl_flag ~= 0 and ((mods & ctrl_flag) ~= 0)
  local shift = shift_flag ~= 0 and ((mods & shift_flag) ~= 0)

  local function key_pressed(key_fn)
    return key_fn and reaper.ImGui_IsKeyPressed and reaper.ImGui_IsKeyPressed(ctx, key_fn())
  end

  if key_pressed(reaper.ImGui_Key_Space) then
    if state.sample_preview_playing or state.sample_preview_waiting then
      SampleBrowserPanel.Stop(state)
      if reaper.GetPlayState()==0 then return end
    end
    reaper.Main_OnCommandEx(40044, 0, 0)
  elseif ctrl and shift and key_pressed(reaper.ImGui_Key_Z) then
    reaper.Main_OnCommandEx(40030, 0, 0)
  elseif ctrl and key_pressed(reaper.ImGui_Key_Y) then
    reaper.Main_OnCommandEx(40030, 0, 0)
  elseif ctrl and key_pressed(reaper.ImGui_Key_Z) then
    reaper.Main_OnCommandEx(40029, 0, 0)
  elseif ctrl and key_pressed(reaper.ImGui_Key_S) then
    reaper.Main_OnCommandEx(40026, 0, 0)
  elseif not ctrl and not shift and key_pressed(reaper.ImGui_Key_R) then
    reaper.Main_OnCommandEx(1013, 0, 0)
  end
end

local function Loop()
  if Startup.CloseRequested() then return end
  Startup.Pulse()
  reaper.ImGui_PushFont(ctx, font, font_size)
  SetInitialWindowSize()

  SetDockingPreference()

  local flags = 0
  if reaper.ImGui_WindowFlags_NoScrollbar then
    flags = flags | reaper.ImGui_WindowFlags_NoScrollbar()
  end
  if reaper.ImGui_WindowFlags_NoScrollWithMouse then
    flags = flags | reaper.ImGui_WindowFlags_NoScrollWithMouse()
  end

  UIUtils.RefreshTheme(false)
  reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_WindowBg(), UIUtils.ThemeColor("window_bg", 0x303030FF))
  local visible, open = reaper.ImGui_Begin(ctx, "RCC", true, flags)
  if visible then
    HandleGlobalReaperShortcuts()
    RememberDockID()

    DrawAppTitle(ctx)
    DrawTabBar(ctx, state)
    SampleBrowserPanel.Update(state,state.active_tab=="sample")
    if state.active_tab~="fx" then FXCapture.Cancel() end

    if state.active_tab == "sample" then
      SampleBrowserPanel.Draw(ctx, state, nil, nil, small_font, small_font_size)
    elseif state.active_tab == "fx" then
      FXBrowserPanel.Draw(ctx,state)
    else
      MonitorPanel.Draw(ctx, state, MonitorManager, small_font, small_font_size)
    end

    reaper.ImGui_End(ctx)
  end
  FXBrowserPanel.UpdateDrag(ctx,state)
  reaper.ImGui_PopStyleColor(ctx, 1)

  reaper.ImGui_PopFont(ctx)

  if open then
    reaper.defer(Loop)
  elseif reaper.ImGui_DestroyContext then
    reaper.ImGui_DestroyContext(ctx)
  end
end

reaper.defer(Loop)
