// Чекає лист із темою SUBJECT (до ~2 хв).
//   MODE=code -> 6-значний код у output.code
//   MODE=link -> посилання з кнопки у output.link
//   MODE=text -> весь текст листа у output.mailText (для перевірок вмісту)
//   NEW_ONLY=true -> лише лист, новіший за попередній знайдений (для перевірки Resend)
const base = 'https://api.mail.tm';
const auth = { headers: { Authorization: 'Bearer ' + output.mailToken } };
const subjectRe = new RegExp(SUBJECT, 'i');
const newOnly = (typeof NEW_ONLY !== 'undefined') && String(NEW_ONLY) === 'true';
const after = output.lastMsgCreatedAt || '';
const attempts = (typeof ATTEMPTS !== 'undefined') ? parseInt(ATTEMPTS, 10) : 24;

function sleep(ms) { const end = Date.now() + ms; while (Date.now() < end) {} }

let msg = null;
for (let i = 0; i < attempts && !msg; i++) {
  const r = http.get(base + '/messages', auth);
  const list = JSON.parse(r.body)['hydra:member'] || [];
  msg = list.find(function (m) {
    return subjectRe.test(m.subject) && (!newOnly || m.createdAt > after);
  }) || null;
  if (!msg) sleep(5000);
}
output.mailFound = !!msg;
if (!msg) {
  if (typeof ALLOW_MISSING !== 'undefined' && String(ALLOW_MISSING) === 'true') {
    console.log('No email "' + SUBJECT + '" (allowed)');
  } else {
    throw new Error('No ' + (newOnly ? 'new ' : '') + 'email with subject matching "' + SUBJECT + '"');
  }
} else {
  output.lastMsgCreatedAt = msg.createdAt;
  const full = JSON.parse(http.get(base + '/messages/' + msg.id, auth).body);
  const text = full.text || '';
  const html = Array.isArray(full.html) ? full.html.join('') : (full.html || '');
  const plainHtml = html.replace(/<style[\s\S]*?<\/style>/gi, ' ').replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ');
  output.mailSubject = msg.subject;
  output.mailText = (text + ' ' + plainHtml).replace(/\s+/g, ' ');

  if (MODE === 'code') {
    const m = text.match(/\b(\d{6})\b/) || plainHtml.match(/\b(\d{6})\b/);
    if (!m) throw new Error('No 6-digit code in email "' + msg.subject + '"');
    output.code = m[1];
    console.log('Code: ' + output.code);
  } else if (MODE === 'link') {
    const anchors = [];
    const re = /<a[^>]*href="([^"]+)"[^>]*>([\s\S]*?)<\/a>/gi;
    let h;
    while ((h = re.exec(html)) !== null) {
      anchors.push({
        href: h[1].replace(/&amp;/g, '&'),
        text: h[2].replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim()
      });
    }
    const byText = anchors.find(function (a) { return /verify|consent|confirm|accept|join/i.test(a.text); });
    const byHref = anchors.find(function (a) { return /consent|verify|deeplink|invite/i.test(a.href); });
    const chosen = byText || byHref || anchors[0];
    if (!chosen) throw new Error('No links in email "' + msg.subject + '"');
    output.link = chosen.href;
    console.log('Link: "' + chosen.text + '" -> ' + output.link);
  } else {
    console.log('Email "' + msg.subject + '": ' + output.mailText.substring(0, 300));
  }
}
