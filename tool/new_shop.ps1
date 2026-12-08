# غينو — make a ready copy for a new shop.
#
#   powershell -ExecutionPolicy Bypass -File tool\new_shop.ps1 -ProjectId ghino-shop-name
#
# Creates the shop's own Firebase project, publishes the security rules, connects the app
# to it, builds the phone app (APK) and the Windows program, and puts both in dist\<ProjectId>.
# Before the first run: install Flutter, then
#   npm install -g firebase-tools ;  firebase login
#   dart pub global activate flutterfire_cli
param(
  [Parameter(Mandatory = $true)][string]$ProjectId,   # lowercase letters, digits and dashes, unique on Firebase
  [string]$Location = "eur3"                           # Firestore region (eur3 = Europe, close to Egypt)
)
$ErrorActionPreference = "Stop"
function Step($t) { Write-Host "`n==> $t" -ForegroundColor Yellow }
function Run($cmd) { Write-Host "   $cmd" -ForegroundColor DarkGray; Invoke-Expression $cmd; if ($LASTEXITCODE -ne 0) { throw "Failed: $cmd" } }

foreach ($c in "flutter", "firebase", "flutterfire", "git") {
  if (-not (Get-Command $c -ErrorAction SilentlyContinue)) { throw "'$c' is not installed - see README.md, section: new shop" }
}
Set-Location (Split-Path $PSScriptRoot -Parent)

if (-not (Test-Path "android")) {
  Step "Adding the Android / Windows project folders (first time only)"
  Run "flutter create . --platforms=android,windows --org com.ghino --project-name ghino"
}
if (-not (Test-Path "android/key.properties")) {
  throw "The release key isn't set up yet. Run once: powershell -ExecutionPolicy Bypass -File tool\setup_signing.ps1"
}

Step "Creating the Firebase project $ProjectId"
Run "firebase projects:create $ProjectId --display-name `"Ghino $ProjectId`""
Run "firebase firestore:databases:create `"(default)`" --location $Location --project $ProjectId"
Run "firebase deploy --only firestore:rules --project $ProjectId"

Step "Turn on Email/Password sign-in (one click in the browser)"
Start-Process "https://console.firebase.google.com/project/$ProjectId/authentication/providers"
Read-Host "In the page that opened: Get started -> Email/Password -> Enable -> Save. Then press Enter here"

Step "Connecting the app to the shop's project"
Run "flutterfire configure --project=$ProjectId --platforms=android,windows --yes"

Step "Setting the app name on the phone"
$label = -join [char[]](0x063A, 0x064A, 0x0646, 0x0648)   # the product name, written as code points so the script's encoding can't break it
$manifest = "android/app/src/main/AndroidManifest.xml"
$xml = [IO.File]::ReadAllText((Resolve-Path $manifest))
$xml = $xml -replace 'android:label="[^"]*"', "android:label=`"$label`""
[IO.File]::WriteAllText((Resolve-Path $manifest), $xml, (New-Object Text.UTF8Encoding $false))

Step "Building"
Run "flutter pub get"
Run "flutter build apk --release"
Run "flutter build windows --release"

$out = "dist/$ProjectId"
New-Item -ItemType Directory -Force $out | Out-Null
Copy-Item "build/app/outputs/flutter-apk/app-release.apk" "$out/ghino-$ProjectId.apk" -Force
Compress-Archive -Path "build/windows/x64/runner/Release/*" -DestinationPath "$out/ghino-$ProjectId-windows.zip" -Force

Step "Putting the placeholder keys back, so the next shop starts clean"
git checkout -- lib/firebase_options.dart 2>$null
Remove-Item "android/app/google-services.json" -ErrorAction SilentlyContinue

Write-Host "`nDone. Give the shop the two files in $out :" -ForegroundColor Green
Write-Host "  ghino-$ProjectId.apk          -> install on the owner's phone"
Write-Host "  ghino-$ProjectId-windows.zip  -> unzip on the shop computer and run ghino.exe"
Write-Host "Firebase project: https://console.firebase.google.com/project/$ProjectId"
