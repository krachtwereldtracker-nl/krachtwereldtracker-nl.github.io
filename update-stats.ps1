# ===================================================================
#  Krachtwereld kantinescherm - haalt ECHTE cijfers op via de
#  officiele API's en schrijft ze naar data.js (leest index.html).
#  Draait elk uur via Taakplanner. Sleutels staan in config.json.
# ===================================================================
$ErrorActionPreference = 'Stop'
$dir   = $PSScriptRoot
$cfgF  = Join-Path $dir 'config.json'
$histF = Join-Path $dir 'history.json'
$outF  = Join-Path $dir 'data.js'
$logF  = Join-Path $dir 'update-log.txt'

function Write-Log($msg){ Add-Content -Path $logF -Value ("{0:yyyy-MM-dd HH:mm}  {1}" -f (Get-Date), $msg) }
function Save-Json($obj, $path){ [IO.File]::WriteAllText($path, ($obj | ConvertTo-Json -Depth 8), (New-Object Text.UTF8Encoding $false)) }
function Save-Config(){ if(-not $env:GITHUB_ACTIONS){ Save-Json $cfg $cfgF } }   # in de cloud nooit sleutels wegschrijven
function Get-Num($v){ if($null -eq $v){ return $null }; return [double]$v }

# ---- versleuteling met de schermcode (GitHub Secret SCHERM_CODE) ----
# Zonder code zijn de cijfers en de bewaarde metingen niet leesbaar.
$code = $env:SCHERM_CODE
function Get-AesKey($salt){ (New-Object Security.Cryptography.Rfc2898DeriveBytes($code, $salt, 100000, [Security.Cryptography.HashAlgorithmName]::SHA256)).GetBytes(32) }
function Protect-Text([string]$plain){
  $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
  $salt = New-Object byte[] 16; $iv = New-Object byte[] 16; $rng.GetBytes($salt); $rng.GetBytes($iv)
  $aes = [Security.Cryptography.Aes]::Create(); $aes.Mode = 'CBC'; $aes.Padding = 'PKCS7'; $aes.Key = (Get-AesKey $salt); $aes.IV = $iv
  $b = [Text.Encoding]::UTF8.GetBytes($plain); $ct = $aes.CreateEncryptor().TransformFinalBlock($b, 0, $b.Length)
  [ordered]@{ enc=1; iter=100000; salt=[Convert]::ToBase64String($salt); iv=[Convert]::ToBase64String($iv); ct=[Convert]::ToBase64String($ct) }
}
function Unprotect-Text($o){
  $aes = [Security.Cryptography.Aes]::Create(); $aes.Mode = 'CBC'; $aes.Padding = 'PKCS7'
  $aes.Key = (Get-AesKey ([Convert]::FromBase64String($o.salt))); $aes.IV = [Convert]::FromBase64String($o.iv)
  $ct = [Convert]::FromBase64String($o.ct)
  [Text.Encoding]::UTF8.GetString($aes.CreateDecryptor().TransformFinalBlock($ct, 0, $ct.Length))
}
function Read-State($path){
  if(-not (Test-Path $path)){ return $null }
  $o = Get-Content $path -Raw | ConvertFrom-Json
  if($o.enc){ if(-not $code){ throw "SCHERM_CODE nodig om $path te lezen" }; $o = (Unprotect-Text $o) | ConvertFrom-Json }
  return $o
}
function Write-State($obj, $path){
  $json = $obj | ConvertTo-Json -Depth 8
  if($code){ $json = (Protect-Text $json) | ConvertTo-Json }
  [IO.File]::WriteAllText($path, $json, (New-Object Text.UTF8Encoding $false))
}

$cfg   = Get-Content $cfgF -Raw | ConvertFrom-Json
$gv    = $cfg.graphVersie
# geheime sleutels mogen ook uit omgevingsvariabelen komen (GitHub Secrets)
if($env:SOCIALAPIS_KEY){ $cfg.socialapis.apiKey = $env:SOCIALAPIS_KEY }
$now   = Get-Date
$since = $now.AddDays(-28)
$sinceUnix = ([DateTimeOffset]$since).ToUnixTimeSeconds()
$nowUnix   = ([DateTimeOffset]$now).ToUnixTimeSeconds()

