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
  language: Language;
};

type Language = 'en' | 'fr' | 'rw';

const money = (amount: number) => `RWF ${amount.toLocaleString('en-US')}`;

// Names and titles are written by members, so they must not become HTML.
const safe = (text: string) =>
  text.replace(/[&<>"']/g, (sign) => `&#${sign.charCodeAt(0)};`);

/** The sentences of the emails. The words are the same as in assets/words/. */
const words = {
  en: {
    hello: 'Hello',
    newOffer: (title: string) => `New offer for ${title}`,
    newMessage: (title: string) => `New message about ${title}`,
    offers: (name: string, amount: string, title: string, price: string) =>
      `${name} offers ${amount} for ${title}. Your price is ${price}.`,
    wrote: (name: string, title: string) => `${name} wrote to you about ${title}.`,
    answerOffer: 'You have 48 hours to accept or decline it in CampusCart.',
    answerMessage: 'Open CampusCart to read it and answer.',
    seeOffer: 'See the offer',
    readMessage: 'Read the message',
    why: 'You get this email because you use CampusCart. To stop these emails, open Me, then Edit profile.',
  },
  fr: {
    hello: 'Bonjour',
    newOffer: (title: string) => `Nouvelle offre pour ${title}`,
    newMessage: (title: string) => `Nouveau message sur ${title}`,
    offers: (name: string, amount: string, title: string, price: string) =>
      `${name} offre ${amount} pour ${title}. Votre prix est de ${price}.`,
    wrote: (name: string, title: string) => `${name} vous a écrit au sujet de ${title}.`,
    answerOffer: "Vous avez 48 heures pour l'accepter ou la refuser dans CampusCart.",
    answerMessage: 'Ouvrez CampusCart pour le lire et répondre.',
    seeOffer: "Voir l'offre",
    readMessage: 'Lire le message',
    why: 'Vous recevez cet email parce que vous utilisez CampusCart. Pour ne plus en recevoir, ouvrez Moi, puis Modifier le profil.',
  },
  rw: {
    hello: 'Muraho',
    newOffer: (title: string) => `Igiciro gishya cyatanzwe kuri ${title}`,
    newMessage: (title: string) => `Ubutumwa bushya kuri ${title}`,
    offers: (name: string, amount: string, title: string, price: string) =>
      `${name} aratanga ${amount} kuri ${title}. Igiciro cyawe ni ${price}.`,
    wrote: (name: string, title: string) => `${name} yakwandikiye kuri ${title}.`,
    answerOffer: 'Ufite amasaha 48 yo kucyemera cyangwa kucyanga muri CampusCart.',
    answerMessage: 'Fungura CampusCart ubusome kandi usubize.',
    seeOffer: 'Kureba igiciro',
    readMessage: 'Gusoma ubutumwa',
    why: 'Ubonye iyi imeri kuko ukoresha CampusCart. Kugira ngo utazongera kuzibona, fungura Njye, hanyuma Guhindura umwirondoro.',
  },
};

/** The email for one offer or one chat with unread messages. */
export function write(email: Due, site: string) {
  const { member_name, other_name, title, amount_rwf, price_rwf } = email;
  const isOffer = amount_rwf !== null;
  const say = words[email.language] ?? words.en;
  const subject = isOffer ? say.newOffer(title) : say.newMessage(title);
  const news = isOffer
    ? say.offers(other_name, money(amount_rwf), title, money(price_rwf))
    : say.wrote(other_name, title);
  const next = isOffer ? say.answerOffer : say.answerMessage;
  const link = new URL(isOffer ? `/listing/${email.listing_id}` : `/chats/${email.conversation_id}`, site).href;

  return {
    to: email.address,
    subject,
    text: `${say.hello} ${member_name},\n\n${news}\n\n${next}\n${link}\n\n${say.why}\n`,
    html: `<div style="font-family: Arial, sans-serif; font-size: 16px; line-height: 1.5; color: #1f2937; max-width: 480px">
  <p>${say.hello} ${safe(member_name)},</p>
  <p>${safe(news)}</p>
  <p>${next}</p>
  <p style="margin: 24px 0"><a href="${link}" style="background: #000000; color: #ffffff; padding: 12px 24px; border-radius: 24px; text-decoration: none">${isOffer ? say.seeOffer : say.readMessage}</a></p>
  <p style="font-size: 13px; color: #4b5563">${say.why}</p>
</div>`,
  };
}
