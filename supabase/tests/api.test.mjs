// Runs the requests from docs/api.md against a real local Supabase:
//   supabase start && node --test supabase/tests/api.test.mjs
// Needs Node 22 or later and nothing else. It refuses to run anywhere but on
// this computer, and removes nothing: use "supabase db reset" to clean up.
import { execFileSync } from 'node:child_process';
import { randomBytes, randomUUID } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import { before, test } from 'node:test';
import assert from 'node:assert/strict';

const root = new URL('../../', import.meta.url);
const doc = readFileSync(new URL('docs/api.md', root), 'utf8');

const env = Object.fromEntries(
  execFileSync('supabase', ['status', '-o', 'env'], { cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] })
    .split('\n')
    .map((line) => line.match(/^([A-Z_0-9]+)="?(.*?)"?$/))
    .filter(Boolean)
    .map(([, name, value]) => [name, value]),
);
const url = env.API_URL;
assert.match(url, /^http:\/\/(127\.0\.0\.1|localhost):/, 'only for a local Supabase');

const password = randomBytes(12).toString('hex');
const newEmail = () => `t${randomUUID().replaceAll('-', '')}@stud.ur.ac.rw`;

async function send(method, path, { as, body, headers = {} } = {}) {
  const answer = await fetch(url + path, {
    method,
    headers: {
      apikey: env.PUBLISHABLE_KEY,
      ...(as?.token && { authorization: `Bearer ${as.token}` }),
      ...(body !== undefined && { 'content-type': 'application/json' }),
      ...headers,
    },
    body: body === undefined || Buffer.isBuffer(body) ? body : JSON.stringify(body),
  });
  const text = await answer.text();
  return { status: answer.status, body: text ? JSON.parse(text) : null };
}

const asServer = (method, path, body, headers = {}) =>
  send(method, path, {
    body,
    headers: { apikey: env.SECRET_KEY, authorization: `Bearer ${env.SERVICE_ROLE_KEY}`, ...headers },
  });

const called = new Map();
function call(name, as, body = {}) {
  called.set(name, new Set([...(called.get(name) ?? []), ...Object.keys(body)]));
  return send('POST', `/rest/v1/rpc/${name}`, { as, body });
}

async function ok(request) {
  const answer = await request;
  assert.ok(answer.status < 300, JSON.stringify(answer));
  return answer.body;
}

async function refused(request, status, code) {
  const answer = await request;
  assert.equal(answer.status, status, JSON.stringify(answer));
  assert.ok([answer.body.message, answer.body.code, answer.body.error_code, answer.body.msg].includes(code), JSON.stringify(answer));
}

async function newMember(name) {
  const email = newEmail();
  const { id } = await ok(
    asServer('POST', '/auth/v1/admin/users', { email, password, email_confirm: true, user_metadata: { full_name: name } }),
  );
  const { access_token: token } = await ok(send('POST', '/auth/v1/token?grant_type=password', { body: { email, password } }));
  return { id, email, token };
}

const people = {};
const ids = {};

// The smallest PNG there is: one see-through pixel.
const png = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==', 'base64');

const put = (as, path, { bucket = 'listing-photos', body = png, type = 'image/png' } = {}) =>
  send('POST', `/storage/v1/object/${bucket}/${path}`, { as, body, headers: { 'content-type': type } });

async function upload(as) {
  const path = `${as.id}/${randomUUID()}.png`;
  await ok(put(as, path));
  return path;
}

// Waits for an email with this subject and returns it, or nothing.
async function findMail(email, subject, tries = 50) {
  for (let count = 0; count < tries; count += 1) {
    const { messages } = await (await fetch(`${env.MAILPIT_URL}/api/v1/search?query=${encodeURIComponent(`to:"${email}"`)}`)).json();
    const found = messages.find((message) => message.Subject === subject);
    if (found) return (await fetch(`${env.MAILPIT_URL}/api/v1/message/${found.ID}`)).json();
    await new Promise((done) => setTimeout(done, 100));
  }
  return undefined;
}

// The 6-digit code in that email.
async function mailTo(email, subject) {
  const mail = await findMail(email, subject);
  assert.ok(mail, `no email "${subject}" arrived`);
  assert.doesNotMatch(mail.HTML, /https?:/, 'the email holds no link');
  return mail.HTML.match(/\b\d{6}\b/)?.[0];
}