$res = [ordered]@{}
foreach($p in 'instagram','tiktok','facebook','linkedin'){
  $res[$p] = [ordered]@{ gekoppeld=$false; volgers=$null; bereik=$null; bereikLabel='bereik'; interacties=$null; posts=$null; fout=$null }
}

# ---------------- INSTAGRAM (Instagram API met Instagram Login) ----------------
$ig = $cfg.instagram
if($ig.accessToken){
  try{
    # long-lived token (60 dagen) elke 30 dagen automatisch verlengen
    $last = if($ig.tokenVernieuwd){ [datetime]$ig.tokenVernieuwd } else { [datetime]'2000-01-01' }
    if(($now - $last).TotalDays -gt 30){
      $r = Invoke-RestMethod "https://graph.instagram.com/refresh_access_token?grant_type=ig_refresh_token&access_token=$($ig.accessToken)"
      $ig.accessToken = $r.access_token; $ig.tokenVernieuwd = $now.ToString('s'); Save-Config
    }
    $t  = $ig.accessToken
    $me = Invoke-RestMethod "https://graph.instagram.com/$gv/me?fields=username,followers_count,media_count&access_token=$t"
    $res.instagram.gekoppeld = $true
    $res.instagram.volgers   = Get-Num $me.followers_count
    try{
      $ins = Invoke-RestMethod "https://graph.instagram.com/$gv/me/insights?metric=reach,total_interactions&period=day&metric_type=total_value&since=$sinceUnix&until=$nowUnix&access_token=$t"
      foreach($m in $ins.data){
        if($m.name -eq 'reach'){ $res.instagram.bereik = Get-Num $m.total_value.value }
        if($m.name -eq 'total_interactions'){ $res.instagram.interacties = Get-Num $m.total_value.value }
      }
    } catch { $res.instagram.fout = "insights: $($_.Exception.Message)" }
    $media = Invoke-RestMethod "https://graph.instagram.com/$gv/me/media?fields=timestamp&limit=100&access_token=$t"
    $res.instagram.posts = @($media.data | Where-Object { [datetime]$_.timestamp -ge $since }).Count
  } catch { $res.instagram.fout = $_.Exception.Message; Write-Log "Instagram: $($_.Exception.Message)" }
}

# ---------------- FACEBOOK PAGINA (Graph API) ----------------
$fb = $cfg.facebook
if($fb.pageId -and $fb.pageAccessToken){
  try{
    $t  = $fb.pageAccessToken; $id = $fb.pageId
    $pg = Invoke-RestMethod "https://graph.facebook.com/$gv/$($id)?fields=name,followers_count&access_token=$t"
    $res.facebook.gekoppeld = $true
    $res.facebook.volgers   = Get-Num $pg.followers_count
    # elke metric apart: een verouderde metric mag de rest niet breken
    foreach($pair in @(@('page_total_media_view_unique','bereik'), @('page_post_engagements','interacties'))){
      try{
        $r = Invoke-RestMethod "https://graph.facebook.com/$gv/$id/insights?metric=$($pair[0])&period=days_28&access_token=$t"
        $vals = @($r.data[0].values); if($vals.Count){ $res.facebook[$pair[1]] = Get-Num $vals[-1].value }
      } catch { Write-Log "Facebook $($pair[0]): $($_.Exception.Message)" }
    }
    $posts = Invoke-RestMethod "https://graph.facebook.com/$gv/$id/posts?fields=id&since=$sinceUnix&limit=100&access_token=$t"
    $res.facebook.posts = @($posts.data).Count
  } catch { $res.facebook.fout = $_.Exception.Message; Write-Log "Facebook: $($_.Exception.Message)" }
}

