// Runs the function that sends the emails about offers and messages, with a
// real local Supabase and its mailbox for tests:
//   supabase start && node --test supabase/tests/emails.test.mjs
// Needs Node 22 or later, and Deno 2 (https://deno.com), which Supabase uses
// for its functions. Nothing leaves this computer.
import { execFileSync, spawn } from 'node:child_process';
import { randomBytes, randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';

const root = new URL('../../', import.meta.url);
const env = Object.fromEntries(
  execFileSync('supabase', ['status', '-o', 'env'], { cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] })
    .split('\n')
    .map((line) => line.match(/^([A-Z_0-9]+)="?(.*?)"?$/))
    .filter(Boolean)
    .map(([, name, value]) => [name, value]),
);
assert.match(env.API_URL, /^http:\/\/(127\.0\.0\.1|localhost):/, 'only for a local Supabase');
const config = readFileSync(new URL('supabase/config.jsonc', root), 'utf8');
const project = config.match(/"project_id": *"([^"]+)"/)[1];

const sql = (text) =>
  execFileSync('docker', ['exec', '-i', `supabase_db_${project}`, 'psql', '-U', 'postgres', '-qtAX', '-v', 'ON_ERROR_STOP=1'],
    { input: text, encoding: 'utf8' }).trim();

const id = randomUUID().replaceAll('-', '').slice(0, 12);
const people = { seller: { email: `s${id}@stud.ur.ac.rw` }, buyer: { email: `b${id}@stud.ur.ac.rw` } };
const functionUrl = 'http://127.0.0.1:8787';
let server;

async function request(method, path, { as, body } = {}) {
  const answer = await fetch(env.API_URL + path, {
    method,
    headers: {
      apikey: as ? env.PUBLISHABLE_KEY : env.SECRET_KEY,
      authorization: `Bearer ${as?.token ?? env.SERVICE_ROLE_KEY}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify(body),
  });
  const text = await answer.text();
  assert.ok(answer.ok, `${path}: ${text}`);
  return text ? JSON.parse(text) : null;
}
const act = (name, as, body) => request('POST', `/rest/v1/rpc/${name}`, { as, body });

const send = async () => (await fetch(functionUrl, { method: 'POST' })).json();
const mailsTo = async ({ email }) => {
  const found = await (await fetch(`${env.MAILPIT_URL}/api/v1/search?query=${encodeURIComponent(`to:"${email}"`)}`)).json();
  return Promise.all(found.messages.map(async ({ ID }) => (await fetch(`${env.MAILPIT_URL}/api/v1/message/${ID}`)).json()));
};

before(async () => {
  // Emails left by other tests must not mix with these.
  sql('delete from private.emails');
  const password = randomBytes(12).toString('hex');
  for (const [name, person] of Object.entries(people)) {
    // This name must arrive as text, not as a link in the email.
    const full_name = name === 'buyer' ? 'Eric <a href=x>' : 'Aline';
    const { id: member } = await request('POST', '/auth/v1/admin/users', {
      body: { email: person.email, password, email_confirm: true, user_metadata: { full_name } } });
    person.id = member;
    person.token = (await request('POST', '/auth/v1/token?grant_type=password', { body: { email: person.email, password } })).access_token;
  }
  const path = `${people.seller.id}/${randomUUID()}.jpg`;
  sql(`insert into storage.objects (bucket_id, name, owner_id) values ('listing-photos', '${path}', '${people.seller.id}')`);
  const [category] = await request('GET', '/rest/v1/categories?select=id&limit=1', { as: people.seller });
  const [campus] = await request('GET', '/rest/v1/campuses?select=id&limit=1', { as: people.seller });
  people.listing = await act('create_listing', people.seller, {
    title: 'Desk lamp', description: 'Works well', category_id: category.id, condition: 'good', price_rwf: 5000,
    campus_id: campus.id, meeting_place: 'Main library', photo_paths: [path],
  });

  server = spawn('deno', ['run', '--quiet', '--no-lock', '--allow-env', '--allow-net', '--allow-read', '--allow-sys',
    new URL('supabase/functions/send-emails/index.ts', root).pathname], {
    cwd: root,
    stdio: ['ignore', 'inherit', 'inherit'],
    env: {
      ...process.env, DENO_SERVE_ADDRESS: 'tcp:127.0.0.1:8787', NO_PROXY: '127.0.0.1,localhost',
      SUPABASE_URL: env.API_URL, SUPABASE_SECRET_KEYS: JSON.stringify({ default: env.SECRET_KEY }),
      SITE_URL: 'https://campuscart.test', SMTP_USER: 'campuscart@example.com',
      SMTP_HOST: '127.0.0.1', SMTP_PORT: config.match(/^ *"smtp_port": *(\d+)/m)[1],
    },
  });
  for (let tries = 0; ; tries += 1) {
    // A GET sends nothing, it only shows that the function is up.
    const answer = await fetch(functionUrl).catch(() => undefined);
    if (answer?.status === 405) return;
    assert.ok(tries < 300, 'the function did not start');
    await new Promise((done) => setTimeout(done, 100));
  }
});
after(() => server?.kill());

test('U3, B18: the seller gets one email in Kinyarwanda about a new offer', async () => {
  const { seller, buyer, listing } = people;
  await request('PATCH', `/rest/v1/profiles?id=eq.${seller.id}`, { as: seller, body: { language: 'rw' } });
  await act('make_offer', buyer, { listing_id: listing, amount_rwf: 4500 });
  assert.deepEqual(await send(), { due: 1, sent: 1 });
  assert.deepEqual(await send(), { due: 0, sent: 0 });

  const [mail, ...more] = await mailsTo(seller);
  assert.equal(more.length, 0);
  assert.equal(mail.Subject, 'Igiciro gishya cyatanzwe kuri Desk lamp');
  assert.equal(mail.From.Name, 'CampusCart');
  assert.match(mail.Text, /aratanga RWF 4,500 kuri Desk lamp\. Igiciro cyawe ni RWF 5,000\./);
  assert.ok(mail.HTML.includes(`href="https://campuscart.test/listing/${listing}"`));
  assert.ok(!mail.HTML.includes('<a href=x>'), 'a name cannot add a link');
  assert.ok(!(mail.HTML + mail.Text).includes(buyer.email), 'B13: the address of the other person stays private');
});

test('B18: an unread message is emailed after 5 minutes, without its text', async () => {
  const { seller, buyer, listing } = people;
  await request('PATCH', `/rest/v1/profiles?id=eq.${seller.id}`, { as: seller, body: { language: 'fr' } });
  const chat = await act('open_conversation', buyer, { listing_id: listing });
  await act('send_message', buyer, { conversation_id: chat, body: 'Can we meet at noon?' });
  assert.deepEqual(await send(), { due: 0, sent: 0 });
  sql(`update private.emails set send_after = send_after - interval '5 minutes' where conversation_id = '${chat}'`);
  assert.deepEqual(await send(), { due: 1, sent: 1 });

  const mail = (await mailsTo(seller)).find(({ Subject }) => Subject === 'Nouveau message sur Desk lamp');
  assert.ok(mail.HTML.includes(`href="https://campuscart.test/chats/${chat}"`));
  assert.ok(!mail.Text.includes('noon'));
  assert.equal((await mailsTo(buyer)).length, 0, 'the writer gets none');
});
