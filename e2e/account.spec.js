import { codeFor, expect, newEmail, newListing, newMember, newPassword, photo, test, unique } from './support.js';

test('V1, P1, B3: a guest searches, filters and opens an item', async ({ person }) => {
  const seller = await newMember('Seller');
  const word = unique('Chair');
  await Promise.all([
    newListing(seller, `${word} one`, { price: 4000, campus: 'Huye' }),
    newListing(seller, `${word} two`, { price: 9000, campus: 'Remera', condition: 'new' }),
  ]);
  const guest = await person();
  await guest.open();
  await guest.tap('Search', { exact: true });
  await guest.type('Search', word);
  await guest.page.keyboard.press('Enter');
  await guest.sees('RWF 4,000');
  await guest.sees('RWF 9,000');

  await guest.tap('Used', { role: 'checkbox', exact: true });
  await guest.doesNotSee('RWF 9,000');
  await guest.tap('New', { role: 'checkbox', exact: true });
  await guest.sees('RWF 9,000');
  await guest.doesNotSee('RWF 4,000');
  await guest.tap('New and used', { role: 'checkbox' });
  await guest.sees('RWF 4,000');

  await guest.tap('Filter and sort');
  await guest.tap('Remera', { role: 'checkbox' });
  await guest.tap('Show items');
  await guest.doesNotSee('RWF 4,000');
  await guest.tap(new RegExp(`^New ${word} two`));
  await guest.at(/\/listing\//);
  await guest.sees('Used for one year, works well.');
});

test('V2, B1: sign up with a UR email and the emailed code', async ({ person }) => {
  const [email, password] = [newEmail(), newPassword()];
  const visitor = await person();
  await visitor.open('/sign-up?next=/sell');
  await visitor.type('Your name', 'Claudine Ishimwe');
  await visitor.type('Email', 'someone@example.com');
  await visitor.type('Password', password);
  await visitor.tap('Create account');
  await visitor.sees('Use your University of Rwanda email');

  await visitor.type('Email', email);
  await visitor.tap('Create account');
  await visitor.sees('Check your email');
  const code = await codeFor(email, 'Your CampusCart code');
  await visitor.type('Code from the email', code === '000000' ? '000001' : '000000');
  await visitor.tap('Confirm');
  await visitor.sees('This code is wrong or too old');
  await visitor.type('Code from the email', code);
  await visitor.tap('Confirm');
  await visitor.at('/sell');
});

test('U1: stay signed in, sign out, and reset the password', async ({ person }) => {
  const member = await newMember('Aline');
  const aline = await person();
  await aline.signIn(member, '/me');
  await aline.open('/me');
  await aline.sees(member.name);
  await aline.tap('Sign out');
  await expect(aline.button('Sign in')).toBeVisible();

  await aline.open('/reset-password');
  await aline.type('Email', member.email);
  await aline.tap('Send code');
  await aline.type('Code from the email', await codeFor(member.email, 'Your CampusCart password code'));
  const password = newPassword();
  await aline.type('New password', password);
  await aline.tap('Save new password');
  await aline.at('/');
  const phone = await person();
  await phone.signIn({ ...member, password }, '/me');
  await phone.sees(member.name);
});

test('U2, B13: others see my new name, photo and campus, but never my email', async ({ person }) => {
  const member = await newMember('Eric');
  const name = unique('Eric Nkurunziza');
  const eric = await person();
  await eric.signIn(member, '/me/edit');
  await eric.type('Your name', name);
  await eric.choose(/Campus/, 'Rukara');
  await eric.addPhotos(photo);
  await eric.tap('Save profile');
  await eric.sees('Profile saved');

  const guest = await person();
  const answers = [];
  guest.page.on('response', (answer) => answers.push(answer.text().catch(() => '')));
  const image = guest.page.waitForResponse((answer) => answer.url().includes('/profile-photos/'));
  await guest.open(`/member/${member.id}`);
  await guest.sees(name);
  await guest.sees('Rukara, joined');
  expect((await image).ok()).toBe(true);
  expect((await Promise.all(answers)).join()).not.toContain(member.email);
});

test('U2, B18: I turn the emails about offers and messages off, and the choice stays', async ({ person }) => {
  const eric = await person();
  await eric.signIn(await newMember('Eric'), '/me/edit');
  const emails = eric.page.getByRole('switch', { name: /Email me/ });
  await expect(emails).toBeChecked();
  await emails.click();
  await expect(emails).not.toBeChecked();
  await eric.tap('Save profile');
  await eric.sees('Profile saved');
  await eric.open('/me/edit');
  await expect(emails).not.toBeChecked();
});

test('U3: I switch to Kinyarwanda, and the app and my emails stay in it', async ({ person }) => {
  const eric = await person();
  const member = await newMember('Eric');
  await eric.signIn(member);
  const saved = eric.page.waitForResponse((answer) => answer.url().includes('/profiles') && answer.request().method() === 'PATCH');
  await eric.tap('Language');
  await eric.tap('Ikinyarwanda', { role: 'menuitem' });
  await eric.sees('Shaka ibyo ukeneye kuri kampisi');
  expect((await saved).ok()).toBe(true);
  await eric.open('/me');
  await eric.sees('Amatangazo yanjye');
  await eric.doesNotSee('My listings');
});