# ---------------- TIKTOK (Display API) ----------------
$tt = $cfg.tiktok
if($tt.refreshToken -and $tt.clientKey){
  try{
    # access token is 24 uur geldig -> elke run verversen met refresh token
    $r = Invoke-RestMethod -Method Post "https://open.tiktokapis.com/v2/oauth/token/" -ContentType 'application/x-www-form-urlencoded' `
         -Body @{ client_key=$tt.clientKey; client_secret=$tt.clientSecret; grant_type='refresh_token'; refresh_token=$tt.refreshToken }
    if($r.access_token){ $tt.accessToken=$r.access_token; $tt.refreshToken=$r.refresh_token; Save-Config }
    $h = @{ Authorization = "Bearer $($tt.accessToken)" }
    $u = Invoke-RestMethod "https://open.tiktokapis.com/v2/user/info/?fields=follower_count,video_count,likes_count" -Headers $h
    $res.tiktok.gekoppeld = $true
    $res.tiktok.volgers   = Get-Num $u.data.user.follower_count
    $views=0; $inter=0; $n=0; $cursor=$null; $more=$true
    while($more){
      $body = @{ max_count = 20 }; if($cursor){ $body.cursor = $cursor }
      $v = Invoke-RestMethod -Method Post "https://open.tiktokapis.com/v2/video/list/?fields=id,create_time,view_count,like_count,comment_count,share_count" `
           -Headers $h -ContentType 'application/json' -Body ($body | ConvertTo-Json)
      $oud = $false
      foreach($vid in $v.data.videos){
        if($vid.create_time -lt $sinceUnix){ $oud = $true; continue }
        $n++; $views += $vid.view_count; $inter += $vid.like_count + $vid.comment_count + $vid.share_count
      }
      $more = $v.data.has_more -and -not $oud; $cursor = $v.data.cursor
    }
    $res.tiktok.bereik = $views; $res.tiktok.bereikLabel = 'weergaven'
    $res.tiktok.interacties = $inter; $res.tiktok.posts = $n
  } catch { $res.tiktok.fout = $_.Exception.Message; Write-Log "TikTok: $($_.Exception.Message)" }
}

# ---------------- LINKEDIN (Community Management API) ----------------
$li = $cfg.linkedin
if($li.organizationId -and $li.accessToken){
  try{
    $h = @{ Authorization="Bearer $($li.accessToken)"; 'LinkedIn-Version'=$li.versie; 'X-Restli-Protocol-Version'='2.0.0' }
    $urn = [uri]::EscapeDataString("urn:li:organization:$($li.organizationId)")
    $ns = Invoke-RestMethod "https://api.linkedin.com/rest/networkSizes/$($urn)?edgeType=COMPANY_FOLLOWED_BY_MEMBER" -Headers $h
    $res.linkedin.gekoppeld = $true
    $res.linkedin.volgers   = Get-Num $ns.firstDegreeSize
    try{
      $s = ([DateTimeOffset]$since).ToUnixTimeMilliseconds(); $e = ([DateTimeOffset]$now).ToUnixTimeMilliseconds()
      $st = Invoke-RestMethod "https://api.linkedin.com/rest/organizationalEntityShareStatistics?q=organizationalEntity&organizationalEntity=$urn&timeIntervals=(timeRange:(start:$s,end:$e),timeGranularityType:DAY)" -Headers $h
      $imp=0; $int=0
      foreach($el in $st.elements){ $x=$el.totalShareStatistics; $imp+=$x.uniqueImpressionsCount; $int+=$x.likeCount+$x.commentCount+$x.shareCount+$x.clickCount }
      $res.linkedin.bereik = $imp; $res.linkedin.interacties = $int
    } catch { Write-Log "LinkedIn statistieken: $($_.Exception.Message)" }
  } catch { $res.linkedin.fout = $_.Exception.Message; Write-Log "LinkedIn: $($_.Exception.Message)" }
}

