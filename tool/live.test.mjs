// Checks a running CampusCart from the outside, as a guest. It changes nothing.
//   SITE_URL=... SUPABASE_URL=... SUPABASE_PUBLISHABLE_KEY=... node --test tool/live.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';

const setting = (name) => {
  const value = process.env[name];
  assert.ok(value, `${name} is missing`);
  return value.replace(/\/+$/, '');
};
const site = setting('SITE_URL');
const api = setting('SUPABASE_URL');
const apikey = setting('SUPABASE_PUBLISHABLE_KEY');

async function ask(path, { body, ...options } = {}) {
  const answer = await fetch(api + path, {
    ...options,
    ...(body && { method: 'POST', body: JSON.stringify(body) }),
    headers: { apikey, 'content-type': 'application/json' },
    signal: AbortSignal.timeout(60_000),
  });
  return { status: answer.status, body: await answer.json() };
}

test('the website opens, also from a link to an item', async () => {
  for (const path of ['/', '/listing/00000000-0000-0000-0000-000000000000']) {
    const page = await fetch(site + path, { signal: AbortSignal.timeout(30_000) });
    assert.equal(page.status, 200, path);
    assert.match(await page.text(), /flutter_bootstrap\.js/, path);
    assert.match(page.headers.get('content-security-policy') ?? '', /frame-ancestors 'none'/);
    assert.equal(page.headers.get('x-content-type-options'), 'nosniff');
  }
});

test('the website talks to this database', async () => {
  const script = await (await fetch(`${site}/main.dart.js`, { signal: AbortSignal.timeout(60_000) })).text();
  assert.ok(script.includes(new URL(api).host), 'the website was built for another database');
});

test('guests can browse', async () => {
  for (const table of ['categories', 'campuses']) {
    const { status, body } = await ask(`/rest/v1/${table}?select=name`);
    assert.equal(status, 200, JSON.stringify(body));
    assert.ok(body.length > 0, `${table} is empty`);
  }
  assert.equal((await ask('/rest/v1/listings?select=id,title&limit=1')).status, 200);
});

test('B13: guests cannot read what is private', async () => {
  for (const path of ['profiles?select=role', 'messages?select=id', 'offers?select=id', 'reports?select=id']) {
    const { status } = await ask(`/rest/v1/${path}&limit=1`);
    assert.ok([401, 403].includes(status), `${path} answered ${status}`);
  }
});

test('B1: only UR emails can sign up, and they must confirm the address', async () => {
  const settings = (await ask('/auth/v1/settings')).body;
  assert.equal(settings.disable_signup, false);
  assert.equal(settings.mailer_autoconfirm, false, 'emails are not confirmed');
  const others = Object.entries(settings.external).filter(([name, isOn]) => isOn && name !== 'email');
  assert.deepEqual(others, [], 'another way to sign in is on');

  const { status, body } = await ask('/auth/v1/signup', {
    body: { email: 'visitor@example.com', password: crypto.randomUUID(), data: { full_name: 'Visitor' } },
  });
  assert.equal(status, 403, JSON.stringify(body));
  assert.match(body.msg ?? body.message, /EMAIL_NOT_ALLOWED/);
});