const listing = async (title, more = {}) => ({
  title,
  description: 'Used for one year, all pages present.',
  category_id: ids.category_id,
  condition: 'good',
  price_rwf: 10000,
  campus_id: ids.campus_id,
  meeting_place: 'Main library',
  photo_paths: [await upload(people.seller)],
  ...more,
});

// A local Supabase that has just started sends its standard emails for some
// seconds, until the sign-in service has loaded ours from supabase/templates.
async function waitForOurEmails() {
  for (let tries = 0; tries < 45; tries += 1) {
    const email = newEmail();
    await ok(send('POST', '/auth/v1/signup', { body: { email, password } }));
    if ((await findMail(email, 'Your CampusCart code', 10)) !== undefined) return;
  }
  assert.fail('the emails from supabase/templates were never used');
}

before(async () => {
  await waitForOurEmails();
  for (const name of ['seller', 'buyer', 'admin']) people[name] = await newMember(name);
  await ok(asServer('PATCH', `/rest/v1/profiles?id=eq.${people.admin.id}`, { role: 'admin' }));
  people.visitor = {};
  ids.seller_id = people.seller.id;
  ids.buyer_id = people.buyer.id;
  ids.words = 'calculus';
  ids.category_id = (await ok(send('GET', '/rest/v1/categories?slug=eq.books')))[0].id;
  ids.campus_id = (await ok(send('GET', '/rest/v1/campuses?name=eq.Huye')))[0].id;
});

test('account: sign up, confirm with the code, refresh, new password, sign out', async () => {
  const email = newEmail();
  await refused(send('POST', '/auth/v1/signup', { body: { email: 'someone@example.com', password } }), 403, 'EMAIL_NOT_ALLOWED');
  await refused(send('POST', '/auth/v1/signup', { body: { email, password: 'short' } }), 422, 'weak_password');

  await ok(send('POST', '/auth/v1/signup', { body: { email, password, data: { full_name: 'New Person' } } }));
  const code = await mailTo(email, 'Your CampusCart code');
  const signIn = { body: { email, password } };
  await refused(send('POST', '/auth/v1/token?grant_type=password', signIn), 400, 'email_not_confirmed');
  await refused(send('POST', '/auth/v1/verify', { body: { type: 'signup', email, token: '000000' === code ? '111111' : '000000' } }), 403, 'otp_expired');
  const session = await ok(send('POST', '/auth/v1/verify', { body: { type: 'signup', email, token: code } }));
  assert.equal(session.expires_in, 3600);

  const next = await ok(send('POST', '/auth/v1/token?grant_type=refresh_token', { body: { refresh_token: session.refresh_token } }));
  const me = { token: next.access_token };
  const [account] = await ok(call('my_account', me));
  assert.deepEqual([account.full_name, account.role, account.suspended_at], ['New Person', 'member', null]);

  await ok(send('POST', '/auth/v1/recover', { body: { email } }));
  const resetCode = await mailTo(email, 'Your CampusCart password code');
  const reset = await ok(send('POST', '/auth/v1/verify', { body: { type: 'recovery', email, token: resetCode } }));
  const changed = randomBytes(12).toString('hex');
  await ok(send('PUT', '/auth/v1/user', { as: { token: reset.access_token }, body: { password: changed } }));
  await mailTo(email, 'Your CampusCart password was changed');
  await refused(send('POST', '/auth/v1/token?grant_type=password', signIn), 400, 'invalid_credentials');
  const known = await ok(send('POST', '/auth/v1/signup', signIn));
  assert.equal(known.error_code, undefined, 'does not tell that the address has an account');
  await ok(send('POST', '/auth/v1/logout', { as: { token: reset.access_token } }));
});

