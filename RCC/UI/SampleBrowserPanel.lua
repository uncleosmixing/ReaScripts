local SampleBrowserPanel = {}
local Help = require("RCCHelp")
local ReferenceWaveform = require("ReferenceWaveform")

local EXT_SECTION = "RCC"
local EXT_DIR_KEY = "sample_browser_dir"
local EXT_AUTOPLAY_KEY = "sample_preview_autoplay"
local EXT_SYNC_KEY = "sample_preview_sync"
local EXT_LOOP_KEY = "sample_preview_loop"
local EXT_WAIT_KEY = "sample_preview_wait_project"
local EXT_SPEED_KEY = "sample_preview_speed"
local DEFAULT_SUBDIR = "Data/rcc_samples"
local MAX_ITEMS = 500
local ROW_H = 24
local PREVIEW_H = 88
local CONTROLS_H = 53
local STATUS_H = 25
local PANEL_GAP = 5

local TOM_BLACK = 0x050505FF
local TOM_SURFACE = 0x070809FF
local TOM_INSET = 0x0A0B0CFF
local TOM_EDGE = 0x1B1F20FF
local TOM_EDGE_INNER = 0x0E1011FF
local TOM_TEXT = 0xE6E8E6FF
local TOM_MUTED = 0x8A908DFF
local TOM_GREEN = 0x2D6F56FF
local TOM_GREEN_BRIGHT = 0x8ED8B8FF
local TOM_TEXT_RGB = 0xE6E8E6
local TOM_GREEN_RGB = 0x2D6F56
local TOM_GREEN_BRIGHT_RGB = 0x8ED8B8
local TOM_LEATHER_RGB = 0x07110D

local SUPPORTED_EXT = {
  wav = true,
  wave = true,
  aif = true,
  aiff = true,
  flac = true,
  mp3 = true,
  ogg = true,
}

local HIDDEN_NAMES = {
  ["$recycle.bin"] = true,
  ["config.msi"] = true,
  ["recovery"] = true,
  ["system volume information"] = true,
}

local function NormalizePath(path)
  path = tostring(path or ""):gsub("\\", "/")
  path = path:gsub("/+$", "")
  return path
end

local function JoinPath(dir, name)
  dir = NormalizePath(dir)
  name = tostring(name or ""):gsub("^[/\\]+", "")
  if dir == "" then return name end
  return dir .. "/" .. name
end

local function FileExt(name)
  return tostring(name or ""):match("%.([^%.]+)$")
end

local function Clamp(value, min_v, max_v)
  value = tonumber(value) or min_v
  if value < min_v then return min_v end
  if value > max_v then return max_v end
  return value
end

local function TextCenterY(ctx, row_y, text)
  local text_h = 14
  if reaper.ImGui_CalcTextSize then
    local _, h = reaper.ImGui_CalcTextSize(ctx, text or "Ag")
    text_h = h or text_h
  elseif reaper.ImGui_GetTextLineHeight then
    text_h = reaper.ImGui_GetTextLineHeight(ctx) or text_h
  end
  return row_y + math.floor((ROW_H - text_h) * 0.5 + 0.5)
end

local function CenterTextY(ctx, y, height, text)
  local text_h = 14
  if reaper.ImGui_CalcTextSize then
    local _, h = reaper.ImGui_CalcTextSize(ctx, text or "Ag")
    text_h = h or text_h
  elseif reaper.ImGui_GetTextLineHeight then
    text_h = reaper.ImGui_GetTextLineHeight(ctx) or text_h
  end
  return y + math.floor((height - text_h) * 0.5 + 0.5)
end

local function UpdateRowHover(state, key, hovered)
  state.sample_row_hover = state.sample_row_hover or {}
  local dt = state.sample_row_hover_dt or 0.016

  local current = state.sample_row_hover[key] or 0.0
  local target = hovered and 1.0 or 0.0
  local speed = hovered and 14.0 or 9.0
  current = current + (target - current) * Clamp(dt * speed, 0.0, 1.0)

  if current < 0.01 and not hovered then
    state.sample_row_hover[key] = nil
    return 0.0
  end

  state.sample_row_hover[key] = current
  return current
end

local function BlendByte(a, b, t)
  return math.floor(a + (b - a) * Clamp(t, 0.0, 1.0) + 0.5)
end

local function BlendColor(from_rgb, to_rgb, alpha, t)
  local fr = math.floor(from_rgb / 65536) % 256
  local fg = math.floor(from_rgb / 256) % 256
  local fb = from_rgb % 256
  local tr = math.floor(to_rgb / 65536) % 256
  local tg = math.floor(to_rgb / 256) % 256
  local tb = to_rgb % 256
  return BlendByte(fr, tr, t) * 16777216
    + BlendByte(fg, tg, t) * 65536
    + BlendByte(fb, tb, t) * 256
    + alpha
end

local function ColorAlpha(rgb, alpha)
  return rgb * 256 + math.floor(Clamp(alpha, 0, 255))
end

local function DrawMagnifier(draw_list, cx, cy, scale, color)
  local r = 4.0 * scale
  reaper.ImGui_DrawList_AddCircle(draw_list, cx - 1.5 * scale, cy - 1.5 * scale, r, color, 16, 1.4)
  reaper.ImGui_DrawList_AddLine(draw_list, cx + 1.8 * scale, cy + 1.8 * scale, cx + 6.0 * scale, cy + 6.0 * scale, color, 1.6)
end

