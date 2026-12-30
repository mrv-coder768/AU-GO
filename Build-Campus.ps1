# Run from the extracted AU GO source with Windows PowerShell.
[CmdletBinding()]
param(
  [switch]$ManualTrips,
  [int]$BuildNumber = 0,
  [string]$Keystore,
  [string]$Alias
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$homeFolder = Join-Path $env:USERPROFILE '.augo-signing'
$config = Join-Path $homeFolder 'client.json'
if (!$Keystore) { $Keystore = (Read-Host 'Full path of the existing college keystore').Trim().Trim('"') }
if (!(Test-Path -LiteralPath $Keystore -PathType Leaf)) { throw 'Existing keystore required. No key will be created.' }
$store = (Resolve-Path -LiteralPath $Keystore).Path
if (!$Alias) { $Alias = (Read-Host 'Existing college signing alias').Trim() }
if (!$Alias) { throw 'Signing alias required.' }
if ($BuildNumber -eq 0) {
  $BuildNumber = [int]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() / 60)
}
$target = Join-Path ([Environment]::GetFolderPath('Desktop')) ("AU-GO-Pilot-" + $BuildNumber)
if (Test-Path $target) { throw 'This build number already exists. Retry with a higher -BuildNumber.' }
$null = Get-Command flutter
$keytool = (Get-Command keytool.exe -ErrorAction SilentlyContinue).Source
if (!$keytool) { $keytool = "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe" }
if (!(Test-Path $keytool)) { throw 'Install JDK 17 or Android Studio.' }
$sdk = $env:ANDROID_HOME
if (!$sdk) { $sdk = $env:ANDROID_SDK_ROOT }
if (!$sdk) { $sdk = "$env:LOCALAPPDATA\Android\Sdk" }
$signer = Get-ChildItem "$sdk\build-tools\*\apksigner.bat" | Sort-Object FullName -Descending | Select-Object -First 1
if (!$env:JAVA_HOME -and (Test-Path "$env:ProgramFiles\Android\Android Studio\jbr")) {
  $env:JAVA_HOME = "$env:ProgramFiles\Android\Android Studio\jbr"
}
if (!$signer) { throw 'Set ANDROID_HOME to your Android SDK folder.' }
New-Item -ItemType Directory -Force -Path $homeFolder | Out-Null
if (!(Test-Path $config)) {
  $url = (Read-Host 'Supabase project URL (https://...supabase.co)').Trim().TrimEnd('/')
  $publicKey = (Read-Host 'Supabase publishable client key only').Trim()
  if ($url -notmatch '^https://[a-z0-9]+\.supabase\.co$' -or $publicKey -cnotmatch '^sb_publishable_[a-zA-Z0-9_-]+$') {
    throw 'Invalid client settings. Never use a private service key.'
  }
  @{SUPABASE_URL=$url;SUPABASE_PUBLISHABLE_KEY=$publicKey} | ConvertTo-Json | Set-Content -Encoding ASCII -Path $config
}
$values = Get-Content $config -Raw | ConvertFrom-Json
if ($values.SUPABASE_URL -notmatch '^https://[a-z0-9]+\.supabase\.co$' -or $values.SUPABASE_PUBLISHABLE_KEY -cnotmatch '^sb_publishable_[a-zA-Z0-9_-]+$' -or @($values.PSObject.Properties).Count -ne 2) {
  throw "Review $config. Only a project URL and publishable key belong here."
}
if ($ManualTrips) { Write-Warning 'Requires the manual_trip column and approved backend changes.' }
$secret = Read-Host 'College keystore password' -AsSecureString
$keySecret = Read-Host 'Key password (Enter to reuse store password)' -AsSecureString
$env:AUGO_PASSWORD = [System.Net.NetworkCredential]::new('', $secret).Password
$env:AUGO_KEY_PASSWORD = if ($keySecret.Length -gt 0) { [System.Net.NetworkCredential]::new('', $keySecret).Password } else { $env:AUGO_PASSWORD }
$env:AUGO_ALIAS = $Alias
$env:AUGO_STORE = $store
try {
  & $keytool -list -keystore $store -alias $Alias -storepass:env AUGO_PASSWORD
  if ($LASTEXITCODE -ne 0) { throw 'Check the keystore, alias and password.' }
  New-Item -ItemType Directory -Path $target | Out-Null
  foreach ($app in @('busmate_app','busmate_driver')) {
    Push-Location (Join-Path $root $app)
    try {
      flutter pub get
      if ($LASTEXITCODE -ne 0) { throw "Dependency error in $app" }
      flutter analyze --no-fatal-infos
      if ($LASTEXITCODE -ne 0) { throw "Analysis failed in $app" }
      flutter test
      if ($LASTEXITCODE -ne 0) { throw "Tests failed in $app" }
      $flag = if ($ManualTrips) { 'true' } else { 'false' }
      flutter build apk --release --build-name=1.1.0 --build-number=$BuildNumber "--dart-define-from-file=$config" "--dart-define=AU_GO_MANUAL_TRIPS=$flag"
      if ($LASTEXITCODE -ne 0) { throw "Android build failed in $app" }
      $apk = 'build\app\outputs\flutter-apk\app-release.apk'
      & $signer.FullName verify --verbose --print-certs $apk
      if ($LASTEXITCODE -ne 0) { throw "Signature verification failed in $app" }
      $name = if ($app -eq 'busmate_app') { 'AU-GO-Student.apk' } else { 'AU-GO-Driver.apk' }
      Copy-Item $apk (Join-Path $target $name)
    } finally { Pop-Location }
  }
  Get-ChildItem "$target\*.apk" | Get-FileHash -Algorithm SHA256 | ForEach-Object { $_.Hash + '  ' + (Split-Path $_.Path -Leaf) } | Set-Content "$target\SHA256SUMS.txt" -Encoding ASCII
  Write-Host "Both signed APKs verified in $target" -ForegroundColor Green
  Invoke-Item $target
} finally {
  Remove-Item Env:AUGO_PASSWORD,Env:AUGO_ALIAS,Env:AUGO_STORE,Env:AUGO_KEY_PASSWORD -ErrorAction SilentlyContinue
  $secret.Dispose()
  $keySecret.Dispose()
}
