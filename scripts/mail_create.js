// Створює тимчасову поштову скриньку на mail.tm
// Результат: output.email, output.mailToken, output.mailPassword
// mail.tm буває недоступний (502, порожня відповідь, 429) — пробуємо до 6 разів з паузою,
// а якщо не вийшло, падаємо з зрозумілим текстом, а не "Unexpected end of JSON input".
const base = 'https://api.mail.tm';
const jsonHeaders = { 'Content-Type': 'application/json' };
function sleep(ms) { const end = Date.now() + ms; while (Date.now() < end) {} }

function call(name, fn, okStatus) {
  let last = '';
  for (let i = 0; i < 6; i++) {
    const r = fn();
    if (r.status === okStatus && r.body) {
      try { return JSON.parse(r.body); } catch (e) { last = 'невалідний JSON'; }
    } else {
      last = r.status + ' ' + String(r.body || '(порожня відповідь)').substring(0, 120);
    }
    console.log('mail.tm ' + name + ': спроба ' + (i + 1) + ' не вдалася (' + last + ')');
    sleep(5000 * (i + 1));
  }
  throw new Error('mail.tm ' + name + ' недоступний: ' + last + '. Сервіс пошти не відповідає — спробуй пізніше.');
}

const domains = call('domains', function () { return http.get(base + '/domains'); }, 200)['hydra:member'];
if (!domains || domains.length === 0) throw new Error('mail.tm: no domains available');
const domain = domains[0].domain;

const address = 'qa' + Date.now() + '@' + domain;
const mailPassword = 'Mb' + Date.now() + '!x';
const creds = JSON.stringify({ address: address, password: mailPassword });

call('account', function () { return http.post(base + '/accounts', { headers: jsonHeaders, body: creds }); }, 201);
const tok = call('token', function () { return http.post(base + '/token', { headers: jsonHeaders, body: creds }); }, 200);

output.email = address;
output.mailPassword = mailPassword;
output.mailToken = tok.token;
console.log('Test mailbox: ' + address + '  mailbox password: ' + mailPassword);
