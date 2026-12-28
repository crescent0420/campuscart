// Runs the requests from docs/api.md against a real local Supabase:
//   supabase start && node --test supabase/tests/api.test.mjs
// Needs Node 20 or later and nothing else. It refuses to run anywhere but on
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
    body: body === undefined ? undefined : JSON.stringify(body),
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
  assert.ok([answer.body.message, answer.body.code, answer.body.error_code].includes(code), JSON.stringify(answer));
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

const listing = (title, more = {}) => ({
  title,
  description: 'Used for one year, all pages present.',
  category_id: ids.category_id,
  condition: 'good',
  price_rwf: 10000,
  campus_id: ids.campus_id,
  meeting_place: 'Main library',
  photo_paths: [`${people.seller.id}/${randomUUID()}.jpg`],
  ...more,
});

before(async () => {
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
  await refused(send('POST', '/auth/v1/signup', { body: { email: 'someone@example.com', password } }), 500, 'EMAIL_NOT_ALLOWED');
  await refused(send('POST', '/auth/v1/signup', { body: { email, password: 'short' } }), 422, 'weak_password');

  // The admin link gives the code that the email would show.
  const { email_otp: code } = await ok(
    asServer('POST', '/auth/v1/admin/generate_link', { type: 'signup', email, password, data: { full_name: 'New Person' } }),
  );
  const signIn = { body: { email, password } };
  await refused(send('POST', '/auth/v1/token?grant_type=password', signIn), 400, 'email_not_confirmed');
  await refused(send('POST', '/auth/v1/verify', { body: { type: 'signup', email, token: '000000' === code ? '111111' : '000000' } }), 403, 'otp_expired');
  const session = await ok(send('POST', '/auth/v1/verify', { body: { type: 'signup', email, token: code } }));
  assert.equal(session.expires_in, 3600);

  const next = await ok(send('POST', '/auth/v1/token?grant_type=refresh_token', { body: { refresh_token: session.refresh_token } }));
  const me = { token: next.access_token };
  const [account] = await ok(call('my_account', me));
  assert.deepEqual([account.full_name, account.role, account.suspended_at], ['New Person', 'member', null]);

  const { email_otp: resetCode } = await ok(asServer('POST', '/auth/v1/admin/generate_link', { type: 'recovery', email }));
  const reset = await ok(send('POST', '/auth/v1/verify', { body: { type: 'recovery', email, token: resetCode } }));
  const changed = randomBytes(12).toString('hex');
  await ok(send('PUT', '/auth/v1/user', { as: { token: reset.access_token }, body: { password: changed } }));
  await refused(send('POST', '/auth/v1/token?grant_type=password', signIn), 400, 'invalid_credentials');
  const known = await ok(send('POST', '/auth/v1/signup', signIn));
  assert.equal(known.error_code, undefined, 'does not tell that the address has an account');
  await ok(send('POST', '/auth/v1/logout', { as: { token: reset.access_token } }));
});

test('selling and buying, from the listing to the ratings', async () => {
  const { seller, buyer } = people;
  await refused(call('create_listing', people.visitor, listing('Calculus textbook')), 401, '42501');
  await refused(call('create_listing', seller, listing('Calculus textbook', { price_rwf: 50 })), 400, '23514');
  ids.listing_id = await ok(call('create_listing', seller, listing('Calculus textbook', { faults: 'Torn cover' })));
  await ok(call('set_listing_photos', seller, {
    listing_id: ids.listing_id,
    photo_paths: [1, 2].map(() => `${seller.id}/${randomUUID()}.jpg`),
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
  ids.listing_id = await ok(call('create_listing', seller, listing('Calculus exercises')));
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

test('admin work', async () => {
  const { seller, buyer, admin } = people;
  const listing_id = await ok(call('create_listing', seller, listing('Fake phone')));
  await ok(call('remove_listing', admin, { listing_id, reason: 'Fake photo' }));
  await ok(call('suspend_member', admin, { member_id: seller.id, reason: 'Fake listing' }));
  await refused(call('hide_listing', seller, { listing_id: ids.listing_id }), 400, 'MEMBER_SUSPENDED');
  await ok(call('restore_member', admin, { member_id: seller.id, reason: 'Talked with them' }));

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
