#!/bin/bash
# Після flows/setup/create_mailbox_account.yaml: бере з НАЙСВІЖІШОГО логу Maestro реальний рядок
# "JsConsole: === ACCOUNT READY === QA_EMAIL=...@... QA_MAIL_PASSWORD=..." і записує креди в ~/.zshrc
[ -n "$QA_NEW_PASSWORD" ] || { echo "QA_NEW_PASSWORD не заданий — це пароль, з яким setup створив акаунт"; exit 1; }
LINE=""
# Беремо ЛИШЕ найсвіжіший прогін Maestro. Раніше скрипт ішов у старіші логи і, якщо setup щойно
# впав (напр. mail.tm 502), мовчки записував креди старого акаунта.
LAST=$(ls -d ~/.maestro/tests/20*/ 2>/dev/null | sort | tail -1)
if [ -n "$LAST" ]; then
  LINE=$(grep -rhE "JsConsole: === ACCOUNT READY === QA_EMAIL=[^ ']+@" "$LAST" 2>/dev/null | tail -1)
fi
if [ -z "$LINE" ]; then
  echo "В останньому прогоні ($LAST) акаунт не створено — креди НЕ змінено."
  echo "Подивись, на чому впав create_mailbox_account (напр. 'mail.tm account: 502' — сервіс пошти недоступний, спробуй пізніше)."
  exit 1
fi
if [ -z "$LINE" ]; then echo "Не знайдено креди в логах ~/.maestro/tests"; exit 1; fi
EMAIL=$(echo "$LINE" | grep -oE "QA_EMAIL=[^ ]+@[^ ]+" | sed -E 's/^QA_EMAIL=//')
MPASS=$(echo "$LINE" | grep -oE "QA_MAIL_PASSWORD=[^ ]+" | sed -E 's/^QA_MAIL_PASSWORD=//')
if [ -z "$EMAIL" ] || [ -z "$MPASS" ]; then echo "Не вдалося розібрати рядок: $LINE"; exit 1; fi

sed -i '' '/^export QA_EMAIL=/d;/^export QA_PASSWORD=/d;/^export QA_MAIL_PASSWORD=/d;/^export QA_AVATAR=/d' ~/.zshrc 2>/dev/null
{
  echo "export QA_EMAIL=\"$EMAIL\""
  echo "export QA_PASSWORD=\"$QA_NEW_PASSWORD\""
  echo "export QA_MAIL_PASSWORD=\"$MPASS\""
  echo "export QA_AVATAR=\"AU\""
} >> ~/.zshrc
echo "Збережено в ~/.zshrc:"
echo "  QA_EMAIL=$EMAIL"
echo "  QA_MAIL_PASSWORD=$MPASS"
echo "Виконай: source ~/.zshrc"
