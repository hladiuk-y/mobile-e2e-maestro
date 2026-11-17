#!/bin/bash
# E2E: підписки і гардіани + ліміти зон на Basic, на ДВОХ пристроях:
#   власник — телефон (QA_PHONE — серійний номер з adb devices), акаунт QA_EMAIL на Basic;
#   гардіан — Android-емулятор (bash scripts/guardian_emulator.sh start), щоразу новий акаунт mail.tm.
#
#   bash subscription_regression.sh                 # SG-00..06 + BL-01/02
#   bash subscription_regression.sh --with-expired  # + SG-07/08: у кінці попросить скасувати підписку в Play Store
#   bash subscription_regression.sh --only-limits   # лише BL-01/02 на телефоні
#   bash subscription_regression.sh --one-device    # гардіан на ТОМУ Ж телефоні (тести самі перелогінюються)
#     (якщо другий пристрій недоступний)
#
# Кожен сценарій — кілька кроків на різних пристроях; якщо крок упав, решта кроків ЦЬОГО сценарію пропускається.
cd "$(dirname "$0")"
WITH_EXPIRED=0; ONLY_LIMITS=0; ONE_DEVICE=0
for a in "$@"; do case "$a" in --with-expired) WITH_EXPIRED=1 ;; --only-limits) ONLY_LIMITS=1 ;; --one-device) ONE_DEVICE=1 ;; *) echo "Невідомий параметр $a"; exit 1 ;; esac; done

PHONE="$QA_PHONE"
G_PASSWORD="$QA_NEW_PASSWORD"
if [ -z "$QA_APP_ID" ] || [ -z "$QA_MOCK_DEVICE" ]; then echo "Задай QA_APP_ID / QA_MOCK_DEVICE (див. README)"; exit 1; fi
APP_ID="$QA_APP_ID"
if [ -z "$QA_EMAIL" ] || [ -z "$QA_PASSWORD" ] || [ -z "$QA_NEW_PASSWORD" ] || [ -z "$QA_PHONE" ]; then echo "Задай QA_EMAIL / QA_PASSWORD / QA_NEW_PASSWORD / QA_PHONE (див. README)"; exit 1; fi
adb devices | grep -q "^$PHONE[[:space:]]*device" || { echo "Телефон $PHONE не підключений (adb devices)"; exit 1; }
if [ "$(adb -s "$PHONE" shell settings get global bluetooth_on 2>/dev/null | tr -d '\r')" = "0" ]; then echo "Увімкни Bluetooth на телефоні"; exit 1; fi
EMU=$(adb devices | awk '/^emulator-[0-9]+[[:space:]]+device/{print $1; exit}')
[ $ONE_DEVICE = 1 ] && EMU="$PHONE"
if [ $ONLY_LIMITS = 0 ] && [ $ONE_DEVICE = 0 ]; then
  [ -n "$EMU" ] || { echo "Емулятор гардіана не запущений: bash scripts/guardian_emulator.sh start"; exit 1; }
  adb -s "$EMU" shell pm list packages | grep -q "$APP_ID" || { echo "На емуляторі немає застосунку: bash scripts/guardian_emulator.sh install"; exit 1; }
  echo "Версія телефон:  $(adb -s "$PHONE" shell dumpsys package "$APP_ID" | grep -m1 versionName | tr -d ' \r')"
  echo "Версія емулятор: $(adb -s "$EMU" shell dumpsys package "$APP_ID" | grep -m1 versionName | tr -d ' \r')"
fi

OUT="reports/subscription_$(date +%Y-%m-%d_%H%M)"; mkdir -p "$OUT"
LOG="$OUT/summary.txt"; : > "$LOG"
echo "Власник: $QA_EMAIL (телефон $PHONE)   Гардіан: $( [ $ONE_DEVICE = 1 ] && echo "той самий телефон" || echo "емулятор ${EMU:-—}")" | tee -a "$LOG"

