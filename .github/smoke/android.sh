#!/usr/bin/env bash
set -euo pipefail

apk=app/build/app/outputs/flutter-apk/app-debug.apk
test "$(adb shell getprop ro.build.version.sdk | tr -d '\r')" = 29
adb install "$apk"
adb shell am start -W -n com.example.atlas/.MainActivity
for attempt in 1 2 3; do
  adb shell uiautomator dump /sdcard/atlas-smoke.xml >/dev/null
  if adb shell cat /sdcard/atlas-smoke.xml | grep -Eq 'ATLAS|Empezar|Apariencia'; then
    adb shell pidof com.example.atlas >/dev/null
    exit 0
  fi
  sleep 2
done
echo 'The initial screen was not visible on Android API 29.' >&2
exit 1
