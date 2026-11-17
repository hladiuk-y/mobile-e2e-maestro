#!/bin/bash
# Android-емулятор для ролі ГАРДІАНА в тестах підписок (flows/20_sub_guardians).
#   bash scripts/guardian_emulator.sh setup     # один раз: завантажити образ Google Play і створити AVD qa_guardian
#   bash scripts/guardian_emulator.sh start     # запустити емулятор і дочекатися завантаження
#   bash scripts/guardian_emulator.sh install   # поставити на емулятор ту саму версію застосунку, що на телефоні
#   bash scripts/guardian_emulator.sh install ~/Downloads/app.apk   # або з файлу
#   bash scripts/guardian_emulator.sh stop
# Телефон: QA_PHONE (серійний номер з adb devices)
set -e
APP_ID="${QA_APP_ID:?Задай QA_APP_ID (package name застосунку)}"
AVD=qa_guardian
API=34
PHONE="$QA_PHONE"
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
[ -d "$SDK" ] || { echo "Не знайдено Android SDK у $SDK. Відкрий Android Studio → Settings → Android SDK і подивись шлях, потім: export ANDROID_HOME=<шлях>"; exit 1; }
CMD="$SDK/cmdline-tools/latest/bin"
EMU_BIN="$SDK/emulator/emulator"
case "$(uname -m)" in arm64|aarch64) ABI=arm64-v8a ;; *) ABI=x86_64 ;; esac
IMG="system-images;android-$API;google_apis_playstore;$ABI"

emu_serial() { adb devices | awk '/^emulator-[0-9]+[[:space:]]+device/{print $1; exit}'; }

case "${1:-}" in
  setup)
    if [ ! -x "$CMD/sdkmanager" ]; then
      echo "Немає Android SDK Command-line Tools."
      echo "Android Studio → Settings → Languages & Frameworks → Android SDK → вкладка SDK Tools →"
      echo "постав галочку «Android SDK Command-line Tools (latest)» → Apply. Потім запусти setup ще раз."
      exit 1
    fi
    echo "Образ: $IMG"
    yes | "$CMD/sdkmanager" --licenses >/dev/null || true
    "$CMD/sdkmanager" "platform-tools" "emulator" "$IMG"
    if "$CMD/avdmanager" list avd -c | grep -qx "$AVD"; then
      echo "AVD $AVD уже існує"
    else
      echo "no" | "$CMD/avdmanager" create avd -n "$AVD" -k "$IMG" -d pixel_6
    fi
    echo "Готово. Далі: bash scripts/guardian_emulator.sh start"
    ;;
  start)
    if [ -n "$(emu_serial)" ]; then echo "Емулятор уже працює: $(emu_serial)"; exit 0; fi
    echo "Запускаю $AVD ..."
    nohup "$EMU_BIN" -avd "$AVD" -no-snapshot-save -no-boot-anim >/tmp/qa_guardian_emulator.log 2>&1 &
    for i in $(seq 1 90); do
      S=$(emu_serial)
      if [ -n "$S" ] && [ "$(adb -s "$S" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; then
        echo "Емулятор готовий: $S"; exit 0
      fi
      sleep 4
    done
    echo "Емулятор не завантажився за 6 хв. Лог: /tmp/qa_guardian_emulator.log"; exit 1
    ;;
  install)
    S=$(emu_serial); [ -n "$S" ] || { echo "Спершу: bash scripts/guardian_emulator.sh start"; exit 1; }
    if [ -n "${2:-}" ]; then
      adb -s "$S" install -r "$2"
    else
      adb devices | grep -q "^$PHONE[[:space:]]*device" || { echo "Телефон $PHONE не підключений (або задай QA_PHONE)"; exit 1; }
      TMP=$(mktemp -d)
      for p in $(adb -s "$PHONE" shell pm path "$APP_ID" | tr -d '\r' | sed 's/^package://'); do
        adb -s "$PHONE" pull "$p" "$TMP/" >/dev/null
      done
      N=$(ls "$TMP"/*.apk 2>/dev/null | wc -l | tr -d ' ')
      [ "$N" -gt 0 ] || { echo "На телефоні не знайдено "$APP_ID""; exit 1; }
      echo "Ставлю на $S застосунок з телефона ($N файлів)"
      if [ "$N" -eq 1 ]; then adb -s "$S" install -r "$TMP"/*.apk; else adb -s "$S" install-multiple -r "$TMP"/*.apk; fi
      rm -rf "$TMP"
    fi
    echo "Версія на емуляторі: $(adb -s "$S" shell dumpsys package "$APP_ID" | grep -m1 versionName | tr -d ' \r')"
    ;;
  stop)
    S=$(emu_serial); [ -n "$S" ] && adb -s "$S" emu kill && echo "Зупинено $S" || echo "Емулятор не запущений"
    ;;
  *)
    sed -n 2,9p "$0"; exit 1 ;;
esac
