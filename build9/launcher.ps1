$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$root=Join-Path $env:LOCALAPPDATA '9RouterDesktop'
$exe=Join-Path $root '9RouterDesktop.exe'
$launcherVersion='1.4.2'
$updateRepo='endiszyd-rgb/9Router-Desktop'
$source=$env:ROUTERDESKTOP_EXE
if(!$source){$source=Join-Path $PSScriptRoot '9Router_Desktop_Setup_x64.exe'}
$auto=$env:ROUTERDESKTOP_ARGS -match '(?i)\s--autostart(?:\s|$)'
$installedLaunch=($source -ieq $exe)
$url='http://127.0.0.1:20128/dashboard'
$mutex=[Threading.Mutex]::new($false,'Local\9RouterDesktopLauncher')
try {$locked=$mutex.WaitOne(0)} catch [Threading.AbandonedMutexException] {$locked=$true}
if(-not $locked){[Windows.Forms.MessageBox]::Show('Launcher jest już otwarty.','9Router Desktop')|Out-Null;exit}
$worker={
param($action,$root,$source,$launcherVersion,$mainPid,$updateRepo)
$ErrorActionPreference='Stop'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$exe=Join-Path $root '9RouterDesktop.exe'
$node=Join-Path $root 'node\node.exe'
$npm=Join-Path $root 'node\node_modules\npm\bin\npm-cli.js'
$router=Join-Path $root 'router'
$cli=Join-Path $router 'node_modules\9router\cli.js'
$pkg=Join-Path $router 'node_modules\9router\package.json'
$state=Join-Path $root 'server.json'
function Log($s){Write-Output $s}
function CompareVersion($a,$b){
  $aa=([string]$a).TrimStart('v').Split('-')[0].Split('.')
  $bb=([string]$b).TrimStart('v').Split('-')[0].Split('.')
  for($i=0;$i -lt 3;$i++){
    $av=if($i -lt $aa.Count){[int]$aa[$i]}else{0}
    $bv=if($i -lt $bb.Count){[int]$bb[$i]}else{0}
    if($av -gt $bv){return 1};if($av -lt $bv){return -1}
  }
  return 0
}
function GetLauncherRelease {
  $headers=@{'User-Agent'='9Router-Desktop-Launcher';'Accept'='application/vnd.github+json'}
  try{$release=Invoke-RestMethod -Uri "https://api.github.com/repos/$updateRepo/releases/latest" -Headers $headers -TimeoutSec 30}
  catch{throw "Nie można odczytać wydań $updateRepo. Repozytorium lub pierwsze wydanie może jeszcze nie istnieć."}
  $version=([string]$release.tag_name).TrimStart('v')
  if($version -notmatch '^\d+\.\d+\.\d+(?:[-+][\w.-]+)?$'){throw 'Wydanie GitHub ma nieprawidłowy numer wersji.'}
  $exeAsset=$release.assets|Where-Object {$_.name -eq '9Router_Desktop_Setup_x64.exe'}|Select-Object -First 1
  $shaAsset=$release.assets|Where-Object {$_.name -eq '9Router_Desktop_Setup_x64.exe.sha256'}|Select-Object -First 1
  if(!$exeAsset -or !$shaAsset){throw 'W wydaniu brakuje EXE lub pliku SHA-256.'}
  $shaResponse=Invoke-WebRequest -UseBasicParsing -Uri $shaAsset.browser_download_url -Headers $headers -TimeoutSec 30
  $shaText=if($shaResponse.Content -is [byte[]]){[Text.Encoding]::UTF8.GetString($shaResponse.Content)}else{[string]$shaResponse.Content}
  $match=[regex]::Match([string]$shaText,'(?i)\b([a-f0-9]{64})\b')
  if(!$match.Success){throw 'Plik kontrolny wydania nie zawiera prawidłowej sumy SHA-256.'}
  [pscustomobject]@{Version=$version;Url=$exeAsset.browser_download_url;Sha=$match.Groups[1].Value.ToLowerInvariant();Size=[int64]$exeAsset.size;Notes=[string]$release.body}
}
function CheckLauncherUpdate {
  $release=GetLauncherRelease
  if((CompareVersion $release.Version $launcherVersion) -gt 0){
    Log "Dostępna aktualizacja launchera: $launcherVersion → $($release.Version)."
    if($release.Notes){Log ('Zmiany: '+(($release.Notes -replace '\s+',' ').Trim()).Substring(0,[Math]::Min(180,(($release.Notes -replace '\s+',' ').Trim()).Length)))}
    Write-Output "__LAUNCHER_UPDATE_AVAILABLE__|$($release.Version)"
  }else{Log "Launcher $launcherVersion jest aktualny."}
}
function InstallLauncherUpdate {
  if(!(Test-Path $exe)){throw 'Najpierw zainstaluj launcher przyciskiem Zainstaluj / napraw.'}
  $release=GetLauncherRelease
  if((CompareVersion $release.Version $launcherVersion) -le 0){Log "Launcher $launcherVersion jest aktualny.";return}
  $updateDir=Join-Path $root 'update'
  New-Item -ItemType Directory -Path $updateDir -Force|Out-Null
  $tempExe=Join-Path $updateDir '9RouterDesktop.new.exe'
  Log "Pobieranie launchera $($release.Version) z GitHub..."
  Invoke-WebRequest -UseBasicParsing -Uri $release.Url -OutFile $tempExe -TimeoutSec 600
  if($release.Size -gt 0 -and (Get-Item $tempExe).Length -ne $release.Size){Remove-Item $tempExe -Force;throw 'Rozmiar pobranej aktualizacji jest nieprawidłowy.'}
  $actual=(Get-FileHash -Algorithm SHA256 $tempExe).Hash.ToLowerInvariant()
  if($actual -ne $release.Sha){Remove-Item $tempExe -Force;throw 'Suma SHA-256 aktualizacji jest nieprawidłowa. Plik usunięto.'}
  $data=@{Pid=[int]$mainPid;Temp=$tempExe;Target=$exe;Sha=$release.Sha;Log=(Join-Path $root 'launcher-update.log')}|ConvertTo-Json -Compress
  $data64=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($data))
  $updater=@"
`$ErrorActionPreference='Stop';`$d=([Text.Encoding]::Unicode.GetString([Convert]::FromBase64String('$data64'))|ConvertFrom-Json);try{for(`$i=0;`$i -lt 120;`$i++){if(!(Get-Process -Id `$d.Pid -ErrorAction SilentlyContinue)){break};Start-Sleep -Milliseconds 500};if(Get-Process -Id `$d.Pid -ErrorAction SilentlyContinue){throw 'Launcher nie zamknął się w wymaganym czasie.'};if((Get-FileHash -Algorithm SHA256 `$d.Temp).Hash.ToLowerInvariant() -ne `$d.Sha){throw 'Kontrola SHA-256 przed podmianą nie powiodła się.'};Copy-Item -LiteralPath `$d.Temp -Destination `$d.Target -Force;Remove-Item `$d.Temp -Force -ErrorAction SilentlyContinue;Add-Content -LiteralPath `$d.Log -Value ((Get-Date).ToString('s')+' Aktualizacja zakończona.');Start-Process -FilePath `$d.Target -ArgumentList '--updated'}catch{Add-Content -LiteralPath `$d.Log -Value ((Get-Date).ToString('s')+' BŁĄD: '+`$_.Exception.Message)}
"@
  $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($updater))
  $powershell=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
  Start-Process -FilePath $powershell -ArgumentList @('-NoLogo','-NoProfile','-WindowStyle','Hidden','-EncodedCommand',$encoded) -WindowStyle Hidden|Out-Null
  Log "Aktualizacja $($release.Version) jest zweryfikowana i gotowa do instalacji."
  Write-Output "__SELF_UPDATE_READY__|$($release.Version)"
}
function Listening {
  $c=New-Object Net.Sockets.TcpClient
  try {$r=$c.BeginConnect('127.0.0.1',20128,$null,$null);if($r.AsyncWaitHandle.WaitOne(300)){ $c.EndConnect($r);return $true };return $false} catch{return $false} finally{$c.Dispose()}
}
function Owned {
  if(!(Test-Path $state)){return $null}
  try {
    $s=Get-Content $state -Raw|ConvertFrom-Json
    $p=Get-CimInstance Win32_Process -Filter ('ProcessId='+[int]$s.pid) -ErrorAction Stop
    if($p -and $p.ExecutablePath -ieq $node -and $p.CommandLine -and $p.CommandLine.IndexOf($cli,[StringComparison]::OrdinalIgnoreCase) -ge 0 -and ([string]$p.CreationDate -eq [string]$s.created)){return $p}
  } catch{}
  return $null
}
function StopRouter {
  $p=Owned
  if($p){
    Log 'Zatrzymywanie procesu 9Router...'
    $killer=Start-Process -FilePath "$env:SystemRoot\System32\taskkill.exe" -ArgumentList @('/PID',([string]$p.ProcessId),'/T','/F') -WindowStyle Hidden -Wait -PassThru
    if($killer.ExitCode -ne 0 -and (Owned)){throw 'Nie udało się zatrzymać własnego procesu 9Router.'}
    for($i=0;$i -lt 30 -and (Listening);$i++){Start-Sleep -Milliseconds 200}
  }
  if(Test-Path $state){Remove-Item $state -Force}
  if(Listening){throw 'Port 20128 jest nadal zajęty. Zamknij serwer z jego ikony w zasobniku. Nie zatrzymano innych procesów.'}
}
function Shortcut($path,$argsText){
  $ws=New-Object -ComObject WScript.Shell
  $s=$ws.CreateShortcut($path);$s.TargetPath=$exe;$s.Arguments=$argsText;$s.WorkingDirectory=$root;$s.IconLocation="$exe,0";$s.Save()
}
function NodeInstall {
  if((Test-Path $node) -and (Test-Path $npm)){return}
  Log 'Pobieranie Node.js 22 LTS (oficjalny serwer)...'
  $base='https://nodejs.org/dist/latest-v22.x/'
  $manifest=(Invoke-WebRequest -UseBasicParsing -Uri ($base+'SHASUMS256.txt') -TimeoutSec 60).Content
  $m=[regex]::Match($manifest,'(?m)^([a-fA-F0-9]{64})\s+(node-v22\.\d+\.\d+-win-x64\.zip)\s*$')
  if(!$m.Success){throw 'Nie znaleziono manifestu Node.js 22 x64.'}
  $zip=Join-Path $root $m.Groups[2].Value
  $stage=Join-Path $root 'node.tmp'
  try {
    Invoke-WebRequest -UseBasicParsing -Uri ($base+$m.Groups[2].Value) -OutFile $zip -TimeoutSec 600
    if((Get-FileHash -Algorithm SHA256 $zip).Hash -ine $m.Groups[1].Value){throw 'Nieprawidłowa suma SHA-256 Node.js.'}
    if(Test-Path $stage){Remove-Item $stage -Recurse -Force}
    Log 'Rozpakowywanie środowiska Node.js...'
    Expand-Archive -LiteralPath $zip -DestinationPath $stage -Force
    $dir=Join-Path $stage ([IO.Path]::GetFileNameWithoutExtension($zip))
    if(!(Test-Path (Join-Path $dir 'node.exe'))){throw 'Brak node.exe w archiwum.'}
    if(Test-Path (Join-Path $root 'node')){Remove-Item (Join-Path $root 'node') -Recurse -Force}
    Move-Item -LiteralPath $dir -Destination (Join-Path $root 'node')
  } finally {Remove-Item $zip,$stage -Recurse -Force -ErrorAction SilentlyContinue}
}
function ApplyMobilePatch {
  $appDir=Join-Path $router 'node_modules\9router\app'
  if(!(Test-Path $appDir)){Log 'Pominięto tryb iPhone: nie znaleziono plików interfejsu.';return}
  $marker='/* 9ROUTER_DESKTOP_IPHONE_V1 */'
  $mobileCss=@'
/* 9ROUTER_DESKTOP_IPHONE_V1 */
@media (max-width: 1023.98px) {
  html, body { width:100%; height:100%; overflow:hidden; overscroll-behavior:none; }
  body { -webkit-text-size-adjust:100%; }
  .lg-app-shell { width:100vw; max-width:100vw; overflow:hidden; }
  .lg-app-shell > main {
    padding: max(6px, env(safe-area-inset-top)) 0 env(safe-area-inset-bottom) !important;
  }
  .lg-app-shell header {
    min-height:56px;
    padding:8px 12px !important;
    background:color-mix(in srgb, var(--color-bg) 88%, transparent);
    -webkit-backdrop-filter:blur(18px) saturate(150%);
    backdrop-filter:blur(18px) saturate(150%);
  }
  .lg-scroll-region {
    width:100%; max-width:100vw;
    padding:10px 12px calc(78px + env(safe-area-inset-bottom)) !important;
    scroll-padding-bottom:calc(78px + env(safe-area-inset-bottom));
    -webkit-overflow-scrolling:touch;
    overscroll-behavior-y:contain;
  }
  .lg-scroll-region > div { width:100%; min-width:0; }
  .lg-mobile-sidebar {
    inset:auto 0 0 0 !important;
    width:100% !important;
    height:min(86dvh,760px) !important;
    padding:0 !important;
    transition:transform .32s cubic-bezier(.22,1,.36,1) !important;
  }
  .lg-mobile-sidebar.translate-x-0 { transform:translate3d(0,0,0) !important; }
  .lg-mobile-sidebar[class*="-translate-x"] { transform:translate3d(0,110%,0) !important; }
  .lg-mobile-sidebar > aside {
    width:100% !important; height:100% !important;
    border-radius:26px 26px 0 0 !important;
    padding-bottom:env(safe-area-inset-bottom);
    box-shadow:0 -16px 48px rgba(0,0,0,.32);
  }
  .lg-mobile-sidebar > aside::before {
    content:""; display:block; width:42px; height:5px; border-radius:99px;
    background:var(--color-border); margin:9px auto 0;
  }
  .lg-mobile-sidebar nav a,
  .lg-mobile-sidebar nav button { min-height:44px !important; padding-top:9px !important; padding-bottom:9px !important; }
  input, textarea, select { font-size:16px !important; max-width:100%; }
  textarea { min-height:104px; }
  button, a, input, select, textarea { touch-action:manipulation; }
  button:not([aria-label]), a[role="button"] { min-height:42px; }
  [role="dialog"] {
    width:calc(100vw - 20px) !important;
    max-width:calc(100vw - 20px) !important;
    max-height:calc(100dvh - 24px - env(safe-area-inset-top) - env(safe-area-inset-bottom)) !important;
    overflow-y:auto !important;
    border-radius:22px !important;
  }
  table { min-width:max-content; }
  .overflow-x-auto { -webkit-overflow-scrolling:touch; scrollbar-width:thin; }
  pre, code { white-space:pre-wrap; overflow-wrap:anywhere; }
  .lg-toast-region {
    top:calc(62px + env(safe-area-inset-top)) !important;
    left:12px !important; right:12px !important; width:auto !important;
  }
}
@media (max-width: 639.98px) {
  [class*="grid-cols-2"], [class*="grid-cols-3"], [class*="grid-cols-4"] {
    grid-template-columns:minmax(0,1fr) !important;
  }
  [class*="min-w-["], [class*="w-[600"], [class*="w-[700"], [class*="w-[800"] {
    max-width:100% !important;
  }
}
@media (display-mode: standalone) and (max-width: 1023.98px) {
  .lg-app-shell header { padding-top:max(8px,env(safe-area-inset-top)) !important; }
}
'@
  $patched=0
  Get-ChildItem -LiteralPath $appDir -Recurse -Filter '*.css' -File -ErrorAction SilentlyContinue | ForEach-Object {
    try {
      $content=[IO.File]::ReadAllText($_.FullName)
      if($content.Contains($marker)){return}
      if($content.Contains('lg-mobile-sidebar') -or $content.Contains('--color-bg')){
        [IO.File]::AppendAllText($_.FullName,[Environment]::NewLine+$mobileCss,[Text.UTF8Encoding]::new($false))
        $patched++
      }
    } catch { Log "Nie udało się poprawić mobilnego CSS: $($_.Name)" }
  }
  if($patched -gt 0){Log "Tryb iPhone zastosowany ($patched plików CSS)."}
  else{Log 'Nie znaleziono właściwego arkusza CSS; panel pozostaje w układzie producenta.'}
}
function PackageInstall {
  $latest=(Invoke-RestMethod -Uri 'https://registry.npmjs.org/9router/latest' -TimeoutSec 60)
  if($latest.name -ne '9router' -or $latest.version -notmatch '^\d+\.\d+\.\d+(?:[-+][\w.-]+)?$'){throw 'Niepoprawne metadane npm.'}
  $version=$latest.version
  $qrPkg=Join-Path $router 'node_modules\qrcode\package.json'
  if((Test-Path $pkg) -and (Test-Path $cli) -and (Test-Path $qrPkg) -and ((Get-Content $pkg -Raw|ConvertFrom-Json).version -eq $version)){ApplyMobilePatch;Log "9Router $version jest aktualny.";return}
  $stage=Join-Path $root 'router.new'
  $old=Join-Path $root 'router.old'
  if(Test-Path $stage){Remove-Item $stage -Recurse -Force}
  New-Item -ItemType Directory -Path $stage|Out-Null
  $env:PATH=(Split-Path $node)+';'+$env:PATH
  $env:npm_config_registry='https://registry.npmjs.org/'
  $env:npm_config_update_notifier='false'
  $outLog=Join-Path $root 'npm-out.log'
  $errLog=Join-Path $root 'npm-error.log'
  Remove-Item $outLog,$errLog -Force -ErrorAction SilentlyContinue
  Log "Instalowanie 9Router $version z npm. Pomijam wadliwy etap postinstall; zwykle trwa 2-8 minut."
  $npmArgs=@(('"{0}"' -f $npm),'install','--prefix',('"{0}"' -f $stage),'--ignore-scripts','--omit=optional','--no-audit','--no-fund','--progress=false','--loglevel=verbose','--fetch-retries=2','--fetch-timeout=120000','--registry=https://registry.npmjs.org/',("9router@"+$version),'qrcode@1.5.4')
  $p=Start-Process -FilePath $node -ArgumentList $npmArgs -WindowStyle Hidden -PassThru -RedirectStandardOutput $outLog -RedirectStandardError $errLog
  $deadline=(Get-Date).AddMinutes(30)
  $nextUpdate=(Get-Date).AddSeconds(30)
  $lastBytes=-1L
  $lastProgress=Get-Date
  while(!$p.HasExited){
    if((Get-Date) -ge $deadline){
      Start-Process -FilePath "$env:SystemRoot\System32\taskkill.exe" -ArgumentList @('/PID',([string]$p.Id),'/T','/F') -WindowStyle Hidden -Wait | Out-Null
      throw 'Instalacja npm przekroczyła 30 minut i została zatrzymana. Sprawdź npm-out.log oraz npm-error.log.'
    }
    if((Get-Date) -ge $nextUpdate){
      $bytes=0L
      if(Test-Path $outLog){$bytes+=(Get-Item $outLog).Length}
      if(Test-Path $errLog){$bytes+=(Get-Item $errLog).Length}
      if($bytes -gt $lastBytes){$lastBytes=$bytes;$lastProgress=Get-Date}
      $last=''
      if(Test-Path $errLog){$last=(Get-Content $errLog -Tail 1 -ErrorAction SilentlyContinue)}
      if(!$last -and (Test-Path $outLog)){$last=(Get-Content $outLog -Tail 1 -ErrorAction SilentlyContinue)}
      if($last){Log ('npm: '+([string]$last).Trim())}else{Log ("npm pracuje; zapisano $bytes bajtów logu...")}
      if(((Get-Date)-$lastProgress).TotalMinutes -ge 8){
        Start-Process -FilePath "$env:SystemRoot\System32\taskkill.exe" -ArgumentList @('/PID',([string]$p.Id),'/T','/F') -WindowStyle Hidden -Wait | Out-Null
        throw 'npm nie wykazał postępu przez 8 minut. Proces zatrzymano; sprawdź npm-out.log i połączenie z registry.npmjs.org.'
      }
      $nextUpdate=(Get-Date).AddSeconds(30)
    }
    Start-Sleep -Seconds 1
    $p.Refresh()
  }
  if($p.ExitCode -ne 0 -or !(Test-Path (Join-Path $stage 'node_modules\9router\cli.js'))){throw "Instalacja npm nie powiodła się (kod $($p.ExitCode)). Sprawdź npm-out.log i npm-error.log."}
  if(Test-Path $old){Remove-Item $old -Recurse -Force}
  if(Test-Path $router){Move-Item $router $old}
  try{Move-Item $stage $router}catch{if(Test-Path $old){Move-Item $old $router};throw}
  if(Test-Path $old){Remove-Item $old -Recurse -Force -ErrorAction SilentlyContinue}
  ApplyMobilePatch
  Log "Zainstalowano 9Router $version."
}
function StartRouter {
  if(!(Test-Path $node) -or !(Test-Path $cli)){throw 'Najpierw zainstaluj 9Router.'}
  if(Owned){Log '9Router już działa lub uruchamia się.';return}
  if(Listening){throw 'Port 20128 jest zajęty przez inny proces. Nie uruchomiono drugiego serwera.'}
  $env:PATH=(Split-Path $node)+';'+$env:PATH
  Log 'Uruchamianie lokalnego serwera...'
  $p=Start-Process -FilePath $node -ArgumentList @(('"{0}"' -f $cli),'--host','127.0.0.1','--port','20128','--tray','--skip-update','--no-browser') -WorkingDirectory $root -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $root 'server-out.log') -RedirectStandardError (Join-Path $root 'server-error.log')
  $c=Get-CimInstance Win32_Process -Filter ('ProcessId='+$p.Id)
  if(!$c){throw 'Proces zakończył się podczas startu. Sprawdź logi.'}
  @{pid=$p.Id;created=[string]$c.CreationDate}|ConvertTo-Json|Set-Content -Encoding UTF8 $state
  for($i=0;$i -lt 180;$i++){
    if($p.HasExited){throw "Serwer zakończył działanie. Sprawdź server-error.log."}
    if(Listening){Log 'Serwer gotowy: http://127.0.0.1:20128';return}
    Start-Sleep -Seconds 1
  }
  throw 'Przekroczono czas startu. Sprawdź logi, serwer może nadal się uruchamiać.'
}
New-Item -Path $root -ItemType Directory -Force|Out-Null
switch($action){
 'install' {
   if($source -ine $exe){Copy-Item -LiteralPath $source -Destination $exe -Force}
   elseif(!(Test-Path $exe)){throw 'Nie znaleziono pliku launchera do instalacji.'}
   if(Owned){StopRouter}
   NodeInstall;PackageInstall
   Shortcut (Join-Path ([Environment]::GetFolderPath('Desktop')) '9Router.lnk') ''
   Shortcut (Join-Path ([Environment]::GetFolderPath('Programs')) '9Router.lnk') ''
   Log 'Skróty na pulpicie i w menu Start są gotowe.'
   StartRouter
 }
 'start' {StartRouter}
 'stop' {StopRouter;Log 'Serwer zatrzymany.'}
 'restart' {StopRouter;StartRouter}
 'check' {
   $current=if(Test-Path $pkg){(Get-Content $pkg -Raw|ConvertFrom-Json).version}else{'brak'}
   $latest=(Invoke-RestMethod -Uri 'https://registry.npmjs.org/9router/latest' -TimeoutSec 40).version
   Log "Zainstalowana: $current | Dostępna: $latest"
   try{CheckLauncherUpdate}catch{Log $_.Exception.Message}
 }
 'update' {
   $wasRunning=[bool](Owned)
   if($wasRunning){StopRouter}
   NodeInstall
   try{PackageInstall}finally{if($wasRunning){StartRouter}}
 }
 'autoon' {if(!(Test-Path $exe)){throw 'Najpierw zainstaluj aplikację.'};Shortcut (Join-Path ([Environment]::GetFolderPath('Startup')) '9Router.lnk') '--autostart';Log 'Autostart włączony.'}
 'autooff' {Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup')) '9Router.lnk') -Force -ErrorAction SilentlyContinue;Log 'Autostart wyłączony.'}
 'launcherupdate' {InstallLauncherUpdate}
}
}
$dark=[Drawing.Color]::FromArgb(19,24,33)
$panel=[Drawing.Color]::FromArgb(30,38,53)
$accent=[Drawing.Color]::FromArgb(37,111,225)
$fg=[Drawing.Color]::FromArgb(234,241,250)
$form=New-Object Windows.Forms.Form
$form.Text='9Router Desktop | launcher'
$form.Size=New-Object Drawing.Size(715,612)
$form.MinimumSize=$form.Size
$form.StartPosition='CenterScreen'
$form.BackColor=$dark;$form.ForeColor=$fg
$form.Font=New-Object Drawing.Font('Segoe UI',10)
try{$form.Icon=[Drawing.Icon]::ExtractAssociatedIcon($source)}catch{}
function Label($text,$x,$y,$w,$h,$size){
 $l=New-Object Windows.Forms.Label;$l.Text=$text;$l.Location=New-Object Drawing.Point($x,$y);$l.Size=New-Object Drawing.Size($w,$h);$l.ForeColor=$fg;$l.Font=New-Object Drawing.Font('Segoe UI',$size);$form.Controls.Add($l);return $l
}
[void](Label '9Router Desktop' 22 17 660 42 23)
[void](Label 'Lokalna bramka AI  |  127.0.0.1:20128' 24 61 650 29 11)
$versionLabel=Label '' 24 92 655 27 10
$log=New-Object Windows.Forms.TextBox
$log.Location=New-Object Drawing.Point(24,330);$log.Size=New-Object Drawing.Size(650,181);$log.Multiline=$true;$log.ScrollBars='Vertical';$log.ReadOnly=$true;$log.BackColor=$panel;$log.ForeColor=$fg;$form.Controls.Add($log)
$progress=New-Object Windows.Forms.ProgressBar;$progress.Location=New-Object Drawing.Point(24,524);$progress.Size=New-Object Drawing.Size(650,10);$form.Controls.Add($progress)
$script:job=$null;$script:action='';$script:failed=$false
$buttons=New-Object Collections.ArrayList
function Append($s){$log.AppendText(([string]$s)+[Environment]::NewLine)}
function Version {
 $p=Join-Path $root 'router\node_modules\9router\package.json'
 try{$v=(Get-Content $p -Raw|ConvertFrom-Json).version}catch{$v='nie zainstalowano'}
 $a=if(Test-Path (Join-Path ([Environment]::GetFolderPath('Startup')) '9Router.lnk')){'włączony'}else{'wyłączony'}
 $new=if($script:availableLauncherVersion){"   |   NOWA: $($script:availableLauncherVersion)"}else{''}
 $versionLabel.Text="Launcher: $launcherVersion   |   9Router: $v   |   Autostart: $a$new"
}
function OpenDashboard {
 try{
  $st=Get-Content (Join-Path $root 'server.json') -Raw|ConvertFrom-Json
  $pr=Get-CimInstance Win32_Process -Filter ('ProcessId='+[int]$st.pid)
  $n=Join-Path $root 'node\node.exe'
  $cl=Join-Path $root 'router\node_modules\9router\cli.js'
  if(!$pr -or $pr.ExecutablePath -ine $n -or !$pr.CommandLine -or $pr.CommandLine.IndexOf($cl,[StringComparison]::OrdinalIgnoreCase) -lt 0 -or [string]$pr.CreationDate -ne [string]$st.created){throw 'Brak własnego procesu'}
 }catch{Append 'Najpierw uruchom serwer z launchera.';return}
 $c=New-Object Net.Sockets.TcpClient
 try{$r=$c.BeginConnect('127.0.0.1',20128,$null,$null);if(!$r.AsyncWaitHandle.WaitOne(400)){throw 'Serwer nie odpowiada'};$c.EndConnect($r)}
 catch{Append 'Najpierw uruchom lokalny serwer.';return}finally{$c.Dispose()}
 $paths=@("$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",(Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Microsoft\Edge\Application\msedge.exe'))
 $browser=$paths|Where-Object {Test-Path $_}|Select-Object -First 1
 if($browser){Start-Process -FilePath $browser -ArgumentList ("--app="+$url)}else{Start-Process $url}
}
function OpenIPhoneAccess {
 $dataDir=Join-Path $env:APPDATA '9router'
 $tunnelState=Join-Path $dataDir 'tunnel\state.json'
 $remoteUrl=$null
 try{
  $state=Get-Content $tunnelState -Raw|ConvertFrom-Json
  if($state.shortId -and $state.tunnelUrl){$remoteUrl="https://r$($state.shortId).abc-tunnel.us/dashboard"}
 }catch{}
 if(!$remoteUrl){
  $message=@'
Aby połączyć iPhone spoza warsztatu:

1. W Profile/Security zmień domyślne hasło i włącz Require login.
2. W Endpoint włącz Require API key i utwórz klucz.
3. W Endpoint > Tunnel wybierz Enable.
4. Włącz Allow dashboard access via tunnel.
5. Poczekaj, aż tunel pokaże status aktywny, i ponownie kliknij iPhone – kod QR.

Nie skanuj kodu ani nie udostępniaj adresu osobom trzecim.
'@
  [Windows.Forms.MessageBox]::Show($message,'Dostęp z iPhone','OK','Information')|Out-Null
  OpenDashboard
  return
 }
 $safeUrl=[Net.WebUtility]::HtmlEncode($remoteUrl)
 $qrFile=Join-Path $root 'iphone-access.html'
 $qrImage=Join-Path $root 'iphone-access-qr.png'
 $qrScript=Join-Path $root 'make-qr.js'
 $node=Join-Path $root 'node\node.exe'
 $qrModule=Join-Path $root 'router\node_modules\qrcode'
 if(!(Test-Path $node) -or !(Test-Path $qrModule)){
  Append 'Brak lokalnego generatora QR. Wybierz Zainstaluj / napraw, aby doinstalować składnik.'
  [Windows.Forms.MessageBox]::Show("Adres do otwarcia ręcznie:`n`n$remoteUrl",'9Router na iPhone','OK','Information')|Out-Null
  return
 }
 $qrCode="const QRCode=require(process.argv[2]);QRCode.toFile(process.argv[3],process.argv[4],{width:320,margin:2,errorCorrectionLevel:'M'}).catch(e=>{console.error(e);process.exit(1)});"
 [IO.File]::WriteAllText($qrScript,$qrCode,[Text.UTF8Encoding]::new($false))
 $qrProcess=Start-Process -FilePath $node -ArgumentList @(('"{0}"' -f $qrScript),('"{0}"' -f $qrModule),('"{0}"' -f $qrImage),('"{0}"' -f $remoteUrl)) -WindowStyle Hidden -Wait -PassThru
 if($qrProcess.ExitCode -ne 0 -or !(Test-Path $qrImage)){
  Append 'Nie udało się utworzyć kodu QR. Adres można otworzyć ręcznie.'
  [Windows.Forms.MessageBox]::Show("Adres do otwarcia ręcznie:`n`n$remoteUrl",'9Router na iPhone','OK','Information')|Out-Null
  return
 }
 $html=@"
<!doctype html><html lang="pl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>9Router – iPhone</title><style>body{margin:0;background:#131821;color:#eaf1fa;font-family:Segoe UI,Arial;text-align:center;padding:32px}main{max-width:560px;margin:auto;background:#1e2635;padding:30px;border-radius:20px}#qr{background:white;padding:18px;display:inline-block;border-radius:14px;margin:18px}a{color:#7db2ff;word-break:break-all}.warn{color:#ffcf70}</style></head>
<body><main><h1>9Router na iPhone</h1><p>Zeskanuj kod aparatem i otwórz adres w Safari.</p><div id="qr"><img src="iphone-access-qr.png" width="320" height="320" alt="Kod QR"></div><p><a href="$safeUrl">$safeUrl</a></p><p class="warn">Dostęp wymaga hasła ustawionego w 9Router. Nie udostępniaj kodu QR.</p></main></body></html>
"@
 [IO.File]::WriteAllText($qrFile,$html,[Text.UTF8Encoding]::new($false))
 Start-Process $qrFile
 Append "Kod QR gotowy: $remoteUrl"
}
function Run($a){
 if($script:job){return}
 if($a -in @('stop','restart','update','install') -and (Test-Path (Join-Path $root 'server.json'))){
   if([Windows.Forms.MessageBox]::Show('Ta operacja może zatrzymać serwer i przerwać trwające zapytania. Kontynuować?','9Router','YesNo','Question') -ne 'Yes'){return}
 }
 $script:action=$a;$script:failed=$false;Append ">> $a"
 $progress.Style='Marquee';$buttons|ForEach-Object {$_.Enabled=$false}
 $script:job=Start-Job -ScriptBlock $worker -ArgumentList $a,$root,$source,$launcherVersion,$PID,$updateRepo
}
function Button($title,$x,$y,$w,$action,$primary=$false){
 $b=New-Object Windows.Forms.Button;$b.Text=$title;$b.Location=New-Object Drawing.Point($x,$y);$b.Size=New-Object Drawing.Size($w,42);$b.FlatStyle='Flat';$b.FlatAppearance.BorderSize=0;$b.BackColor=if($primary){$accent}else{$panel};$b.ForeColor=$fg;$b.Add_Click($action);$form.Controls.Add($b);[void]$buttons.Add($b)
}
Button 'Zainstaluj / napraw' 24 126 210 {Run 'install'} $true
Button 'Otwórz panel' 244 126 210 {OpenDashboard} $true
Button 'Uruchom serwer' 464 126 210 {Run 'start'}
Button 'Zatrzymaj' 24 176 210 {Run 'stop'}
Button 'Restart' 244 176 210 {Run 'restart'}
Button 'Sprawdź aktualizacje' 464 176 210 {Run 'check'}
Button 'Aktualizuj 9Router' 24 226 150 {Run 'update'}
Button 'Autostart ON' 184 226 155 {Run 'autoon'}
Button 'Autostart OFF' 349 226 155 {Run 'autooff'}
Button 'Folder logów' 514 226 160 {if(Test-Path $root){Start-Process explorer.exe -ArgumentList ('"'+$root+'"')}else{Append 'Brak logów - najpierw zainstaluj.'}}
Button 'Aktualizuj launcher' 24 276 210 {Run 'launcherupdate'} $true
Button 'iPhone – konfiguracja i kod QR' 244 276 430 {OpenIPhoneAccess} $true
$t=New-Object Windows.Forms.Timer;$t.Interval=500
$t.Add_Tick({
 if(!$script:job){return}
 $errors=@()
 Receive-Job $script:job -ErrorAction SilentlyContinue -ErrorVariable errors|ForEach-Object{
   $line=[string]$_
   if($line.StartsWith('__LAUNCHER_UPDATE_AVAILABLE__|')){$script:availableLauncherVersion=$line.Split('|')[1]}
   elseif($line.StartsWith('__SELF_UPDATE_READY__|')){$script:selfUpdateReady=$true;Append ('Gotowa aktualizacja launchera '+$line.Split('|')[1]+'.')}
   else{Append $line}
 }
 foreach($e in $errors){Append ("BŁĄD: "+$e.Exception.Message);$script:failed=$true}
 if($script:job.State -in @('Completed','Failed','Stopped')){
  $ok=$script:job.State -eq 'Completed' -and !$script:failed
  if(!$ok){Append 'Operacja nie powiodła się. Szczegóły w logach.'}
  Remove-Job $script:job -Force;$script:job=$null;$progress.Style='Blocks';$buttons|ForEach-Object {$_.Enabled=$true};Version
  if($ok -and $script:selfUpdateReady){$script:selfUpdateReady=$false;[Windows.Forms.MessageBox]::Show('Launcher zostanie zamknięty, podmieniony i uruchomiony ponownie. Serwer 9Router pozostanie aktywny.','Aktualizacja gotowa','OK','Information')|Out-Null;$form.Close();return}
  if($ok -and ($script:action -eq 'install' -or ($script:action -eq 'start' -and !$auto))){OpenDashboard}
  if($auto -and $script:action -eq 'start' -and $ok){$form.Close()}
  elseif($script:action -eq 'start' -and $ok){Run 'check'}
 }
})
$form.Add_FormClosing({param($sender,$e) if($script:job){$e.Cancel=$true;Append 'Poczekaj na zakończenie bieżącej operacji.'}})
$form.Add_Shown({Version;if($auto -or $installedLaunch){Run 'start'}})
$t.Start()
Append 'Pierwsze uruchomienie: wybierz Zainstaluj / napraw.'
Append 'Zamknięcie launchera nie zatrzymuje serwera. Korzystaj z ikony 9Router w zasobniku.'
Append 'Dostęp z iPhone: po zabezpieczeniu i uruchomieniu tunelu kliknij iPhone – konfiguracja i kod QR.'
try{[void]$form.ShowDialog()}finally{$t.Stop();$mutex.ReleaseMutex();$mutex.Dispose()}
