# MAINALI -ROLL bootstrap for Windows (PowerShell) - v3
# Run this INSIDE the unzipped torlink-mobile folder.
# It does 6 things, in order:
#   0. Checks Flutter is installed (stops here with a plain message if not)
#   1. Backs up your hand-written code (lib, pubspec.yaml, assets) to TEMP.
#      Any backup left by an earlier run is deleted first, so running this
#      script a second time cannot nest the backup inside itself.
#   2. Lets "flutter create" generate the android/ and ios/ shells
#   3. Puts your code back (flutter create can refresh template files)
#      and CHECKS the real Torlink code came back, not the template app
#   4. Sets the Android app name to "MAINALI -ROLL" and adds the INTERNET permission
#   5. Downloads the packages and generates the dot-matrix app icon sizes

$ErrorActionPreference = "Stop"

Write-Host "Step 0 of 5: checking Flutter is installed ..."
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw "Flutter was not found on PATH. Close this window, open a NEW PowerShell window and run 'flutter doctor'. If that also fails, Flutter is not installed for this user - reinstall it, then run this script again."
}

Write-Host "Step 1 of 5: backing up lib, pubspec.yaml, assets ..."
$libBackup = "$env:TEMP\mainali_lib_backup"
$pubBackup = "$env:TEMP\mainali_pubspec_backup.yaml"
$assetsBackup = "$env:TEMP\mainali_assets_backup"
foreach ($p in @($libBackup, $assetsBackup)) { if (Test-Path $p) { Remove-Item -Recurse -Force $p } }
if (Test-Path $pubBackup) { Remove-Item -Force $pubBackup }
Copy-Item -Recurse -Force lib $libBackup
Copy-Item -Force pubspec.yaml $pubBackup
if (Test-Path assets) { Copy-Item -Recurse -Force assets $assetsBackup }

Write-Host "Step 2 of 5: generating android/ and ios/ shells (flutter create) ..."
flutter create --platforms=android,ios --project-name torlink_mobile --org dev.bairon.torlink .
if ($LASTEXITCODE -ne 0) { throw "flutter create failed (exit code $LASTEXITCODE). Your code is still safe in the TEMP backup. Paste the red text above and I will fix it - do not run the next steps yet." }

Write-Host "Step 3 of 5: restoring your code over the templates ..."
Copy-Item -Recurse -Force "$libBackup\*" lib
Copy-Item -Force $pubBackup pubspec.yaml
if (Test-Path $assetsBackup) { Copy-Item -Recurse -Force "$assetsBackup\*" assets }
if (-not (Select-String -Quiet -Pattern "TorlinkApp" -Path "lib\main.dart")) {
    throw "Restore check FAILED: lib\main.dart does not contain the Torlink code (it looks like the Flutter template app). Stop here and paste this message - do NOT run flutter run yet."
}
Write-Host "Restore check passed: lib\main.dart is the Torlink code."

Write-Host "Step 4 of 5: setting app name and INTERNET permission ..."
$manifest = "android\app\src\main\AndroidManifest.xml"
$xml = [IO.File]::ReadAllText((Resolve-Path $manifest))
$xml = $xml -replace 'android:label="[^"]*"', 'android:label="MAINALI -ROLL"'
if ($xml -notmatch 'android.permission.INTERNET') {
    $perm = '<uses-permission android:name="android.permission.INTERNET"/>' + "`n    " + '<application'
    $xml = $xml -replace '<application', $perm
}
[IO.File]::WriteAllText((Resolve-Path $manifest), $xml, (New-Object Text.UTF8Encoding $false))
if (-not (Select-String -Quiet -Pattern "MAINALI -ROLL" -Path $manifest)) {
    throw "App-name check FAILED: the Android manifest does not say MAINALI -ROLL. Stop here and paste this message."
}
Write-Host "App-name check passed: the manifest says MAINALI -ROLL."

Write-Host "Step 5 of 5: packages + dot-matrix icon ..."
flutter pub get
if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed (exit code $LASTEXITCODE). Paste the red text above and I will fix it." }
dart run flutter_launcher_icons
if ($LASTEXITCODE -ne 0) { throw "Icon generation failed (exit code $LASTEXITCODE). The app itself is still fine - paste the red text above and I will fix it." }

Write-Host ""
Write-Host "DONE. Next commands:"
Write-Host "  flutter analyze"
Write-Host "  flutter test"
Write-Host "  flutter run"
