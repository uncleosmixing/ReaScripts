-- Peak envelopes share one solid rendering style in live and file waveforms.
local WaveformRender = {}

function WaveformRender.Draw(draw_list, points, first, last, x, center_y, width, amplitude, top, bottom, color)
  first, last = math.max(1, first), math.min(#points, last)
  if last < first then return end
  local previous_x, previous_top, previous_bottom
  local column_x, column_min, column_max
  local span = math.max(1, last - first)
  local function flush()
    if not column_x then return end
    local upper = math.max(top, math.min(bottom, center_y - column_max * amplitude))
    local lower = math.max(top, math.min(bottom, center_y - column_min * amplitude))
    if previous_x and column_x > previous_x then
      -- Aligned, unrounded pixel strips have no antialiased shared edges.
      -- Adjacent translucent quads otherwise leave vertical seams.
      local distance = column_x - previous_x
      for px = previous_x, column_x - 1 do
        local t = (px - previous_x + 0.5) / distance
        local strip_top = previous_top + (upper - previous_top) * t
        local strip_bottom = previous_bottom + (lower - previous_bottom) * t
        reaper.ImGui_DrawList_AddRectFilled(draw_list, px, strip_top, px + 1, strip_bottom, color)
      end
    else
      reaper.ImGui_DrawList_AddLine(draw_list, column_x, upper, column_x, lower, color, 1)
    end
    previous_x, previous_top, previous_bottom = column_x, upper, lower
  end
  for index = first, last do
    local point = points[index]
    local px = math.floor(x + (index - first) / span * width)
    local lo, hi = point and point.min or 0, point and point.max or 0
    lo, hi = math.min(lo, hi), math.max(lo, hi)
    if px ~= column_x then
      flush()
      column_x, column_min, column_max = px, lo, hi
    else
      column_min, column_max = math.min(column_min, lo), math.max(column_max, hi)
    end
  end
  flush()
end

-- A whole mastered song needs a quieter peak layer and a denser average body:
-- peak-only reduction otherwise turns every column into a full-height block.
function WaveformRender.DrawOverview(draw_list, points, first, last, x, center_y, width, amplitude, top, bottom, color, cache)
  local columns = math.max(2, math.floor(width))
  local count = last - first + 1
  if count <= columns then
    return WaveformRender.Draw(draw_list, points, first, last, x, center_y, width, amplitude, top, bottom, color)
  end
  local rgb, alpha = color & 0xFFFFFF00, color & 0xFF
  for column = 1, columns do
    local a = first + math.floor((column - 1) * count / columns)
    local b = math.min(last, first + math.floor(column * count / columns) - 1)
    local lo, hi, sum_lo, sum_hi = 0, 0, 0, 0
    for index = a, b do
      local point = points[index]
      local minimum, maximum = point.min or 0, point.max or 0
      lo, hi = math.min(lo, minimum), math.max(hi, maximum)
      sum_lo, sum_hi = sum_lo + minimum, sum_hi + maximum
    end
    local n = math.max(1, b - a + 1)
    local point = cache[column] or {}; cache[column] = point
    point.min, point.max = sum_lo / n, sum_hi / n
    local px = x + (column - 1) / (columns - 1) * width
    reaper.ImGui_DrawList_AddLine(draw_list, px,
      math.max(top, center_y - hi * amplitude), px,
      math.min(bottom, center_y - lo * amplitude), rgb | math.floor(alpha * 0.28), 1)
  end
  for index = #cache, columns + 1, -1 do cache[index] = nil end
  WaveformRender.Draw(draw_list, cache, 1, columns, x, center_y, width, amplitude, top, bottom, color)
end

return WaveformRender
