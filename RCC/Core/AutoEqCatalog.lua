local Help=require("RCCHelp")
local AutoEqCatalog = {}
local UIUtils = require("RCCUIUtils")
local WindowStyle = require("RCCWindowStyle")
local ResponsePlot = require("RCCResponsePlot")
local Photo = require("RCCHeadphonePhoto")
local RoofControlManager = require("RoofControlManager")
local ROOT_URL = "https://raw.githubusercontent.com/jaakkopasanen/AutoEq/master/results/"
local directory
local core_directory=debug.getinfo(1,"S").source:match("@?(.*[\\/])") or ""
local entries, brands, groups
local job, status, loaded
local preview_job
local show_after = false
local brand, family, selected, query = nil, nil, nil, ""
local filtered, last_query
local multiword = {"Audio Technica", "64 Audio", "7th Acoustics", "Advanced AcousticWerkes",
  "Bang & Olufsen", "Bowers & Wilkins", "Campfire Audio", "Dan Clark Audio", "Final Audio",
  "Harman Kardon", "House of Marley", "JH Audio", "Jerry Harvey Audio", "Master & Dynamic",
  "Monoprice Monolith", "Noble Audio", "Periodic Audio", "Shanling Audio", "Sound Lab",
  "Ultimate Ears", "Unique Melody", "Vision Ears", "Warwick Acoustics"}

local function Read(path)
  local f = io.open(path, "rb"); if not f then return nil end
  local data = f:read("*a"); f:close(); return data
end
local function CacheDirectory()
  if not directory then
    directory = reaper.GetResourcePath() .. "/Data/RCC/AutoEq"
    reaper.RecursiveCreateDirectory(directory, 0)
  end
  return directory
