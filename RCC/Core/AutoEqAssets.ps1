param(
  [Parameter(Mandatory=$true)][string]$Vendor,
  [Parameter(Mandatory=$true)][string]$Model,
  [Parameter(Mandatory=$true)][string]$ModelPath,
  [Parameter(Mandatory=$true)][string]$BrandPath
)
# Local preview cache only. Network responses are data, never executable code.
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$headers=@{'User-Agent'='RoomControlCenter/2.0 (https://github.com/uncleosmixing/ReaScripts)'}
function Normalize([string]$text) { return ($text.ToLowerInvariant() -replace '[^\p{L}\p{N}]','') }
function PublicUrl([string]$url) {
  try {
    $u=[Uri]$url
    if($u.Scheme -ne 'https' -or $u.IsLoopback -or $u.UserInfo -or $u.Host -match '^(localhost|127\.|10\.|192\.168\.|169\.254\.|172\.(1[6-9]|2[0-9]|3[01])\.)') { return $false }
    $ip=$null
    if([Net.IPAddress]::TryParse($u.Host,[ref]$ip)) { return $false }
    return $true
  } catch { return $false }
}
function GetJson($url) { return Invoke-RestMethod -Uri $url -Headers $headers -TimeoutSec 12 }
function GetPage($url) {
  if(-not (PublicUrl $url)) { throw 'Invalid public HTTPS URL' }
  return Invoke-WebRequest -UseBasicParsing -Uri $url -Headers $headers -TimeoutSec 12 -MaximumRedirection 3
}
function WriteText($suffix,$value) { [IO.File]::WriteAllText(($ModelPath+$suffix),[string]$value,[Text.UTF8Encoding]::new($false)) }
function Claim($entity,$property) {
  return @($entity.claims.$property | Where-Object {$_.rank -ne 'deprecated'} | ForEach-Object {$_.mainsnak.datavalue.value})
}
function Entity($id) {
  $reply=GetJson ('https://www.wikidata.org/wiki/Special:EntityData/'+$id+'.json')
  return $reply.entities.$id
}
function SaveLogo($imageUrl,$file,$source) {
  if(-not (PublicUrl $imageUrl)) { return $false }
  $bitmap=$null; $thumb=$null; $graphics=$null
  try {
    $reply=GetPage $imageUrl
    if($reply.RawContentLength -gt 8388608) { return $false }
    [IO.File]::WriteAllBytes(($file+'.part'),$reply.Content)
    $bitmap=[Drawing.Bitmap]::FromFile($file+'.part')
    $scale=[Math]::Min([double]1,[double](144.0/[Math]::Max($bitmap.Width,$bitmap.Height)))
    $w=[Math]::Max(1,[int][Math]::Round($bitmap.Width*$scale))
    $h=[Math]::Max(1,[int][Math]::Round($bitmap.Height*$scale))
    $thumb=New-Object Drawing.Bitmap($w,$h,[Drawing.Imaging.PixelFormat]::Format32bppPArgb)
    $graphics=[Drawing.Graphics]::FromImage($thumb)
    $graphics.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $graphics.PixelOffsetMode=[Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $graphics.DrawImage($bitmap,0,0,$w,$h)
    $thumb.Save(($file+'.smooth'),[Drawing.Imaging.ImageFormat]::Png)
    Move-Item -LiteralPath ($file+'.smooth') -Destination $file -Force
    [IO.File]::WriteAllText(($file+'.credit'),$source,[Text.Encoding]::UTF8)
    return $true
  } catch { return $false }
  finally {
    if($graphics){$graphics.Dispose()}; if($thumb){$thumb.Dispose()}; if($bitmap){$bitmap.Dispose()}
    if(Test-Path -LiteralPath ($file+'.part')) { Remove-Item -LiteralPath ($file+'.part') }
  }
}
function MetaImage($html,$pageUrl) {
  foreach($tag in [regex]::Matches($html,'(?is)<meta\s+[^>]+>')) {
    if($tag.Value -notmatch '(?i)(property|name)\s*=\s*["'']og:image(:secure_url)?["'']') { continue }
    $m=[regex]::Match($tag.Value,'(?i)content\s*=\s*["'']([^"'']+)')
    if($m.Success) {
      $candidate=[Uri]::new([Uri]$pageUrl,[Net.WebUtility]::HtmlDecode($m.Groups[1].Value)).AbsoluteUri
      if($candidate.StartsWith('http://')) { $candidate='https://'+$candidate.Substring(7) }
      if(PublicUrl $candidate) { return $candidate }
    }
  }
}
function ValidateProduct($url,$domains,$model) {
  if(-not (PublicUrl $url)) { return $null }
  $hostName=([Uri]$url).Host
  $allowed=$false
  foreach($domain in $domains) { if($hostName -eq $domain -or $hostName.EndsWith('.'+$domain)) { $allowed=$true } }
  if(-not $allowed) { return $null }
  try {
    $page=GetPage $url
    $final=$page.BaseResponse.ResponseUri.AbsoluteUri
    if(-not $final) { $final=$page.BaseResponse.RequestMessage.RequestUri.AbsoluteUri }
    if(-not $final) { $final=$url }
    $finalHost=([Uri]$final).Host
    if(-not (@($domains | Where-Object {$finalHost -eq $_ -or $finalHost.EndsWith('.'+$_)}).Count)) { return $null }
    $title=[Net.WebUtility]::HtmlDecode([regex]::Match($page.Content,'(?is)<title[^>]*>(.*?)</title>').Groups[1].Value)
    # Full alphanumeric tokens: HD 600 cannot match HD 6000, XM4 cannot match XM4C.
    $tokens=@([regex]::Matches($model.ToLowerInvariant(),'[\p{L}\p{N}]+') | ForEach-Object {$_.Value})
    foreach($token in $tokens) {
      if($title.ToLowerInvariant() -notmatch ('(?<![\p{L}\p{N}])'+[regex]::Escape($token)+'(?![\p{L}\p{N}])')) { return $null }
    }
    if($title -match '(?i)replacement|earpads|ear pads|cable|accessories|search results') { return $null }
    return @{url=$final; image=(MetaImage $page.Content $final)}
  } catch { return $null }
}
try {
  Add-Type -AssemblyName System.Drawing
  # Expired product links must not survive a failed revalidation.
  foreach($suffix in @('.product','.image')) {
    if(Test-Path -LiteralPath ($ModelPath+$suffix)) { Remove-Item -LiteralPath ($ModelPath+$suffix) }
  }
  $modelBase=($Model -replace '\s*\([^)]*\)','').Trim()
  $brandEntity=$null
  $sites=@()
  $logoFile=$BrandPath+'.png'
  if(Test-Path -LiteralPath ($BrandPath+'.sites')) {
    $sites=@([IO.File]::ReadAllLines($BrandPath+'.sites') | Where-Object {PublicUrl $_})
  } else {
    $known=@{'Sony'='Q41187'; 'Sennheiser'='Q167221'; 'Audio-Technica'='Q700466'}
    $id=$known[$Vendor]
    if(-not $id) {
      $search=GetJson ('https://www.wikidata.org/w/api.php?action=wbsearchentities&language=en&format=json&limit=5&search='+[Uri]::EscapeDataString($Vendor))
      $match=@($search.search | Where-Object {(Normalize $_.label) -eq (Normalize $Vendor)})
      if($match.Count) { $id=$match[0].id }
    }
    if($id) { $brandEntity=Entity $id; $sites=@(Claim $brandEntity 'P856' | Where-Object {PublicUrl $_}) }
    if($sites.Count) { [IO.File]::WriteAllLines(($BrandPath+'.sites'),[string[]]$sites,[Text.Encoding]::UTF8) }
  }
  if(-not (Test-Path -LiteralPath $logoFile)) {
    if(-not $brandEntity -and $sites.Count) {
      # Domain discovery was cached but the logo may still need its entity.
      $search=GetJson ('https://www.wikidata.org/w/api.php?action=wbsearchentities&language=en&format=json&limit=5&search='+[Uri]::EscapeDataString($Vendor))
      $match=@($search.search | Where-Object {(Normalize $_.label) -eq (Normalize $Vendor) -or ($Vendor -eq 'Sony' -and $_.id -eq 'Q41187')})
      if($match.Count) { $brandEntity=Entity $match[0].id }
    }
    foreach($logo in @(Claim $brandEntity 'P154')) {
      try {
        $reply=GetJson ('https://commons.wikimedia.org/w/api.php?action=query&format=json&formatversion=2&prop=imageinfo&iiprop=url%7Cextmetadata&iiurlwidth=160&titles='+[Uri]::EscapeDataString('File:'+$logo))
        $info=$reply.query.pages[0].imageinfo[0]
        $license=$info.extmetadata.LicenseShortName.value
        $credit=@($Vendor,$info.descriptionurl,$license,$info.extmetadata.LicenseUrl.value,[Net.WebUtility]::HtmlDecode(($info.extmetadata.Artist.value -replace '<[^>]+>','')),'Resized brand logo; trademark rights remain with their owner.') -join [Environment]::NewLine
        if($info.thumburl -and (SaveLogo $info.thumburl $logoFile $credit)) { break }
      } catch { }
    }
  }
  $domains=@($sites | ForEach-Object {([Uri]$_).Host -replace '^www\.',''} | Select-Object -Unique)
  # Consumer division uses a separate official domain.
  if($Vendor -eq 'Sennheiser') { $domains+= 'sennheiser-hearing.com' }
  if($Vendor -eq 'Sony') { $domains+= 'sony.jp' }
  $candidates=@()
  if($Vendor -eq 'Audio-Technica') { $candidates+= 'https://www.audio-technica.co.jp/product/'+[Uri]::EscapeDataString($modelBase) }
  if($Vendor -eq 'Sennheiser') { $candidates+= 'https://global.sennheiser-hearing.com/products/'+($modelBase.ToLowerInvariant() -replace '\s+','-') }
  if($Vendor -eq 'Sony' -and $modelBase -match '^WH-') { $candidates+= 'https://www.sony.jp/headphone/products/'+[Uri]::EscapeDataString($modelBase)+'/' }
  $product=$null
  foreach($candidate in $candidates) { $product=ValidateProduct $candidate $domains $modelBase; if($product) { break } }
  if(-not $product -and $domains.Count) {
    try {
      $query=[Uri]::EscapeDataString('"'+$Vendor+'" "'+$modelBase+'" site:'+$domains[0])
      $page=GetPage ('https://www.bing.com/search?q='+$query)
      $html=[Net.WebUtility]::HtmlDecode($page.Content)
      $attempts=0
      foreach($link in [regex]::Matches($html,'(?i)href=["''](https://[^"'']+)')) {
        $url=$link.Groups[1].Value
        $hostName=([Uri]$url).Host
        if(-not (@($domains | Where-Object {$hostName -eq $_ -or $hostName.EndsWith('.'+$_)}).Count)) { continue }
        if($url -notmatch [regex]::Escape(($modelBase -replace '\s+','-')) -and (Normalize $url) -notlike ('*'+(Normalize $modelBase)+'*')) { continue }
        $product=ValidateProduct $url $domains $modelBase
        $attempts++; if($product -or $attempts -ge 3) { break }
      }
    } catch { }
  }
  if($product) {
    WriteText '.product' $product.url
    if($product.image) { WriteText '.image' $product.image }
  }
  WriteText '.status' $(if($product){'Official product page verified'}else{'Official product page not found'})
  WriteText '.done' 'OK'
} catch {
  WriteText '.status' 'Metadata lookup failed. Try again later.'
  WriteText '.done' 'FAILED'
}
