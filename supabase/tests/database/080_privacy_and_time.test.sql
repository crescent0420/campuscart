begin;
select plan(3);

select is_empty($$select table_name, column_name from information_schema.columns
  where table_schema = 'public' and column_name ~ 'mail|phone'$$,
  'B13: no table or view that the app can read holds an email or phone number');
select tests.act_as(tests.new_member('Member'));
select throws_ok('select email from auth.users', '42501', null, 'B13: members cannot read the accounts');
reset role;
select is_empty($$select table_name, column_name from information_schema.columns
  where table_schema = 'public' and data_type = 'timestamp without time zone'$$,
  'B17: every time is stored with its zone, so as UTC');

select * from finish();
rollback;