# ---------------- SOCIALAPIS.IO (alleen volgers, als officiele koppeling ontbreekt) ----------------
# Spaart credits: roept per platform maar eens per X uur aan en hergebruikt anders de laatste meting.
function Find-Followers($o, $depth){
  if($null -eq $o -or $depth -gt 6){ return $null }
  if($o -is [array]){ foreach($x in $o){ $r = Find-Followers $x ($depth+1); if($null -ne $r){ return $r } }; return $null }
  if($o -isnot [pscustomobject]){ return $null }
  foreach($pr in $o.PSObject.Properties){
    $n = $pr.Name; $v = $pr.Value
    if($n -match '^(followers?_count|follower_count|followers|followersCount)$'){
      if($v -is [int] -or $v -is [long] -or $v -is [double] -or $v -is [decimal]){ return [double]$v }
      if($v -is [string] -and $v -match '^[\d.,]+$'){ return [double]($v -replace '[.,]','') }
    }
    if($n -eq 'edge_followed_by' -and $null -ne $v.count){ return [double]$v.count }
  }
  foreach($pr in $o.PSObject.Properties){ $r = Find-Followers $pr.Value ($depth+1); if($null -ne $r){ return $r } }
  return $null
}
$sa = $cfg.socialapis
if($sa){   # zonder sleutel: geen nieuwe metingen, wel de laatst bekende waarde tonen
  $stateF = Join-Path $dir 'socialapis-status.json'
  $state = @{}
  $tmp = Read-State $stateF; if($tmp){ $tmp.PSObject.Properties | ForEach-Object { $state[$_.Name] = $_.Value } }
  $plan = @(
    @{ p='instagram'; uren=$sa.instagramElkeUren; url="https://api.socialapis.io/instagram/profile/details?username=$([uri]::EscapeDataString($sa.instagramGebruikersnaam))"; aan=[bool]$sa.instagramGebruikersnaam },
    @{ p='facebook';  uren=$sa.facebookElkeUren;  url="https://api.socialapis.io/facebook/pages/details?link=$([uri]::EscapeDataString($sa.facebookLink))$(if($sa.facebookExact){'&exact_followers_count=true'})"; aan=[bool]$sa.facebookLink }
  )
  foreach($x in $plan){
    $p = $x.p
    if(-not $x.aan -or $res[$p].gekoppeld){ continue }   # officiele koppeling heeft voorrang
    $st = $state[$p]
    # Instagram + Facebook via SocialAPIs: 1x per dag vanaf 07:25 (gratis tegoed = 200 credits per kalendermaand; 6 per dag = max 186)
    $due = (-not $st) -or ((([datetime]$st.t).Date -lt $now.Date) -and ($now.Hour -ge 8 -or ($now.Hour -eq 7 -and $now.Minute -ge 25)))
    $kosten = if($p -eq 'facebook' -and $sa.facebookExact){ 5 } else { 1 }
    $maand = $now.ToString('yyyy-MM'); if(-not $state['_credits'] -or $state['_credits'].maand -ne $maand){ $state['_credits'] = [pscustomobject]@{ maand=$maand; verbruikt=0 } }
    $max = if($sa.maxCreditsPerMaand){ [int]$sa.maxCreditsPerMaand } else { 190 }
    if($due -and $sa.apiKey -and ($state['_credits'].verbruikt + $kosten) -gt $max){ Write-Log "SocialAPIs $($p): maandlimiet van $max credits bereikt, overgeslagen"; $due = $false }
    # max. 2 pogingen per dag; na een antwoord zonder volgersaantal (wel betaald) niet meer opnieuw die dag
    $pk = "_poging_$p"; $vd = $now.ToString('yyyy-MM-dd')
    if(-not $state[$pk] -or $state[$pk].d -ne $vd){ $state[$pk] = [pscustomobject]@{ d=$vd; n=0; stop=$false } }
    if($due -and ($state[$pk].stop -or $state[$pk].n -ge 2)){ $due = $false }
    # echt tegoed opvragen (gratis): nooit aanroepen als daarna minder dan de reserve overblijft
    if($due -and $sa.apiKey){
      try{ $u = Invoke-RestMethod 'https://api.socialapis.io/usage' -Headers @{ 'x-api-token' = $sa.apiKey } -TimeoutSec 30
           $reserve = if($null -ne $sa.reserveCredits){ [int]$sa.reserveCredits } else { 14 }
           if(([int]$u.creditsRemaining - $kosten) -lt $reserve){ Write-Log "SocialAPIs $($p): tegoed $($u.creditsRemaining), reserve $reserve - overgeslagen"; $due = $false } }
      catch { Write-Log "SocialAPIs $($p): tegoed niet op te vragen - overgeslagen"; $due = $false }
    }
    if($due -and $sa.apiKey){
      $state[$pk].n++
      $state['_credits'].verbruikt += $kosten   # vooraf tellen (ook bij fouten): de teller is nooit lager dan het echte verbruik
      try{
        $r = Invoke-RestMethod $x.url -Headers @{ 'x-api-token' = $sa.apiKey } -TimeoutSec 90
        $v = Find-Followers $r 0
        if($null -ne $v){ $state[$p] = [pscustomobject]@{ t=$now.ToString('s'); v=$v } }
        else {
          $state[$pk].stop = $true
          Save-Json $r (Join-Path $dir "socialapis-antwoord-$p.json")
          Write-Log "SocialAPIs $($p): geen volgersaantal gevonden in antwoord (opgeslagen voor controle)"
        }
      } catch { Write-Log "SocialAPIs $($p): $($_.Exception.Message)" }
    }
    if($state[$p]){
      $res[$p].gekoppeld = $true
      $res[$p].volgers   = [double]$state[$p].v
      $res[$p].bron      = 'socialapis'
      $res[$p].gemetenOp = ([datetime]$state[$p].t).ToString('yyyy-MM-dd')
    }
  }
  Write-State $state $stateF
}

