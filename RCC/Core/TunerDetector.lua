-- Monophonic YIN detector. No REAPER dependency; independently testable.
local Tuner = {}
local names={"C","C#","D","D#","E","F","F#","G","G#","A","A#","B"}
Tuner.presets={
  {name="CHROM",notes=nil},
  {name="STANDARD",notes={40,45,50,55,59,64}},
  {name="DROP D",notes={38,45,50,55,59,64}},
  {name="BASS",notes={28,33,38,43}},
}
function Tuner.Detect(samples,sample_rate,work)
  local n=#samples
  if n<768 or not sample_rate or sample_rate<=0 then return nil end
  local minimum=math.max(2,math.floor(sample_rate/1200))
  local maximum=math.min(math.floor(sample_rate/35),math.floor(n/3))
  local size=n-maximum-1
  local mean,energy=0,0
  for i=1,n do mean=mean+samples[i] end
  mean=mean/n
  for i=1,n do local s=samples[i]-mean; energy=energy+s*s end
  local rms=math.sqrt(energy/n)
  if rms<0.0005 then return nil end
  work=work or {}
  local total=0
  for lag=1,maximum+1 do
    local difference=0
    for i=1,size do local d=samples[i]-samples[i+lag]; difference=difference+d*d end
    total=total+difference
    work[lag]=total>1e-20 and difference*lag/total or 1
  end
  local lag=minimum
  while lag<=maximum do
    if work[lag]<0.15 then
      while lag<maximum and work[lag+1]<work[lag] do lag=lag+1 end
      local left,mid,right=work[lag-1],work[lag],work[lag+1]
      local denominator=left-2*mid+right
      local correction=math.abs(denominator)>1e-12 and 0.5*(left-right)/denominator or 0
      correction=math.max(-1,math.min(1,correction))
      return sample_rate/(lag+correction),1-mid,rms
    end
    lag=lag+1
  end
  return nil
end
function Tuner.Note(frequency,a4,preset)
  if not frequency or frequency<=0 then return nil end
  a4=a4 or 440
  local exact=69+12*math.log(frequency/a4)/math.log(2)
  local midi=math.floor(exact+0.5)
  local config=Tuner.presets[preset or 1] or Tuner.presets[1]
  if config.notes then
    midi=config.notes[1]
    for _,candidate in ipairs(config.notes) do if math.abs(candidate-exact)<math.abs(midi-exact) then midi=candidate end end
  end
  return {name=names[midi%12+1]..tostring(math.floor(midi/12)-1),midi=midi,
    cents=(exact-midi)*100,target=a4*2^((midi-69)/12)}
end
-- Independent display controller: note acquisition, attack settling and damping.
-- Interaction reference: Reapertips TunerBox; upstream source is not copied.
function Tuner.UpdateDisplay(state,result,now)
  local view=state.tuner_display or {valid=false,cents=0}
  state.tuner_display=view
  if not result then view.valid=false; view.in_tune=false; view.pending=nil; return view end
  if view.valid and view.midi~=result.midi then
    if view.pending~=result.midi then view.pending=result.midi; view.pending_since=now end
    if now-(view.pending_since or now)<0.08 then return view end
  end
  local changed=not view.valid or view.midi~=result.midi
  if changed then view.since=now; view.cents=result.cents; view.in_tune=false
  else
    local dt=math.max(0,math.min(0.25,now-(view.updated or now)))
    view.cents=view.cents+(result.cents-view.cents)*(1-math.exp(-dt/0.16))
  end
  view.valid=true; view.midi=result.midi; view.name=result.name
  view.frequency=result.frequency; view.updated=now; view.pending=nil
  view.settled=now-(view.since or now)>=0.18
  local limit=view.in_tune and 3 or 2
  view.in_tune=view.settled and math.abs(result.cents)<=limit
  return view
end
return Tuner
