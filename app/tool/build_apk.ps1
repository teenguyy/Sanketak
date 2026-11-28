# Sanketak - one-click APK builder for Windows.
# 1. Looks for an existing Flutter / Android SDK / Java on this laptop (e.g. from an earlier project).
# 2. Installs whatever is missing into %USERPROFILE%\sanketak-tools (no admin needed).
# 3. Builds the APK and copies it next to this project as Sanketak.apk.

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$ProgressPreference = 'SilentlyContinue'   # makes downloads much faster
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Project = Split-Path -Parent $PSScriptRoot
$Tools   = Join-Path $env:USERPROFILE 'sanketak-tools'
New-Item -ItemType Directory -Force -Path $Tools | Out-Null
Set-Location $Project

function Say($msg, $color = 'Cyan') { Write-Host ""; Write-Host "  $msg" -ForegroundColor $color }
function Fail($msg) {
    Write-Host ""
    Write-Host "  [X] $msg" -ForegroundColor Red
    Write-Host "      Is window ka screenshot Claude ko bhejo." -ForegroundColor Yellow
    exit 1
}
function Add-UserPath($dir) {
    $cur = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not $cur) { $cur = '' }
    if (($cur -split ';') -notcontains $dir) {
        [Environment]::SetEnvironmentVariable('Path', ($dir + ';' + $cur).TrimEnd(';'), 'User')
    }
    if (($env:Path -split ';') -notcontains $dir) { $env:Path = "$dir;$env:Path" }
}
function Download($url, $out) {
    Write-Host "      download: $url"
    Invoke-WebRequest -Uri $url -OutFile $out -UseBasicParsing
}
function Unzip($zip, $dest) {
    Write-Host "      extracting..."
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    tar -xf $zip -C $dest     # built into Windows 10/11, much faster than Expand-Archive
    if ($LASTEXITCODE -ne 0) { Expand-Archive -Path $zip -DestinationPath $dest -Force }
    Remove-Item $zip -Force
}

Write-Host ""
Write-Host "  ===============================================" -ForegroundColor White
Write-Host "    SANKETAK - Android APK ban raha hai" -ForegroundColor White
Write-Host "    Pehli baar: downloads + setup 20-40 min" -ForegroundColor White
Write-Host "    (internet chahiye, ~3 GB). Agli baar 2-3 min." -ForegroundColor White
Write-Host "  ===============================================" -ForegroundColor White

# ---------------------------------------------------------------- 1. Flutter
Say "[1/5] Flutter dhoondh raha hoon..."
$flutter = $null
$cmd = Get-Command flutter -ErrorAction SilentlyContinue
if ($cmd) { $flutter = Split-Path -Parent $cmd.Source }
if (-not $flutter) {
    $candidates = @(
        "$Tools\flutter\bin", "C:\src\flutter\bin", "C:\flutter\bin", "D:\flutter\bin", "D:\src\flutter\bin",
        "$env:USERPROFILE\flutter\bin", "$env:USERPROFILE\development\flutter\bin", "$env:USERPROFILE\dev\flutter\bin",
        "$env:USERPROFILE\Downloads\flutter\bin", "$env:USERPROFILE\Documents\flutter\bin", "$env:USERPROFILE\Desktop\flutter\bin",
        "$env:LOCALAPPDATA\flutter\bin", "C:\tools\flutter\bin", "$env:USERPROFILE\scoop\apps\flutter\current\bin",
        "C:\Program Files\flutter\bin"
    )
    foreach ($c in $candidates) { if (Test-Path "$c\flutter.bat") { $flutter = $c; break } }
}
if (-not $flutter) {
    Write-Host "      common jagah nahi mila, user folder mein search kar raha hoon (1-2 min)..."
    $hit = Get-ChildItem -Path $env:USERPROFILE, 'C:\src', 'D:\' -Filter flutter.bat -Recurse -Depth 5 -ErrorAction SilentlyContinue |
        Where-Object { $_.DirectoryName -like '*\flutter\bin' } | Select-Object -First 1
    if ($hit) { $flutter = $hit.DirectoryName }
}
if ($flutter) {
    Say "      Flutter mila: $flutter" 'Green'
} else {
    Say "      Flutter nahi mila - install kar raha hoon (~1 GB)..." 'Yellow'
    $rel = Invoke-RestMethod 'https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json'
    $hash = $rel.current_release.stable
    $stable = $rel.releases | Where-Object { $_.hash -eq $hash -and $_.channel -eq 'stable' } | Select-Object -First 1
    if (-not $stable) { Fail "Flutter ka latest version nahi mila (internet check karo)." }
    Write-Host "      version: $($stable.version)"
    $zip = Join-Path $Tools 'flutter.zip'
    Download "$($rel.base_url)/$($stable.archive)" $zip
    Unzip $zip $Tools
    $flutter = "$Tools\flutter\bin"
    if (-not (Test-Path "$flutter\flutter.bat")) { Fail "Flutter install nahi hua." }
}
Add-UserPath $flutter

# Flutter needs git. Use the installed one; GitHub Desktop / Git for Windows are fine.
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    $gitDirs = @("C:\Program Files\Git\cmd", "$env:LOCALAPPDATA\Programs\Git\cmd")
    $gd = Get-ChildItem "$env:LOCALAPPDATA\GitHubDesktop" -Filter git.exe -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($gd) { $gitDirs += $gd.DirectoryName }
    foreach ($g in $gitDirs) { if (Test-Path "$g\git.exe") { Add-UserPath $g; break } }
}
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Fail "Git nahi mila. https://git-scm.com/download/win se install karo, phir dobara double-click."
}