# ---------------- OPENBARE PROFIELPAGINA'S (TikTok + LinkedIn, zonder API) ----------------
# Leest het volgersaantal dat iedereen op de openbare pagina kan zien. Eens per X uur.
$ob = $cfg.openbaar
if($ob){
  $obF = Join-Path $dir 'openbaar-status.json'
  $obState = @{}
  $tmp = Read-State $obF; if($tmp){ $tmp.PSObject.Properties | ForEach-Object { $obState[$_.Name] = $_.Value } }
  $hdr = @{ 'User-Agent'='Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36'; 'Accept-Language'='nl-NL,nl;q=0.9,en;q=0.8' }
  $jobs = @(
    @{ p='tiktok';   aan=[bool]$ob.tiktokGebruikersnaam; url="https://www.tiktok.com/@$($ob.tiktokGebruikersnaam)"; re='"followerCount"\s*:\s*"?(\d+)' },
    @{ p='linkedin'; aan=[bool]$ob.linkedinBedrijf;      url="https://www.linkedin.com/company/$($ob.linkedinBedrijf)/"; re='([\d][\d\.,]*)\s*(?:volgers|followers)' }
  )
  foreach($j in $jobs){
    $p = $j.p
    if(-not $j.aan -or $res[$p].gekoppeld){ continue }   # officiele koppeling heeft voorrang
    $st = $obState[$p]
    $due = (-not $st) -or ((([datetime]$st.t).Date -lt $now.Date) -and ($now.Hour -ge 8 -or ($now.Hour -eq 7 -and $now.Minute -ge 25)))   # alle kanalen tegelijk, 1x per dag na 08:00
    if($due){
      try{
        $html = (Invoke-WebRequest -UseBasicParsing $j.url -Headers $hdr -TimeoutSec 45).Content
        $m = [regex]::Match($html, $j.re)
        if($m.Success){ $obState[$p] = [pscustomobject]@{ t=$now.ToString('s'); v=[double]($m.Groups[1].Value -replace '[.,]','') } }
        else { Write-Log "Openbaar $($p): volgersaantal niet gevonden op de pagina" }
      } catch { Write-Log "Openbaar $($p): $($_.Exception.Message)" }
    }
    if($obState[$p]){
      $res[$p].gekoppeld = $true
      $res[$p].volgers   = [double]$obState[$p].v
      $res[$p].bron      = 'openbaar'
      $res[$p].gemetenOp = ([datetime]$obState[$p].t).ToString('yyyy-MM-dd')
    }
  }
  Write-State $obState $obF
}

# ---------------- GESCHIEDENIS + ECHTE GROEI ----------------
$hist = @{}
$tmp = Read-State $histF
if($tmp){ $tmp.PSObject.Properties | ForEach-Object {
  $hist[$_.Name] = @($_.Value | ForEach-Object { [pscustomobject]@{ d = $(if($_.d -is [datetime]){ $_.d.ToString('yyyy-MM-dd') } else { [string]$_.d }); v = [double]$_.v } })
} }
$vandaag = $now.ToString('yyyy-MM-dd')
$mnd = 'jan','feb','mrt','apr','mei','jun','jul','aug','sep','okt','nov','dec'

