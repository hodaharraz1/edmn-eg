#!/usr/bin/env bash
# The Android purchase tour on a booted emulator (native-ci.yml, android-tour job): installs the debug app built with
# -PazmnApiFlavor=local and its instrumented tests, runs LocalPurchaseTourTest, and pulls its screenshots and notes into
# $1 whatever the result. The server it talks to (10.0.2.2:3000 from the emulator) is started first by
# scripts/native/tour-server.sh. Not Gradle's connectedAndroidTest: that uninstalls the app when the run ends, and the
# screenshots live in the app's own external files folder.
set -uo pipefail

OUT="${1:?usage: android-tour-run.sh <output dir>}"
APP_ID=com.edmneg.edmn_customer
mkdir -p "$OUT"
cd "$(dirname "$0")/../../native/android"

app=$(find app/customer/build/outputs/apk/debug -name '*.apk' | head -1)
tests=$(find app/customer/build/outputs/apk/androidTest/debug -name '*.apk' | head -1)
test -n "$app" && test -n "$tests" || { echo "android-tour: the debug or androidTest APK is missing"; exit 1; }

# A root shell reads the app's external files folder on every image version.
adb root >/dev/null 2>&1 || true
adb wait-for-device
# The tour server's image links are https://localhost:3000/media/... (tour-server.sh, TOUR_MEDIA_TLS=1). The emulator's
# localhost is mapped to the machine's, and the run's own certificate authority goes into the emulator's user store
# (named by its old-style subject hash, as Android expects), which only the debug build's localhost entry trusts.
CA="${TOUR_CA:-${RUNNER_TEMP:-/tmp}/edmn-tour/tour-ca.pem}"
adb reverse tcp:3000 tcp:3000 || echo "android-tour: adb reverse failed; product images will not load"
if [ -f "$CA" ]; then
  hash=$(openssl x509 -subject_hash_old -noout -in "$CA")
  adb shell mkdir -p /data/misc/user/0/cacerts-added
  adb push "$CA" "/data/misc/user/0/cacerts-added/$hash.0" >/dev/null
  adb shell "chown system:system /data/misc/user/0/cacerts-added/$hash.0; chmod 644 /data/misc/user/0/cacerts-added/$hash.0" || true
else
  echo "android-tour: no tour CA at $CA; product images will not load"
fi
adb install -r -t "$app"
adb install -r -t "$tests"
adb logcat -c || true
# The emulator's own launcher hung under the tour's load and its "isn't responding" dialog covered the app in the
# screenshots (run 52276906085): system error dialogs are hidden for the run.
adb shell settings put global hide_error_dialogs 1 || true
# It still showed "Pixel Launcher isn't responding" over every screenshot in run 52739866668. The tests start the app
# themselves and never go home, so the launcher is switched off for the run (the emulator is thrown away after it).
adb shell pm disable-user --user 0 com.google.android.apps.nexuslauncher >/dev/null 2>&1 || true
# The app's refused calls (method, path, status, problem code) go to logcat for this run only.
adb shell setprop log.tag.AzmnHttp DEBUG || true

adb shell am instrument -w -r \
  -e class eg.edmn.azmn.customer.LocalPurchaseTourTest \
  "$APP_ID.test/androidx.test.runner.AndroidJUnitRunner" | tee "$OUT/instrument.txt"

adb logcat -d -s AzmnTour:I AzmnScreens:I TestRunner:I AndroidRuntime:E AzmnHttp:D AzmnImage:W > "$OUT/logcat.txt" 2>&1 || true
adb pull "/sdcard/Android/data/$APP_ID/files/tour" "$OUT/" >/dev/null 2>&1 \
  || adb pull "/storage/emulated/0/Android/data/$APP_ID/files/tour" "$OUT/" >/dev/null 2>&1 \
  || echo "android-tour: no screenshots pulled"
ls "$OUT/tour" 2>/dev/null | head -60

# The signed-out screens in Arabic and then English (ScreensTourTest), so the two languages can be compared screen by
# screen. It changes no data, so it runs after the purchase whatever the purchase's result. The purchase left a buyer
# signed in, so the app's data is cleared first (its screenshots were pulled above).
adb shell pm clear "$APP_ID" >/dev/null || true
adb shell am instrument -w -r \
  -e class eg.edmn.azmn.customer.ScreensTourTest \
  "$APP_ID.test/androidx.test.runner.AndroidJUnitRunner" | tee "$OUT/instrument-screens.txt"
adb pull "/sdcard/Android/data/$APP_ID/files/tour-screens" "$OUT/" >/dev/null 2>&1 \
  || adb pull "/storage/emulated/0/Android/data/$APP_ID/files/tour-screens" "$OUT/" >/dev/null 2>&1 \
  || echo "android-tour: no language screenshots pulled"
ls "$OUT/tour-screens" 2>/dev/null | head -60
adb logcat -d -s AzmnScreens:I TestRunner:I AndroidRuntime:E AzmnHttp:D AzmnImage:W > "$OUT/logcat-screens.txt" 2>&1 || true

grep -q "^OK (1 test)" "$OUT/instrument.txt" && grep -q "^OK (2 tests)" "$OUT/instrument-screens.txt"