test('photos: only your own folder, only photos, and used ones stay', async () => {
  const { seller, buyer, visitor } = people;
  const mine = `${buyer.id}/${randomUUID()}.png`;
  await refused(put(visitor, mine), 400, 'new row violates row-level security policy');
  await refused(put(buyer, `${seller.id}/${randomUUID()}.png`), 400, 'new row violates row-level security policy');
  await refused(put(buyer, mine, { body: Buffer.from('<h1>hi</h1>'), type: 'text/html' }), 400, 'mime type text/html is not supported');
  await refused(put(buyer, mine, { body: Buffer.alloc(5 * 1024 * 1024 + 1) }), 400, 'The object exceeded the maximum allowed size');
  await ok(put(buyer, mine));
  await refused(put(buyer, mine), 400, 'The resource already exists');
  const photo = await fetch(`${url}/storage/v1/object/public/listing-photos/${mine}`);
  assert.deepEqual([photo.status, photo.headers.get('content-type')], [200, 'image/png'], 'visitors can open it');

  const remove = (as, path) => send('DELETE', '/storage/v1/object/listing-photos', { as, body: { prefixes: [path] } });
  assert.deepEqual(await ok(remove(seller, mine)), [], 'others cannot delete it');
  assert.equal((await ok(remove(buyer, mine))).length, 1);

  const item = await listing('Item with a photo');
  await refused(call('create_listing', seller, { ...item, photo_paths: [`${seller.id}/missing.png`] }), 400, 'PHOTO_NOT_UPLOADED');
  await ok(call('create_listing', seller, item));
  assert.deepEqual(await ok(remove(seller, item.photo_paths[0])), [], 'a used photo stays');
});

test('selling and buying, from the listing to the ratings', async () => {
  const { seller, buyer } = people;
  await refused(call('create_listing', people.visitor, await listing('Calculus textbook')), 401, '42501');
  await refused(call('create_listing', seller, await listing('Calculus textbook', { price_rwf: 50 })), 400, '23514');
  ids.listing_id = await ok(call('create_listing', seller, await listing('Calculus textbook', { faults: 'Torn cover' })));
  await ok(call('set_listing_photos', seller, {
    listing_id: ids.listing_id,
    photo_paths: [await upload(seller), await upload(seller)],
  }));
  await ok(call('hide_listing', seller, { listing_id: ids.listing_id }));
  await ok(call('relist_listing', seller, { listing_id: ids.listing_id }));

  const edit = (as, body) =>
    send('PATCH', `/rest/v1/listings?id=eq.${ids.listing_id}`, { as, body, headers: { prefer: 'return=representation' } });
  assert.equal((await ok(edit(seller, { price_rwf: 9000 })))[0].price_rwf, 9000);
  assert.deepEqual(await ok(edit(buyer, { price_rwf: 100 })), [], 'another member changes nothing');
  await refused(edit(seller, { status: 'sold' }), 403, '42501');

  await refused(call('make_offer', seller, { listing_id: ids.listing_id, amount_rwf: 8000 }), 400, 'OWN_LISTING');
  const offer = () => ok(call('make_offer', buyer, { listing_id: ids.listing_id, amount_rwf: 8000 }));
  await ok(call('withdraw_offer', buyer, { offer_id: await offer() }));
  await refused(edit(seller, { title: 'Another book' }), 400, 'LISTING_HAS_OFFERS');
  await ok(call('decline_offer', seller, { offer_id: await offer() }));
  const cancelled = await ok(call('accept_offer', seller, { offer_id: await offer() }));
  await ok(call('cancel_sale', buyer, { sale_id: cancelled, reason: 'Found another one' }));

  const sale_id = await ok(call('accept_offer', seller, { offer_id: await offer() }));
  assert.equal(await ok(call('open_sale_conversation', buyer, { sale_id })), await ok(call('open_sale_conversation', seller, { sale_id })));
  await ok(call('mark_handed_over', seller, { sale_id }));
  await ok(call('confirm_received', buyer, { sale_id }));
  await ok(call('rate_sale', buyer, { sale_id, stars: 5, comment: 'As described' }));
  await ok(call('rate_sale', seller, { sale_id, stars: 4 }));
  const [profile] = await ok(send('GET', `/rest/v1/profiles?select=sales_count,rating_average&id=eq.${seller.id}`));
  assert.deepEqual(profile, { sales_count: 1, rating_average: 5 });
});