foreach($p in @($res.Keys)){
  $rows = @(); if($hist.ContainsKey($p)){ $rows = @($hist[$p] | Where-Object { $_.d -ne $vandaag }) }
  # alleen een rij voor vandaag als er vandaag echt gemeten is (anders lijkt een oude waarde op "0 erbij")
  if($null -ne $res[$p].volgers -and (-not $res[$p].gemetenOp -or $res[$p].gemetenOp -eq $vandaag)){ $rows += [pscustomobject]@{ d=$vandaag; v=$res[$p].volgers } }
  $rows = @($rows | Sort-Object d); $hist[$p] = $rows

  # groei t.o.v. ~30 dagen geleden (alleen als we echt zo lang meten)
  $res[$p].groei30 = $null
  $ref = @($rows | Where-Object { [datetime]$_.d -le $now.AddDays(-28) }) | Select-Object -Last 1
  if($ref -and $ref.v -gt 0 -and $null -ne $res[$p].volgers){ $res[$p].groei30 = [math]::Round(($res[$p].volgers - $ref.v) / $ref.v * 100, 1) }

  # laatste meting per maand, laatste 6 maanden
  $bars = @()
  for($i=5; $i -ge 0; $i--){
    $m = $now.AddMonths(-$i); $key = $m.ToString('yyyy-MM')
    $last = @($rows | Where-Object { $_.d.StartsWith($key) }) | Select-Object -Last 1
    if($last){ $bars += [ordered]@{ m=$mnd[$m.Month-1]; v=$last.v } }
  }
  $res[$p].maanden = $bars
  $res[$p].groei6m = $null
  if($bars.Count -ge 2 -and $bars[0].v -gt 0){ $res[$p].groei6m = [math]::Round(($bars[-1].v - $bars[0].v) / $bars[0].v * 100, 1) }
  $res[$p].meetSinds = if($rows.Count){ $rows[0].d } else { $null }

  # nieuwe volgers sinds de meting van gisteren
  $res[$p].sindsGisteren = $null
  # = verschil tussen de laatste meting en de meting van de dag daarvoor (als de laatste van vandaag of gisteren is)
  $laatsteD = if($res[$p].gemetenOp){ $res[$p].gemetenOp } else { $vandaag }
  $cur  = @($rows | Where-Object { $_.d -eq $laatsteD }) | Select-Object -First 1
  $gist = @($rows | Where-Object { $_.d -lt $laatsteD }) | Select-Object -Last 1
  # dagrij = laatste meting van die dag, dus dit = erbij vandaag t.o.v. de laatste meting van gisteren
  if($cur -and $gist -and $laatsteD -eq $vandaag){ $res[$p].sindsGisteren = $cur.v - $gist.v }
  # nieuwe volgers per dag: gemiddelde over de laatste 7 dagen (of korter als we korter meten)
  $res[$p].perDag = $null
  $ref = @($rows | Where-Object { [datetime]$_.d -ge $now.Date.AddDays(-7) }) | Select-Object -First 1
  if($ref -and $null -ne $res[$p].volgers){
    $dagen = ($now.Date - [datetime]$ref.d).TotalDays
    if($dagen -ge 1){ $res[$p].perDag = [math]::Round(($res[$p].volgers - $ref.v) / $dagen, 1) }
  }
}
Write-State $hist $histF

