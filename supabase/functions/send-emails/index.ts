// Sends the emails that the database says are due (B18). The database wakes
// this function every minute when there is something to send. The request
// itself carries nothing, so calling it from outside changes nothing.
import nodemailer from 'npm:nodemailer@11.4.1';
import { type Due, write } from './write.ts';

const need = (name: string) => Deno.env.get(name) ?? fail(`${name} is not set`);
const fail = (text: string): never => {
  throw new Error(text);
};

const secretKey = () =>
  Deno.env.has('SUPABASE_SECRET_KEYS')
    ? JSON.parse(need('SUPABASE_SECRET_KEYS')).default
    : need('SUPABASE_SERVICE_ROLE_KEY');

async function ask(action: string, fields = {}) {
  const answer = await fetch(`${need('SUPABASE_URL')}/rest/v1/rpc/${action}`, {
    method: 'POST',
    headers: { apikey: secretKey(), 'content-type': 'application/json' },
    body: JSON.stringify(fields),
  });
  if (!answer.ok) fail(`${action} answered ${answer.status}`);
  return answer;
}

Deno.serve(async (request) => {
  if (request.method !== 'POST') return new Response('Only POST', { status: 405 });
  // Check the settings first: an email that is taken but not sent waits 10 minutes.
  const site = need('SITE_URL');
  const port = Number(Deno.env.get('SMTP_PORT') ?? 465);
  const user = need('SMTP_USER');
  const mailer = nodemailer.createTransport({
    host: Deno.env.get('SMTP_HOST') ?? 'smtp.gmail.com',
    port,
    secure: port === 465,
    // Google shows app passwords with spaces, which are not part of them.
    auth: port === 465 ? { user, pass: need('SMTP_PASSWORD').replace(/\s/g, '') } : undefined,
    connectionTimeout: 10_000,
  });

  const due: Due[] = await (await ask('take_emails')).json();
  let sent = 0;
  for (const email of due) {
    try {
      await mailer.sendMail({ from: { name: 'CampusCart', address: user }, ...write(email, site) });
      await ask('email_sent', { email_id: email.id });
      sent += 1;
    } catch (error) {
      // The database hands it out again after 10 minutes, 3 times at most.
      console.error(`Email ${email.id} was not sent:`, (error as Error).message);
    }
  }
  return Response.json({ due: due.length, sent });
});