test('chat, saving, blocking and reporting', async () => {
  const { seller, buyer, admin } = people;
  // This listing stays on sale, so the reading test can find it.
  ids.listing_id = await ok(call('create_listing', seller, await listing('Calculus exercises')));
  await ok(send('PATCH', `/rest/v1/listings?id=eq.${ids.listing_id}`, { as: seller, body: { price_rwf: 12000 } }));
  await ok(call('make_offer', buyer, { listing_id: ids.listing_id, amount_rwf: 11000 }));
  ids.conversation_id = await ok(call('open_conversation', buyer, { listing_id: ids.listing_id }));
  await ok(call('send_message', buyer, { conversation_id: ids.conversation_id, body: 'Is it still there?' }));
  const [chat] = await ok(send('GET', `/rest/v1/conversations?id=eq.${ids.conversation_id}`, { as: seller }));
  assert.ok(chat.buyer_read_at >= chat.last_message_at, 'read for the sender');
  assert.equal(chat.seller_read_at, null, 'unread for the other side');
  await ok(call('mark_conversation_read', seller, { conversation_id: ids.conversation_id }));

  const save = () => send('POST', '/rest/v1/saved_listings', { as: buyer, body: { member_id: buyer.id, listing_id: ids.listing_id } });
  await ok(save());
  await refused(save(), 409, '23505');
  await ok(send('DELETE', `/rest/v1/saved_listings?listing_id=eq.${ids.listing_id}`, { as: buyer }));
  await ok(save());

  const block = () => send('POST', '/rest/v1/blocks', { as: buyer, body: { blocker_id: buyer.id, blocked_id: seller.id } });
  await ok(block());
  await refused(call('send_message', seller, { conversation_id: ids.conversation_id, body: 'Hi' }), 400, 'MEMBER_BLOCKED');
  await ok(send('DELETE', `/rest/v1/blocks?blocked_id=eq.${seller.id}`, { as: buyer }));
  await ok(block());

  const report_id = await ok(call('send_report', buyer, { about: 'listing', target_id: ids.listing_id, reason: 'other', details: 'Check' }));
  await ok(call('send_report', buyer, { about: 'conversation', target_id: ids.conversation_id, reason: 'rude' }));
  await refused(call('close_report', buyer, { report_id, upheld: true, reason: 'Mine' }), 400, 'ADMIN_ONLY');
  await ok(call('close_report', admin, { report_id, upheld: false, reason: 'Nothing wrong' }));
});

test('live chat reaches the two people in it and nobody else', async () => {
  const { seller } = people;
  const outsider = await newMember('Outsider');
  const listing_id = await ok(call('create_listing', seller, await listing('Desk fan')));
  const other = await newMember('Other buyer');
  const conversation_id = await ok(call('open_conversation', other, { listing_id }));

  const listen = (as) => new Promise((ready, fail) => {
    const heard = [];
    const socket = new WebSocket(`${url.replace('http', 'ws')}/realtime/v1/websocket?apikey=${env.PUBLISHABLE_KEY}&vsn=1.0.0`);
    const timer = setTimeout(() => fail(new Error('live chat did not start')), 20000);
    socket.onopen = () => socket.send(JSON.stringify({
      topic: 'realtime:messages', event: 'phx_join', ref: '1', join_ref: '1',
      payload: { access_token: as.token, config: { postgres_changes: [{ event: 'INSERT', schema: 'public', table: 'messages' }] } },
    }));
    socket.onmessage = ({ data }) => {
      const { event, payload } = JSON.parse(data);
      if (event === 'postgres_changes') heard.push(payload.data.record.body);
      if (event === 'system' && payload.extension === 'postgres_changes') {
        clearTimeout(timer);
        if (payload.status === 'ok') ready({ heard, socket });
        else fail(new Error(JSON.stringify(payload)));
      }
    };
    socket.onerror = () => fail(new Error('live chat refused the connection'));
  });

  const [inChat, outside] = await Promise.all([listen(seller), listen(outsider)]);
  await ok(call('send_message', other, { conversation_id, body: 'Hello live' }));
  for (let tries = 0; tries < 100 && inChat.heard.length === 0; tries += 1) await new Promise((done) => setTimeout(done, 100));
  await new Promise((done) => setTimeout(done, 1000));
  inChat.socket.close();
  outside.socket.close();
  assert.deepEqual(inChat.heard, ['Hello live']);
  assert.deepEqual(outside.heard, []);
});