local function DrawIcon(draw_list, kind, cx, cy, color, alpha_scale, icon_scale)
  alpha_scale = alpha_scale or 1.0
  icon_scale = icon_scale or 1.0
  local icon_color = color
  local dim_color = ColorAlpha(0x8A908D, 115 * alpha_scale)
  if kind=="manual_play" then
    reaper.ImGui_DrawList_AddTriangleFilled(draw_list,cx-4,cy-6,cx-4,cy+6,cx+6,cy,icon_color)
    return
  end
  -- Outline transport glyphs: consistent optical size, smooth continuous paths.
  if kind=="auto" or kind=="wait" or kind=="loop" or kind=="sync" or kind=="play" or kind=="stop" then
    local function line(a,b,c,d)
      reaper.ImGui_DrawList_AddLine(draw_list,cx+a,cy+b,cx+c,cy+d,icon_color,1.4)
    end
    local function path(points,closed)
      for _,p in ipairs(points) do reaper.ImGui_DrawList_PathLineTo(draw_list,cx+p[1],cy+p[2]) end
      reaper.ImGui_DrawList_PathStroke(draw_list,icon_color,closed and reaper.ImGui_DrawFlags_Closed() or 0,1.4)
    end
    local function arc(ox,r,a,b)
      reaper.ImGui_DrawList_PathArcTo(draw_list,cx+ox,cy,r,a,b,20)
      reaper.ImGui_DrawList_PathStroke(draw_list,icon_color,0,1.4)
    end
    if kind=="play" then
      path({{-8,-3},{-5,-3},{0,-7},{0,7},{-5,3},{-8,3}},true)
      arc(0,4,-0.85,0.85)
      arc(0,8,-0.85,0.85)
    elseif kind=="auto" then
      reaper.ImGui_DrawList_AddCircle(draw_list,cx,cy,7.5,icon_color,48,1.4)
      path({{-2.5,-3.5},{3.5,0},{-2.5,3.5}},true)
    elseif kind=="stop" then
      reaper.ImGui_DrawList_AddRectFilled(draw_list,cx-5,cy-5,cx+5,cy+5,icon_color,1.5)
    elseif kind=="wait" then
      reaper.ImGui_DrawList_AddCircle(draw_list,cx,cy,7,icon_color,48,1.4)
      path({{0,-4},{0,0},{3,2}},false)
    elseif kind=="loop" then
      reaper.ImGui_DrawList_PathArcTo(draw_list,cx+3,cy,5,-math.pi/2,math.pi/2,16)
      reaper.ImGui_DrawList_PathLineTo(draw_list,cx-5,cy+5)
      reaper.ImGui_DrawList_PathStroke(draw_list,icon_color,0,1.4)
      reaper.ImGui_DrawList_PathArcTo(draw_list,cx-3,cy,5,math.pi/2,3*math.pi/2,16)
      reaper.ImGui_DrawList_PathLineTo(draw_list,cx+5,cy-5)
      reaper.ImGui_DrawList_PathStroke(draw_list,icon_color,0,1.4)
      path({{2,-8},{5,-5},{2,-2}},false)
      path({{-2,2},{-5,5},{-2,8}},false)
    else
      local h=3
      line(-6,-h,6,-h); line(6,-h,3,-h-3); line(6,-h,3,-h+3)
      line(6,h,-6,h); line(-6,h,-3,h-3); line(-6,h,-3,h+3)
    end
    return
  end

  if kind == "computer" then
    reaper.ImGui_DrawList_AddRect(draw_list, cx - 7, cy - 6, cx + 7, cy + 4, icon_color, 2, nil, 1.4)
    reaper.ImGui_DrawList_AddLine(draw_list, cx - 4, cy + 7, cx + 4, cy + 7, icon_color, 1.4)
    reaper.ImGui_DrawList_AddLine(draw_list, cx, cy + 4, cx, cy + 7, icon_color, 1.4)
  elseif kind == "up" then
    reaper.ImGui_DrawList_AddLine(draw_list, cx, cy - 7, cx, cy + 7, icon_color, 1.6)
    reaper.ImGui_DrawList_AddLine(draw_list, cx, cy - 7, cx - 5, cy - 2, icon_color, 1.6)
    reaper.ImGui_DrawList_AddLine(draw_list, cx, cy - 7, cx + 5, cy - 2, icon_color, 1.6)
  elseif kind == "set" then
    reaper.ImGui_DrawList_AddCircle(draw_list, cx, cy, 6, icon_color, 18, 1.4)
    reaper.ImGui_DrawList_AddCircleFilled(draw_list, cx, cy, 2, icon_color, 12)
    reaper.ImGui_DrawList_AddLine(draw_list, cx - 9, cy, cx - 6, cy, dim_color, 1)
    reaper.ImGui_DrawList_AddLine(draw_list, cx + 6, cy, cx + 9, cy, dim_color, 1)
    reaper.ImGui_DrawList_AddLine(draw_list, cx, cy - 9, cx, cy - 6, dim_color, 1)
    reaper.ImGui_DrawList_AddLine(draw_list, cx, cy + 6, cx, cy + 9, dim_color, 1)
  elseif kind == "open" then
    reaper.ImGui_DrawList_AddLine(draw_list, cx - 8, cy - 4, cx - 2, cy - 4, icon_color, 1.4)
    reaper.ImGui_DrawList_AddLine(draw_list, cx - 2, cy - 4, cx, cy - 7, icon_color, 1.4)
    reaper.ImGui_DrawList_AddLine(draw_list, cx, cy - 7, cx + 7, cy - 7, icon_color, 1.4)
    reaper.ImGui_DrawList_AddRect(draw_list, cx - 8, cy - 3, cx + 8, cy + 7, icon_color, 2, nil, 1.4)
  elseif kind == "auto" then
    local s = icon_scale
    reaper.ImGui_DrawList_AddCircle(draw_list, cx, cy, 7 * s, icon_color, 32, 1.45)
    reaper.ImGui_DrawList_AddTriangleFilled(draw_list, cx + 6 * s, cy - 6 * s, cx + 11 * s, cy - 5 * s, cx + 8 * s, cy - 1 * s, icon_color)
  elseif kind == "play" then
    local s = icon_scale
    reaper.ImGui_DrawList_AddTriangleFilled(draw_list, cx - 4 * s, cy - 7 * s, cx - 4 * s, cy + 7 * s, cx + 8 * s, cy, icon_color)
  elseif kind == "stop" then
    local s = icon_scale
    reaper.ImGui_DrawList_AddRectFilled(draw_list, cx - 6 * s, cy - 6 * s, cx + 6 * s, cy + 6 * s, icon_color, 1)
  elseif kind == "sync" then
    local s = icon_scale
    reaper.ImGui_DrawList_AddLine(draw_list, cx - 8 * s, cy - 2 * s, cx + 5 * s, cy - 2 * s, icon_color, 1.55)
    reaper.ImGui_DrawList_AddLine(draw_list, cx + 5 * s, cy - 2 * s, cx + 1 * s, cy - 6 * s, icon_color, 1.55)
    reaper.ImGui_DrawList_AddLine(draw_list, cx + 5 * s, cy - 2 * s, cx + 1 * s, cy + 2 * s, icon_color, 1.55)
    reaper.ImGui_DrawList_AddLine(draw_list, cx + 8 * s, cy + 3 * s, cx - 5 * s, cy + 3 * s, icon_color, 1.55)
    reaper.ImGui_DrawList_AddLine(draw_list, cx - 5 * s, cy + 3 * s, cx - 1 * s, cy - 1 * s, icon_color, 1.55)
    reaper.ImGui_DrawList_AddLine(draw_list, cx - 5 * s, cy + 3 * s, cx - 1 * s, cy + 7 * s, icon_color, 1.55)
  elseif kind == "loop" then
    local s = icon_scale
    reaper.ImGui_DrawList_AddCircle(draw_list, cx, cy, 7 * s, icon_color, 30, 1.45)
    reaper.ImGui_DrawList_AddTriangleFilled(draw_list, cx + 5 * s, cy - 8 * s, cx + 10 * s, cy - 7 * s, cx + 7 * s, cy - 3 * s, icon_color)
    reaper.ImGui_DrawList_AddTriangleFilled(draw_list, cx - 5 * s, cy + 8 * s, cx - 10 * s, cy + 7 * s, cx - 7 * s, cy + 3 * s, icon_color)
  elseif kind == "insert" then
    local s = icon_scale
    reaper.ImGui_DrawList_AddLine(draw_list, cx, cy - 8 * s, cx, cy + 4 * s, icon_color, 1.65)
    reaper.ImGui_DrawList_AddLine(draw_list, cx, cy + 4 * s, cx - 5 * s, cy - 1 * s, icon_color, 1.65)
    reaper.ImGui_DrawList_AddLine(draw_list, cx, cy + 4 * s, cx + 5 * s, cy - 1 * s, icon_color, 1.65)
    reaper.ImGui_DrawList_AddLine(draw_list, cx - 8 * s, cy + 8 * s, cx + 8 * s, cy + 8 * s, icon_color, 1.65)
  elseif kind == "wait" then
    local s = icon_scale
    reaper.ImGui_DrawList_AddCircle(draw_list, cx - 2 * s, cy, 6.5 * s, icon_color, 28, 1.35)
    reaper.ImGui_DrawList_AddLine(draw_list, cx - 2 * s, cy, cx - 2 * s, cy - 4.5 * s, icon_color, 1.35)
    reaper.ImGui_DrawList_AddLine(draw_list, cx - 2 * s, cy, cx + 1.8 * s, cy + 2.3 * s, icon_color, 1.35)
    reaper.ImGui_DrawList_AddTriangleFilled(draw_list, cx + 5.5 * s, cy - 5.5 * s, cx + 5.5 * s, cy + 5.5 * s, cx + 12 * s, cy, icon_color)
  elseif kind == "half" then
    local s = icon_scale
    reaper.ImGui_DrawList_AddText(draw_list, cx - 8.0 * s, cy - 6.8 * s, icon_color, "/2")
  elseif kind == "double" then
    local s = icon_scale
    reaper.ImGui_DrawList_AddText(draw_list, cx - 8.5 * s, cy - 6.8 * s, icon_color, "x2")
  end
end

local function DrawTooltip(ctx, text)
  if not Help.Enabled() then return end
  if not text or text == "" or not reaper.ImGui_BeginTooltip then return end
  reaper.ImGui_BeginTooltip(ctx)
  reaper.ImGui_Text(ctx, text)
  reaper.ImGui_EndTooltip(ctx)
end

local function IconButton(ctx, id, width, height, active, enabled, kind, tooltip, icon_scale)
  enabled = enabled ~= false
  local x, y = reaper.ImGui_GetCursorScreenPos(ctx)
  local clicked = reaper.ImGui_InvisibleButton(ctx, id, width, height)
  local hovered = enabled and reaper.ImGui_IsItemHovered(ctx)
  local draw_list = reaper.ImGui_GetWindowDrawList(ctx)
  local bg = active and 0x0B2A20FF or (hovered and 0x0D1814FF or TOM_SURFACE)
  local border = active and 0x2D6F56AA or (hovered and 0x2D6F5655 or TOM_EDGE)
  local icon = enabled and (hovered or active) and TOM_GREEN_BRIGHT or (enabled and TOM_TEXT or 0x6B655AAA)

  reaper.ImGui_DrawList_AddRectFilled(draw_list, x, y, x + width, y + height, bg, 4)
  reaper.ImGui_DrawList_AddRect(draw_list, x, y, x + width, y + height, border, 4, nil, 1)
  if kind=="half" or kind=="double" then
    local label=kind=="half" and "/2" or "x2"
    local tw,th=reaper.ImGui_CalcTextSize(ctx,label)
    reaper.ImGui_DrawList_AddText(draw_list,
      x+math.floor((width-tw)*0.5+0.5),
      y+math.floor((height-th)*0.5+0.5),icon,label)
  else
    DrawIcon(draw_list, kind, x + width * 0.5, y + height * 0.5, icon, enabled and 1.0 or 0.55, icon_scale or 1.0)
  end

  if hovered then
    DrawTooltip(ctx, tooltip)
  end

  return enabled and clicked
end

