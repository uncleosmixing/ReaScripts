local ReferencePlayer = {}
local FX_DIR = "RCC"
local ensure_checked = false
local ensure_changed = false
local ensure_error = nil

local REF_PLAYER_FILE = "RCC_RefPlayer_v1.jsfx"
local REF_PLAYER_FX_NAMES = {
  "JS: RCC/RCC_RefPlayer_v1",
  "JS: RCC Reference Player v1",
  "RCC_RefPlayer_v1",
  "RCC Reference Player v1",
}
local JSFX_REF_PLAYER = [[desc:RCC Reference Player v1
options:gmem=RCC_ANALYZER_TAP
options:maxmem=33554432

slider1:0<0,1,1{Mix (A),Reference (B)}>Mode
slider2:0<-60,12,0.1>Volume (dB)
slider3:0<0,100,1>Offset (fake)
slider4:1<0,1,1{Free,Sync}>Sync Mode
slider5:0<0,1,1{Stereo,Mono}>Ref Mono

@init
fade_ref = 0;
fade_speed = 1 / (srate * 0.025); // 25ms equal-power crossfade transition speed

slot_fade = 1.0;
ref_load_triggered = 0;
load_state = 0; // 0 - idle, 1 - fadeout, 2 - load first chunk, 3 - async loading
mem_ptr = 0;
total_samples_loaded = 0;
loaded_frames = 0;
loaded_nch = 0;
loaded_srate = 44100;
fp = 0;

free_play_pos = 0;
free_playing = 0;

last_gmem_path_time = 0;
last_transport_serial = 0;

sync_start_frame = 0;
sample_offset = 0;
last_played_frame = 0;
// Comparison scratch memory stays above the 33,000,000-sample file limit.
cmp_mix = 33000000;
cmp_ref = 33002048;
cmp_window = 33004096;
cmp_position = 0;
cmp_sequence = 0;
cmp_timeout = 0;
cmp_last_heartbeat = gmem[40000];
// Paired stereo level measurements, independent of Spectrum's FFT/HOLD.
lv_timeout = 0; lv_heartbeat = gmem[44000]; lv_sequence = 0; lv_ready = 0;
lv_session = 0; lv_history_count = 0;
lv_filters = 33007000;
lv_km = 33008000; lv_kr = 33008030;
lv_em = 33008060; lv_er = 33008090;
lv_block_size = max(1,floor(srate*0.1+0.5));
// BS.1770 K weighting: prefilter followed by RLB high-pass.
lv_k = tan($pi*1681.974450955533/srate);
lv_vh = 10^(3.999843853973347/20);
lv_vb = lv_vh^0.4996667741545416;
lv_a0 = 1+lv_k/0.7071752369554196+sqr(lv_k);
lv_b0 = (lv_vh+lv_vb*lv_k/0.7071752369554196+sqr(lv_k))/lv_a0;
lv_b1 = 2*(sqr(lv_k)-lv_vh)/lv_a0;
lv_b2 = (lv_vh-lv_vb*lv_k/0.7071752369554196+sqr(lv_k))/lv_a0;
lv_a1 = 2*(sqr(lv_k)-1)/lv_a0;
lv_a2 = (1-lv_k/0.7071752369554196+sqr(lv_k))/lv_a0;
lv_k = tan($pi*38.13547087602444/srate);
lv_a0 = 1+lv_k/0.5003270373238773+sqr(lv_k);
lv_h1 = 2*(sqr(lv_k)-1)/lv_a0;
lv_h2 = (1-lv_k/0.5003270373238773+sqr(lv_k))/lv_a0;
function lv_weight(base,x) local(y,z) (
  y = lv_b0*x+base[0];
  base[0] = lv_b1*x-lv_a1*y+base[1];
  base[1] = lv_b2*x-lv_a2*y;
  z = y-2*base[2]+base[3]-lv_h1*base[4]-lv_h2*base[5];
  base[3]=base[2]; base[2]=y; base[5]=base[4]; base[4]=z;
  z;
);
function lv_lufs(energy) (energy>0.000000000000001 ? -0.691+10*log(energy)/log(10) : -150;);

@block
gmem[44000] == 0 ? lv_timeout = 0;
gmem[44000] > 0 && gmem[44000] != lv_heartbeat ? (
  lv_heartbeat = gmem[44000]; lv_timeout = srate*0.5;
);
lv_timeout <= 0 ? (lv_ready=0; gmem[44010]=0;);
// Heartbeat expires if RCC is closed or the comparison view stops drawing.
gmem[40000] == 0 ? cmp_timeout = 0;
gmem[40000] > 0 && gmem[40000] != cmp_last_heartbeat ? (
  cmp_last_heartbeat = gmem[40000];
  cmp_timeout = srate * 0.5;
);
cmp_timeout <= 0 ? (
  cmp_position = 0;
  cmp_ready = 0;
  gmem[40010] = 0;
);
// Check for file path change in gmem
gmem_path_time = gmem[10100];
gmem_path_time != last_gmem_path_time ? (
  last_gmem_path_time = gmem_path_time;
  len = gmem[19999];
  len > 0 ? (
    // Assemble string #path from global memory
    str_setlen(#path, len);
    i = 0;
    loop(len,
      char = gmem[20000 + i];
      str_setchar(#path, i, char);
      i += 1;
    );
    // Trigger smooth fade-out before loading new slot
    ref_load_triggered = 1;
  ) : (
    // Clear reference file
    ref_load_triggered = 0;
    load_state = 0;
    fp > 0 ? (
      file_close(fp);
      fp = 0;
    );
    total_samples_loaded = 0;
    loaded_frames = 0;
    loaded_nch = 0;
    last_played_frame = 0;
  );
);

// Check for transport commands from UI
curr_serial = gmem[10300];
curr_serial != last_transport_serial ? (
  last_transport_serial = curr_serial;
  free_playing = gmem[10302];
  seek_norm = gmem[10301];
  free_play_pos = seek_norm * loaded_frames;
  last_played_frame = free_play_pos;
);

// Read settings from gmem
ref_sync_mode = gmem[10303]; // 1 - sync, 0 - free
ref_loop_enabled = gmem[10307]; // 1 - loop, 0 - off
ref_loop_start = gmem[10308];
ref_loop_end = gmem[10309];

// Load State Machine - Load entire file instantly (since progressive file handles are killed by host between blocks)
load_state == 2 ? (
  fp = file_open(#path);
  fp > 0 ? (
    file_riff(fp, loaded_nch, loaded_srate);
    loaded_nch > 0 && loaded_srate > 0 ? (
      mem_ptr = 0;
      total_samples_loaded = 0;
      max_remaining = 33000000;
      samples_read = file_mem(fp, mem_ptr, max_remaining);
      while(samples_read > 0 ? (
        total_samples_loaded += samples_read;
        mem_ptr += samples_read;
        max_remaining = 33000000 - mem_ptr;
        samples_read = file_mem(fp, mem_ptr, max_remaining);
      ));
      file_close(fp);
      fp = 0;
      loaded_frames = total_samples_loaded / loaded_nch;
      
      ref_load_triggered = 3; // Trigger fade-in for the new slot
      free_play_pos = 0;
      last_played_frame = 0;
    ) : (
      file_close(fp);
      fp = 0;
      ref_load_triggered = 0;
      total_samples_loaded = 0;
      loaded_frames = 0;
      slot_fade = 1.0; // Reset fade on error
    );
  ) : (
    ref_load_triggered = 0;
    total_samples_loaded = 0;
    loaded_frames = 0;
    slot_fade = 1.0; // Reset fade on error
  );
  load_state = 0;
);

// Track exact start frame of the block for sample-accurate host sync (compensating for project start time offset)
project_time_offset = gmem[10310];
sync_play_pos = play_position - project_time_offset;
sync_start_frame = sync_play_pos * loaded_srate;
sample_offset = 0;

// Force visual cursor alignment on host stop in SYNC mode
ref_sync_mode == 1 && (play_state & 1) == 0 ? (
  last_played_frame = sync_start_frame;
);

// Publish diagnostics for UI
gmem[10202] = loaded_frames;
gmem[10203] = loaded_nch;
gmem[10204] = loaded_srate;
gmem[10306] = free_playing;

// Share playback position with Lua based on actual DSP played frame
loaded_frames > 0 ? (
  gmem[10304] = last_played_frame / loaded_frames;
) : (
  gmem[10304] = 0;
);

@sample
gain = 10 ^ (slider2 / 20);
is_ref = (slider1 == 1);

// Smooth A/B crossfading
fade_ref = max(0, min(1, fade_ref + (is_ref ? fade_speed : -fade_speed)));

// Smooth Slot switching crossfading
ref_load_triggered == 1 ? (
  slot_fade = max(0, slot_fade - fade_speed);
  slot_fade == 0 ? (
    load_state = 2; // Signal @block to load new file
    ref_load_triggered = 2; // Wait for load
  );
) : ref_load_triggered == 3 ? (
  slot_fade = min(1, slot_fade + fade_speed);
  slot_fade == 1 ? (
    ref_load_triggered = 0; // Transition completed
  );
);

ref_l = 0;
ref_r = 0;

loaded_frames > 0 && slot_fade > 0 ? (
  ref_sync_mode == 1 ? (
    (play_state & 1) != 0 ? (
      raw_frame = sync_start_frame + sample_offset * (loaded_srate / srate);
      sample_offset += 1;
      
      // SYNC Mode Loop support
      ref_loop_enabled == 1 && ref_loop_end > ref_loop_start ? (
        loop_start_frame = ref_loop_start * loaded_frames;
        loop_end_frame = ref_loop_end * loaded_frames;
        raw_frame >= loop_start_frame ? (
          loop_len = loop_end_frame - loop_start_frame;
          loop_len > 0 ? (
            frame_idx = loop_start_frame + (raw_frame - loop_start_frame) % loop_len;
          ) : (
            frame_idx = raw_frame;
          );
        ) : (
          frame_idx = raw_frame;
        );
      ) : (
        frame_idx = raw_frame;
      );
    ) : (
      frame_idx = -1;
    );
  ) : (
    frame_idx = free_play_pos;
    
    free_playing && (is_ref || cmp_timeout > 0 || lv_timeout > 0) ? (
      step = loaded_srate / srate;
      free_play_pos += step;
      
      ref_loop_enabled == 1 && ref_loop_end > ref_loop_start ? (
        loop_start_frame = ref_loop_start * loaded_frames;
        loop_end_frame = ref_loop_end * loaded_frames;
        free_play_pos >= loop_end_frame ? (
          free_play_pos = loop_start_frame;
        );
      ) : (
        free_play_pos >= loaded_frames ? (
          free_play_pos = loaded_frames;
          free_playing = 0;
        );
      );
    );
  );
  
  // Track last played frame for UI visual alignment
  frame_idx >= 0 ? (
    last_played_frame = frame_idx;
  );
  
  // Real-time linear interpolation resampling
  frame_idx >= 0 && frame_idx < loaded_frames - 1 ? (
    idx_floor = floor(frame_idx);
    frac = frame_idx - idx_floor;
    
    loaded_nch == 2 ? (
      addr = idx_floor * 2;
      ref_l = (mem[addr] * (1 - frac) + mem[addr + 2] * frac) * gain * slot_fade;
      ref_r = (mem[addr + 1] * (1 - frac) + mem[addr + 3] * frac) * gain * slot_fade;
    ) : (
      ref_l = (mem[idx_floor] * (1 - frac) + mem[idx_floor + 1] * frac) * gain * slot_fade;
      ref_r = ref_l;
    );
  );
);

// Ref mono control
slider5 == 1 ? (
  ref_mono_val = (ref_l + ref_r) * 0.5;
  ref_l = ref_mono_val;
  ref_r = ref_mono_val;
);

// Premium trigonometric equal-power crossfade
// A/B measurements use the same samples, BEFORE monitoring crossfade/correction.
lv_timeout > 0 ? (
  lv_timeout -= 1;
  lv_ready == 0 || lv_file != gmem[10100] || lv_reset != gmem[44001] ? (
    lv_reset=gmem[44001]; gmem[44114]=lv_reset;
    lv_session+=1; lv_history_count=0;
    lv_file=gmem[10100]; lv_pos=0; lv_filled=0; lv_n=0;
    lv_sum_km=0; lv_sum_kr=0; lv_sum_em=0; lv_sum_er=0;
    lv_peak_m=0; lv_peak_r=0;
    memset(lv_filters,0,64); memset(lv_km,0,120);
    lv_ready=1;
  );
  lv_peak_m=max(lv_peak_m,max(abs(spl0),abs(spl1)));
  lv_peak_r=max(lv_peak_r,max(abs(ref_l),abs(ref_r)));
  lv_sum_em += (sqr(spl0)+sqr(spl1))*0.5;
  lv_sum_er += (sqr(ref_l)+sqr(ref_r))*0.5;
  lv_ml=lv_weight(lv_filters,spl0); lv_mr=lv_weight(lv_filters+16,spl1);
  lv_rl=lv_weight(lv_filters+32,ref_l); lv_rr=lv_weight(lv_filters+48,ref_r);
  lv_sum_km += sqr(lv_ml)+sqr(lv_mr);
  lv_sum_kr += sqr(lv_rl)+sqr(lv_rr);
  lv_n += 1;
  lv_n >= lv_block_size ? (
    lv_km[lv_pos]=lv_sum_km/lv_n; lv_kr[lv_pos]=lv_sum_kr/lv_n;
    lv_em[lv_pos]=lv_sum_em/lv_n; lv_er[lv_pos]=lv_sum_er/lv_n;
    lv_pos=(lv_pos+1)%30; lv_filled=min(30,lv_filled+1);
    lv_m4=0; lv_r4=0; lv_e4m=0; lv_e4r=0; lv_m30=0; lv_r30=0;
    i=0; loop(lv_filled,
      lv_idx=(lv_pos-1-i+30)%30;
      lv_m30+=lv_km[lv_idx]; lv_r30+=lv_kr[lv_idx];
      i<4 ? (
        lv_m4+=lv_km[lv_idx]; lv_r4+=lv_kr[lv_idx];
        lv_e4m+=lv_em[lv_idx]; lv_e4r+=lv_er[lv_idx];
      );
      i+=1;
    );
    gmem[44100]=lv_peak_m; gmem[44101]=lv_peak_r;
    gmem[44102]=lv_filled>=4 ? sqrt(lv_e4m/4) : 0;
    gmem[44103]=lv_filled>=4 ? sqrt(lv_e4r/4) : 0;
    gmem[44104]=lv_filled>=4 ? lv_lufs(lv_m4/4) : -150;
    gmem[44105]=lv_filled>=4 ? lv_lufs(lv_r4/4) : -150;
    gmem[44106]=lv_filled>=30 ? lv_lufs(lv_m30/30) : -150;
    gmem[44107]=lv_filled>=30 ? lv_lufs(lv_r30/30) : -150;
    lv_filled>=4 ? (
      // Lossless 400 ms blocks at 100 ms hop; Lua integrates outside audio DSP.
      lv_hi=45000+(lv_history_count%8192)*2;
      gmem[lv_hi]=lv_m4/4; gmem[lv_hi+1]=lv_r4/4;
      lv_history_count+=1;
    );
    gmem[44112]=lv_session; gmem[44113]=lv_history_count;
    gmem[44108]=lv_filled; gmem[44011]=lv_file;
    lv_sequence+=1; gmem[44010]=lv_sequence;
    lv_n=0; lv_sum_km=0; lv_sum_kr=0; lv_sum_em=0; lv_sum_er=0;
    lv_peak_m=0; lv_peak_r=0;
  );
);
// Analyze independent signals BEFORE the A/B crossfade, at identical times.
cmp_timeout > 0 ? (
  cmp_timeout -= 1;
  cmp_ready == 0 || cmp_file != gmem[10100] ? (
    cmp_file = gmem[10100];
    cmp_position = 0;
    i = 0;
    loop(2048,
      cmp_window[i] = 0.5 - 0.5 * cos(2 * $pi * i / 2047);
      i += 1;
    );
    i = 0; loop(128, gmem[40100+i] = 0; gmem[40228+i] = 0; i += 1;);
    cmp_mix_energy = 0; cmp_ref_energy = 0;
    cmp_ready = 1;
  );
  cmp_m = (spl0 + spl1) * 0.5;
  cmp_r = (ref_l + ref_r) * 0.5;
  cmp_mix_energy += cmp_m * cmp_m;
  cmp_ref_energy += cmp_r * cmp_r;
  cmp_mix[cmp_position] = cmp_m * cmp_window[cmp_position];
  cmp_ref[cmp_position] = cmp_r * cmp_window[cmp_position];
  cmp_position += 1;
  cmp_position >= 2048 ? (
    fft_real(cmp_mix,2048); fft_permute(cmp_mix,1024);
    fft_real(cmp_ref,2048); fft_permute(cmp_ref,1024);
    i = 0;
    loop(128,
      cmp_freq = exp(log(20) + i / 127 * log(1000));
      cmp_bin = max(1,min(1022,floor(cmp_freq * 2048 / srate)));
      cmp_idx = cmp_bin * 2;
      cmp_mag_m = sqrt(sqr(cmp_mix[cmp_idx]) + sqr(cmp_mix[cmp_idx+1])) / 512;
      cmp_mag_r = sqrt(sqr(cmp_ref[cmp_idx]) + sqr(cmp_ref[cmp_idx+1])) / 512;
      gmem[40100+i] = gmem[40100+i]*0.82 + cmp_mag_m*0.18;
      gmem[40228+i] = gmem[40228+i]*0.82 + cmp_mag_r*0.18;
      i += 1;
    );
    gmem[40360] = sqrt(cmp_mix_energy / 2048);
    gmem[40361] = sqrt(cmp_ref_energy / 2048);
    gmem[40011] = cmp_file;
    cmp_sequence += 1;
    gmem[40010] = cmp_sequence;
    cmp_position = 0;
    cmp_mix_energy = 0; cmp_ref_energy = 0;
  );
);

angle = fade_ref * $pi * 0.5;
cos_fade = cos(angle);
sin_fade = sin(angle);

spl0 = spl0 * cos_fade + ref_l * sin_fade;
spl1 = spl1 * cos_fade + ref_r * sin_fade;
]]

local function PathJoin(left, right)
  local sep = package.config:sub(1, 1)
  if left:sub(-1) == sep then
    return left .. right
  end

  return left .. sep .. right
end

local function ReadFile(path)
  local file = io.open(path, "rb")
  if not file then
    return nil
  end

  local content = file:read("*a")
  file:close()
  return content
end

local function WriteFile(path, content)
  local file = io.open(path, "wb")
  if not file then
    return false
  end

  file:write(content)
  file:close()
  return true
end

function ReferencePlayer.Install()
  local effects_dir = PathJoin(reaper.GetResourcePath(), "Effects")
  local rcc_dir = PathJoin(effects_dir, FX_DIR)
  local fx_path = PathJoin(rcc_dir, REF_PLAYER_FILE)

  reaper.RecursiveCreateDirectory(rcc_dir, 0)
  
  -- Create reference tracks directory: REAPER/Data/ref_tracks
  local data_dir = PathJoin(reaper.GetResourcePath(), "Data")
  local ref_tracks_dir = PathJoin(data_dir, "ref_tracks")
  reaper.RecursiveCreateDirectory(ref_tracks_dir, 0)

  if ReadFile(fx_path) ~= JSFX_REF_PLAYER and not WriteFile(fx_path, JSFX_REF_PLAYER) then
    return false, "Cannot write RCC Reference Player JSFX"
  end

  if not reaper.TrackFX_AddByName then
    return false, "TrackFX_AddByName is unavailable"
  end

  local master = reaper.GetMasterTrack(0)
  if not master then return false,"Monitoring FX master is not ready" end
  local fx_index = -1

  for _, fx_name in ipairs(REF_PLAYER_FX_NAMES) do
    fx_index = reaper.TrackFX_AddByName(master, fx_name, true, 1)
    if fx_index >= 0 then
      break
    end
  end

  if fx_index < 0 then
    return false, "RCC Reference Player was installed, but REAPER did not load it"
  end

  return true, fx_index
end

function ReferencePlayer.EnsureFile()
  if ensure_checked then
    local changed = ensure_changed
    ensure_changed = false
    return ensure_error == nil, ensure_error, changed
  end

  local effects_dir = PathJoin(reaper.GetResourcePath(), "Effects")
  local rcc_dir = PathJoin(effects_dir, FX_DIR)
  local fx_path = PathJoin(rcc_dir, REF_PLAYER_FILE)

  reaper.RecursiveCreateDirectory(rcc_dir, 0)

  local changed = ReadFile(fx_path) ~= JSFX_REF_PLAYER
  if changed and not WriteFile(fx_path, JSFX_REF_PLAYER) then
    ensure_checked = true
    ensure_error = "Cannot write RCC Reference Player JSFX"
    ensure_changed = false
    return false, ensure_error, false
  end

  ensure_checked = true
  ensure_changed = changed
  ensure_changed = false
  return true, nil, changed
end

return ReferencePlayer