# $1 = owner|guardian, $2 = файл тесту, далі -e ...
run() {
  local who="$1" f="$2"; shift 2
  local dev="$PHONE"; [ "$who" = guardian ] && dev="$EMU"
  local name; name=$(basename "$f" .yaml)
  echo ""; echo "──── $name  [$who]  $(date +%H:%M)"
  if maestro --device "$dev" test -e APP_ID="$QA_APP_ID" -e MOCK_DEVICE="$QA_MOCK_DEVICE" -e MOCK_DEVICE_2="$QA_MOCK_DEVICE_2" "$@" --format junit --output "$OUT/$name.xml" "flows/20_sub_guardians/$f"; then
    echo "PASS  $name" | tee -a "$LOG"; return 0
  else
    echo "FAIL  $name" | tee -a "$LOG"; return 1
  fi
}
owner()    { run owner "$1" -e EMAIL="$QA_EMAIL" -e PASSWORD="$QA_PASSWORD" -e AVATAR="$QA_AVATAR" -e MAIL_PASSWORD="$QA_MAIL_PASSWORD" -e NEW_ACCOUNT_PASSWORD="$QA_NEW_PASSWORD" -e G_EMAIL="$G_EMAIL"; }
guardian() { run guardian "$1" -e EMAIL="$G_EMAIL" -e G_EMAIL="$G_EMAIL" -e PASSWORD="$G_PASSWORD" -e G_MAIL_PASSWORD="$G_MAIL_PASSWORD" -e NEW_ACCOUNT_PASSWORD="$G_PASSWORD" -e AVATAR="GU"; }
skip()     { echo "SKIP  $1 (попередній крок упав)" | tee -a "$LOG"; }
new_guardian() {
  read -r G_EMAIL G_MAIL_PASSWORD < <(bash scripts/new_mailbox.sh) || true
  [ -n "$G_EMAIL" ] || { echo "Не вдалося створити скриньку mail.tm" | tee -a "$LOG"; return 1; }
  echo "Гардіан $1: $G_EMAIL  (пароль застосунку $G_PASSWORD, скринька $G_MAIL_PASSWORD)" | tee -a "$LOG"
}

if [ $ONLY_LIMITS = 0 ]; then
  owner SG-00_owner_prepare.yaml || { echo "Підготовка власника не вдалася — зупиняю"; cat "$LOG"; exit 1; }

  # Гардіан A: запрошення -> реєстрація -> Accept -> власник бачить гардіана -> (пізніше) прострочка
  if new_guardian A; then
    G_A="$G_EMAIL"; G_A_MAIL="$G_MAIL_PASSWORD"
    owner SG-01_owner_invite.yaml \
    && guardian SG-01_guardian_signup_sees_invite.yaml \
    && guardian SG-02_guardian_accept.yaml \
    && owner SG-03_owner_sees_guardian.yaml \
    || skip "решта сценарію гардіана A"
  fi

  # Гардіан B: запрошення -> реєстрація -> Decline -> пейвол з Back
  if new_guardian B; then
    owner SG-01_owner_invite.yaml \
    && guardian SG-01_guardian_signup_sees_invite.yaml \
    && guardian SG-05_guardian_decline_paywall.yaml \
    || skip "решта сценарію гардіана B"
  fi

  # Гардіан C: запрошення -> реєстрація -> Accept -> сам виходить з браслета -> пейвол з Back
  if new_guardian C; then
    owner SG-01_owner_invite.yaml \
    && guardian SG-01_guardian_signup_sees_invite.yaml \
    && guardian SG-02_guardian_accept.yaml \
    && guardian SG-06_guardian_leave_paywall.yaml \
    || skip "решта сценарію гардіана C"
  fi
fi

# Ліміти зон на Basic (телефон)
owner BL-01-02_zone_limits.yaml

if [ $WITH_EXPIRED = 1 ] && [ $ONLY_LIMITS = 0 ] && [ -n "$G_A" ]; then
  echo ""
  echo "════ Прострочена підписка власника ════"
  echo "На ТЕЛЕФОНІ: Play Store → профіль → Payments & subscriptions → Subscriptions → <застосунок> → Cancel subscription."
  echo "Через ~5 хв тестова підписка закінчиться. Коли в Play Store вона буде Expired — натисни Enter."
  read -r _
  G_EMAIL="$G_A"; G_MAIL_PASSWORD="$G_A_MAIL"
  guardian SG-07_guardian_owner_expired.yaml
  owner SG-08_owner_expired_paywall.yaml
  echo "Увага: власник тепер без плану. Для інших тестів купи план знову або створи нового власника." | tee -a "$LOG"
fi

echo ""; echo "════════ ПІДСУМОК ════════"; cat "$LOG"; echo "Звіти й скриншоти: $OUT  та  ~/.maestro/tests/<дата>/"