local function DrawRowHover(ctx, draw_list, row_x, row_y, width, anim, selected)
  if anim <= 0.0 and not selected then return end

  local right = row_x + width - 6
  local top = row_y + 1
  local bottom = row_y + ROW_H - 1
  local base_alpha = selected and 18 or 7
  local hover_alpha = base_alpha + 13 * anim
  local edge_alpha = (selected and 18 or 0) + 11 * anim

  reaper.ImGui_DrawList_AddRectFilled(draw_list, row_x + 2, top, right, bottom, ColorAlpha(TOM_LEATHER_RGB, hover_alpha), 4)

  if edge_alpha > 0 then
    reaper.ImGui_DrawList_AddRect(draw_list, row_x + 2, top, right, bottom, ColorAlpha(TOM_GREEN_RGB, edge_alpha), 4, nil, 1)
  end

  if anim > 0.0 and reaper.ImGui_GetMousePos then
    local mx = select(1, reaper.ImGui_GetMousePos(ctx))
    local bump_w = math.min(74, math.max(12, right - row_x - 8))
    if bump_w > 12 then
      local bump_left = Clamp(mx - bump_w * 0.5, row_x + 4, right - bump_w)
      local bump_right = bump_left + bump_w
      reaper.ImGui_DrawList_AddRectFilled(draw_list, bump_left, row_y + 3, bump_right, row_y + ROW_H - 3, ColorAlpha(0x0B2A20, 8 * anim), 5)
      reaper.ImGui_DrawList_AddLine(draw_list, bump_left + 10, row_y + 4, bump_right - 10, row_y + 4, ColorAlpha(TOM_GREEN_BRIGHT_RGB, 12 * anim), 1)
      reaper.ImGui_DrawList_AddLine(draw_list, bump_left + 10, row_y + ROW_H - 4, bump_right - 10, row_y + ROW_H - 4, ColorAlpha(0x000000, 9 * anim), 1)
    end
  end
end

local function DrawBrowserItemIcon(draw_list, kind, x, y, active)
  local mid_y = y + ROW_H * 0.5
  local main = active and TOM_GREEN_BRIGHT or 0xE6E8E6DD
  local soft = active and 0x2D6F5666 or 0x8A908D55
  local dark = active and 0x0B2A20CC or 0x0A0B0CCC

  if kind == "folder" or kind == "drive" then
    local fx = x + 2
    local fy = mid_y - 6
    reaper.ImGui_DrawList_AddRectFilled(draw_list, fx, fy + 3, fx + 16, fy + 13, dark, 3)
    reaper.ImGui_DrawList_AddRectFilled(draw_list, fx + 2, fy, fx + 8, fy + 5, dark, 2)
    reaper.ImGui_DrawList_AddLine(draw_list, fx + 3, fy + 3, fx + 14, fy + 3, soft, 1)
    reaper.ImGui_DrawList_AddRect(draw_list, fx, fy + 3, fx + 16, fy + 13, main, 3, nil, 1.1)
    if kind == "drive" then
      reaper.ImGui_DrawList_AddCircleFilled(draw_list, fx + 12, fy + 10, 1.4, main, 8)
    end
  else
    local fx = x + 3
    local fy = mid_y - 8
    reaper.ImGui_DrawList_AddRectFilled(draw_list, fx, fy, fx + 13, fy + 16, dark, 2)
    reaper.ImGui_DrawList_AddLine(draw_list, fx + 9, fy, fx + 13, fy + 4, soft, 1)
    reaper.ImGui_DrawList_AddLine(draw_list, fx + 9, fy, fx + 9, fy + 4, main, 1)
    reaper.ImGui_DrawList_AddLine(draw_list, fx + 9, fy + 4, fx + 13, fy + 4, main, 1)
    reaper.ImGui_DrawList_AddRect(draw_list, fx, fy, fx + 13, fy + 16, main, 2, nil, 1)

    local wx = fx + 2
    local wy = fy + 10
    reaper.ImGui_DrawList_AddLine(draw_list, wx, wy, wx + 2, wy - 3, active and TOM_GREEN_BRIGHT or 0xE6E8E6DD, 1)
    reaper.ImGui_DrawList_AddLine(draw_list, wx + 2, wy - 3, wx + 4, wy + 2, active and TOM_GREEN_BRIGHT or 0xE6E8E6DD, 1)
    reaper.ImGui_DrawList_AddLine(draw_list, wx + 4, wy + 2, wx + 6, wy - 4, active and TOM_GREEN_BRIGHT or 0xE6E8E6DD, 1)
    reaper.ImGui_DrawList_AddLine(draw_list, wx + 6, wy - 4, wx + 9, wy + 1, active and TOM_GREEN_BRIGHT or 0xE6E8E6DD, 1)
  end
end

local function DrawPathIcon(draw_list, kind, x, y, h)
  DrawBrowserItemIcon(draw_list, kind, x, y + math.floor((h - ROW_H) * 0.5 + 0.5), false)
end

local function ParseBpm(text)
  text = tostring(text or "")
  local patterns = {
    "(%d+%.?%d*)%s*[bB][pP][mM]",
    "[bB][pP][mM]%s*(%d+%.?%d*)",
    "[_%-%s](%d%d%d)[_%-%s]",
  }
  for _, pattern in ipairs(patterns) do
    local value = tonumber(text:match(pattern))
    if value and value >= 40 and value <= 300 then
      return value
    end
  end
  return nil
end

local function ProjectTempo()
  if reaper.Master_GetTempo then
    return reaper.Master_GetTempo()
  end
  return 120.0
end

local function TempoSyncRate(sample_bpm)
  sample_bpm = tonumber(sample_bpm)
  if not sample_bpm or sample_bpm <= 0 then return 1.0 end
  local rate = ProjectTempo() / sample_bpm
  while rate < 0.5 do rate = rate * 2.0 end
  while rate > 2.0 do rate = rate * 0.5 end
  return Clamp(rate, 0.25, 4.0)
end

local function IsHiddenName(name)
  name = tostring(name or "")
  if name:sub(1, 1) == "." then return true end
  return HIDDEN_NAMES[name:lower()] == true
end

