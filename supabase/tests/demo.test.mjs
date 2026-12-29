// Runs tool/demo.mjs twice against a local Supabase, then the SQL from
// docs/deployment.md that takes the items off again.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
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

const addDemo = () => execFileSync('node', ['tool/demo.mjs'], {
  cwd: root,
  encoding: 'utf8',
  env: { ...process.env, SUPABASE_URL: env.API_URL, SUPABASE_PUBLISHABLE_KEY: env.PUBLISHABLE_KEY, SUPABASE_SECRET_KEY: env.SECRET_KEY },
});

async function onSale() {
  const path = '/rest/v1/listings?select=title,description,condition,faults,seller:profiles!listings_seller_id_fkey!inner(full_name),listing_photos(path)&status=eq.on_sale&seller.full_name=like.*(demo)';
  const answer = await fetch(env.API_URL + path, { headers: { apikey: env.PUBLISHABLE_KEY } });
  const body = await answer.json();
  assert.equal(answer.status, 200, JSON.stringify(body));
  return body;
}

test('demo items go on sale once, say that they are demos, and can be taken off', async () => {
  addDemo();
  const items = await onSale();
  assert.equal(items.length, 11);
  for (const item of items) {
    assert.match(item.description, /This is a demo item\. It is not really for sale\.$/, item.title);
    const photo = await fetch(`${env.API_URL}/storage/v1/object/public/listing-photos/${item.listing_photos[0].path}`);
    assert.equal(photo.status, 200, item.title);
  }
  const conditions = new Set(items.map(({ condition }) => condition));
  assert.deepEqual([...conditions].sort(), ['fair', 'good', 'like_new', 'new', 'worn']);

  addDemo();
  assert.equal((await onSale()).length, 11, 'a second run adds nothing');

  const doc = readFileSync(new URL('docs/deployment.md', root), 'utf8');
  const [sql] = doc.match(/with hidden as \([\s\S]*?;/);
  execFileSync('docker', ['exec', 'supabase_db_campuscart', 'psql', '-v', 'ON_ERROR_STOP=1', '-U', 'postgres', '-c', sql]);
  assert.equal((await onSale()).length, 0);

  addDemo();
  assert.equal((await onSale()).length, 11, 'hidden items come back');
});