# ---------------- AUTOMATISCH DOEL ----------------
# Deadline = eerstvolgende nieuwjaar (1 jan) of zomer (21 jun), minstens 3 weken weg.
# Grootte = wat realistisch is in die tijd: groeitempo x aantal dagen (min 100, max 600),
# afgerond op een rond honderdtal (altijd boven het huidige totaal). Basistempo: ~300 per half jaar; zodra we
# 30+ dagen meten gebruiken we het echte tempo.
# Gehaald? Dan wordt er vanzelf een nieuw doel gezet. Niet gehaald? Dan blijft het staan.
function Get-Deadline([datetime]$vanaf){
  $kand = foreach($j in $vanaf.Year, ($vanaf.Year+1)){ (Get-Date -Year $j -Month 1 -Day 1).Date; (Get-Date -Year $j -Month 6 -Day 21).Date; (Get-Date -Year ($j+1) -Month 1 -Day 1).Date }
  $kand | Sort-Object -Unique | Where-Object { ($_ - $vanaf.Date).TotalDays -ge 21 } | Select-Object -First 1
}
function Get-Tempo(){
  $basis = 300 / 182.0
  $datums = @{}; foreach($p in $res.Keys){ foreach($r in @($hist[$p])){ if($r){ if(-not $datums.ContainsKey($r.d)){ $datums[$r.d]=@{} }; $datums[$r.d][$p]=[double]$r.v } } }
  $vol = @($datums.Keys | Where-Object { $datums[$_].Count -eq $res.Count } | Sort-Object)
  if($vol.Count -lt 2){ return $basis }
  $eerste=$vol[0]; $laatste=$vol[-1]; $dagen=([datetime]$laatste - [datetime]$eerste).TotalDays
  if($dagen -lt 30){ return $basis }
  $som = { param($d) ($datums[$d].Values | Measure-Object -Sum).Sum }
  $echt = ((& $som $laatste) - (& $som $eerste)) / $dagen
  return [math]::Max(0.3, $echt)
}
$doelF = Join-Path $dir 'doel.json'
$doel  = Read-State $doelF
$bekend = @($res.Keys | Where-Object { $null -ne $res[$_].volgers })
$totaal = 0; foreach($p in $bekend){ $totaal += $res[$p].volgers }
if($bekend.Count -eq $res.Count -and $totaal -gt 0){      # alleen als alle kanalen een echte meting hebben
  $oudModel = $doel -and (-not $doel.deadline -or ($doel.gezetOp -eq '2026-12-07' -and [double]$doel.doel -eq 9000))              # doel uit de oude 'altijd +500'-regel: eenmalig opnieuw zetten
  if(-not $doel -or $oudModel -or $totaal -ge [double]$doel.doel){
    $vorig = $null
    if($doel -and -not $oudModel){ $vorig = [ordered]@{ doel = [double]$doel.doel; gehaaldOp = $vandaag } }
    $start = [ordered]@{}; foreach($p in $bekend){ $start[$p] = $res[$p].volgers }
    $dl = Get-Deadline $now; $dagen = ($dl - $now.Date).TotalDays; $tempo = Get-Tempo
    $erbij = [math]::Min(500, $tempo * $dagen)
    $doelGetal = [math]::Max([math]::Round(($totaal + $erbij) / 100, [MidpointRounding]::AwayFromZero) * 100, [math]::Floor($totaal / 100) * 100 + 100)
    $doel = [pscustomobject][ordered]@{ doel = $doelGetal; deadline = $dl.ToString('yyyy-MM-dd'); gezetOp = $vandaag; startTotaal = $totaal; start = $start; vorig = $vorig }
    Write-Log ("Nieuw doel gezet: {0} voor {1} (totaal nu {2}, tempo {3:N1}/dag, {4} dagen)" -f $doelGetal, $doel.deadline, $totaal, $tempo, $dagen)
  }  Write-State $doel $doelF
}

# "Bijgewerkt" = moment van de laatste echte meting (niet van elke uurlijkse controle)
$meetTijden = @(); foreach($st in @($state, $obState)){ if($st){ foreach($k in @($st.Keys)){ if($st[$k] -and $st[$k].t){ $meetTijden += [datetime]$st[$k].t } } } }
$gemeten = if($meetTijden.Count){ ($meetTijden | Sort-Object | Select-Object -Last 1) } else { $now }
$out = [ordered]@{ bijgewerkt = $gemeten.ToString('s'); platforms = $res; doel = $doel }
$json = $out | ConvertTo-Json -Depth 8
$js = if($code){ "window.KW_ENC = " + ((Protect-Text $json) | ConvertTo-Json -Compress) + ";" } else { "window.KW_STATS = " + $json + ";" }
[IO.File]::WriteAllText($outF, $js, (New-Object Text.UTF8Encoding $false))
Write-Log "bijgewerkt"
