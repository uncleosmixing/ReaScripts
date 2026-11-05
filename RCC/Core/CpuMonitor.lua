local Help=require("RCCHelp")
local CpuMonitor = {}
local last_poll, value
local background_window
local cleanup_registered = false
local watched_window, close_time

local function WatchClose(window)
  if watched_window == window then return end
  if watched_window and reaper.JS_WindowMessage_Release then
    reaper.JS_WindowMessage_Release(watched_window, "WM_CLOSE")
  end
  watched_window, close_time = nil, nil
  if reaper.JS_WindowMessage_Intercept and reaper.JS_WindowMessage_Intercept(window, "WM_CLOSE", false) then
    watched_window = window
  end
end

local function ServiceClose()
  if not watched_window then return end
  if not reaper.JS_Window_IsWindow(watched_window) then watched_window = nil; return end
  local ok, _, timestamp = reaper.JS_WindowMessage_Peek(watched_window, "WM_CLOSE")
  if ok and timestamp ~= close_time then
    close_time = timestamp
    reaper.JS_Window_Show(watched_window, "HIDE")
    background_window = watched_window
  end
end

local function FindMeter()
  local title = reaper.JS_Localize and reaper.JS_Localize("Performance Meter", "common") or "Performance Meter"
  return reaper.JS_Window_Find(title, true)
end

local function EnsureMeter()
  local window = FindMeter()
  if window then WatchClose(window); return window end
  if not reaper.JS_Window_Show then return nil end
  reaper.Main_OnCommand(40240, 0)
  window = FindMeter()
  if not window then return nil end
  reaper.JS_Window_Show(window, "HIDE")
  background_window = window
  WatchClose(window)
  if not cleanup_registered then
    cleanup_registered = true
    reaper.atexit(function()
      if watched_window and reaper.JS_Window_IsWindow(watched_window) then
        reaper.JS_WindowMessage_Release(watched_window, "WM_CLOSE")
      end
      -- Close only our hidden meter, leaving a user-visible meter alone.
      if background_window and reaper.JS_Window_IsWindow(background_window)
          and not reaper.JS_Window_IsVisible(background_window) then
        reaper.JS_WindowMessage_Post(background_window, "WM_CLOSE", 0, 0, 0, 0)
      end
    end)
  end
  return window
end

function CpuMonitor.Read()
  ServiceClose()
  local now = reaper.time_precise()
  if last_poll and now - last_poll < 0.5 then return value end
  last_poll, value = now, nil
  if not (reaper.JS_Window_Find and reaper.JS_Window_ListAllChild
      and reaper.JS_Window_HandleFromAddress and reaper.JS_Window_GetTitle) then return nil end
  local window = EnsureMeter()
  if not window then return nil end
  local _, addresses = reaper.JS_Window_ListAllChild(window)
  for address in (addresses or ""):gmatch("[^,]+") do
    local child = reaper.JS_Window_HandleFromAddress(address)
    local text = reaper.JS_Window_GetTitle(child)
    -- Read only the total CPU field, never RT CPU or per-track FX values.
    local percent = text:match("^%s*CPU:%s*([%d.,]+)%%")
      or text:match("^%s*Total CPU:%s*([%d.,]+)%%")
    if percent then
      value = tonumber((percent:gsub(",", ".")))
      break
    end
  end
  return value
end

function CpuMonitor.Draw(ctx, draw_list, x, y, width, height)
  local current = CpuMonitor.Read()
  local fill = current and math.max(0, math.min(1, current / 100)) or 0
  reaper.ImGui_DrawList_AddRectFilled(draw_list, x, y, x + width, y + height, 0x24272BFF, 2)
  if fill > 0 then
    local color = current >= 90 and 0xE67969FF or (current >= 70 and 0xD3AE70FF or 0xC4CACFFF)
    reaper.ImGui_DrawList_AddRectFilled(draw_list, x + 2, y + 2,
      x + 2 + (width - 4) * fill, y + height - 2, color, 1)
  end
  for i = 1, 3 do
    local tick = x + width * i / 4
    reaper.ImGui_DrawList_AddLine(draw_list, tick, y + 2, tick, y + height - 2, 0x15171A66, 1)
  end
  reaper.ImGui_DrawList_AddRect(draw_list, x, y, x + width, y + height, 0x686D7288, 2)
  reaper.ImGui_SetCursorScreenPos(ctx, x, y)
  if reaper.ImGui_InvisibleButton(ctx, "##rcc_performance", width, height) then
    local window = FindMeter()
    if window then
      reaper.JS_Window_Show(window, "SHOW")
      if reaper.JS_Window_SetForeground then reaper.JS_Window_SetForeground(window) end
    else
      reaper.Main_OnCommand(40240, 0)
    end
  end
  if reaper.ImGui_IsItemHovered(ctx) then
    Help.Show(ctx, current and string.format("Performance Meter: %.2f%%", current)
      or "Waiting for Performance Meter data")
  end
end
return CpuMonitor