# ---------------------------------------------------------------- 2. Java (JDK 17)
Say "[2/5] Java (JDK 17) check..."
$jdk = $null
$jcands = @("$Tools\jdk", "C:\Program Files\Android\Android Studio\jbr", "$env:LOCALAPPDATA\Programs\Android Studio\jbr")
foreach ($j in $jcands) {
    if (Test-Path "$j\bin\java.exe") { $jdk = $j; break }
    $sub = Get-ChildItem $j -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path "$($_.FullName)\bin\java.exe" } | Select-Object -First 1
    if ($sub) { $jdk = $sub.FullName; break }
}
if (-not $jdk -and $env:JAVA_HOME -and (Test-Path "$env:JAVA_HOME\bin\java.exe")) {
    try {
        $ErrorActionPreference = 'Continue'
        $ver = (cmd /c "`"$env:JAVA_HOME\bin\java.exe`" -version 2>&1" | Out-String)
        if ($ver -match 'version "(17|21)') { $jdk = $env:JAVA_HOME }
    } catch {} finally { $ErrorActionPreference = 'Stop' }
}
if ($jdk) {
    Say "      Java mila: $jdk" 'Green'
} else {
    Say "      Java install kar raha hoon (~190 MB)..." 'Yellow'
    $zip = Join-Path $Tools 'jdk.zip'
    Download 'https://aka.ms/download-jdk/microsoft-jdk-17-windows-x64.zip' $zip
    $tmp = Join-Path $Tools 'jdk-tmp'
    Unzip $zip $tmp
    $inner = Get-ChildItem $tmp -Directory | Select-Object -First 1
    Move-Item $inner.FullName "$Tools\jdk"
    Remove-Item $tmp -Recurse -Force
    $jdk = "$Tools\jdk"
}
$env:JAVA_HOME = $jdk
[Environment]::SetEnvironmentVariable('JAVA_HOME', $jdk, 'User')
Add-UserPath "$jdk\bin"

# ---------------------------------------------------------------- 3. Android SDK
Say "[3/5] Android SDK check..."
$sdk = $null
foreach ($s in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk", "$Tools\android-sdk")) {
    if ($s -and (Test-Path "$s\platform-tools")) { $sdk = $s; break }
}
if (-not $sdk) { $sdk = "$Tools\android-sdk" }
$sdkmanager = Get-ChildItem "$sdk\cmdline-tools" -Filter sdkmanager.bat -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $sdkmanager) {
    Say "      Android command-line tools install kar raha hoon (~150 MB)..." 'Yellow'
    $zip = Join-Path $Tools 'cmdline-tools.zip'
    Download 'https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip' $zip
    $tmp = Join-Path $Tools 'clt-tmp'
    Unzip $zip $tmp
    New-Item -ItemType Directory -Force -Path "$sdk\cmdline-tools" | Out-Null
    if (Test-Path "$sdk\cmdline-tools\latest") { Remove-Item "$sdk\cmdline-tools\latest" -Recurse -Force }
    Move-Item "$tmp\cmdline-tools" "$sdk\cmdline-tools\latest"
    Remove-Item $tmp -Recurse -Force
    $sdkmanager = Get-Item "$sdk\cmdline-tools\latest\bin\sdkmanager.bat"
}
$env:ANDROID_HOME = $sdk
[Environment]::SetEnvironmentVariable('ANDROID_HOME', $sdk, 'User')
Add-UserPath "$sdk\platform-tools"

Say "      SDK packages + licenses (pehli baar ~300 MB)..."
$yes = ("y`n" * 30)
$yes | & $sdkmanager.FullName --sdk_root=$sdk --licenses | Out-Null
& $sdkmanager.FullName --sdk_root=$sdk "platform-tools" "platforms;android-35" "build-tools;35.0.0" | Out-Host
if ($LASTEXITCODE -ne 0) { Fail "Android SDK packages install nahi hue." }

& "$flutter\flutter.bat" config --android-sdk $sdk --jdk-dir $jdk | Out-Null
& "$flutter\flutter.bat" config --no-analytics | Out-Null

# ---------------------------------------------------------------- 4. Project files
Say "[4/5] Sanketak project tayyar kar raha hoon..."
if (-not (Test-Path "$Project\android")) {
    & "$flutter\flutter.bat" create . --project-name sanketak --org com.sanketak --platforms android
    if ($LASTEXITCODE -ne 0) { Fail "flutter create fail hua." }
}
if (Test-Path "$Project\test\widget_test.dart") { Remove-Item "$Project\test\widget_test.dart" -Force }
Copy-Item "$Project\tool\AndroidManifest.xml" "$Project\android\app\src\main\AndroidManifest.xml" -Force
& "$flutter\flutter.bat" pub get
if ($LASTEXITCODE -ne 0) { Fail "flutter pub get fail hua." }
& "$flutter\flutter.bat" pub run flutter_launcher_icons
if ($LASTEXITCODE -ne 0) { Fail "App icon nahi ban paya." }

# ---------------------------------------------------------------- 5. Build
Say "[5/5] APK build ho raha hai (pehli baar 5-10 min)..."
& "$flutter\flutter.bat" build apk --release
if ($LASTEXITCODE -ne 0) { Fail "APK build fail hua." }

$apk = "$Project\build\app\outputs\flutter-apk\app-release.apk"
Copy-Item $apk "$Project\Sanketak.apk" -Force
Say "[OK] Ban gaya! Sanketak.apk is folder mein hai. Phone mein bhej ke install karo." 'Green'
Start-Process explorer.exe "/select,`"$Project\Sanketak.apk`""
exit 0
