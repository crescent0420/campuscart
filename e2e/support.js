// Everything the browser tests share. They run against a local Supabase only.
import { execFileSync } from 'node:child_process';
import { randomBytes, randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { test as base, expect } from '@playwright/test';

const root = new URL('../', import.meta.url);
export const photo = fileURLToPath(new URL('web/icons/Icon-512.png', root));

const env = Object.fromEntries(
  execFileSync('supabase', ['status', '-o', 'env'], { cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] })
    .split('\n')
    .map((line) => line.match(/^([A-Z_0-9]+)="?(.*?)"?$/))
    .filter(Boolean)
    .map(([, name, value]) => [name, value]),
);
if (!/^http:\/\/(127\.0\.0\.1|localhost):/.test(env.API_URL)) throw new Error('only for a local Supabase');

export const newPassword = () => randomBytes(9).toString('hex');
export const newEmail = () => `t${randomUUID().replaceAll('-', '')}@stud.ur.ac.rw`;
// Titles and names are different in every run, so old rows never get in the way.
export const unique = (words) => `${words} ${randomBytes(3).toString('hex').replaceAll(/\d/g, (n) => 'ghijklmnop'[n])}`;

async function send(method, path, { token, body, type = 'application/json', server = false } = {}) {
  const answer = await fetch(env.API_URL + path, {
    method,
    headers: {
      apikey: server ? env.SECRET_KEY : env.PUBLISHABLE_KEY,
      ...(server && { authorization: `Bearer ${env.SERVICE_ROLE_KEY}` }),
      ...(token && { authorization: `Bearer ${token}` }),
      'content-type': type,
    },
    body: body === undefined || Buffer.isBuffer(body) ? body : JSON.stringify(body),
  });
  const text = await answer.text();
  if (!answer.ok) throw new Error(`${method} ${path}: ${text}`);
  return text ? JSON.parse(text) : null;
}

/** A member who has already confirmed their email. */
export async function newMember(name, { isAdmin = false } = {}) {
  const [email, password, fullName] = [newEmail(), newPassword(), unique(name)];
  const { id } = await send('POST', '/auth/v1/admin/users', {
    server: true,
    body: { email, password, email_confirm: true, user_metadata: { full_name: fullName } },
  });
  if (isAdmin) {
    execFileSync('docker', ['exec', 'supabase_db_campuscart', 'psql', '-U', 'postgres', '-c',
      `update public.profiles set role = 'admin' where id = '${id}'`]);
  }
  const { access_token: token } = await send('POST', '/auth/v1/token?grant_type=password', { body: { email, password } });
  return { id, email, password, name: fullName, token };
}

/** An action from docs/api.md, to prepare what a test is not about. */
export const call = (name, member, body) => send('POST', `/rest/v1/rpc/${name}`, { token: member.token, body });

export async function newListing(seller, title, { price = 10000, condition = 'good', campus = 'Huye', category = 'Books' } = {}) {
  const path = `${seller.id}/${randomUUID()}.png`;
  await send('POST', `/storage/v1/object/listing-photos/${path}`, { token: seller.token, body: readFileSync(photo), type: 'image/png' });
  const idOf = async (table, name) => (await send('GET', `/rest/v1/${table}?select=id&name=eq.${name}`))[0].id;
  return call('create_listing', seller, {
    title, condition, price_rwf: price, description: 'Used for one year, works well.', meeting_place: 'Library gate',
    category_id: await idOf('categories', category), campus_id: await idOf('campuses', campus), photo_paths: [path],
  });
}

/** The 6-digit code in the newest email to this address. */
export async function codeFor(email, subject) {
  for (let tries = 0; tries < 60; tries += 1) {
    const search = await fetch(`${env.MAILPIT_URL}/api/v1/search?query=${encodeURIComponent(`to:"${email}"`)}`);
    const found = (await search.json()).messages.find((message) => message.Subject === subject);
    if (found) {
      const mail = await (await fetch(`${env.MAILPIT_URL}/api/v1/message/${found.ID}`)).json();
      return mail.HTML.match(/\b\d{6}\b/)[0];
    }
    await new Promise((done) => setTimeout(done, 250));
  }
  throw new Error(`no email "${subject}" arrived`);
}

