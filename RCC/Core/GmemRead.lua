local GmemRead = {}

local GMEM_NAME, MAGIC = "RCC_ANALYZER_TAP", 822031
local SPECTRUM_BINS, SCOPE_POINTS = 128, 384
local analyzer = { spectrum = {}, scope = {}, waveform = {}, waveform_l = {}, waveform_r = {}, scope_raw = {}, waveform_raw = {}, waveform_l_raw = {}, waveform_r_raw = {} }

local function Attach() reaper.gmem_attach(GMEM_NAME) end
local function Db(v) return v <= 0 and -150 or 20 * (math.log(v) / math.log(10)) end
local function Count(v, limit) v = math.floor(v or 0); return v > 0 and math.min(v, limit) or limit end
local function Point(list, i) local p = list[i]; if not p then p = {}; list[i] = p end; return p end
local function Ordered(raw, output, count, write, fields)
  for i = 1, count do
    local source, target = raw[(write + i - 1) % count + 1], Point(output, i)
    for _, field in ipairs(fields) do target[field] = source and source[field] or 0 end
  end
end

local function ReadLegacy(active, bins, count, scope_write, wave_write, wave_ok, stereo_ok)
  for i = 1, bins do analyzer.spectrum[i] = active and reaper.gmem_read(19 + i) or 0 end
  for i = 1, count do
    local si, wi = (scope_write + i - 1) % count, (wave_write + i - 1) % count
    local p = Point(analyzer.scope, i); p.x = active and reaper.gmem_read(200 + si * 2) or 0; p.y = active and reaper.gmem_read(201 + si * 2) or 0
    p = Point(analyzer.waveform, i); p.min = wave_ok and reaper.gmem_read(1200 + wi * 2) or 0; p.max = wave_ok and reaper.gmem_read(1201 + wi * 2) or 0
    p = Point(analyzer.waveform_l, i); p.min = stereo_ok and reaper.gmem_read(2000 + wi * 4) or 0; p.max = stereo_ok and reaper.gmem_read(2001 + wi * 4) or 0
    p = Point(analyzer.waveform_r, i); p.min = stereo_ok and reaper.gmem_read(2002 + wi * 4) or 0; p.max = stereo_ok and reaper.gmem_read(2003 + wi * 4) or 0
  end
end

local function ReadV18(active, bins, count, scope_write, wave_write)
  local sequence = math.floor(reaper.gmem_read(156) or 0)
  if active and sequence ~= analyzer.last_spectrum_sequence then
    for i = 1, bins do analyzer.spectrum[i] = reaper.gmem_read(19 + i) end
    analyzer.last_spectrum_sequence = sequence
  end
  sequence = math.floor(reaper.gmem_read(154) or 0)
  local delta = analyzer.last_scope_sequence == nil and count or sequence - analyzer.last_scope_sequence
  if delta < 0 then delta = count end
  delta = math.min(delta, count)
  if active and delta > 0 then
    local first = (scope_write - delta + count) % count
    for offset = 0, delta - 1 do
      local index = (first + offset) % count
      local p = Point(analyzer.scope_raw, index + 1); p.x = reaper.gmem_read(200 + index * 2); p.y = reaper.gmem_read(201 + index * 2)
    end
    Ordered(analyzer.scope_raw, analyzer.scope, count, scope_write, {"x", "y"})
  end
  analyzer.last_scope_sequence = sequence
  sequence = math.floor(reaper.gmem_read(155) or 0)
  delta = analyzer.last_waveform_sequence == nil and count or sequence - analyzer.last_waveform_sequence
  if delta < 0 then delta = count end
  delta = math.min(delta, count)
  if active and delta > 0 then
    local first = (wave_write - delta + count) % count
    for offset = 0, delta - 1 do
      local index = (first + offset) % count
      local p = Point(analyzer.waveform_raw, index + 1); p.min = reaper.gmem_read(1200 + index * 2); p.max = reaper.gmem_read(1201 + index * 2)
      p = Point(analyzer.waveform_l_raw, index + 1); p.min = reaper.gmem_read(2000 + index * 4); p.max = reaper.gmem_read(2001 + index * 4)
      p = Point(analyzer.waveform_r_raw, index + 1); p.min = reaper.gmem_read(2002 + index * 4); p.max = reaper.gmem_read(2003 + index * 4)
    end
    Ordered(analyzer.waveform_raw, analyzer.waveform, count, wave_write, {"min", "max"})
    Ordered(analyzer.waveform_l_raw, analyzer.waveform_l, count, wave_write, {"min", "max"})
    Ordered(analyzer.waveform_r_raw, analyzer.waveform_r, count, wave_write, {"min", "max"})
  end
  analyzer.last_waveform_sequence = sequence
end

function GmemRead.ReadAnalyzer()
  Attach()
  local magic, version, counter = reaper.gmem_read(0), reaper.gmem_read(1), reaper.gmem_read(2)
  local active = magic == MAGIC and counter > 0
  local count, bins = Count(active and reaper.gmem_read(14), SCOPE_POINTS), Count(active and reaper.gmem_read(8), SPECTRUM_BINS)
  local scope_write = active and math.floor(reaper.gmem_read(15)) or 0
  local wave_write = active and math.floor(reaper.gmem_read(151)) or scope_write
  local wave_ok, stereo_ok = active and reaper.gmem_read(17) == 1, active and reaper.gmem_read(18) == 1
  if version >= 18 then ReadV18(active, bins, count, scope_write, wave_write) else ReadLegacy(active, bins, count, scope_write, wave_write, wave_ok, stereo_ok) end
  local pl, pr, rl, rr = active and reaper.gmem_read(3) or 0, active and reaper.gmem_read(4) or 0, active and reaper.gmem_read(5) or 0, active and reaper.gmem_read(6) or 0
  local tl, tr = active and reaper.gmem_read(9) or 0, active and reaper.gmem_read(10) or 0
  analyzer.active, analyzer.version, analyzer.counter = active, version, counter
  analyzer.peak_l, analyzer.peak_r, analyzer.rms_l, analyzer.rms_r = pl, pr, rl, rr
  analyzer.peak_l_db, analyzer.peak_r_db, analyzer.rms_l_db, analyzer.rms_r_db = Db(pl), Db(pr), Db(rl), Db(rr)
  analyzer.correlation = active and reaper.gmem_read(7) or 0
  analyzer.true_peak_l, analyzer.true_peak_r, analyzer.true_peak_l_db, analyzer.true_peak_r_db = tl, tr, Db(tl), Db(tr)
  analyzer.lufs_m, analyzer.lufs_s, analyzer.lufs_i = active and reaper.gmem_read(11) or -150, active and reaper.gmem_read(12) or -150, active and reaper.gmem_read(13) or -150
  analyzer.spectrum_count, analyzer.scope_count, analyzer.waveform_count, analyzer.waveform_write = bins, count, count, wave_write
  local sr = active and reaper.gmem_read(153) or 0; analyzer.sample_rate = sr > 0 and sr or nil
  analyzer.waveform_supported, analyzer.waveform_stereo_supported = wave_ok, stereo_ok
  return analyzer
end

return GmemRead
