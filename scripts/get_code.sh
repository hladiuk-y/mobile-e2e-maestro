#!/bin/bash
# Останній лист у тестовій скриньці mail.tm: тема, час, 6-значний код і посилання з листа (згода, інвайт тощо).
#   bash scripts/get_code.sh            # акаунт з .qa_account
#   bash scripts/get_code.sh new        # скринька, створена scripts/new_mailbox.sh
#   bash scripts/get_code.sh EMAIL MAILPASS
cd "$(dirname "$0")/.."
[ -f .qa_account ] && . ./.qa_account
if [ "$1" = "new" ]; then
  [ -f .manual_mailbox ] || { echo "Спершу: bash scripts/new_mailbox.sh"; exit 1; }
  . ./.manual_mailbox; set -- "$MAN_EMAIL" "$MAN_MAIL_PASSWORD"
fi
MAIL="${1:-$QA_EMAIL}"; MP="${2:-$QA_MAIL_PASSWORD}"
TOKEN=$(curl -s -X POST https://api.mail.tm/token -H 'Content-Type: application/json' \
  -d "{\"address\":\"$MAIL\",\"password\":\"$MP\"}" | python3 -c 'import sys,json
try: print(json.load(sys.stdin).get("token",""))
except Exception: print("")')
[ -z "$TOKEN" ] && { echo "Не вдалося увійти в скриньку $MAIL"; exit 1; }
ID=$(curl -s -H "Authorization: Bearer $TOKEN" https://api.mail.tm/messages | python3 -c 'import sys,json
try: l=json.load(sys.stdin)["hydra:member"]; print(l[0]["id"] if l else "")
except Exception: print("")')
[ -z "$ID" ] && { echo "Листів немає"; exit 1; }
curl -s -H "Authorization: Bearer $TOKEN" "https://api.mail.tm/messages/$ID" | python3 -c '
import sys,json,re
m=json.load(sys.stdin)
t=(m.get("text") or "")+" "+re.sub(r"<[^>]+>"," "," ".join(m.get("html") or []))
c=re.search(r"\b\d{6}\b",t)
print(m["createdAt"][:19].replace("T"," "),"UTC |",m["subject"])
print("КОД:",c.group(0) if c else "у листі немає 6-значного коду")
html=" ".join(m.get("html") or [])
links=[]
for href,txt in re.findall(r"<a[^>]*href=\"([^\"]+)\"[^>]*>([\s\S]*?)</a>",html,re.I):
    href=href.replace("&amp;","&"); txt=re.sub(r"<[^>]+>|\s+"," ",txt).strip()
    if href.startswith("http") and href not in [l for l,_ in links]: links.append((href,txt))
if not links: links=[(u,"") for u in dict.fromkeys(re.findall(r"https?://[^\s<>\"]+",m.get("text") or ""))]
main=[l for l in links if re.search(r"verify|consent|confirm|accept|join|invite",l[1]+" "+l[0],re.I)]
if main: print("ПОСИЛАННЯ:",main[0][0])
for href,txt in links: print("  -",(txt+": " if txt else "")+href)'
