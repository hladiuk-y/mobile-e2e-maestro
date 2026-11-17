#!/bin/bash
# Створює скриньку mail.tm для нового гардіана. Друкує: <email> <пароль скриньки>
# Мережа — системний curl (сертифікати macOS); до 5 спроб, бо mail.tm буває недоступний.
B=https://api.mail.tm
for i in 1 2 3 4 5; do
  DOM=$(curl -sS -m 20 "$B/domains" | python3 -c 'import json,sys; print(json.load(sys.stdin)["hydra:member"][0]["domain"])' 2>/dev/null)
  if [ -n "$DOM" ]; then
    ID=$(date +%s)$RANDOM
    EMAIL="qagrd${ID}@${DOM}"; PASS="Mg${ID}!x"
    BODY=$(printf '{"address":"%s","password":"%s"}' "$EMAIL" "$PASS")
    CODE=$(curl -sS -m 20 -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d "$BODY" "$B/accounts")
    [ "$CODE" = "201" ] && { echo "$EMAIL $PASS"; exit 0; }
  fi
  sleep $((i * 5))
done
echo "mail.tm недоступний" >&2; exit 1
