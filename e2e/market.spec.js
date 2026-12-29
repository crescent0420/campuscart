import { call, expect, newListing, newMember, photo, test, unique } from './support.js';

test('S1, S2, P3, B4: post an item, and buyers see each price change', async ({ person }) => {
  const [member, title] = [await newMember('Seller'), unique('Desk lamp')];
  const seller = await person();
  await seller.signIn(member, '/sell');
  await seller.addPhotos(photo, photo);
  await seller.type('What are you selling', title);
  await seller.choose('Category', 'Furniture');
  await seller.tap('Used', { exact: true });
  await seller.choose('Condition', 'Good');
  await seller.type('Price', '8000');
  await seller.type('Description', 'Bends in every direction.');
  await seller.type('Known faults', 'A small scratch');
  await seller.choose('Campus', 'Huye');
  await seller.type('Meeting place', 'Library gate');
  await seller.tap('Put on sale');
  await seller.at(/\/listing\//);
  await seller.sees('It stays on sale for 60 days');

  await seller.tap('Edit');
  await seller.type('Price', '9500');
  await seller.tap('Save changes');
  await seller.sees('RWF 9,500');
  const address = new URL(seller.page.url()).pathname;

  const guest = await person();
  await guest.open(address);
  await guest.sees('Was RWF 8,000 until');
  await guest.sees('A small scratch');
  await guest.sees('Condition Used, good');
  await guest.sees('Photo 1 of 2');

  await seller.tap('Hide');
  await seller.tap('Hide item');
  await seller.sees('Only you can see it');
  await guest.open(address);
  await guest.doesNotSee(title);
  await seller.tap('Show it again');
  await seller.sees('It stays on sale for');
});

test('P2: an item saved on one device is there on another', async ({ person }) => {
  const [buyer, seller, title] = [await newMember('Buyer'), await newMember('Seller'), unique('Kettle')];
  const id = await newListing(seller, title);
  const laptop = await person({ viewport: { width: 1280, height: 860 } });
  await laptop.signIn(buyer, `/listing/${id}`);
  await laptop.tap('Save this item');
  await expect(laptop.button('Remove from saved')).toBeVisible();
  const phone = await person();
  await phone.signIn(buyer, '/saved');
  await phone.sees(title);
});

test('P4, S3, S5, P6, S6, B9, B12: from the offers to the ratings', async ({ person }) => {
  test.slow();
  const [sellerAccount, buyerAccount, rival] = await Promise.all([newMember('Seller'), newMember('Buyer'), newMember('Rival')]);
  const title = unique('Bicycle');
  const id = await newListing(sellerAccount, title, { price: 90000 });
  await call('make_offer', rival, { listing_id: id, amount_rwf: 70000 });
  const [seller, buyer] = [await person(), await person({ colorScheme: 'dark' })];
  await Promise.all([seller.signIn(sellerAccount), buyer.signIn(buyerAccount, `/listing/${id}`)]);

  await buyer.tap('Make an offer');
  await buyer.type('Your offer', '80000');
  await buyer.tap('Send offer');
  await buyer.sees('You offered RWF 80,000');
  await buyer.tap('Withdraw offer');
  await buyer.tap('Make an offer');
  await buyer.type('Your offer', '95000');
  await buyer.tap('Send offer');
  await buyer.sees('You offered RWF 95,000');

  await seller.open('/me/listings');
  await seller.sees('2 offers to answer');
  await seller.tap(new RegExp(title));
  await seller.sees('RWF 95,000');
  await seller.sees('RWF 70,000');
  // The highest offer comes first.
  await seller.tap('Accept');
  await seller.sees(`Sell to ${buyerAccount.name} for RWF 95,000?`);
  await seller.tap('Accept offer');
  await seller.sees('Reserved. Follow the handover');

  await seller.open('/me/sales');
  await seller.tap('I handed it over');
  await seller.sees('Handed over. Waiting for');
  await buyer.open('/me/sales');
  await buyer.tap('I received it');
  await buyer.sees('This completes the purchase');
  await buyer.button('I received it').last().click();
  await buyer.sees('Complete since');
  await buyer.tap(/^Rate /);
  await buyer.tap('5 stars');
  await buyer.type('Comment', 'Honest and on time.');
  await buyer.tap('Send rating');
  await buyer.sees('You gave');

  await seller.open('/me/sales');
  await seller.tap(/^Rate /);
  await seller.tap('4 stars');
  await seller.tap('Send rating');
  await seller.sees('You gave');
  await seller.open('/me/listings');
  await seller.sees('Sold (1)');

  const guest = await person();
  await guest.open(`/member/${sellerAccount.id}`);
  await guest.sees('5.0 from 1 rating, 1 sale');
  await guest.sees('Honest and on time.');
});

test('S4: a cancelled sale puts the item back, and the buyer sees the reason', async ({ person }) => {
  const [seller, buyer, title] = [await newMember('Seller'), await newMember('Buyer'), unique('Stool')];
  const id = await newListing(seller, title);
  await call('accept_offer', seller, { offer_id: await call('make_offer', buyer, { listing_id: id, amount_rwf: 9000 }) });
  const [one, two] = [await person(), await person()];
  await Promise.all([one.signIn(seller, '/me/sales'), two.signIn(buyer, '/me/sales')]);
  await one.tap('Cancel sale');
  await one.type('Reason', 'The buyer did not come');
  await one.tap('Cancel it');
  await one.sees('Cancelled: The buyer did not come');
  await two.open('/me/sales');
  await two.sees('Cancelled: The buyer did not come');
  await two.open(`/listing/${id}`);
  await expect(two.button('Make an offer')).toBeVisible();
});

test('P5: two people chat live, and Back returns to the item', async ({ person }) => {
  const [seller, buyer] = [await newMember('Seller'), await newMember('Buyer')];
  const title = unique('Guitar');
  const id = await newListing(seller, title);
  const [one, two] = [await person(), await person()];
  await Promise.all([one.signIn(seller, '/chats'), two.signIn(buyer, `/listing/${id}`)]);
  await two.tap('Chat with the seller');
  await two.type('Write a message', 'Is it still there?');
  await two.page.keyboard.press('Enter');
  await one.sees('Is it still there?');
  await one.tap(new RegExp(buyer.name));
  await one.type('Write a message', 'Yes. Library gate at noon?');
  await one.tap('Send', { exact: true });
  await two.sees('They: Yes. Library gate at noon?');

  await expect(two.page).toHaveTitle(`${seller.name} - CampusCart`);
  await two.page.goBack();
  await expect(two.page).toHaveTitle(`${title} - CampusCart`);
  await two.at(`/listing/${id}`);
  await expect(two.button('Chat with the seller')).toBeEnabled();
});

test('P1: an item opened from a link shows its photo', async ({ person }) => {
  const id = await newListing(await newMember('Aline'), unique('Desk lamp'));
  const guest = await person();
  await guest.open(`/listing/${id}`);
  // Safari's engine once kept the photo back until something else moved, so
  // this looks at the drawing itself. An empty box makes a tiny picture file.
  const clip = { x: 0, y: 60, width: 390, height: 300 };
  await expect.poll(async () => (await guest.page.screenshot({ clip })).length).toBeGreaterThan(2500);
});
