export type Due = {
  id: string;
  address: string;
  member_name: string;
  other_name: string;
  title: string;
  amount_rwf: number | null;
  price_rwf: number;
  listing_id: string;
  conversation_id: string | null;
};

const money = (amount: number) => `RWF ${amount.toLocaleString('en-US')}`;

// Names and titles are written by members, so they must not become HTML.
const safe = (text: string) =>
  text.replace(/[&<>"']/g, (sign) => `&#${sign.charCodeAt(0)};`);

/** The email for one offer or one chat with unread messages. */
export function write(email: Due, site: string) {
  const { member_name, other_name, title, amount_rwf, price_rwf } = email;
  const isOffer = amount_rwf !== null;
  const subject = isOffer ? `New offer for ${title}` : `New message about ${title}`;
  const news = isOffer
    ? `${other_name} offers ${money(amount_rwf)} for ${title}. Your price is ${money(price_rwf)}.`
    : `${other_name} wrote to you about ${title}.`;
  const next = isOffer
    ? 'You have 48 hours to accept or decline it in CampusCart.'
    : 'Open CampusCart to read it and answer.';
  const why = 'You get this email because you use CampusCart. To stop these emails, open Me, then Edit profile.';
  const link = new URL(isOffer ? `/listing/${email.listing_id}` : `/chats/${email.conversation_id}`, site).href;

  return {
    to: email.address,
    subject,
    text: `Hello ${member_name},\n\n${news}\n\n${next}\n${link}\n\n${why}\n`,
    html: `<div style="font-family: Arial, sans-serif; font-size: 16px; line-height: 1.5; color: #1f2937; max-width: 480px">
  <p>Hello ${safe(member_name)},</p>
  <p>${safe(news)}</p>
  <p>${next}</p>
  <p style="margin: 24px 0"><a href="${link}" style="background: #000000; color: #ffffff; padding: 12px 24px; border-radius: 24px; text-decoration: none">${isOffer ? 'See the offer' : 'Read the message'}</a></p>
  <p style="font-size: 13px; color: #4b5563">${why}</p>
</div>`,
  };
}
