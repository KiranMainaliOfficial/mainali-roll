#!/bin/sh
# Generates the native android/ + ios/ shells around the hand-written Dart code.
set -e
cp -r lib /tmp/mainali_lib_backup; cp pubspec.yaml /tmp/mainali_pubspec_backup; cp -r assets /tmp/mainali_assets_backup 2>/dev/null || true
flutter create --platforms=android,ios --project-name torlink_mobile --org dev.bairon.torlink .
cp -r /tmp/mainali_lib_backup/. lib/; cp /tmp/mainali_pubspec_backup pubspec.yaml
cp -r /tmp/mainali_assets_backup/. assets/ 2>/dev/null || true
# App display name: MAINALI -ROLL
sed -i 's/android:label="[^"]*"/android:label="MAINALI -ROLL"/' android/app/src/main/AndroidManifest.xml
grep -q 'android.permission.INTERNET' android/app/src/main/AndroidManifest.xml || sed -i 's/<application/<uses-permission android:name="android.permission.INTERNET"\/>\n    <application/' android/app/src/main/AndroidManifest.xml
# Nothing-style dot-matrix icon (assets/icon/app_icon.png) -> all mipmap / AppIcon sizes
flutter pub get
dart run flutter_launcher_icons
echo "Ready:  flutter run        (or: flutter build apk --release)"
