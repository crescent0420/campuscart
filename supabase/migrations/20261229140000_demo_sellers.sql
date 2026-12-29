-- The four sellers of the demo items (tool/demo.mjs) may join without a UR
-- address (B1). example.com belongs to nobody, so no code can ever reach them.
insert into private.allowed_emails (email, note) values
  ('demo-aline@example.com', 'Demo seller'),
  ('demo-eric@example.com', 'Demo seller'),
  ('demo-grace@example.com', 'Demo seller'),
  ('demo-jean@example.com', 'Demo seller')
on conflict (email) do nothing;
