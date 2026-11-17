#!/bin/bash
# Запуск e2e-тестів Maestro.
#   ./run.sh                 -> усе, крім наборів, які створюють/видаляють акаунти або змінюють згоди
#   ./run.sh smoke           -> швидкий набір
#   ./run.sh <тег>           -> один набір: auth, devices, zones, guardians, chat, activity, profile,
#                               notifications, help, privacy, reports, offline, permissions ...
#   ./run.sh <ID чекліста>   -> один пункт, напр. ZON-05
#   ./run.sh signup          -> повна реєстрація нового акаунта з видаленням
#   ./run.sh own-account     -> PRF-11a/b: створити окремий акаунт і видалити його
#   ./run.sh consent         -> вимкнення/увімкнення згод (змінюють стан основного акаунта)
#   ./run.sh destructive     -> зміна пароля, Revoke Kids policy (дані акаунта видаляються за 24 год)
#   ./run.sh restore-consents -> повернути всі згоди через лист (потрібен QA_MAIL_PASSWORD)
#   (власник + гардіан на двох пристроях — окремо: bash subscription_regression.sh)
#
# Змінні оточення (див. README):
#   QA_EMAIL, QA_PASSWORD, QA_AVATAR  — основний тестовий акаунт
#   QA_MAIL_PASSWORD                  — пароль скриньки mail.tm (для тестів з поштою)
#   QA_NEW_PASSWORD                   — пароль для нових акаунтів, які створюють тести
#   QA_APP_ID                         — package name застосунку
#   QA_MOCK_DEVICE, QA_MOCK_DEVICE_2  — імена мок-браслетів у тестовій збірці
#   QA_PHONE                          — (необов'язково) серійний номер пристрою з adb devices
cd "$(dirname "$0")"
echo "Акаунт для тестів: QA_EMAIL=${QA_EMAIL:-<не задано>}"
if [ -z "$QA_EMAIL" ] || [ -z "$QA_PASSWORD" ]; then echo "QA_EMAIL / QA_PASSWORD не задані (див. README → Змінні оточення)"; exit 1; fi
if [ -z "$QA_APP_ID" ] || [ -z "$QA_MOCK_DEVICE" ]; then echo "QA_APP_ID / QA_MOCK_DEVICE не задані (див. README)"; exit 1; fi
if [ -z "$QA_NEW_PASSWORD" ]; then echo "QA_NEW_PASSWORD не заданий (пароль для акаунтів, які створюють тести)"; exit 1; fi

ARGS=()
EXCL="setup,signup,own-account,destructive-own-account,consent,destructive,restore-consents,sub-guardian"
if [ -n "$1" ]; then
  ARGS+=("--include-tags=$1")
  # якщо явно попросили виключений тег — не виключаємо його
  EXCL=$(echo "$EXCL" | tr ',' '\n' | grep -v -x "$1" | paste -sd, -)
fi
case "$1" in
  own-account) EXCL=$(echo "$EXCL" | tr ',' '\n' | grep -v -x 'destructive-own-account' | paste -sd, -) ;;
  restore-consents) EXCL="" ;;
esac
[ -z "$QA_MAIL_PASSWORD" ] && EXCL="${EXCL:+$EXCL,}mailbox"
[ -n "$EXCL" ] && ARGS+=("--exclude-tags=$EXCL")

# якщо підключено кілька пристроїв — явно вибираємо QA_PHONE
MDEV=()
[ -n "$QA_PHONE" ] && adb devices 2>/dev/null | grep -q "^$QA_PHONE[[:space:]]*device" && MDEV=(--device "$QA_PHONE")

maestro "${MDEV[@]}" test "${ARGS[@]}" \
  -e APP_ID="$QA_APP_ID" \
  -e MOCK_DEVICE="$QA_MOCK_DEVICE" \
  -e MOCK_DEVICE_2="$QA_MOCK_DEVICE_2" \
  -e EMAIL="$QA_EMAIL" \
  -e PASSWORD="$QA_PASSWORD" \
  -e AVATAR="$QA_AVATAR" \
  -e MAIL_PASSWORD="$QA_MAIL_PASSWORD" \
  -e NEW_ACCOUNT_PASSWORD="$QA_NEW_PASSWORD" \
  --format junit --output "${REPORT:-report.xml}" \
  .
