# Ghino - create the ONE release key that signs the Android app for every shop, and tell Gradle to use it.
#
#   powershell -ExecutionPolicy Bypass -File tool\setup_signing.ps1
#
# Run once, after `flutter create` has added the android folder. Keep the key file AND its password safe
# (copy them to a USB stick / Google Drive): without them no shop can ever install an update over
# the version it has - they would have to uninstall and start over.
param([string]$KeyDir = "$env:USERPROFILE\ghino-keys")
$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)
if (-not (Test-Path "android/app")) {
  throw "No android folder yet. Run first: flutter create . --platforms=android,windows --org com.ghino --project-name ghino"
}

# keytool ships with Java; Android Studio carries its own copy
$candidates = @(
  "$env:JAVA_HOME\bin\keytool.exe",
  "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe",
  "$env:ProgramFiles\Android\Android Studio\jre\bin\keytool.exe",
  "$env:LOCALAPPDATA\Programs\Android Studio\jbr\bin\keytool.exe"
)
$keytool = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $keytool) { $keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source }
if (-not $keytool) { throw "keytool not found. Install Android Studio, or set JAVA_HOME to a JDK." }

$jks = Join-Path $KeyDir "ghino-release.jks"
if (Test-Path $jks) {
  Write-Host "The key already exists: $jks" -ForegroundColor Yellow
  $pass = Read-Host "Type its password"
} else {
  New-Item -ItemType Directory -Force $KeyDir | Out-Null
  do { $pass = Read-Host "Choose a password for the key (at least 6 characters, write it down)" } while ($pass.Length -lt 6)
  & $keytool -genkeypair -v -keystore $jks -keyalg RSA -keysize 2048 -validity 10000 -alias ghino `
      -storepass $pass -keypass $pass -dname "CN=Ghino, O=Ghino, C=EG"
  if ($LASTEXITCODE -ne 0) { throw "keytool failed" }
}

# android/key.properties holds the path and password; it is in .gitignore and never leaves this computer
$store = $jks -replace '\\', '/'
[IO.File]::WriteAllText((Join-Path (Get-Location) "android/key.properties"),
  "storePassword=$pass`nkeyPassword=$pass`nkeyAlias=ghino`nstoreFile=$store`n")

$utf8 = New-Object Text.UTF8Encoding $false
$kts = "android/app/build.gradle.kts"
$groovy = "android/app/build.gradle"
if (Test-Path $kts) {
  $path = (Resolve-Path $kts).Path
  $g = [IO.File]::ReadAllText($path)
  if ($g -notmatch "key\.properties") {
    $imports = @'
import java.io.FileInputStream
import java.util.Properties

'@
    $load = @'
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) load(FileInputStream(f))
}

android {
    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = file(keystoreProperties["storeFile"] as String)
            storePassword = keystoreProperties["storePassword"] as String
        }
    }
'@
    $g = $imports + $g
    $g = ([regex]'android\s*\{').Replace($g, $load, 1)
    $g = $g -replace 'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)', 'signingConfig = signingConfigs.getByName("release")'
    [IO.File]::WriteAllText($path, $g, $utf8)
  }
} elseif (Test-Path $groovy) {
  $path = (Resolve-Path $groovy).Path
  $g = [IO.File]::ReadAllText($path)
  if ($g -notmatch "key\.properties") {
    $load = @'
def keystoreProperties = new Properties()
def keystorePropertiesFile = rootProject.file('key.properties')
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
}

android {
    signingConfigs {
        release {
            keyAlias keystoreProperties['keyAlias']
            keyPassword keystoreProperties['keyPassword']
            storeFile keystoreProperties['storeFile'] ? file(keystoreProperties['storeFile']) : null
            storePassword keystoreProperties['storePassword']
        }
    }
'@
    $g = ([regex]'android\s*\{').Replace($g, $load, 1)
    $g = $g -replace 'signingConfig\s*=?\s*signingConfigs\.debug', 'signingConfig signingConfigs.release'
    [IO.File]::WriteAllText($path, $g, $utf8)
  }
} else {
  throw "Can't find android/app/build.gradle(.kts)"
}

Write-Host "`nDone. Every release APK is now signed with $jks" -ForegroundColor Green
Write-Host "BACK UP that file and its password now - you need both for every future update."
