#!/bin/bash
# Повний прогін усіх груп у безпечному порядку, з поверненням згод між групами.
#   bash run_all.sh                     -> основний + signup + consent (з поверненням згод) + destructive у кінці
#                                          (Forgot password і PRV-05 Revoke Kids policy: дані акаунта
#                                          видаляються за 24 год)
#   bash run_all.sh --no-destructive    -> те саме, але без destructive
# Звіти: reports/<дата>/<група>.xml, підсумок у кінці. Скриншоти/логи: ~/.maestro/tests/<дата>/
cd "$(dirname "$0")"
MDEV=(); [ -n "$QA_PHONE" ] && adb devices 2>/dev/null | grep -q "^$QA_PHONE[[:space:]]*device" && MDEV=(--device "$QA_PHONE")
WITH_DESTRUCTIVE=1
for a in "$@"; do
  case "$a" in
    --no-destructive) WITH_DESTRUCTIVE=0 ;;
    --with-destructive) WITH_DESTRUCTIVE=1 ;;
    *) echo "Невідомий параметр: $a"; exit 1 ;;
  esac
done

STAMP=$(date +%Y-%m-%d_%H%M)
OUT="reports/$STAMP"; mkdir -p "$OUT"

check_device() {
  command -v adb >/dev/null 2>&1 || return 0   # adb не в PATH — перевірку пропускаємо
  if ! adb devices | grep -q "device$"; then
    echo "!!! Телефон не підключений (adb devices порожній). Зупиняю прогін на кроці: $1"
    summary; exit 1
  fi
  # з вимкненим Bluetooth мок-пристрій не пейриться — ~35 тестів падають на пейрингу
  if [ "$(adb shell settings get global bluetooth_on 2>/dev/null | tr -d '\r')" = "0" ]; then
    echo "!!! На телефоні вимкнений Bluetooth. Увімкни його і запусти знову. Зупиняю прогін на кроці: $1"
    summary; exit 1
  fi
}

run_group() {   # $1 = назва групи для звіту, $2 = аргумент для run.sh (порожній = основний прогін)
  check_device "$1"
  echo ""
  echo "================ $1  ($(date +%H:%M)) ================"
  REPORT="$OUT/$1.xml" bash run.sh $2
}

restore() {
  check_device "restore-consents ($1)"
  echo ""
  echo "---------------- повертаю згоди ($1) ----------------"
  REPORT="$OUT/restore_$1.xml" bash run.sh restore-consents
}

summary() {
  echo ""
  echo "================ ПІДСУМОК ($STAMP) ================"
  for f in "$OUT"/*.xml; do
    [ -f "$f" ] || continue
    t=$(grep -o 'tests="[0-9]*"' "$f" | head -1 | grep -o '[0-9]*')
    fl=$(grep -o 'failures="[0-9]*"' "$f" | head -1 | grep -o '[0-9]*')
    printf "  %-28s тестів: %-4s впало: %s\n" "$(basename "$f" .xml)" "${t:-?}" "${fl:-?}"
  done
  echo "Звіти: $OUT"
}

# 0. перевірки
echo "Акаунт: ${QA_EMAIL:-<не задано>}"
if [ -z "$QA_EMAIL" ] || [ -z "$QA_PASSWORD" ] || [ -z "$QA_MAIL_PASSWORD" ] || [ -z "$QA_NEW_PASSWORD" ]; then
  echo "QA_EMAIL / QA_PASSWORD / QA_MAIL_PASSWORD / QA_NEW_PASSWORD не задані (див. README)"; exit 1
fi
check_device "старт"
if [ "$WITH_DESTRUCTIVE" = 1 ]; then
  echo "У кінці буде destructive: Revoke Kids policy на цьому акаунті (дані видаляються за 24 год)."
  echo "Щоб пропустити — Ctrl+C зараз і запусти: bash run_all.sh --no-destructive"
  sleep 10
fi

# 1. чистий старт: усі згоди увімкнені
restore "start"
# 2. основний прогін
run_group "1_main" ""
# 3. реєстрації нових акаунтів (основний акаунт не чіпають)
run_group "2_signup" "signup"
# 4. зміни згод, потім обов'язково повертаємо
run_group "3_consent" "consent"
restore "after_consent"
# 5. destructive — в останню чергу (за бажанням)
if [ "$WITH_DESTRUCTIVE" = 1 ]; then
  echo "УВАГА: destructive змінює пароль і відкликає Kids policy (дані видаляються за 24 год)."
  run_group "4_destructive" "destructive"
  check_device "PRV-05"
  maestro "${MDEV[@]}" test -e APP_ID="$QA_APP_ID" -e MOCK_DEVICE="$QA_MOCK_DEVICE" -e MOCK_DEVICE_2="$QA_MOCK_DEVICE_2" -e EMAIL="$QA_EMAIL" -e PASSWORD="$QA_PASSWORD" -e AVATAR="$QA_AVATAR" \
    -e MAIL_PASSWORD="$QA_MAIL_PASSWORD" -e NEW_ACCOUNT_PASSWORD="$QA_NEW_PASSWORD" --format junit --output "$OUT/5_PRV-05.xml" flows/14_privacy_consent/PRV-05_revoke_kids_policy.yaml
fi

summary