test('admin work', async () => {
  const { seller, buyer, admin } = people;
  const listing_id = await ok(call('create_listing', seller, await listing('Fake phone')));
  await ok(call('remove_listing', admin, { listing_id, reason: 'Fake photo' }));
  await ok(call('suspend_member', admin, { member_id: seller.id, reason: 'Fake listing' }));
  await refused(call('hide_listing', seller, { listing_id: ids.listing_id }), 400, 'MEMBER_SUSPENDED');
  const found = await ok(call('admin_members', admin, { search: 'seller', suspended_only: true }));
  assert.ok(found.some((member) => member.id === seller.id));
  await ok(call('restore_member', admin, { member_id: seller.id, reason: 'Talked with them' }));

  await refused(call('dashboard_figures', buyer), 400, 'ADMIN_ONLY');
  const [figures] = await ok(call('dashboard_figures', admin));
  assert.ok(figures.members >= 3 && figures.listings_on_sale >= 1 && figures.sales_completed >= 1);

  for (const [table, row] of [
    ['categories', { slug: `t${randomBytes(6).toString('hex')}`, name: `Test ${randomUUID()}` }],
    ['campuses', { name: `Test ${randomUUID()}` }],
  ]) {
    await refused(send('POST', `/rest/v1/${table}`, { as: buyer, body: row }), 403, '42501');
    const [{ id }] = await ok(send('POST', `/rest/v1/${table}`, { as: admin, body: row, headers: { prefer: 'return=representation' } }));
    const edited = await ok(send('PATCH', `/rest/v1/${table}?id=eq.${id}`, {
      as: admin, body: { is_active: false }, headers: { prefer: 'return=representation' },
    }));
    assert.equal(edited[0].is_active, false);
  }
  await ok(send('PATCH', `/rest/v1/profiles?id=eq.${buyer.id}`, { as: buyer, body: { full_name: 'Buyer Two', campus_id: ids.campus_id } }));
  await refused(send('GET', '/rest/v1/profiles?select=role', { as: buyer }), 403, '42501');
});

test('every reading request in the document returns rows', async () => {
  const sections = doc.split('\n### ').slice(1);
  let count = 0;
  for (const section of sections) {
    const who = section.match(/^Who: (\w+)$/m)?.[1];
    assert.ok(people[who], `no "Who:" line in: ${section.split('\n')[0]}`);
    for (const [, path] of section.matchAll(/^GET (\S+)$/gm)) {
      const filled = path.replace(/\{(\w+)\}/g, (_, name) => ids[name] ?? assert.fail(`unknown value {${name}}`));
      const rows = await ok(send('GET', filled, { as: people[who] }));
      assert.ok(rows.length > 0, `no rows for ${who}: ${path}`);
      count += 1;
    }
  }
  assert.ok(count >= 20, `only ${count} requests found in the document`);
});

test('the document lists every action, field and error code', () => {
  const project = readFileSync(new URL('supabase/config.jsonc', root), 'utf8').match(/"project_id": *"([^"]+)"/)[1];
  const sql = `select p.proname, coalesce(p.proargnames[1:p.pronargs], '{}') as fields
    from pg_proc p where p.pronamespace = 'public'::regnamespace and has_function_privilege('authenticated', p.oid, 'execute')`;
  const inDatabase = JSON.parse(
    execFileSync('docker', ['exec', `supabase_db_${project}`, 'psql', '-U', 'postgres', '-tAc',
      `select json_object_agg(proname, fields) from (${sql}) f`], { encoding: 'utf8' }),
  );

  const table = doc.split('\n## Actions\n')[1].split('\n## ')[0];
  const inDocument = Object.fromEntries(
    [...table.matchAll(/^\| `(\w+)` \| \w+ \|(.*?)\|/gm)].map(([, name, fields]) => [
      name,
      [...fields.replace(/\([^)]*\)/g, '').matchAll(/`(\w+)\??`/g)].map(([, field]) => field),
    ]),
  );
  const sorted = (actions) => Object.entries(actions).map(([name, fields]) => [name, [...fields].sort()]).sort();
  assert.deepEqual(sorted(inDocument), sorted(inDatabase));
  assert.deepEqual(sorted(Object.fromEntries(called)), sorted(inDatabase), 'the tests above call every action with every field');

  const folder = new URL('supabase/migrations/', root);
  const migrations = readdirSync(folder).map((file) => readFileSync(new URL(file, folder), 'utf8')).join('\n');
  const codes = new Set([...migrations.matchAll(/private\.fail\('([A-Z_]+)'/g)].map(([, code]) => code));
  assert.deepEqual([...codes].filter((code) => !doc.includes(`\`${code}\``)), [], 'codes missing from the document');
});
