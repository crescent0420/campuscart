// Puts demo items on sale. Safe to run twice. docs/deployment.md says how to
// run it for the live site, and how to take the items off again.
//   SUPABASE_URL=... SUPABASE_PUBLISHABLE_KEY=... SUPABASE_SECRET_KEY=... node tool/demo.mjs
//
// The secret key only makes the demo sellers. Everything else is done as those
// sellers, with the same requests as the app, so every rule applies to them.
// Their passwords are random, new in every run and never shown.
import { randomBytes, randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';

const setting = (name) => {
  const value = process.env[name]?.trim();
  if (!value) throw new Error(`${name} is missing`);
  return value.replace(/\/+$/, '');
};
const api = setting('SUPABASE_URL');
const publicKey = setting('SUPABASE_PUBLISHABLE_KEY');
const secretKey = setting('SUPABASE_SECRET_KEY');

// The addresses are allowed by the migration demo_sellers.
// The newest item gets the largest photo, so the bicycle comes last.
const sellers = { grace: 'Grace (demo)', jean: 'Jean (demo)', aline: 'Aline (demo)', eric: 'Eric (demo)' };

const items = [
  { seller: 'aline', photo: 'laptop', title: 'Laptop, 8 GB memory', category: 'Electronics', condition: 'good', price: 180000, newPrice: 165000, campus: 'Nyarugenge', place: 'Main library entrance', text: 'Holds a charge for about 4 hours. Comes with its charger.', faults: 'One key is loose, and there is a small dent on the lid.' },
  { seller: 'grace', photo: 'phone', title: 'Smartphone, 64 GB', category: 'Electronics', condition: 'fair', price: 140000, campus: 'Huye', place: 'Student restaurant', text: 'Works with every network. Charger included.', faults: 'Scratches on the back. The battery lasts half a day.' },
  { seller: 'eric', photo: 'headphones', title: 'Wireless headphones', category: 'Electronics', condition: 'new', price: 25000, campus: 'Remera', place: 'Main gate', text: 'Never used and still in the box. A gift I do not need.' },
  { seller: 'jean', photo: 'books', title: 'Business books, set of 8', category: 'Books', condition: 'like_new', price: 30000, campus: 'Gikondo', place: 'Library entrance', text: 'Good for entrepreneurship and management classes. No notes inside.' },
  { seller: 'jean', photo: 'notebook', title: 'Large notebook with pen', category: 'Books', condition: 'new', price: 2500, campus: 'Gikondo', place: 'Library entrance', text: 'Lined pages, never written in. I have five of them.' },
  { seller: 'aline', photo: 'bag', title: 'Navy backpack', category: 'Clothing', condition: 'new', price: 15000, campus: 'Nyarugenge', place: 'Main library entrance', text: 'Fits a 15 inch laptop. The label is still on it.' },
  { seller: 'grace', photo: 'lamp', title: 'Reading lamp', category: 'Furniture', condition: 'good', price: 8000, campus: 'Huye', place: 'Hostel reception', text: 'Bends in every direction. The bulb is included.', faults: 'The switch is a little stiff.' },
  { seller: 'grace', photo: 'chair', title: 'Wooden stool', category: 'Furniture', condition: 'worn', price: 5000, campus: 'Huye', place: 'Hostel reception', text: 'Strong enough for daily use in a small room.', faults: 'The paint is worn off and one leg is slightly shorter.' },
  { seller: 'eric', photo: 'guitar', title: 'Acoustic guitar', category: 'Others', condition: 'like_new', price: 60000, campus: 'Nyagatare', place: 'Main gate', text: 'Played only a few times. It got new strings last month.' },
  { seller: 'jean', photo: 'kettle', title: 'Metal kettle', category: 'Others', condition: 'fair', price: 6500, campus: 'Rukara', place: 'Hostel reception', text: 'Holds about 2 litres. Works on gas and on charcoal.', faults: 'Some dents, and dark marks at the bottom.' },
  { seller: 'eric', photo: 'bike', title: 'City bicycle', category: 'Others', condition: 'good', price: 90000, newPrice: 95000, campus: 'Busogo', place: 'Main gate', text: 'New tyres since October. I am moving closer to campus.', faults: 'The back brake needs adjusting soon.' },
];

async function send(method, path, { token, body, type = 'application/json', key = publicKey } = {}) {
  const answer = await fetch(api + path, {
    method,
    headers: { apikey: key, 'content-type': type, ...(token && { authorization: `Bearer ${token}` }) },
    body: body === undefined || Buffer.isBuffer(body) ? body : JSON.stringify(body),
    signal: AbortSignal.timeout(60_000),
  });
  const text = await answer.text();
  if (!answer.ok) throw new Error(`${method} ${path.split('?')[0]} answered ${answer.status}: ${text}`);
  return text ? JSON.parse(text) : null;
}
const asServer = (method, path, body) => send(method, path, { key: secretKey, body });

const { users } = await asServer('GET', '/auth/v1/admin/users?per_page=1000');

async function signIn(slug) {
  const email = `demo-${slug}@example.com`;
  const password = randomBytes(18).toString('hex');
  const known = users.find((user) => user.email === email);
  if (known) await asServer('PUT', `/auth/v1/admin/users/${known.id}`, { password });
  else await asServer('POST', '/auth/v1/admin/users', { email, password, email_confirm: true, user_metadata: { full_name: sellers[slug] } });
  const session = await send('POST', '/auth/v1/token?grant_type=password', { body: { email, password } });
  return { id: session.user.id, token: session.access_token };
}

const idsOf = async (table) => Object.fromEntries((await send('GET', `/rest/v1/${table}?select=id,name`)).map((row) => [row.name, row.id]));
const [categories, campuses] = [await idsOf('categories'), await idsOf('campuses')];

for (const slug of Object.keys(sellers)) {
  const me = await signIn(slug);
  const act = (name, body) => send('POST', `/rest/v1/rpc/${name}`, { token: me.token, body });
  const mine = await send('GET', `/rest/v1/listings?select=id,title,status&seller_id=eq.${me.id}`, { token: me.token });

  for (const item of items.filter(({ seller }) => seller === slug)) {
    const old = mine.filter(({ title }) => title === item.title);
    const resting = old.find(({ status }) => ['hidden', 'expired'].includes(status));
    if (old.some(({ status }) => ['on_sale', 'reserved'].includes(status))) {
      console.log(`already there: ${item.title}`);
      continue;
    }
    if (resting) {
      await act('relist_listing', { listing_id: resting.id });
      console.log(`on sale again: ${item.title}`);
      continue;
    }
    const path = `${me.id}/${randomUUID()}.jpg`;
    await send('POST', `/storage/v1/object/listing-photos/${path}`, {
      token: me.token, type: 'image/jpeg', body: readFileSync(new URL(`demo/${item.photo}.jpg`, import.meta.url)),
    });
    const id = await act('create_listing', {
      title: item.title, description: `${item.text}\n\nThis is a demo item. It is not really for sale.`,
      category_id: categories[item.category], condition: item.condition, price_rwf: item.price,
      campus_id: campuses[item.campus], meeting_place: item.place, photo_paths: [path], faults: item.faults ?? '',
    });
    // Two prices move, one down and one up, to show the price history.
    if (item.newPrice) await send('PATCH', `/rest/v1/listings?id=eq.${id}`, { token: me.token, body: { price_rwf: item.newPrice } });
    console.log(`on sale: ${item.title}`);
  }
}
