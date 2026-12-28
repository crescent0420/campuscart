#!/usr/bin/env bash
# Two things happen at the same moment. pgTAP tests use one connection, so
# they cannot show this. Here one connection does its action and holds it open
# while a second one tries. Run it after "supabase db start":
#   bash supabase/tests/concurrency.sh
# It works on the local database only and leaves test rows behind; run
# "supabase db reset" to clear them.
set -euo pipefail

db="supabase_db_$(sed -n 's/.*"project_id": *"\([^"]*\)".*/\1/p' "$(dirname "$0")/../config.jsonc" | head -n 1)"
sql() { docker exec -i "$db" psql -U postgres -v ON_ERROR_STOP=1 -qtA; }

# Usage: as_member <id> <sql>  (runs the sql as this member in one transaction)
as_member() {
  printf "begin; select set_config('request.jwt.claims', '{\"sub\":\"%s\"}', true) \\\\g /dev/null
set local role authenticated; %s commit;" "$1" "$2" | sql
}

new_member() {
  printf "insert into auth.users (id, aud, role, email, email_confirmed_at)
    select id, 'authenticated', 'authenticated', 'c' || replace(id::text, '-', '') || '@ur.ac.rw', now()
    from gen_random_uuid() id returning id;" | sql
}

upload() { # owner, file name
  echo "insert into storage.objects (bucket_id, name) values ('listing-photos', '$1/$2') returning name;" | sql
}

post() { # seller, title
  as_member "$1" "select public.create_listing('$2', 'Made by the concurrency check.',
    (select id from public.categories where slug = 'books'), 'good', 5000,
    (select id from public.campuses where name = 'Huye'), 'Gate',
    array['$(upload "$1" "p$RANDOM$RANDOM$RANDOM.jpg")']);"
}

expect() { # what, wanted, found
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: wanted $2, found $3"; exit 1; fi
}

refused_with() { # what, code, file with the error
  if grep -q "$2" "$3"; then echo "ok   $1"; else echo "FAIL $1: wanted $2, found:"; cat "$3"; exit 1; fi
}

errors=$(mktemp)
trap 'rm -f "$errors"' EXIT

seller=$(new_member); first=$(new_member); second=$(new_member)

# B9: two accepts at once leave one sale.
item=$(post "$seller" 'Two accepts')
offer1=$(as_member "$first" "select public.make_offer('$item', 5000);")
offer2=$(as_member "$second" "select public.make_offer('$item', 6000);")
as_member "$seller" "select public.accept_offer('$offer1'); select pg_sleep(3);" > /dev/null &
sleep 1
if as_member "$seller" "select public.accept_offer('$offer2');" > /dev/null 2> "$errors"; then
  echo 'FAIL B9: both accepts went through'; exit 1
fi
wait $!
refused_with 'B9: the second accept is refused' LISTING_NOT_ON_SALE "$errors"
expect 'B9: one sale exists' 1 "$(echo "select count(*) from public.sales where listing_id = '$item';" | sql)"

# B9: a withdrawal during an accept comes too late.
item=$(post "$seller" 'Late withdrawal')
offer1=$(as_member "$first" "select public.make_offer('$item', 5000);")
as_member "$seller" "select public.accept_offer('$offer1'); select pg_sleep(3);" > /dev/null &
sleep 1
if as_member "$first" "select public.withdraw_offer('$offer1');" > /dev/null 2> "$errors"; then
  echo 'FAIL B9: an accepted offer was withdrawn'; exit 1
fi
wait $!
refused_with 'B9: an offer being accepted cannot be withdrawn' OFFER_NOT_OPEN "$errors"

# B6: two posts at once cannot pass the limit of 20 together.
for n in $(seq 1 19); do post "$second" "Item $n" > /dev/null; done
as_member "$second" "select public.create_listing('Item 20', 'Made by the concurrency check.',
  (select id from public.categories where slug = 'books'), 'good', 5000,
  (select id from public.campuses where name = 'Huye'), 'Gate', array['$(upload "$second" twenty.jpg)']);
  select pg_sleep(3);" > /dev/null &
sleep 1
if post "$second" 'Item 21' > /dev/null 2> "$errors"; then
  echo 'FAIL B6: 21 listings are on sale'; exit 1
fi
wait $!
refused_with 'B6: the 21st listing is refused' TOO_MANY_LISTINGS "$errors"
echo 'All concurrency checks passed.'
