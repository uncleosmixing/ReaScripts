local Compare={}
-- Exact two-stage gating of stored 400 ms stereo K-weighted energies.
local ABS_GATE=10^((-70+0.691)/10)
function Compare.Integrated(energies)
  local total,count=0,0
  for _,energy in ipairs(energies) do
    if energy>ABS_GATE then total=total+energy; count=count+1 end
  end
  if count==0 then return nil end
  local threshold=math.max(ABS_GATE,total/count*0.1)
  total,count=0,0
  for _,energy in ipairs(energies) do
    if energy>threshold then total=total+energy; count=count+1 end
  end
  return count>0 and (-0.691+10*math.log(total/count)/math.log(10)) or nil
end
function Compare.ResetIntegrated(state)
  state.level_integrated=nil; state.level_compare_hold=nil
  local token=reaper.gmem_read(44001)+1
  state.level_i_reset_pending=token
  reaper.gmem_write(44001,token)
end
local function ReadIntegrated(state,identity,now)
  local pending=state.level_i_reset_pending
  if pending and reaper.gmem_read(44114)~=pending then return nil,nil end
  state.level_i_reset_pending=nil
  local session=reaper.gmem_read(44112)
  local cursor=reaper.gmem_read(44113)
  local cache=state.level_integrated
  if not cache or cache.identity~=identity then
    cache={identity=identity,mix={},ref={},cursor=0}; state.level_integrated=cache
  end
  if cache.session~=session or cursor<cache.cursor then cache.cursor=0; cache.session=session end
  if cursor-cache.cursor>8192 then
    -- Never silently claim an integrated measurement with missing blocks.
    cache.mix={}; cache.ref={}; cache.integrated_mix=nil; cache.integrated_ref=nil
    cache.cursor=cursor-8192
  end
  for index=cache.cursor,cursor-1 do
    local address=45000+(index%8192)*2
    local mix,ref=reaper.gmem_read(address),reaper.gmem_read(address+1)
    if mix>ABS_GATE then cache.mix[#cache.mix+1]=mix end
    if ref>ABS_GATE then cache.ref[#cache.ref+1]=ref end
  end
  cache.cursor=cursor
  if not cache.updated or now-cache.updated>=1 then
    local mix,ref=Compare.Integrated(cache.mix),Compare.Integrated(cache.ref)
    cache.integrated_mix=mix
    cache.integrated_ref=ref
    cache.updated=now
  end
  return cache.integrated_mix,cache.integrated_ref
end
local function Db(value)
  return value and value>1e-8 and 20*math.log(value)/math.log(10) or nil
end
function Compare.Delta(mix,ref)
  if not mix or not ref then return nil end
  return mix-ref
end
function Compare.Available(state)
  local slot=state.ref_slots and state.ref_slots[state.ref_active_slot or 1]
  return slot and slot.path and slot.path~=""
end
function Compare.Read(state,visible)
  reaper.gmem_attach("RCC_ANALYZER_TAP")
  local slot=state.ref_slots and state.ref_slots[state.ref_active_slot or 1]
  if not state.level_compare or not Compare.Available(state) then
    state.level_compare=false; state.level_compare_data=nil; state.level_compare_hold=nil; state.level_integrated=nil
    reaper.gmem_write(44000,0); return nil
  end
  if not visible then reaper.gmem_write(44000,0); return nil end
  local identity=reaper.gmem_read(10100)
  local held=state.level_compare_hold
  if held and held.identity==identity and held.path==slot.path then
    reaper.gmem_write(44000,0); return held
  elseif held then state.level_compare_hold=nil; state.level_compare_data=nil end
  local now=reaper.time_precise()
  reaper.gmem_write(44000,now)
  local sequence=reaper.gmem_read(44010)
  if sequence<=0 or reaper.gmem_read(44011)~=identity then state.level_compare_data=nil; return nil end
  local data=state.level_compare_data
  if not data or data.sequence~=sequence or data.identity~=identity or data.path~=slot.path then
    local values={}
    for i=1,8 do values[i]=reaper.gmem_read(44099+i) end
    local count=reaper.gmem_read(44108)
    if reaper.gmem_read(44010)~=sequence then return nil end
    local integrated_mix,integrated_ref=ReadIntegrated(state,identity,now)
    data={sequence=sequence,identity=identity,path=slot.path,updated=now,rows={
      {Db(values[1]),Db(values[2])},
      {count>=4 and Db(values[3]) or nil,count>=4 and Db(values[4]) or nil},
      {count>=4 and values[5]>-149 and values[5] or nil,count>=4 and values[6]>-149 and values[6] or nil},
      {count>=30 and values[7]>-149 and values[7] or nil,count>=30 and values[8]>-149 and values[8] or nil},
      {integrated_mix,integrated_ref},
    }}
    state.level_compare_data=data
  end
  if now-data.updated>0.5 then return nil end
  return data
end
function Compare.ToggleHold(state,data)
  if state.level_compare_hold then state.level_compare_hold=nil; state.level_compare_data=nil
  elseif data then
    local held={identity=data.identity,path=data.path,rows={}}
    for i,row in ipairs(data.rows) do held.rows[i]={row[1],row[2]} end
    state.level_compare_hold=held
  end
end
return Compare