end
local function Quote(value) return "'" .. value:gsub("'", "''") .. "'" end
local function Base64(data)
  local chars, out = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", {}
  for i = 1, #data, 3 do
    local a,b,c = data:byte(i,i+2); b,c = b or 0,c or 0
    local n = a*65536+b*256+c
    out[#out+1] = chars:sub(math.floor(n/262144)%64+1,math.floor(n/262144)%64+1)
      .. chars:sub(math.floor(n/4096)%64+1,math.floor(n/4096)%64+1)
      .. (i+1<=#data and chars:sub(math.floor(n/64)%64+1,math.floor(n/64)%64+1) or "=")
      .. (i+2<=#data and chars:sub(n%64+1,n%64+1) or "=")
  end
  return table.concat(out)
end

function AutoEqCatalog.Parse(text)
  local list, vendor_list, tree = {}, {}, {}
  for line in text:gmatch("[^\r\n]+") do
    local name, path = line:match("^%- %[(.*)%]%(%./(.*)%)$")
    if name and path and not path:find("..",1,true) and not path:find("[\r\n]") then
      local vendor = name:match("^(%S+)") or name
      for _, prefix in ipairs(multiword) do
        if name:sub(1,#prefix+1):lower() == (prefix.." "):lower() then vendor=prefix; break end
      end
      local model = name:sub(#vendor+1):match("^%s*(.*)$")
      local series = model:match("^([%a]+[%-%s]?[%a]*)") or "Other models"
      series = series:gsub("%s+$",""):gsub("%-$","")
      if series=="" then series="Other models" end
      local encoded_name = path:match("([^/]+)$")
      local item={name=name,model=model,vendor=vendor,series=series,
        source=path:match("^([^/]+)") or "",url=ROOT_URL..path.."/"..encoded_name.."%20ParametricEQ.txt"}
      list[#list+1]=item
      if not tree[vendor] then tree[vendor]={}; vendor_list[#vendor_list+1]=vendor end
      tree[vendor][series]=tree[vendor][series] or {}
      table.insert(tree[vendor][series],item)
    end
  end
  table.sort(vendor_list,function(a,b) return a:lower()<b:lower() end)
  return list,vendor_list,tree
end

local function LoadIndex()
  local text=Read(CacheDirectory().."/catalog.md")
  if not text then return false end
  local a,b,c=AutoEqCatalog.Parse(text)
  if #a==0 then return false end
  entries,brands,groups=a,b,c
  filtered,last_query=nil,nil
  return true
end
local function Download(url,path,kind,item)
  local preview = kind=="curve" or kind=="photo" or kind=="assets"
  if (preview and preview_job) or (not preview and job) then return end
  if not reaper.GetOS():find("Win") or not reaper.ExecProcess then
    status="Online downloads currently require Windows. Local profile import is available."; return
  end
  local done=path..".done"
  os.remove(done)
  local script="$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; try { "
    .."[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; "
    .."Invoke-WebRequest -UseBasicParsing -TimeoutSec 45 -Uri "..Quote(url).." -OutFile "..Quote(path..".part").."; "
    .."Move-Item -LiteralPath "..Quote(path..".part").." -Destination "..Quote(path).." -Force; "
    .."[IO.File]::WriteAllText("..Quote(done)..",'OK') "
    .."} catch { [IO.File]::WriteAllText("..Quote(done)..", 'Download failed. Check internet connection and retry.') }"
  if kind=="photo" then
    local model=item.model:gsub("%s*%b()",""):match("^%s*(.-)%s*$")
    script="$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; $model="..Quote(model)
      .."; $vendor="..Quote(item.vendor or "")
      .."; $path="..Quote(path).."; $done="..Quote(done).."; "..[[
try {
  [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
  Add-Type -AssemblyName System.Drawing
  $found=$false
  function Save-PreviewThumbnail {
    # Pre-filter once instead of shrinking a full-resolution cutout every frame.
    $original=[Drawing.Bitmap]::FromFile($path+'.part')
    $thumbnail=$null; $graphics=$null; $attributes=$null
    try {
      $scale=[Math]::Min([double]1,[double](144.0/[Math]::Max($original.Width,$original.Height)))
      $w=[Math]::Max(1,[int][Math]::Round($original.Width*$scale))
      $h=[Math]::Max(1,[int][Math]::Round($original.Height*$scale))
      $thumbnail=New-Object Drawing.Bitmap($w,$h,[Drawing.Imaging.PixelFormat]::Format32bppPArgb)
      $graphics=[Drawing.Graphics]::FromImage($thumbnail)
      $graphics.CompositingMode=[Drawing.Drawing2D.CompositingMode]::SourceCopy
      $graphics.CompositingQuality=[Drawing.Drawing2D.CompositingQuality]::HighQuality
      $graphics.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
      $graphics.PixelOffsetMode=[Drawing.Drawing2D.PixelOffsetMode]::HighQuality
      $attributes=New-Object Drawing.Imaging.ImageAttributes
      $attributes.SetWrapMode([Drawing.Drawing2D.WrapMode]::TileFlipXY)
      $rect=New-Object Drawing.Rectangle(0,0,$w,$h)
      $graphics.DrawImage($original,$rect,0,0,$original.Width,$original.Height,[Drawing.GraphicsUnit]::Pixel,$attributes)
      $thumbnail.Save(($path+'.smooth'),[Drawing.Imaging.ImageFormat]::Png)
    } finally {
      if($attributes){$attributes.Dispose()}; if($graphics){$graphics.Dispose()}
      if($thumbnail){$thumbnail.Dispose()}; $original.Dispose()
    }
    Move-Item -LiteralPath ($path+'.smooth') -Destination $path -Force
    Remove-Item -LiteralPath ($path+'.part')
  }
  function Try-ModelImage($imageUrl,$source,$allowOpaque=$false) {
    try {
      $uri=[Uri]$imageUrl
      if($uri.Scheme -ne 'https' -or $uri.IsLoopback -or $uri.Host -match '^(localhost|127\.|10\.|192\.168\.|169\.254\.|172\.(1[6-9]|2[0-9]|3[01])\.)') { return $false }
      $response=Invoke-WebRequest -UseBasicParsing -Uri $uri -TimeoutSec 10 -MaximumRedirection 3
      if($response.RawContentLength -gt 8388608) { return $false }
      [IO.File]::WriteAllBytes(($path+'.part'),$response.Content)
      $bitmap=[Drawing.Bitmap]::FromFile($path+'.part')
      $transparent=$false
      try {
        if($bitmap.Width -lt 64 -or $bitmap.Height -lt 64) { return $false }
        for($y=0; $y -lt $bitmap.Height -and -not $transparent; $y+=4) {
          for($x=0; $x -lt $bitmap.Width; $x+=4) {
            if($bitmap.GetPixel($x,$y).A -lt 16) { $transparent=$true; break }
          }
        }
      } finally { $bitmap.Dispose() }
      if(-not $transparent -and -not $allowOpaque) { return $false }
      Save-PreviewThumbnail
      if(-not $transparent) { [IO.File]::WriteAllText(($path+'.opaque'),'Official product photo with original background') }
      elseif(Test-Path -LiteralPath ($path+'.opaque')) { Remove-Item -LiteralPath ($path+'.opaque') }
      [IO.File]::WriteAllText(($path+'.credit'),('Model image: '+$model+[Environment]::NewLine+$source+[Environment]::NewLine+'Rights remain with the image owner. Local preview cache.'))
      [IO.File]::WriteAllText($done,'OK')
      return $true
    } catch { return $false }
  }
  # Visually verified full PNG. The manufacturer's old endpoint returns its logo.
  $officialImage=$null
  if(Test-Path -LiteralPath ($path+'.official-image')) {
    $officialImage=[IO.File]::ReadAllText($path+'.official-image').Trim()
    $found=Try-ModelImage $officialImage $officialImage
  }
  if(-not $found -and $vendor -eq 'Audio-Technica' -and $model -eq 'ATH-M50x') {
    $found=Try-ModelImage 'https://image.pngaaa.com/683/4669683.png' 'https://www.pngaaa.com/detail/4669683'
  }
  if(-not $found) {
    try {
      $query=[Uri]::EscapeDataString('"'+$vendor+'" "'+$model+'" headphones icon transparent png')
      $html=(Invoke-WebRequest -UseBasicParsing -Uri ('https://www.bing.com/images/search?q='+$query) -TimeoutSec 10).Content
      $html=[Net.WebUtility]::HtmlDecode($html)
      $candidates=[regex]::Matches($html,'"murl":"([^" ]+)"')
      $attempts=0
      foreach($candidate in $candidates) {
        $url=$candidate.Groups[1].Value -replace '\\/', '/'
        $decoded=[Uri]::UnescapeDataString($url)
        if($decoded -notmatch ('(?i)(?<![a-z0-9])'+[regex]::Escape($model)+'(?![a-z0-9])') -or $url -notmatch '(?i)\.png([?]|$)') { continue }
        $found=Try-ModelImage $url $url
        $attempts++
        if($found -or $attempts -ge 2) { break }
      }
    } catch { }
  }
  if(-not $found) {
  try {
  foreach($search in @(('"'+$vendor+'" "'+$model+'"'))) {
  $generic=$search -eq 'headphones icon filetype:drawing'
  $query=[Uri]::EscapeDataString($search)
  $api='https://commons.wikimedia.org/w/api.php?action=query&format=json&formatversion=2&generator=search&gsrnamespace=6&gsrlimit=8&gsrsearch='+$query+'&prop=imageinfo&iiprop=url%7Cextmetadata&iiurlwidth=160'
  $headers=@{'User-Agent'='RoomControlCenter/1.0 (https://github.com/uncleosmixing/ReaScripts)'}
  $reply=Invoke-RestMethod -Uri $api -Headers $headers -TimeoutSec 20
  $pages=@($reply.query.pages | Sort-Object @{Expression={if($_.title -match '(?i)icon|silhouette|pictogram|\.svg$'){0}else{1}}})
  foreach($page in $pages) {
    if (-not $generic -and $page.title -notmatch ('(?i)(?<![a-z0-9])'+[regex]::Escape($model)+'(?![a-z0-9])')) { continue }
    if ($generic -and $page.title -notmatch '(?i)headphone') { continue }
    $info=$page.imageinfo[0]
    $license=$info.extmetadata.LicenseShortName.value
    if ($license -notmatch '^(CC BY|CC0|Public domain)') { continue }
    $imageUrl=$info.thumburl
    if ($page.title -notmatch '(?i)\.(png|svg)$') { continue }
    if (-not $imageUrl.StartsWith('https://upload.wikimedia.org/')) { continue }
    Invoke-WebRequest -UseBasicParsing -Uri $imageUrl -Headers $headers -TimeoutSec 20 -OutFile ($path+'.part')
    # Accept actual alpha transparency, never a white/checkerboard JPEG.
    $bitmap=[Drawing.Bitmap]::FromFile($path+'.part')
    $transparent=$false
    try {
      for($y=0; $y -lt $bitmap.Height -and -not $transparent; $y+=2) {
        for($x=0; $x -lt $bitmap.Width; $x+=2) {
          if($bitmap.GetPixel($x,$y).A -lt 16) { $transparent=$true; break }
        }
      }
    } finally { $bitmap.Dispose() }
    if(-not $transparent) { Remove-Item -LiteralPath ($path+'.part'); continue }
    Save-PreviewThumbnail
    $artist=[Net.WebUtility]::HtmlDecode(($info.extmetadata.Artist.value -replace '<[^>]+>',''))
    $label=if($generic){'Generic headphone icon (not a model photograph)'}else{'Exact model image'}
    $credit=@($label,$page.title,$artist,$license,$info.extmetadata.LicenseUrl.value,$info.descriptionurl,'Resized thumbnail; no other changes.') -join [Environment]::NewLine
    [IO.File]::WriteAllText(($path+'.credit'),$credit)
    [IO.File]::WriteAllText($done,'OK')
    $found=$true
    break
  }
  if($found) { break }
  }
  } catch { }
  }
  # Prefer a genuine official photograph over an unrelated generic web icon.
  # Keep its original background rather than inventing a cutout or erasing parts.
  if(-not $found -and $officialImage) { $found=Try-ModelImage $officialImage $officialImage $true }
  if (-not $found) { [IO.File]::WriteAllText($done,'NOIMAGE') }
} catch { [IO.File]::WriteAllText($done,'NOIMAGE') }
]]
  end
  if kind=="assets" then
    script="$ErrorActionPreference='Stop'; try { & "..Quote(core_directory.."AutoEqAssets.ps1")
      .." -Vendor "..Quote(item.vendor).." -Model "..Quote(item.model)
      .." -ModelPath "..Quote(path).." -BrandPath "..Quote(item.brand_base)
      .." } catch { [IO.File]::WriteAllText("..Quote(done)..",'FAILED') }"
  end
  -- EncodedCommand prevents model names and local paths from becoming shell code.
  -- Commands contain ASCII URL/path escapes below; PowerShell literals may be
  -- UTF-8 names, so encode Unicode codepoints to UTF-16 explicitly.
  local units={}
  for _, cp in utf8.codes(script) do
    if cp<65536 then units[#units+1]=string.char(cp%256,math.floor(cp/256))
    else cp=cp-65536; local hi=0xD800+math.floor(cp/1024); local lo=0xDC00+cp%1024
      units[#units+1]=string.char(hi%256,math.floor(hi/256),lo%256,math.floor(lo/256)) end
  end
  reaper.ExecProcess("powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand "..Base64(table.concat(units)),-2)
  local request={path=path,done=done,kind=kind,item=item,started=reaper.time_precise()}
  if preview then preview_job=request
  else
    job=request
    status=kind=="index" and "Downloading AutoEq catalog..." or "Downloading profile..."
  end
end
local function ProfilePath(item)
  local hash=0
  for i=1,#item.url do hash=(hash*31+item.url:byte(i))%2147483647 end
  local name=item.name:gsub('[<>:"/\\|?*%c]',"_")
  return CacheDirectory().."/"..name.."_"..hash.." ParametricEQ.txt"
end
local function PreviewPaths(item)
  local stem=ProfilePath(item):gsub(" ParametricEQ%.txt$","")
  return stem..".csv",stem.."_transparent_v3.png"
end

local function MetadataPaths(item)
  if not item.asset_base then
    local hash=0
    for i=1,#item.vendor do hash=(hash*31+item.vendor:byte(i))%2147483647 end
    item.brand_base=CacheDirectory().."/brand_"..hash
    item.asset_base=ProfilePath(item):gsub(" ParametricEQ%.txt$","_assets_v1")
  end
  return item.asset_base
end
local function LoadMetadata(item)
  local base=MetadataPaths(item)
  local product=Read(base..".product")
  if product then product=product:gsub("^\239\187\191",""):match("^%s*(.-)%s*$") end
  item.product_url=product and product:match("^https://[^%s]+$") and product or nil
  item.asset_status=(Read(base..".status") or ""):gsub("^\239\187\191","")
  if Read(item.brand_base..".png") then item.brand_logo=item.brand_base..".png" end
  local image_url=Read(base..".image")
  if image_url then
    local _,photo=PreviewPaths(item)
    local f=io.open(photo..".official-image","wb")
    if f then f:write(image_url:gsub("^\239\187\191","")); f:close() end
  end
end

local function RequestPreview(item)
  if not item then return end
  local csv,photo=PreviewPaths(item)
  if not item.curve_requested then
    local data=Read(csv)
    if data then item.curves=ResponsePlot.ParseCSV(data); item.curve_requested=true end
    if not item.curve_requested and not preview_job then
      item.curve_requested=true
      Download(item.url:gsub("%%20ParametricEQ%.txt$",".csv"),csv,"curve",item)
    end
  end
  if item.curve_requested and not item.assets_requested and not preview_job then
    item.assets_requested=true
    local base=MetadataPaths(item)
    local checked=tonumber(Read(base..".checked") or "") or 0
    if not item.assets_refresh and os.time()-checked<7*86400 then LoadMetadata(item)
    else item.assets_refresh=nil; Download("",base,"assets",item) end
  end
  if item.curve_requested and item.assets_requested and not item.photo_requested and not preview_job then
    item.photo_requested=true
    if not item.photo_refresh and Read(photo) then item.photo_path=photo; item.photo_opaque=Read(photo..".opaque")~=nil
    else item.photo_refresh=nil; Download("",photo,"photo",item) end
  end
end

local function PumpPreview()
  if not preview_job then return end
  local result=Read(preview_job.done)
  local timeout=(preview_job.kind=="photo" or preview_job.kind=="assets") and 180 or 60
  if not result and reaper.time_precise()-preview_job.started<timeout then return end
  local finished=preview_job; preview_job=nil
  os.remove(finished.done)
  if finished.kind=="curve" then
    local text=result=="OK" and Read(finished.path)
    finished.item.curves=text and ResponsePlot.ParseCSV(text) or nil
    finished.item.curve_error=not finished.item.curves
  elseif finished.kind=="assets" then
    if result=="OK" then
      LoadMetadata(finished.item)
      local f=io.open(finished.path..".checked","wb")
      if f then f:write(tostring(os.time())); f:close() end
    else finished.item.asset_status="Metadata lookup unavailable. Right-click the photo to retry." end
  elseif result=="OK" then finished.item.photo_path=finished.path; finished.item.photo_opaque=Read(finished.path..".opaque")~=nil end
end

local function DrawPreview(ctx,item)
  RequestPreview(item)
  local width=reaper.ImGui_GetContentRegionAvail(ctx)
  local x,y=reaper.ImGui_GetCursorScreenPos(ctx)
  local size=80
  -- Keep the previous, visually verified Audio-Technica logo as branding.
  -- It is deliberately separate from the model photograph and its cache.
  local logo=CacheDirectory().."/Audio-Technica ATH-M50x_264335209_transparent.png"
  local logo_data=item.vendor=="Audio-Technica" and Read(logo)
  if item.brand_logo then
    Photo.Draw(ctx,item.brand_logo,x,y,size,"brand")
  elseif logo_data and #logo_data==5590 then
    Photo.Draw(ctx,logo,x,y,size,"brand")
  else
    local dl=reaper.ImGui_GetWindowDrawList(ctx)
    reaper.ImGui_DrawList_AddRectFilled(dl,x,y,x+size,y+size,0x11161BFF,6)
    reaper.ImGui_SetCursorScreenPos(ctx,x+6,y+size/2-8)
    reaper.ImGui_PushTextWrapPos(ctx,x+size-6)
    reaper.ImGui_TextDisabled(ctx,item.vendor or "")
    reaper.ImGui_PopTextWrapPos(ctx)
  end
  local photo_y=y+size+8
  Photo.Draw(ctx,item.photo_path,x,photo_y,size,"model",item.photo_opaque)
  reaper.ImGui_SetCursorScreenPos(ctx,x,photo_y)
  reaper.ImGui_InvisibleButton(ctx,"##autoeq_photo",size,size)
  if reaper.ImGui_IsItemHovered(ctx) then
    local credit=item.photo_path and Read(item.photo_path..".credit")
    local hint=item.product_url and ("Click: official product page\n"..item.product_url) or
      (item.asset_status and item.asset_status~="" and item.asset_status or "Looking up official product page...")
    Help.Show(ctx,hint.."\nRight-click: refresh images and product link\n\n"..(credit or "Model photo unavailable. Generic headphone icon."))
  end
  if reaper.ImGui_IsItemClicked(ctx,0) and item.product_url and reaper.CF_ShellExecute then
    reaper.CF_ShellExecute(item.product_url)
  end
  if reaper.ImGui_IsItemClicked(ctx,1) and not preview_job then
    item.assets_requested=nil; item.assets_refresh=true; item.photo_requested=nil; item.photo_refresh=true
  end
  reaper.ImGui_SetCursorScreenPos(ctx,x+size+8,y)
  if item.curves then ResponsePlot.Draw(ctx,item.curves,width-size-8,170,show_after)
  else
    reaper.ImGui_TextDisabled(ctx,item.curve_error and "Response data unavailable" or "Loading frequency response...")
    reaper.ImGui_Dummy(ctx,width-size-8,145)
  end
  reaper.ImGui_SetCursorScreenPos(ctx,x,y+178)
  reaper.ImGui_TextColored(ctx,0xA6AFBBFF,"Measured (smoothed)")
  reaper.ImGui_SameLine(ctx)
  reaper.ImGui_TextColored(ctx,0x5CFFB6FF,"Parametric EQ")
  reaper.ImGui_SameLine(ctx)
  if UIUtils.PremiumMonitorButton(ctx,"After EQ",78,18,show_after) then show_after=not show_after end
  reaper.ImGui_TextDisabled(ctx,"20 Hz - 20 kHz | relative dB | preamp excluded")
end

local function Apply(state,item,path)
  local key=path:match("([^/]+)$")
  local imported=reaper.GetExtState and reaper.GetExtState("RCC_AutoEq",key) or ""
  for index,preset in ipairs(state.roof_presets or {}) do
    if imported~="" and preset.file_name==imported then
      RoofControlManager.SetPresetIndex(state,index-1,state.roof_fx_idx)
      status="Applied cached profile: "..item.name
      return
    end
  end
  if RoofControlManager.ImportAutoEqProfileFromPath(state,path) then
    local preset=(state.roof_presets or {})[(state.roof_preset_idx or 0)+1]
    if preset and reaper.SetExtState then reaper.SetExtState("RCC_AutoEq",key,preset.file_name,true) end
    status="Applied: "..item.name.." ("..item.source..")"
  else status=state.analyzer_error or "Cannot import this profile" end
end

function AutoEqCatalog.Pump(state)
  if not job then return end
  local result=Read(job.done)
  if not result and reaper.time_precise()-job.started<60 then return end
  local finished=job; job=nil
  if result~="OK" then status=result or "Download timed out. Retry."; return end
  os.remove(finished.done)
  if finished.kind=="index" then
    status=LoadIndex() and ("Catalog ready: "..#entries.." models") or "Invalid catalog. Retry update."
  else Apply(state,finished.item,finished.path) end
end

function AutoEqCatalog.Draw(ctx,state)
  PumpPreview()
  AutoEqCatalog.Pump(state)
  if not state.autoeq_catalog_open then return end
  if not loaded then
    loaded=true
    if not LoadIndex() then Download(ROOT_URL.."README.md",CacheDirectory().."/catalog.md","index") end
  end
  local colors,vars=WindowStyle.Push(ctx)
  reaper.ImGui_SetNextWindowSizeConstraints(ctx,520,720,1000,1100)
  reaper.ImGui_SetNextWindowSize(ctx,560,760,reaper.ImGui_Cond_FirstUseEver())
  local visible,open=reaper.ImGui_Begin(ctx,"AutoEq headphones",true)
  state.autoeq_catalog_open=open
  if visible then
    reaper.ImGui_TextColored(ctx,UIUtils.STYLE.accent,"ROOF CONTROL / AUTOEQ")
    reaper.ImGui_TextDisabled(ctx,"Recommended headphone profiles")
    reaper.ImGui_SetNextItemWidth(ctx,-1)
    local changed,text=reaper.ImGui_InputTextWithHint(ctx,"##autoeq_search","Search headphone model...",query)
    if changed then query=text end
    if UIUtils.PremiumMonitorButton(ctx,"Update catalog",120,18,false) and not job then
      Download(ROOT_URL.."README.md",CacheDirectory().."/catalog.md","index")
    end
    if entries then
      reaper.ImGui_TextDisabled(ctx,"MANUFACTURER")
      reaper.ImGui_SetNextItemWidth(ctx,-1)
      if reaper.ImGui_BeginCombo(ctx,"##manufacturer",brand or "Select manufacturer") then
        for _,name in ipairs(brands) do
          if reaper.ImGui_Selectable(ctx,name,brand==name) then brand,family,selected=name,nil,nil end
        end
        reaper.ImGui_EndCombo(ctx)
      end
      reaper.ImGui_TextDisabled(ctx,"SERIES / MODEL PREFIX")
      reaper.ImGui_SetNextItemWidth(ctx,-1)
      if brand and reaper.ImGui_BeginCombo(ctx,"##series",family or "Select series") then
        local series={}
        for name in pairs(groups[brand]) do series[#series+1]=name end
        table.sort(series)
        for _,name in ipairs(series) do
          if reaper.ImGui_Selectable(ctx,name,family==name) then family,selected=name,nil end
        end
        reaper.ImGui_EndCombo(ctx)
      end
      if query~=last_query then
        filtered={}
        local find=query:lower()
        if find~="" then
          for _,item in ipairs(entries) do if item.name:lower():find(find,1,true) then filtered[#filtered+1]=item end end
        end
        last_query=query
      end
      local models=query~="" and filtered or (brand and family and groups[brand][family] or {})
      if reaper.ImGui_BeginChild(ctx,"##autoeq_models",0,190) then
        for index=1,math.min(#models,250) do
          local item=models[index]
          if reaper.ImGui_Selectable(ctx,item.name.."##aq_"..index,selected==item,0,0,22) then selected=item end
        end
        reaper.ImGui_EndChild(ctx)
      end
      if #models>250 then reaper.ImGui_TextDisabled(ctx,"First 250 matches shown. Refine the search.") end
      if selected then
        DrawPreview(ctx,selected)
        reaper.ImGui_TextWrapped(ctx,selected.name.." | Measurements: "..selected.source)
        local button_w=reaper.ImGui_GetContentRegionAvail(ctx)
        if UIUtils.PremiumMonitorButton(ctx,"Download / apply profile",button_w,22,true) and not job then
          local path=ProfilePath(selected)
          if Read(path) then Apply(state,selected,path) else Download(selected.url,path,"profile",selected) end
        end
      end
    end
    if status then reaper.ImGui_TextWrapped(ctx,status) end
    reaper.ImGui_TextDisabled(ctx,"AutoEq by Jaakko Pasanen | MIT | github.com/jaakkopasanen/AutoEq")
    reaper.ImGui_End(ctx)
  end
  WindowStyle.Pop(ctx,colors,vars)
end
return AutoEqCatalog
