// Вхід у вже існуючу скриньку mail.tm (для постійного тестового акаунта)
// Потрібно env: MAIL_ADDRESS, MAIL_PASSWORD -> output.email, output.mailToken
const base = 'https://api.mail.tm';
const tok = http.post(base + '/token', {
  headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({ address: MAIL_ADDRESS, password: MAIL_PASSWORD })
});
if (tok.status !== 200) throw new Error('mail.tm login: ' + tok.status + ' ' + tok.body);
output.email = MAIL_ADDRESS;
output.mailToken = JSON.parse(tok.body).token;
output.lastMsgCreatedAt = '';
