import { call, expect, newListing, newMember, test, unique } from './support.js';

test('M1, B14: report a chat and block the person', async ({ person }) => {
  const [seller, buyer] = [await newMember('Seller'), await newMember('Buyer')];
  const id = await newListing(seller, unique('Phone'));
  const chat = await call('open_conversation', buyer, { listing_id: id });
  await call('send_message', buyer, { conversation_id: chat, body: 'Pay me first' });
  const [one, two] = [await person(), await person()];
  await Promise.all([one.signIn(seller, `/chats/${chat}`), two.signIn(buyer, `/chats/${chat}`)]);
  await one.tap('More');
  await one.tap('Report', { role: 'menuitem' });
  await one.tap('Scam', { role: 'radio' });
  await one.tap('Send report');
  await one.sees('Report sent');
  await one.tap('More');
  await one.tap('Block', { role: 'menuitem' });
  await one.tap('Block', { exact: true });
  await one.sees('is blocked');
  await two.type('Write a message', 'Hello?');
  await two.tap('Send', { exact: true });
  await two.sees('cannot contact each other');
});

test('A1, A4: an admin sees the figures, answers a report and removes the listing', async ({ person }) => {
  const [admin, seller, buyer, title] = [
    await newMember('Admin', { isAdmin: true }), await newMember('Seller'), await newMember('Buyer'), unique('Fake laptop'),
  ];
  const id = await newListing(seller, title);
  await call('send_report', buyer, { about: 'listing', target_id: id, reason: 'fake_photo', details: 'From Google' });
  const one = await person({ viewport: { width: 1280, height: 2400 } });
  await one.signIn(admin, '/admin');
  await one.sees('items on sale');
  await one.sees(title);
  const report = one.page.getByRole('group', { name: new RegExp(title) });
  await report.getByRole('button', { name: 'Open listing' }).click();
  await one.tap('More');
  await one.tap(/Remove/, { role: 'menuitem' });
  await one.type('Reason', 'The photo is not real');
  await one.tap('Remove listing');
  await one.sees('removed');
  await one.open('/admin');
  await report.getByRole('button', { name: 'Agree' }).click();
  await one.type('Reason', 'The photo is not real');
  await one.button('Agree').last().click();
  await expect(report).toBeHidden();
  const guest = await person();
  await guest.open(`/listing/${id}`);
  await guest.doesNotSee(title);
});

test('A2, B15: a suspended member cannot offer until they are restored', async ({ person }) => {
  const [admin, member, seller] = [await newMember('Admin', { isAdmin: true }), await newMember('Member'), await newMember('Seller')];
  const id = await newListing(seller, unique('Bag'));
  const [one, two] = [await person(), await person()];
  await Promise.all([one.signIn(admin, '/admin'), two.signIn(member)]);
  await one.tap('Members', { role: 'tab' });
  await one.type('Find a member by name', member.name);
  await one.page.keyboard.press('Enter');
  await expect(one.button('Suspend')).toHaveCount(1);
  await one.tap('Suspend');
  await one.type('Reason', 'Sold a fake phone');
  await one.button('Suspend').last().click();
  await expect(one.button('Restore')).toBeVisible();

  await two.open('/me');
  await two.sees('Your account is suspended');
  await two.open(`/listing/${id}`);
  await two.tap('Make an offer');
  await two.tap('Send offer');
  await two.sees('Your account is suspended, so you cannot do this');

  await one.tap('Restore');
  await one.type('Reason', 'A mistake');
  await one.button('Restore').last().click();
  await expect(one.button('Suspend')).toBeVisible();
  await two.tap('Make an offer');
  await two.tap('Send offer');
  await two.sees('You offered');
});

test('A3: a new category appears for guests, and disappears when switched off', async ({ person }) => {
  const [admin, name] = [await newMember('Admin', { isAdmin: true }), unique('Sports')];
  const [one, guest] = [await person({ viewport: { width: 800, height: 3000 } }), await person()];
  await one.signIn(admin, '/admin');
  await one.tap('Lists', { role: 'tab' });
  await one.tap('Add category');
  await one.type('Name', name);
  await one.tap('Save', { exact: true });
  await one.sees(name);
  await guest.open();
  await guest.sees(name);
  await one.page.getByRole('switch', { name: `Show ${name}` }).click();
  await expect(one.page.getByRole('switch', { name: `Show ${name}` })).not.toBeChecked();
  await guest.open();
  await guest.doesNotSee(name);
});

test('members cannot open the admin page', async ({ person }) => {
  const member = await person();
  await member.signIn(await newMember('Member'));
  await member.open('/admin');
  await member.at('/me');
});