/** One browser with the app in it. Finds things by what a screen reader hears. */
class Person {
  constructor(page, problems) {
    this.page = page;
    page.on('pageerror', (error) => {
      // Leaving a page stops its open requests. Safari's engine reports that as
      // an error, in these words. At any other moment it is a real one.
      if (this.isLeaving && /due to access control checks\.$/.test(error.message)) return;
      problems.push(String(error));
    });
  }

  async open(path = '/') {
    this.isLeaving = true;
    await this.page.goto(path);
    this.isLeaving = false;
    // Flutter draws on a canvas, and describes it for screen readers when asked.
    await this.page.locator('flt-semantics-placeholder').evaluate((button) => button.click());
    await expect(this.page.locator('flt-semantics[role], flt-semantics h2, flt-semantics input').first()).toBeAttached();
  }

  button(name, options) {
    return this.page.getByRole('button', { name, ...options });
  }

  /** Waits until the page has been drawn some more times, however slow the computer is. */
  frames(count = 10) {
    return this.page.evaluate((left) => new Promise((done) => {
      const next = () => (left-- > 0 ? requestAnimationFrame(next) : done());
      next();
    }), count);
  }

  /** Clicks where Flutter draws the thing. Scrolling moves the description at
   *  once, but the drawing a moment later, and a click in between would land on
   *  whatever is still drawn there. */
  async click(target) {
    await target.scrollIntoViewIfNeeded();
    await this.frames();
    await target.click();
  }

  async tap(name, { role = 'button', exact = false } = {}) {
    await this.click(this.page.getByRole(role, { name, exact }).first());
  }

  /** Enters the text in one go, because on a slow computer every single key
   *  costs up to half a second. Then looks if it really arrived. */
  async type(label, text) {
    const field = this.page.getByRole('textbox', { name: label }).first();
    await expect(async () => {
      await this.click(field);
      // Flutter can still move the keyboard to the field it saw the click on.
      // Typing before that is settled would change that other field.
      await this.frames();
      await expect(field).toBeFocused({ timeout: 1000 });
      await this.page.keyboard.press('ControlOrMeta+A');
      await this.page.keyboard.insertText(text);
      await expect(field).toHaveValue(text, { timeout: 1000 });
    }).toPass({ timeout: 45_000 });
  }

  async choose(label, option) {
    await this.tap(label);
    await this.tap(option, { role: 'menuitem', exact: true });
  }

  async addPhotos(...files) {
    const [chooser] = await Promise.all([this.page.waitForEvent('filechooser'), this.tap(/photo/i)]);
    await chooser.setFiles(files);
  }

  async signIn(member, next = '/') {
    await this.open(`/sign-in?next=${encodeURIComponent(next)}`);
    await this.type('Email', member.email);
    await this.type('Password', member.password);
    await this.tap('Sign in');
    await this.at(next);
    // Safari's engine gives up when a test opens the next address while Flutter
    // is still writing this one into the history.
    await this.frames();
  }

  at(path) {
    return expect(this.page).toHaveURL(typeof path === 'string' ? (url) => url.pathname === path : path);
  }

  /** Text on the page, also when it is part of a button's name. */
  async sees(text) {
    await expect.poll(() => this.page.locator('flutter-view').ariaSnapshot(), { timeout: 30_000 }).toContain(text);
  }

  async doesNotSee(text) {
    await expect.poll(() => this.page.locator('flutter-view').ariaSnapshot()).not.toContain(text);
  }
}

/** `person()` opens a new browser, so two people can use the app together. */
export const test = base.extend({
  person: async ({ browser }, use, testInfo) => {
    const contexts = [];
    const problems = [];
    await use(async (options = {}) => {
      const context = await browser.newContext({ ...testInfo.project.use, ...options });
      contexts.push(context);
      const page = await context.newPage();
      return new Person(page, problems);
    });
    if (testInfo.status !== testInfo.expectedStatus) {
      for (const [index, context] of contexts.entries()) {
        await testInfo.attach(`person ${index + 1}`, { body: await context.pages()[0].screenshot(), contentType: 'image/png' });
      }
    }
    await Promise.all(contexts.map((context) => context.close()));
    expect(problems, 'errors in the page').toEqual([]);
  },
});
export { expect };