local function ShortenMiddle(text, max_chars)
  text = tostring(text or "")
  max_chars = math.max(8, max_chars or 24)
  if #text <= max_chars then return text end
  local left = math.floor((max_chars - 3) * 0.58)
  local right = math.max(4, max_chars - 3 - left)
  return text:sub(1, left) .. "..." .. text:sub(#text - right + 1)
end

local function ShortenPathTail(path, max_chars)
  path = NormalizePath(path)
  max_chars = math.max(12, max_chars or 28)
  if #path <= max_chars then return path end

  local root = path:match("^(%a:)/") or path:match("^(/)")
  root = root and (root .. "/") or ""
  local suffix_budget = max_chars - #root - 3
  if suffix_budget < 8 then
    return "..." .. path:sub(#path - max_chars + 4)
  end

  local suffix = path:sub(#path - suffix_budget + 1)
  suffix = suffix:gsub("^[^/]+/", "")
  if #suffix < math.floor(suffix_budget * 0.55) then
    suffix = path:sub(#path - suffix_budget + 1)
  end
  return root .. "..." .. suffix
end

local function ParentDir(path)
  path = NormalizePath(path)
  local parent = path:match("^(.*)/[^/]*$")
  if parent and parent:match("^%a:$") then
    parent = parent .. "/"
  end
  return parent or ""
end

local function DefaultSampleDir()
  return JoinPath(reaper.GetResourcePath(), DEFAULT_SUBDIR)
end

local function DirectoryLooksReadable(path)
  if not path or path == "" then return false end
  return reaper.EnumerateFiles(path, 0) ~= nil or reaper.EnumerateSubdirectories(path, 0) ~= nil
end

local function DriveFromPath(path)
  return tostring(path or ""):match("^(%a:)")
end

local function ListDrives(current_dir)
  local drives = {}
  local active_drive = DriveFromPath(current_dir)
  for byte = string.byte("A"), string.byte("Z") do
    local drive = string.char(byte) .. ":/"
    if drive:sub(1, 2) == active_drive or DirectoryLooksReadable(drive) then
      drives[#drives + 1] = {
        name = drive,
        path = drive,
        rel = drive,
        kind = "drive",
      }
    end
  end
  return drives
end

local SaveSettings

local function EnterDirectory(state, path)
  path = NormalizePath(path)
  if path == "" then return end

  state.sample_browser_dir = path
  state.sample_browser_selected = nil
  state.sample_browser_at_computer = false
  state.sample_browser_query = ""
  SaveSettings(state)
  state.sample_browser_scan_needed = true
end

local function GoComputer(state)
  state.sample_browser_at_computer = true
  state.sample_browser_selected = nil
  state.sample_browser_scan_needed = true
  state.sample_browser_status = "Computer"
end

local function GoUp(state)
  if state.sample_browser_at_computer then return end

  local parent = ParentDir(state.sample_browser_dir)
  if parent == "" then
    GoComputer(state)
    return
  end
  EnterDirectory(state, parent)
end

local function OpenPath(path)
  path = NormalizePath(path)
  if path == "" then return end
  if reaper.CF_ShellExecute then
    reaper.CF_ShellExecute(path)
    return
  end
  reaper.ShowMessageBox(path, "RCC Sample Browser", 0)
end

local function StopPreview(state)
  if state.sample_preview_handle and reaper.CF_Preview_Stop then
    pcall(reaper.CF_Preview_Stop, state.sample_preview_handle)
  end
  if state.sample_preview_source and reaper.PCM_Source_Destroy then
    pcall(reaper.PCM_Source_Destroy, state.sample_preview_source)
  end
  state.sample_preview_handle = nil
  state.sample_preview_source = nil
  state.sample_preview_path = nil
  state.sample_preview_playing = false
  state.sample_preview_started_at = nil
  state.sample_preview_waiting = false
  state.sample_preview_waiting_file = nil
end

local function NormalizePreviewSpeed(value)
  return Clamp(tonumber(value) or 1.0, 0.25, 4.0)
end

local function ProjectIsPlaying()
  local play_state = reaper.GetPlayState and reaper.GetPlayState() or 0
  return (play_state & 1) == 1 or (play_state & 4) == 4
end

local function EffectivePreviewRate(state, sample_bpm)
  local sync_rate = (state.sample_preview_sync and sample_bpm) and TempoSyncRate(sample_bpm) or 1.0
  return Clamp(sync_rate * NormalizePreviewSpeed(state.sample_preview_speed), 0.25, 4.0)
end

local function StartPreview(state, file)
  if not file or not file.path then return end

  if not (reaper.PCM_Source_CreateFromFile and reaper.CF_CreatePreview and reaper.CF_Preview_Play) then
    state.sample_browser_status = "Preview requires SWS"
    return
  end

  StopPreview(state)

  local sample_bpm = ParseBpm(file.name)
  local rate = EffectivePreviewRate(state, sample_bpm)
  local source = reaper.PCM_Source_CreateFromFile(file.path)
  if not source then
    state.sample_browser_status = "Preview source failed"
    return
  end

  local preview = reaper.CF_CreatePreview(source)
  if not preview then
    if reaper.PCM_Source_Destroy then
      pcall(reaper.PCM_Source_Destroy, source)
    end
    state.sample_browser_status = "Preview failed"
    return
  end

  if reaper.CF_Preview_SetValue then
    pcall(reaper.CF_Preview_SetValue, preview, "I_OUTCHAN", 0)
    pcall(reaper.CF_Preview_SetValue, preview, "D_VOLUME", 1.0)
    pcall(reaper.CF_Preview_SetValue, preview, "D_PAN", 0.0)
    pcall(reaper.CF_Preview_SetValue, preview, "B_LOOP", state.sample_preview_loop and 1 or 0)
    pcall(reaper.CF_Preview_SetValue, preview, "D_PLAYRATE", rate)
    pcall(reaper.CF_Preview_SetValue, preview, "B_PPITCH", 1)
    pcall(reaper.CF_Preview_SetValue, preview, "D_POSITION", 0.0)
  end

  local ok = reaper.CF_Preview_Play(preview)
  if not ok then
    if reaper.CF_Preview_Stop then
      pcall(reaper.CF_Preview_Stop, preview)
    end
    if reaper.PCM_Source_Destroy then
      pcall(reaper.PCM_Source_Destroy, source)
    end
    state.sample_browser_status = "Preview play failed"
    return
  end

  state.sample_preview_handle = preview
  state.sample_preview_source = source
  state.sample_preview_path = file.path
  state.sample_preview_playing = true
  state.sample_preview_started_at = reaper.time_precise and reaper.time_precise() or os.clock()
  state.sample_preview_bpm = sample_bpm
  state.sample_preview_rate = rate
  state.sample_project_was_playing = ProjectIsPlaying()
  if sample_bpm then
    state.sample_browser_status = string.format("Preview  %.0f BPM  %.2fx", sample_bpm, rate)
  else
    state.sample_browser_status = string.format("Preview  %.2fx", rate)
  end
end

local function SeekPreview(state,file,position)
  if not file or not reaper.CF_Preview_SetValue then return end
  if not state.sample_preview_playing or state.sample_preview_path~=file.path then
    StartPreview(state,file)
  end
  if not state.sample_preview_handle then return end
  local ok,changed=pcall(reaper.CF_Preview_SetValue,state.sample_preview_handle,"D_POSITION",position)
  if ok and changed~=false then
    local now=reaper.time_precise and reaper.time_precise() or os.clock()
    state.sample_preview_started_at=now-position/(state.sample_preview_rate or 1)
  end
end

local function ArmPreviewForProjectStart(state, file)
  if not file or not file.path then return end
  StopPreview(state)
  state.sample_preview_waiting = true
  state.sample_preview_waiting_file = file
  state.sample_browser_status = "Waiting for project start"
end

local function StartPreviewOrWait(state, file)
  if state.sample_preview_wait_project and not ProjectIsPlaying() then
    ArmPreviewForProjectStart(state, file)
    return
  end
  StartPreview(state, file)
end

local function UpdateProjectStartWait(state)
  if not state.sample_preview_waiting then
    state.sample_project_was_playing = ProjectIsPlaying()
    return
  end

  if ProjectIsPlaying() then
    local file = state.sample_preview_waiting_file or state.sample_browser_selected
    state.sample_preview_waiting = false
    state.sample_preview_waiting_file = nil
    if file and file.path then
      StartPreview(state, file)
    end
  end

  state.sample_project_was_playing = ProjectIsPlaying()
end

local function RestartPreviewIfPlaying(state)
  local file = state.sample_browser_selected
  if state.sample_preview_playing and file and file.path then
    StartPreview(state, file)
  elseif state.sample_preview_waiting and file and file.path then
    ArmPreviewForProjectStart(state, file)
  end
end

local function LoadSampleWaveform(state, file, point_count)
  if not file or not file.path then
    state.sample_waveform_path = nil
    state.sample_waveform_preview = nil
    state.sample_waveform_error = nil
    return nil
  end

  local path = file.path
  if state.sample_waveform_path ~= path then
    state.sample_waveform_path = path
    state.sample_waveform_preview = nil
    state.sample_waveform_error = nil

    local preview, error_message = ReferenceWaveform.Get(path, point_count or 320)
    state.sample_waveform_preview = preview
    state.sample_waveform_error = error_message
  end

  return state.sample_waveform_preview, state.sample_waveform_error
end

function SaveSettings(state)
  if not state then return end
  reaper.SetExtState(EXT_SECTION, EXT_DIR_KEY, NormalizePath(state.sample_browser_dir or ""), true)
  reaper.SetExtState(EXT_SECTION, EXT_AUTOPLAY_KEY, state.sample_preview_autoplay and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, EXT_SYNC_KEY, state.sample_preview_sync and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, EXT_LOOP_KEY, state.sample_preview_loop and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, EXT_WAIT_KEY, state.sample_preview_wait_project and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, EXT_SPEED_KEY, tostring(NormalizePreviewSpeed(state.sample_preview_speed)), true)
end

local function InitState(state)
  if state.sample_browser_initialized then return end
  -- Application exit cleanup is owned by RCC.lua (one shared atexit handler).

  local stored_dir = reaper.GetExtState(EXT_SECTION, EXT_DIR_KEY)
  local stored_autoplay = reaper.GetExtState(EXT_SECTION, EXT_AUTOPLAY_KEY)
  local stored_sync = reaper.GetExtState(EXT_SECTION, EXT_SYNC_KEY)
  local stored_loop = reaper.GetExtState(EXT_SECTION, EXT_LOOP_KEY)
  local stored_wait = reaper.GetExtState(EXT_SECTION, EXT_WAIT_KEY)
  local stored_speed = reaper.GetExtState(EXT_SECTION, EXT_SPEED_KEY)

  state.sample_browser_dir = NormalizePath(stored_dir ~= "" and stored_dir or DefaultSampleDir())
  state.sample_browser_query = state.sample_browser_query or ""
  state.sample_browser_dirs = state.sample_browser_dirs or {}
  state.sample_browser_files = state.sample_browser_files or {}
  state.sample_browser_selected = state.sample_browser_selected or nil
  state.sample_browser_at_computer = stored_dir == ""
  state.sample_preview_autoplay = stored_autoplay == "" and true or stored_autoplay == "1"
  state.sample_preview_sync = stored_sync == "1"
  state.sample_preview_loop = stored_loop == "1"
  state.sample_preview_wait_project = stored_wait == "1"
  state.sample_preview_speed = NormalizePreviewSpeed(stored_speed ~= "" and stored_speed or 1.0)
  state.sample_preview_playing = false
  state.sample_preview_waiting = false
  state.sample_preview_rate = 1.0
  state.sample_browser_status = state.sample_browser_status or "Ready"
  state.sample_browser_initialized = true
  state.sample_browser_scan_needed = true
end

local function AddFile(files, root, dir, name)
  if IsHiddenName(name) then return end
  local ext = FileExt(name)
  if not ext or not SUPPORTED_EXT[ext:lower()] then return end

  local path = JoinPath(dir, name)

  files[#files + 1] = {
    name = name,
    path = path,
    rel = name,
    ext = ext:lower(),
  }
end

local function ScanFiles(files, root)
  local capped = false
  local index = 0
  while true do
    local name = reaper.EnumerateFiles(root, index)
    if not name then break end
    AddFile(files, root, root, name)
    if #files >= MAX_ITEMS then
      capped = true
      break
    end
    index = index + 1
  end
  return capped
end

local function RefreshItems(state)
  local root = NormalizePath(state.sample_browser_dir or "")
  local dirs = {}
  local files = {}

  if state.sample_browser_at_computer then
    dirs = ListDrives(root)
    state.sample_browser_dirs = dirs
    state.sample_browser_files = files
    state.sample_browser_scan_needed = false
    state.sample_browser_status = tostring(#dirs) .. " drives"
    return
  end

  if root == "" then
    GoComputer(state)
    return
  end

  local dir_index = 0
  while true do
    local name = reaper.EnumerateSubdirectories(root, dir_index)
    if not name then break end
    if name ~= "." and name ~= ".." and not IsHiddenName(name) then
      dirs[#dirs + 1] = {
        name = name,
        path = JoinPath(root, name),
        rel = name,
        kind = "folder",
      }
    end
    if #dirs >= MAX_ITEMS then break end
    dir_index = dir_index + 1
  end

  local capped = ScanFiles(files, root)
  table.sort(dirs, function(a, b)
    return (a.name or ""):lower() < (b.name or ""):lower()
  end)
  table.sort(files, function(a, b)
    return (a.rel or a.name):lower() < (b.rel or b.name):lower()
  end)

  state.sample_browser_dirs = dirs
  state.sample_browser_files = files
  state.sample_browser_scan_needed = false
  state.sample_browser_selected = nil
  state.sample_browser_status = tostring(#dirs) .. " folders, " .. tostring(#files) .. (capped and "+" or "") .. " files"
end

local function FilterItems(state)
  local query = tostring(state.sample_browser_query or ""):lower()
  local out_dirs = {}
  local out_files = {}
  for _, dir in ipairs(state.sample_browser_dirs or {}) do
    local haystack = tostring(dir.rel or dir.name):lower()
    if query == "" or haystack:find(query, 1, true) then
      out_dirs[#out_dirs + 1] = dir
    end
  end
  for _, file in ipairs(state.sample_browser_files or {}) do
    local haystack = tostring(file.rel or file.name):lower()
    if query == "" or haystack:find(query, 1, true) then
      out_files[#out_files + 1] = file
    end
  end
  return out_dirs, out_files
end

local function LeftMouseDownGlobal()
  if reaper.JS_Mouse_GetState then
    local ok, state = pcall(reaper.JS_Mouse_GetState, 1)
    if ok and type(state) == "number" then
      return (state & 1) == 1
    end
  end
  return nil
end

local function MousePositionFromContext(ctx)
  if reaper.ImGui_GetMousePos then
    local x, y = reaper.ImGui_GetMousePos(ctx)
    return x or 0, y or 0
  end
  return 0, 0
end

local function PointInRect(x, y, rect)
  if not rect then return false end
  return x >= rect.x and x <= rect.right and y >= rect.y and y <= rect.bottom
end

local function ResolveDropTarget(ctx)
  local mx, my = MousePositionFromContext(ctx)
  local target = {
    x = mx,
    y = my,
    position = nil,
    track = nil,
    create_track = false,
  }

  if reaper.BR_GetMouseCursorContext then
    pcall(reaper.BR_GetMouseCursorContext)
  end

  if reaper.BR_GetMouseCursorContext_Position then
    local ok, position = pcall(reaper.BR_GetMouseCursorContext_Position)
    if ok and type(position) == "number" and position >= 0 then
      target.position = position
    end
  end

  if not target.position and reaper.BR_PositionAtMouseCursor then
    local ok, position = pcall(reaper.BR_PositionAtMouseCursor, false)
    if ok and type(position) == "number" and position >= 0 then
      target.position = position
    end
  end

  if reaper.BR_GetMouseCursorContext_Track then
    local ok, track = pcall(reaper.BR_GetMouseCursorContext_Track)
    if ok and track then
      target.track = track
    end
  end

  if not target.track and reaper.GetTrackFromPoint then
    local ok, track = pcall(reaper.GetTrackFromPoint, mx, my)
    if ok and track then
      target.track = track
    end
  end

  if not target.track then
    target.create_track = true
  end

  return target
end

local function SampleGhostLength(state, file)
  local waveform = file and LoadSampleWaveform(state, file, 96) or nil
  local duration = waveform and waveform.duration or nil
  duration = tonumber(duration) or 1.0
  return Clamp(duration, 0.25, 6.0)
end

local function ClearSampleDropGhost(state, keep_track)
  local item_track = nil
  if state.sample_drag_ghost_item and reaper.GetMediaItemTrack then
    item_track = reaper.GetMediaItemTrack(state.sample_drag_ghost_item)
  end

  if state.sample_drag_ghost_item and reaper.ValidatePtr2
      and reaper.ValidatePtr2(0, state.sample_drag_ghost_item, "MediaItem*") then
    reaper.DeleteTrackMediaItem(item_track or state.sample_drag_ghost_track, state.sample_drag_ghost_item)
  elseif state.sample_drag_ghost_item then
    pcall(reaper.DeleteTrackMediaItem, item_track or state.sample_drag_ghost_track or nil, state.sample_drag_ghost_item)
  end

  state.sample_drag_ghost_item = nil
  state.sample_drag_ghost_take = nil

  if state.sample_drag_ghost_track and state.sample_drag_ghost_track_created and not keep_track then
    local track = state.sample_drag_ghost_track
    if not reaper.ValidatePtr2 or reaper.ValidatePtr2(0, track, "MediaTrack*") then
      pcall(reaper.DeleteTrack, track)
    end
  end

  if not keep_track then
    state.sample_drag_ghost_track = nil
    state.sample_drag_ghost_track_created = nil
  end
end

local function EnsureSampleDropGhostTrack(state)
  local track = state.sample_drag_ghost_track
  if state.sample_drag_ghost_track_created and track
      and (not reaper.ValidatePtr2 or reaper.ValidatePtr2(0, track, "MediaTrack*")) then
    return track
  end

  local index = reaper.CountTracks(0)
  reaper.InsertTrackAtIndex(index, true)
  track = reaper.GetTrack(0, index)
  if track then
    state.sample_drag_ghost_track = track
    state.sample_drag_ghost_track_created = true
    if reaper.GetSetMediaTrackInfo_String then
      reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "Drop sample", true)
    end
  end
  return track
end

local function CreateSampleDropGhost(state, file, track, position)
  ClearSampleDropGhost(state, track == state.sample_drag_ghost_track)
  local item = reaper.AddMediaItemToTrack(track)
  if not item then return nil end

  local length = SampleGhostLength(state, file)
  reaper.SetMediaItemInfo_Value(item, "D_POSITION", position)
  reaper.SetMediaItemInfo_Value(item, "D_LENGTH", length)
  reaper.SetMediaItemInfo_Value(item, "B_LOOPSRC", 0)
  if reaper.ColorToNative then
    reaper.SetMediaItemInfo_Value(item, "I_CUSTOMCOLOR", reaper.ColorToNative(45, 111, 86) | 0x1000000)
  end

  local take = reaper.AddTakeToMediaItem(item)
  if take and reaper.GetSetMediaItemTakeInfo_String then
    reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", file.name or "Drop sample", true)
  end

  state.sample_drag_ghost_item = item
  state.sample_drag_ghost_take = take
  state.sample_drag_ghost_track = track
  return item
end

local function UpdateSampleDropGhost(ctx, state)
  local file = state.sample_drag_file
  if not file then
    ClearSampleDropGhost(state, false)
    state.sample_drag_drop_target = nil
    return
  end

  local target = ResolveDropTarget(ctx)
  state.sample_drag_drop_target = target
  if PointInRect(target.x, target.y, state.sample_browser_panel_rect) or not target.position then
    ClearSampleDropGhost(state, false)
    return
  end

  local track = target.track
  if not track then
    track = EnsureSampleDropGhostTrack(state)
    target.track = track
  end
  if not track then return end

  local item = state.sample_drag_ghost_item
  local item_track = item and reaper.GetMediaItemTrack and reaper.GetMediaItemTrack(item) or nil
  if not item or item_track ~= track then
    item = CreateSampleDropGhost(state, file, track, target.position)
  else
    reaper.SetMediaItemInfo_Value(item, "D_POSITION", target.position)
    reaper.SetMediaItemInfo_Value(item, "D_LENGTH", SampleGhostLength(state, file))
  end

  if reaper.UpdateArrange then
    reaper.UpdateArrange()
  end
end

local function PrepareDropTrack(target)
  if target and target.track then
    reaper.SetOnlyTrackSelected(target.track)
    return target.track
  end

  local index = reaper.CountTracks(0)
  reaper.InsertTrackAtIndex(index, true)
  local track = reaper.GetTrack(0, index)
  if track then
    reaper.SetOnlyTrackSelected(track)
  end
  return track
end

local function InsertFile(state, file, drop_target)
  if not file or not file.path then
    state.sample_browser_status = "Select a sample"
    return false
  end

  local target_position = drop_target and drop_target.position or nil
  if drop_target and not target_position then
    state.sample_browser_status = "Drop on arrange"
    return false
  end

  reaper.Undo_BeginBlock()
  if drop_target then
    PrepareDropTrack(drop_target)
  end
  if target_position then
    reaper.SetEditCurPos(target_position, false, false)
  end

  local ok = reaper.InsertMedia(file.path, 0)
  local sample_bpm = ParseBpm(file.name)
  local rate = EffectivePreviewRate(state, sample_bpm)
  local apply_rate = math.abs(rate - 1.0) > 0.0001
  if (ok == true or ok == 1) and apply_rate then
    for i = 0, reaper.CountSelectedMediaItems(0) - 1 do
      local item = reaper.GetSelectedMediaItem(0, i)
      local take = item and reaper.GetActiveTake(item)
      if take and not reaper.TakeIsMIDI(take) then
        reaper.SetMediaItemTakeInfo_Value(take, "D_PLAYRATE", rate)
        reaper.SetMediaItemTakeInfo_Value(take, "B_PPITCH", 1)
      end
    end
  end
  reaper.Undo_EndBlock("RCC: insert sample", -1)
  local inserted = ok == true or ok == 1
  if inserted and apply_rate then
    state.sample_browser_status = string.format("Inserted %.2fx", rate)
  else
    state.sample_browser_status = inserted and "Inserted" or "Insert failed"
  end
  return inserted
end

local function InsertSelected(state)
  return InsertFile(state, state.sample_browser_selected, nil)
end

local function BeginSampleDrag(state, file)
  if not file or not file.path then return end
  if state.sample_drag_file and state.sample_drag_file.path == file.path then return end
  state.sample_drag_file = file
  state.sample_drag_started_at = reaper.time_precise and reaper.time_precise() or os.clock()
  state.sample_drag_mouse_down = true
end

local function FinishSampleDrag(ctx, state)
  local file = state.sample_drag_file
  if not file then return end
  local released = reaper.ImGui_IsMouseReleased and reaper.ImGui_IsMouseReleased(ctx, 0)
  local global_down = LeftMouseDownGlobal()
  if global_down == false and state.sample_drag_mouse_down then
    released = true
  elseif global_down == true then
    state.sample_drag_mouse_down = true
  end
  if not released then return end

  local mx, my = MousePositionFromContext(ctx)
  local cancel = PointInRect(mx, my, state.sample_browser_panel_rect)
  if not cancel then
    state.sample_browser_selected = file
    local target = state.sample_drag_drop_target or ResolveDropTarget(ctx)
    ClearSampleDropGhost(state, target and target.track == state.sample_drag_ghost_track)
    InsertFile(state, file, target)
    state.sample_drag_ghost_track = nil
    state.sample_drag_ghost_track_created = nil
  else
    ClearSampleDropGhost(state, false)
  end

  state.sample_drag_file = nil
  state.sample_drag_started_at = nil
  state.sample_drag_mouse_down = nil
  state.sample_drag_drop_target = nil
end

local function DrawSampleDragOverlay(ctx, state)
  local file = state.sample_drag_file
  if not file or not reaper.ImGui_GetMousePos then return end

  local mx, my = reaper.ImGui_GetMousePos(ctx)
  local draw_list = reaper.ImGui_GetForegroundDrawList and reaper.ImGui_GetForegroundDrawList(ctx) or reaper.ImGui_GetWindowDrawList(ctx)
  local label = file.name or file.rel or "Sample"
  local max_chars = 34
  if #label > max_chars then
    label = label:sub(1, max_chars - 3) .. "..."
  end
  local now = reaper.time_precise and reaper.time_precise() or os.clock()
  local age = Clamp(now - (state.sample_drag_started_at or now), 0.0, 0.18)
  local t = age / 0.18
  local w = 238
  local h = 34
  local x = mx + 18
  local y = my + 16 - 5 * (1.0 - t)
  local right = x + w
  local bottom = y + h
  local alpha = math.floor(170 + 55 * t)

  reaper.ImGui_DrawList_AddRectFilled(draw_list, x + 3, y + 5, right + 3, bottom + 5, ColorAlpha(0x000000, 95 * t), 6)
  reaper.ImGui_DrawList_AddRectFilled(draw_list, x, y, right, bottom, ColorAlpha(0x070809, alpha), 6)
  reaper.ImGui_DrawList_AddRect(draw_list, x, y, right, bottom, ColorAlpha(TOM_GREEN_RGB, 120 + 50 * t), 6, nil, 1.1)
  DrawBrowserItemIcon(draw_list, "file", x + 10, y + 5, true)
  reaper.ImGui_DrawList_AddText(draw_list, x + 36, CenterTextY(ctx, y, h, label), TOM_TEXT, label)
end

local function SetDirectory(state)
  local ok, value = reaper.GetUserInputs("RCC Sample Browser", 1, "Sample folder path:", state.sample_browser_dir or "")
  if not ok then return end

  value = NormalizePath(value)
  if value == "" then return end

  EnterDirectory(state, value)
end

local function DrawSearch(ctx, state, width)
  local row_h = 24
  local gap = 5

  local search_x, search_y = reaper.ImGui_GetCursorScreenPos(ctx)
  local draw_list = reaper.ImGui_GetWindowDrawList(ctx)
  reaper.ImGui_DrawList_AddRectFilled(draw_list, search_x, search_y, search_x + width, search_y + row_h, TOM_BLACK, 4)
  reaper.ImGui_DrawList_AddRect(draw_list, search_x, search_y, search_x + width, search_y + row_h, TOM_EDGE, 4, nil, 1)
  DrawMagnifier(draw_list, search_x + 15, search_y + row_h * 0.5, 0.82, TOM_MUTED)

  reaper.ImGui_SetCursorScreenPos(ctx, search_x + 30, search_y + 1)
  reaper.ImGui_SetNextItemWidth(ctx, math.max(1, width - 36))
  reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_FrameBg(), 0x00000000)
  reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_FrameBgHovered(), 0x00000000)
  reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_FrameBgActive(), 0x00000000)
  reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Border(), 0x2D6F5633)
  reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Text(), TOM_TEXT)
  local changed, query = reaper.ImGui_InputText(ctx, "##sample_browser_search", state.sample_browser_query or "")
  reaper.ImGui_PopStyleColor(ctx, 5)
  if changed then
    state.sample_browser_query = query
  end

  reaper.ImGui_SetCursorScreenPos(ctx,search_x,search_y+row_h+gap)
end

local function DrawControls(ctx, state, width)
  local row_h, gap = 24, 5
  local button_w = math.max(48, math.floor((width - gap * 3) / 4))
  local controls_x, controls_y = reaper.ImGui_GetCursorScreenPos(ctx)
  if IconButton(ctx, "##sample_pc", button_w, row_h, state.sample_browser_at_computer, true, "computer", "Computer") then
    GoComputer(state)
  end

  reaper.ImGui_SameLine(ctx, nil, gap)
  if IconButton(ctx, "##sample_up", button_w, row_h, false, true, "up", "Go up") then
    GoUp(state)
  end

  reaper.ImGui_SameLine(ctx, nil, gap)
  if IconButton(ctx, "##sample_dir", button_w, row_h, false, true, "set", "Set folder") then
    SetDirectory(state)
  end

  reaper.ImGui_SameLine(ctx, nil, gap)
  if IconButton(ctx, "##sample_open", button_w, row_h, false, not state.sample_browser_at_computer, "open", "Open folder") then
    if not state.sample_browser_at_computer then
      OpenPath(state.sample_browser_dir)
    end
  end
  reaper.ImGui_SetCursorScreenPos(ctx,controls_x,controls_y+row_h+gap)
end

local function DrawStatusRow(ctx, state, width)
  local dir = state.sample_browser_at_computer and "Computer" or (state.sample_browser_dir or "")
  local text = dir

  local max_chars = math.max(18, math.floor((width - 48) / 7))
  if state.sample_browser_at_computer then
    text = ShortenMiddle(text, max_chars)
  else
    text = ShortenPathTail(text, max_chars)
  end

  local x, y = reaper.ImGui_GetCursorScreenPos(ctx)
  local h = STATUS_H
  local right = x + width
  local bottom = y + h
  local draw_list = reaper.ImGui_GetWindowDrawList(ctx)

  reaper.ImGui_DrawList_AddRectFilled(draw_list, x, y, right, bottom, TOM_SURFACE, 5)
  reaper.ImGui_DrawList_AddRect(draw_list, x, y, right, bottom, TOM_EDGE, 5, nil, 1)
  reaper.ImGui_DrawList_AddRect(draw_list, x + 1, y + 1, right - 1, bottom - 1, TOM_EDGE_INNER, 4, nil, 1)
  DrawPathIcon(draw_list, state.sample_browser_at_computer and "drive" or "folder", x + 8, y, h)
  reaper.ImGui_DrawList_AddText(draw_list, x + 34, CenterTextY(ctx, y, h, text), TOM_MUTED, text)
  reaper.ImGui_Dummy(ctx, width, h)
end

local function DrawWaveform(ctx, state, draw_list, x, y, right, bottom, file)
  reaper.ImGui_DrawList_AddRectFilled(draw_list, x, y, right, bottom, TOM_BLACK, 4)
  reaper.ImGui_DrawList_AddRect(draw_list, x, y, right, bottom, TOM_EDGE_INNER, 4, nil, 1)

  if not file or not file.path then
    reaper.ImGui_DrawList_AddText(draw_list, x + 8, y + 18, TOM_MUTED, "Select a sample")
    return
  end

  local mid = math.floor((y + bottom) * 0.5 + 0.5)
  local pad_x = 8
  local wave_x = x + pad_x
  local wave_right = right - pad_x
  local wave_top = y + 7
  local wave_bottom = bottom - 7
  local wave_w = math.max(1, wave_right - wave_x)
  local wave_h = math.max(1, wave_bottom - wave_top)

  reaper.ImGui_DrawList_AddLine(draw_list, wave_x, mid, wave_right, mid, 0x15191AFF, 1)

  local waveform, error_message = LoadSampleWaveform(state, file, math.max(96, math.floor(wave_w)))
  local points = waveform and waveform.points
  if not points or #points == 0 then
    reaper.ImGui_DrawList_AddText(draw_list, x + 8, y + 18, TOM_MUTED, error_message or "Waveform unavailable")
    return
  end

  local count = #points
  local visible_count = math.max(32, math.min(count, math.floor(wave_w / 2)))
  local step = wave_w / visible_count
  local body_color = state.sample_preview_playing and 0x8ED8B8AA or 0x2D6F5688
  local edge_color = state.sample_preview_playing and 0xBFEAD8DD or 0xE6E8E6AA

  for i = 1, visible_count do
    local src_start = math.floor((i - 1) * count / visible_count) + 1
    local src_end = math.max(src_start, math.floor(i * count / visible_count))
    local min_v = 0
    local max_v = 0
    for src_index = src_start, src_end do
      local point = points[src_index] or {}
      local point_min = Clamp(point.min or 0, -1.0, 1.0)
      local point_max = Clamp(point.max or 0, -1.0, 1.0)
      if point_min < min_v then min_v = point_min end
      if point_max > max_v then max_v = point_max end
    end

    local px = wave_x + (i - 1) * step
    local px2 = math.max(px + 1, wave_x + i * step - 0.8)
    local top_y = mid - max_v * wave_h * 0.46
    local bot_y = mid - min_v * wave_h * 0.46
    if bot_y < top_y then
      top_y, bot_y = bot_y, top_y
    end
    if bot_y - top_y < 1 then
      top_y = mid - 0.5
      bot_y = mid + 0.5
    end

    if step <= 1.3 then
      reaper.ImGui_DrawList_AddLine(draw_list, px, top_y, px, bot_y, body_color, 1)
    else
      reaper.ImGui_DrawList_AddRectFilled(draw_list, px, top_y, px2, bot_y, body_color, 1)
    end
  end

  reaper.ImGui_DrawList_AddLine(draw_list, wave_x, wave_top, wave_x, wave_bottom, 0x2D6F5633, 1)
  reaper.ImGui_DrawList_AddLine(draw_list, wave_right, wave_top, wave_right, wave_bottom, 0x2D6F5622, 1)

  if waveform.duration and waveform.duration>0 then
    local saved_x,saved_y=reaper.ImGui_GetCursorScreenPos(ctx)
    reaper.ImGui_SetCursorScreenPos(ctx,x,y)
    reaper.ImGui_InvisibleButton(ctx,"##sample_waveform_seek",right-x,bottom-y)
    if reaper.ImGui_IsItemActive(ctx) and reaper.ImGui_IsMouseDown(ctx,0) then
      local mx=reaper.ImGui_GetMousePos(ctx)
      local fraction=Clamp((mx-wave_x)/wave_w,0,1)
      SeekPreview(state,file,math.min(fraction*waveform.duration,math.max(0,waveform.duration-0.001)))
    end
    if reaper.ImGui_IsItemHovered(ctx) then
      DrawTooltip(ctx,"Click or drag to seek through the sample.")
    end
    reaper.ImGui_SetCursorScreenPos(ctx,saved_x,saved_y)
  end

  if state.sample_preview_playing and state.sample_preview_started_at and waveform.duration and waveform.duration > 0 then
    local now = reaper.time_precise and reaper.time_precise() or os.clock()
    local elapsed = (now - state.sample_preview_started_at) * (state.sample_preview_rate or 1.0)
    if reaper.CF_Preview_GetValue and state.sample_preview_handle then
      local ok,valid,position=pcall(reaper.CF_Preview_GetValue,state.sample_preview_handle,"D_POSITION")
      if ok and valid and type(position)=="number" then elapsed=position end
    end
    local progress = elapsed / waveform.duration
    if state.sample_preview_loop then
      progress = progress - math.floor(progress)
    else
      progress = Clamp(progress, 0.0, 1.0)
    end
    local cursor_x = wave_x + wave_w * progress
    reaper.ImGui_DrawList_AddRectFilled(draw_list, wave_x, wave_top, cursor_x, wave_bottom, 0x2D6F5618, 0)
    reaper.ImGui_DrawList_AddLine(draw_list, cursor_x, wave_top, cursor_x, wave_bottom, edge_color, 1.5)
    if not state.sample_preview_loop and progress >= 1.0 then
      StopPreview(state)
    end
  end
end

local function DrawPreviewDeck(ctx, state, screen_x, width)
  local selected = state.sample_browser_selected
  local x, y = reaper.ImGui_GetCursorScreenPos(ctx)
  local draw_list = reaper.ImGui_GetWindowDrawList(ctx)
  local right = x + width
  local bottom = y + PREVIEW_H
  local wave_h = 46
  local controls_y = y + wave_h + 8

  reaper.ImGui_DrawList_AddRectFilled(draw_list, x, y, right, bottom, TOM_SURFACE, 5)
  reaper.ImGui_DrawList_AddRect(draw_list, x, y, right, bottom, TOM_EDGE, 5, nil, 1)
  reaper.ImGui_DrawList_AddRect(draw_list, x + 1, y + 1, right - 1, bottom - 1, TOM_EDGE_INNER, 4, nil, 1)
  DrawWaveform(ctx, state, draw_list, x + 6, y + 6, right - 6, y + wave_h, selected)

  local gap = 5
  local control_count = 8
  local btn_w = math.max(28, math.min(34, math.floor((width - 12 - gap * (control_count - 1)) / control_count)))
  local btn_h = 26
  local controls_w = btn_w * control_count + gap * (control_count - 1)
  reaper.ImGui_SetCursorScreenPos(ctx, x + math.max(6, math.floor((width - controls_w) * 0.5 + 0.5)), controls_y)
  if IconButton(ctx,"##sample_manual_play",btn_w,btn_h,state.sample_preview_playing,true,"manual_play","Play selected sample") then
    StartPreviewOrWait(state,selected)
  end
  reaper.ImGui_SameLine(ctx,nil,gap)
  if IconButton(ctx, "##sample_wait", btn_w, btn_h, state.sample_preview_wait_project or state.sample_preview_waiting, true, "wait", "Wait for project start", 0.95) then
    state.sample_preview_wait_project = not state.sample_preview_wait_project
    if not state.sample_preview_wait_project then
      state.sample_preview_waiting = false
      state.sample_preview_waiting_file = nil
    elseif selected and not state.sample_preview_playing and not ProjectIsPlaying() then
      ArmPreviewForProjectStart(state, selected)
    end
    SaveSettings(state)
  end
  reaper.ImGui_SameLine(ctx, nil, gap)
  if IconButton(ctx, "##sample_play", btn_w, btn_h, state.sample_preview_autoplay, true, "play", "Toggle Autoplay without restarting playback. Clicking a sample always starts its preview.", 1.14) then
    state.sample_preview_autoplay = not state.sample_preview_autoplay
    SaveSettings(state)
  end
  reaper.ImGui_SameLine(ctx, nil, gap)
  if IconButton(ctx, "##sample_stop", btn_w, btn_h, false, true, "stop", "Stop preview", 1.12) then
    StopPreview(state)
    state.sample_browser_status = "Stopped"
  end
  reaper.ImGui_SameLine(ctx, nil, gap)
  if IconButton(ctx, "##sample_loop", btn_w, btn_h, state.sample_preview_loop, true, "loop", "Loop preview", 1.08) then
    state.sample_preview_loop = not state.sample_preview_loop
    SaveSettings(state)
    RestartPreviewIfPlaying(state)
  end
  reaper.ImGui_SameLine(ctx, nil, gap)
  if IconButton(ctx, "##sample_sync", btn_w, btn_h, state.sample_preview_sync, true, "sync", "Tempo sync", 1.12) then
    state.sample_preview_sync = not state.sample_preview_sync
    SaveSettings(state)
    RestartPreviewIfPlaying(state)
  end
  reaper.ImGui_SameLine(ctx, nil, gap)
  if IconButton(ctx, "##sample_half", btn_w, btn_h, (state.sample_preview_speed or 1.0) < 1.0, true, "half", "Half speed", 0.95) then
    state.sample_preview_speed = (state.sample_preview_speed or 1.0)<1.0 and 1.0 or 0.5
    state.sample_browser_status = string.format("Speed %.2fx", state.sample_preview_speed)
    SaveSettings(state)
    RestartPreviewIfPlaying(state)
  end
  reaper.ImGui_SameLine(ctx, nil, gap)
  if IconButton(ctx, "##sample_double", btn_w, btn_h, (state.sample_preview_speed or 1.0) > 1.0, true, "double", "Double speed", 0.95) then
    state.sample_preview_speed = (state.sample_preview_speed or 1.0)>1.0 and 1.0 or 2.0
    state.sample_browser_status = string.format("Speed %.2fx", state.sample_preview_speed)
    SaveSettings(state)
    RestartPreviewIfPlaying(state)
  end

  reaper.ImGui_SetCursorScreenPos(ctx, screen_x, bottom)
  reaper.ImGui_Dummy(ctx, width, 1)
end

local function DrawList(ctx, state, dirs, files, width, height)
  local flags = 0
  if reaper.ImGui_WindowFlags_HorizontalScrollbar then
    flags = flags | reaper.ImGui_WindowFlags_HorizontalScrollbar()
  end

  local frame_x, frame_y = reaper.ImGui_GetCursorScreenPos(ctx)
  local frame_right = frame_x + width
  local frame_bottom = frame_y + height
  local pad = 5
  local inner_w = math.max(1, width - pad * 2)
  local inner_h = math.max(1, height - pad * 2)
  local row_w = math.max(24, inner_w - 6)
  local draw_list = reaper.ImGui_GetWindowDrawList(ctx)

  reaper.ImGui_DrawList_AddRectFilled(draw_list, frame_x, frame_y, frame_right, frame_bottom, TOM_SURFACE, 5)
  reaper.ImGui_DrawList_AddRect(draw_list, frame_x, frame_y, frame_right, frame_bottom, TOM_EDGE, 5, nil, 1)
  reaper.ImGui_DrawList_AddRect(draw_list, frame_x + 1, frame_y + 1, frame_right - 1, frame_bottom - 1, TOM_EDGE_INNER, 4, nil, 1)

  reaper.ImGui_SetCursorScreenPos(ctx, frame_x + pad, frame_y + pad)
  reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ChildBg(), 0x00000000)
  reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Border(), 0x00000000)

  if reaper.ImGui_BeginChild(ctx, "##sample_browser_list", inner_w, inner_h, 0, flags) then
    local keyboard_selection
    if #files>0 and reaper.ImGui_IsWindowFocused(ctx,reaper.ImGui_FocusedFlags_RootAndChildWindows())
        and not reaper.ImGui_IsAnyItemActive(ctx) then
      local direction=reaper.ImGui_IsKeyPressed(ctx,reaper.ImGui_Key_DownArrow(),true) and 1
        or (reaper.ImGui_IsKeyPressed(ctx,reaper.ImGui_Key_UpArrow(),true) and -1 or 0)
      if direction~=0 then
        local current
        for i,file in ipairs(files) do
          if state.sample_browser_selected and state.sample_browser_selected.path==file.path then current=i; break end
        end
        keyboard_selection=current and math.max(1,math.min(#files,current+direction))
          or (direction>0 and 1 or #files)
        if keyboard_selection~=current then
          state.sample_browser_selected=files[keyboard_selection]
          if state.sample_preview_autoplay then StartPreviewOrWait(state,files[keyboard_selection]) end
        else
          keyboard_selection=nil
        end
      end
    end
    local now = reaper.time_precise and reaper.time_precise() or os.clock()
    local last_time = state.sample_row_hover_time or now
    state.sample_row_hover_dt = Clamp(now - last_time, 0.0, 0.05)
    state.sample_row_hover_time = now

    if #(state.sample_browser_dirs or {}) == 0 and #(state.sample_browser_files or {}) == 0 then
      reaper.ImGui_TextDisabled(ctx, state.sample_browser_at_computer and "No drives found" or "Empty folder")
    elseif #dirs == 0 and #files == 0 then
      reaper.ImGui_TextDisabled(ctx, "No matches")
    else
      for index, dir in ipairs(dirs) do
        local row_x, row_y = reaper.ImGui_GetCursorScreenPos(ctx)
        local label = dir.kind == "drive" and (dir.name or dir.path) or (dir.name or "")
        if reaper.ImGui_InvisibleButton(ctx, "##sample_dir_" .. tostring(index), row_w, ROW_H) then
          state.sample_browser_selected = nil
        end
        local hovered = reaper.ImGui_IsItemHovered(ctx)
        if hovered and reaper.ImGui_IsMouseDoubleClicked(ctx, 0) then
          EnterDirectory(state, dir.path)
        end
        local row_key = "dir|" .. tostring(dir.path or index)
        local hover_anim = UpdateRowHover(state, row_key, hovered)
        DrawRowHover(ctx, draw_list, row_x, row_y, row_w, hover_anim, false)
        local text_y = TextCenterY(ctx, row_y, label)
        local text_color = BlendColor(TOM_TEXT_RGB, TOM_GREEN_BRIGHT_RGB, 255, hover_anim)
        DrawBrowserItemIcon(draw_list, dir.kind == "drive" and "drive" or "folder", row_x + 7, row_y, hovered)
        reaper.ImGui_DrawList_AddText(draw_list, row_x + 31, text_y, text_color, label)
      end

      for index, file in ipairs(files) do
        local row_x, row_y = reaper.ImGui_GetCursorScreenPos(ctx)
        local label = file.name or file.rel or ""
        local selected = state.sample_browser_selected and state.sample_browser_selected.path == file.path
        if reaper.ImGui_InvisibleButton(ctx, "##sample_file_" .. tostring(index), row_w, ROW_H) then
          state.sample_browser_selected = file
          StartPreviewOrWait(state, file)
        end
        if keyboard_selection==index then reaper.ImGui_SetScrollHereY(ctx) end
        local hovered = reaper.ImGui_IsItemHovered(ctx)
        if reaper.ImGui_IsItemActive and reaper.ImGui_IsMouseDragging
            and reaper.ImGui_IsItemActive(ctx)
            and reaper.ImGui_IsMouseDragging(ctx, 0, 6) then
          BeginSampleDrag(state, file)
          state.sample_browser_selected = file
        end
        if hovered and reaper.ImGui_IsMouseDoubleClicked(ctx, 0) then
          state.sample_browser_selected = file
          InsertSelected(state)
        end
        local row_key = "file|" .. tostring(file.path or index)
        local hover_anim = UpdateRowHover(state, row_key, hovered)
        local dragging = state.sample_drag_file and state.sample_drag_file.path == file.path
        DrawRowHover(ctx, draw_list, row_x, row_y, row_w, dragging and math.max(hover_anim, 0.85) or hover_anim, selected or dragging)
        local text_y = TextCenterY(ctx, row_y, label)
        local selected_anim = (selected or dragging) and math.max(hover_anim, 0.65) or hover_anim
        local name_color = BlendColor(TOM_TEXT_RGB, TOM_GREEN_BRIGHT_RGB, 255, selected_anim)
        DrawBrowserItemIcon(draw_list, "file", row_x + 8, row_y, selected or hovered or dragging)
        reaper.ImGui_DrawList_AddText(draw_list, row_x + 31, text_y, name_color, label)
      end
    end
    reaper.ImGui_EndChild(ctx)
  end

  reaper.ImGui_PopStyleColor(ctx, 2)
  reaper.ImGui_SetCursorScreenPos(ctx, frame_x, frame_bottom)
end

SampleBrowserPanel.Stop = StopPreview

function SampleBrowserPanel.Update(state, visible)
  local playing=ProjectIsPlaying()
  if (visible==false or (state.sample_project_was_playing and not playing))
      and (state.sample_preview_handle or state.sample_preview_waiting) then
    StopPreview(state)
    state.sample_browser_status="Stopped"
  end
  state.sample_project_was_playing=playing
  if state.sample_preview_handle and reaper.CF_Preview_GetValue then
    local ok,valid=pcall(reaper.CF_Preview_GetValue,state.sample_preview_handle,"D_POSITION")
    if not ok or not valid then StopPreview(state) end
  end
  if visible~=false then UpdateProjectStartWait(state) end
end

function SampleBrowserPanel.Draw(ctx, state, _, _, small_font, small_font_size)
  InitState(state)
  SampleBrowserPanel.Update(state,true)
  if state.sample_browser_scan_needed then
    RefreshItems(state)
  end

  local width, avail_h = reaper.ImGui_GetContentRegionAvail(ctx)
  width = math.max(1, width or 1)
  avail_h = math.max(120, avail_h or 120)
  local body_x, body_y = reaper.ImGui_GetCursorScreenPos(ctx)
  local body_w = width
  state.sample_browser_panel_rect = {
    x = body_x,
    y = body_y,
    right = body_x + body_w,
    bottom = body_y + avail_h,
  }

  DrawControls(ctx, state, body_w)
  DrawStatusRow(ctx, state, body_w)
  DrawSearch(ctx, state, body_w)

  local dirs, files = FilterItems(state)
  local list_h = avail_h - PREVIEW_H - CONTROLS_H - STATUS_H - PANEL_GAP * 3
  DrawList(ctx, state, dirs, files, body_w, math.max(56, list_h))
  DrawPreviewDeck(ctx, state, body_x, body_w)
  UpdateSampleDropGhost(ctx, state)
  DrawSampleDragOverlay(ctx, state)
  FinishSampleDrag(ctx, state)
end

return SampleBrowserPanel
