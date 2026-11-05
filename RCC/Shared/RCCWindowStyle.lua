local WindowStyle = {}
local UIUtils = require("RCCUIUtils")

function WindowStyle.Push(ctx)
  UIUtils.RefreshTheme(false)
  local s = UIUtils.STYLE
  local colors = {
    {"WindowBg", s.panel_bg}, {"PopupBg", s.panel_bg}, {"ChildBg", 0x0B0D11FF},
    {"Border", s.panel_border}, {"Text", s.text}, {"TextDisabled", 0x8C94A0FF},
    {"TitleBg", s.button}, {"TitleBgActive", s.panel_header}, {"TitleBgCollapsed", s.button},
    {"FrameBg", s.button}, {"FrameBgHovered", s.button_hover}, {"FrameBgActive", s.button_pressed},
    {"Button", s.button}, {"ButtonHovered", s.button_hover}, {"ButtonActive", s.button_pressed},
    {"Header", s.button_active}, {"HeaderHovered", s.button_active_hover}, {"HeaderActive", s.button_active_pressed},
    {"CheckMark", s.accent}, {"TextSelectedBg", s.button_active},
    {"ScrollbarBg", 0x00000000}, {"ScrollbarGrab", 0x353B44AA},
    {"ScrollbarGrabHovered", 0x48515CFF}, {"ScrollbarGrabActive", s.accent_dim},
    {"ResizeGrip", 0xFFFFFF16}, {"ResizeGripHovered", s.accent_dim}, {"ResizeGripActive", s.accent},
  }
  local pushed = 0
  for _, item in ipairs(colors) do
    local enum = reaper["ImGui_Col_" .. item[1]]
    if enum then reaper.ImGui_PushStyleColor(ctx, enum(), item[2]); pushed = pushed + 1 end
  end
  local vars = {
    {"WindowRounding", 6}, {"ChildRounding", 6}, {"FrameRounding", 4}, {"PopupRounding", 6},
    {"WindowPadding", 8, 8}, {"FramePadding", 6, 3}, {"ItemSpacing", 6, 6},
    {"WindowBorderSize", 1}, {"FrameBorderSize", 1}, {"ScrollbarSize", 6}, {"ScrollbarRounding", 4},
  }
  local count = 0
  for _, item in ipairs(vars) do
    local enum = reaper["ImGui_StyleVar_" .. item[1]]
    if enum then
      if item[3] then reaper.ImGui_PushStyleVar(ctx, enum(), item[2], item[3])
      else reaper.ImGui_PushStyleVar(ctx, enum(), item[2]) end
      count = count + 1
    end
  end
  return pushed, count
end

function WindowStyle.Pop(ctx, colors, vars)
  reaper.ImGui_PopStyleVar(ctx, vars)
  reaper.ImGui_PopStyleColor(ctx, colors)
end

return WindowStyle

