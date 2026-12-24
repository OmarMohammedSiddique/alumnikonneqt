-- AlumniKonneQt - RLS test suite (Sprint 1).
-- Run with: psql <local db url> -v ON_ERROR_STOP=1 -f supabase/tests/rls_tests.sql
-- Impersonates each role by setting the JWT claims RLS policies read.
-- Every scenario raises an exception (failing the run) if a policy misbehaves.

begin;

-- Seed users directly in auth.users; the on_auth_user_created trigger builds profiles.
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mentee@test.local',  '{"role":"mentee","full_name":"Mia Mentee"}',   now(), now()),
  ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mentor@test.local',  '{"role":"mentor","full_name":"Max Mentor"}',   now(), now()),
  ('00000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mentor2@test.local', '{"role":"mentor","full_name":"Nina Mentor"}',  now(), now()),
  ('00000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mod@test.local',     '{"role":"moderator","full_name":"Moe Mod"}',   now(), now()),
  ('00000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'admin@test.local',   '{"role":"admin","full_name":"Ada Admin"}',     now(), now()),
  ('00000000-0000-0000-0000-000000000006', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'evil@test.local',    '{"role":"mentee","full_name":"Eve Attacker"}', now(), now());

-- TEST 0: sign-up metadata cannot self-assign staff roles (clamped to mentee).
do $$ begin
  if (select role from public.profiles where id = '00000000-0000-0000-0000-000000000004') <> 'mentee' then
    raise exception 'FAIL 0: moderator self-assignment was not clamped';
  end if;
  if (select role from public.profiles where id = '00000000-0000-0000-0000-000000000005') <> 'mentee' then
    raise exception 'FAIL 0: admin self-assignment was not clamped';
  end if;
end $$;

-- Promote staff the legitimate way (superuser/service context).
update public.profiles set role = 'moderator' where id = '00000000-0000-0000-0000-000000000004';
update public.profiles set role = 'admin'     where id = '00000000-0000-0000-0000-000000000005';
-- Hide one mentor to test visibility.
update public.profiles set is_visible = false where id = '00000000-0000-0000-0000-000000000003';

-- Helper to impersonate a user for the rest of the transaction block.
create or replace function pg_temp.impersonate(uid text)
returns void language plpgsql as $$
begin
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', uid, 'role', 'authenticated')::text, true);
end $$;

create or replace function pg_temp.reset_role()
returns void language plpgsql as $$
begin
  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', '', true);
end $$;

-- ---------------------------------------------------------------------------
-- TEST 1: mentee sees visible profiles but not the hidden mentor.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
do $$ begin
  if exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000003') then
    raise exception 'FAIL 1: mentee can see a hidden profile';
  end if;
  if not exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000002') then
    raise exception 'FAIL 1: mentee cannot see a visible mentor';
  end if;
end $$;

-- TEST 2: hidden mentor can still see their own profile.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000003');
do $$ begin
  if not exists (select 1 from public.profiles where id = auth.uid()) then
    raise exception 'FAIL 2: hidden user cannot see own profile';
  end if;
end $$;

-- TEST 3: moderator sees hidden profiles.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000004');
do $$ begin
  if not exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000003') then
    raise exception 'FAIL 3: moderator cannot see hidden profile';
  end if;
end $$;

-- TEST 4: user can update own bio (and updated_at advances), but NOT another user's profile.
update public.profiles set updated_at = '2020-01-01T00:00:00Z' where id = '00000000-0000-0000-0000-000000000001';
select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
update public.profiles set bio = 'Aspiring data engineer' where id = auth.uid();
do $$ begin
  if (select bio from public.profiles where id = auth.uid()) <> 'Aspiring data engineer' then
    raise exception 'FAIL 4: user could not update own bio';
  end if;
  if (select updated_at from public.profiles where id = auth.uid()) <= '2020-01-01T00:00:00Z'::timestamptz then
    raise exception 'FAIL 4: protect_profile_columns did not advance updated_at';
  end if;
end $$;
update public.profiles set bio = 'hacked' where id = '00000000-0000-0000-0000-000000000002';
select pg_temp.reset_role();
do $$ begin
  if (select bio from public.profiles where id = '00000000-0000-0000-0000-000000000002') = 'hacked' then
    raise exception 'FAIL 4: user updated someone else''s profile';
  end if;
end $$;

-- TEST 5: privilege escalation blocked - mentee cannot change own role.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$ begin
  begin
    update public.profiles set role = 'admin' where id = auth.uid();
    raise exception 'FAIL 5: mentee changed own role to admin';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if; -- expected: trigger rejects
  end;
end $$;

-- TEST 6: embedding writes blocked for normal users (server-side only).
do $$ begin
  begin
    update public.profiles set embedding = array_fill(0.1, array[384])::extensions.vector(384)
      where id = auth.uid();
    raise exception 'FAIL 6: client wrote an embedding';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if; -- expected: trigger rejects
  end;
end $$;

-- TEST 7: member self-service visibility vs staff moderation priority.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
-- Mentee can hide own profile:
update public.profiles set member_visible = false where id = auth.uid();
do $$ begin
  if (select is_visible from public.profiles where id = auth.uid()) is not false then
    raise exception 'FAIL 7: setting member_visible=false did not make is_visible false';
  end if;
end $$;
-- Mentee can restore own profile visibility:
update public.profiles set member_visible = true where id = auth.uid();
do $$ begin
  if (select is_visible from public.profiles where id = auth.uid()) is not true then
    raise exception 'FAIL 7: setting member_visible=true did not make is_visible true';
  end if;
end $$;
-- Mentee cannot tamper with staff_hidden moderation flag:
do $$ begin
  begin
    update public.profiles set staff_hidden = true where id = auth.uid();
    raise exception 'FAIL 7: mentee altered staff_hidden';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;
select pg_temp.reset_role();
-- Staff moderates mentee profile:
select pg_temp.impersonate('00000000-0000-0000-0000-000000000004');
update public.profiles set is_visible = false where id = '00000000-0000-0000-0000-000000000006';
select pg_temp.reset_role();
-- Mentee attempts to toggle member_visible = true while staff-hidden:
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
update public.profiles set member_visible = true where id = auth.uid();
do $$ begin
  if (select is_visible from public.profiles where id = auth.uid()) is not false then
    raise exception 'FAIL 7: member visibility preference overrode staff moderation';
  end if;
  if (select staff_hidden from public.profiles where id = auth.uid()) is not true then
    raise exception 'FAIL 7: staff_hidden was unexpectedly cleared';
  end if;
end $$;
select pg_temp.reset_role();
-- Staff un-moderates mentee:
select pg_temp.impersonate('00000000-0000-0000-0000-000000000004');
update public.profiles set is_visible = true where id = '00000000-0000-0000-0000-000000000006';
select pg_temp.reset_role();
do $$ begin
  if (select is_visible from public.profiles where id = '00000000-0000-0000-0000-000000000006') is not true then
    raise exception 'FAIL 7: unhiding by staff did not restore profile visibility';
  end if;
end $$;
select pg_temp.reset_role();

-- TEST 8: moderator CAN toggle visibility; admin CAN change roles.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000004');
update public.profiles set is_visible = true where id = '00000000-0000-0000-0000-000000000003';
select pg_temp.reset_role();
do $$ begin
  if not (select is_visible from public.profiles where id = '00000000-0000-0000-0000-000000000003') then
    raise exception 'FAIL 8: moderator could not toggle visibility';
  end if;
end $$;
-- TEST 8b: moderator cannot edit another user's content fields.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000004');
do $$ begin
  begin
    update public.profiles set bio = 'moderator overreach'
      where id = '00000000-0000-0000-0000-000000000001';
    raise exception 'FAIL 8b: moderator edited another profile''s bio';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;
select pg_temp.reset_role();
select pg_temp.impersonate('00000000-0000-0000-0000-000000000005');
update public.profiles set role = 'mentor' where id = '00000000-0000-0000-0000-000000000006';
select pg_temp.reset_role();
do $$ begin
  if (select role from public.profiles where id = '00000000-0000-0000-0000-000000000006') <> 'mentor' then
    raise exception 'FAIL 8: admin could not change a role';
  end if;
end $$;
-- put Eve back to mentee for later tests
update public.profiles set role = 'mentee' where id = '00000000-0000-0000-0000-000000000006';

-- TEST 8c: outcomes the admin page relies on (#22). The app maps these exact
-- trigger messages to a permission denial and treats zero affected rows as a
-- stale or inaccessible target rather than success.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000004');
do $$ begin
  begin
    update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-000000000006';
    raise exception 'FAIL 8c: moderator changed a role';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
    if sqlerrm <> 'only admins can change roles' then
      raise exception 'FAIL 8c: unexpected moderator role error: %', sqlerrm;
    end if;
  end;
end $$;
select pg_temp.reset_role();
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$
declare affected integer;
begin
  update public.profiles set is_visible = false where id = '00000000-0000-0000-0000-000000000002';
  get diagnostics affected = row_count;
  if affected <> 0 then
    raise exception 'FAIL 8c: member changed another profile''s visibility';
  end if;
end $$;
select pg_temp.reset_role();
select pg_temp.impersonate('00000000-0000-0000-0000-000000000005');
do $$
declare affected integer;
begin
  update public.profiles set role = 'mentor' where id = '00000000-0000-0000-0000-0000000000ff';
  get diagnostics affected = row_count;
  if affected <> 0 then
    raise exception 'FAIL 8c: update of a missing profile reported affected rows';
  end if;
end $$;
select pg_temp.reset_role();
do $$ begin
  if (select is_visible from public.profiles where id = '00000000-0000-0000-0000-000000000002') is not true then
    raise exception 'FAIL 8c: rejected visibility change mutated data';
  end if;
  if (select role from public.profiles where id = '00000000-0000-0000-0000-000000000006') <> 'mentee' then
    raise exception 'FAIL 8c: rejected role change mutated data';
  end if;
  if not exists (
    select 1 from public.audit_logs
    where action = 'role_changed'
      and actor_id = '00000000-0000-0000-0000-000000000005'
      and target_id = '00000000-0000-0000-0000-000000000006'
      and detail ->> 'to' = 'mentor'
  ) then
    raise exception 'FAIL 8c: admin role change was not audited';
  end if;
end $$;

-- TEST 9: mentee creates a request to a mentor; cannot forge mentee_id;
-- cannot request a non-mentor.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
insert into public.mentorship_requests (mentee_id, mentor_id, message)
values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002', 'Please mentor me');
select set_config('test.request_id', (select id::text from public.mentorship_requests
  where mentee_id = auth.uid() and status = 'pending'), true);
do $$ begin
  begin
    insert into public.mentorship_requests (mentee_id, mentor_id, message)
    values ('00000000-0000-0000-0000-000000000006', '00000000-0000-0000-0000-000000000002', 'forged');
    raise exception 'FAIL 9: mentee forged another mentee_id';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
  begin
    insert into public.mentorship_requests (mentee_id, mentor_id, message)
    values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000006', 'not a mentor');
    raise exception 'FAIL 9: request created to a non-mentor';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;

-- TEST 10: request visibility - parties yes, third parties no.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000002');
do $$ begin
  if not exists (select 1 from public.mentorship_requests where mentor_id = auth.uid()) then
    raise exception 'FAIL 10: mentor cannot see incoming request';
  end if;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$ begin
  if exists (select 1 from public.mentorship_requests) then
    raise exception 'FAIL 10: third party can see others'' requests';
  end if;
end $$;

-- TEST 11: only the recipient mentor can accept; accept creates connection.
-- Use a known request ID so this exercises authorization rather than an empty
-- RLS-filtered subquery. Anonymous and missing-subject contexts must fail too.
select pg_temp.reset_role();
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
do $$ begin
  begin
    perform public.respond_to_request(current_setting('test.request_id')::uuid, true);
    raise exception 'FAIL 11a: anonymous caller accepted a known request';
  exception when insufficient_privilege then null;
  end;
end $$;
select pg_temp.reset_role();
set local role authenticated;
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
do $$ begin
  begin
    perform public.respond_to_request(current_setting('test.request_id')::uuid, false);
    raise exception 'FAIL 11b: caller without a subject declined a known request';
  exception when insufficient_privilege then null;
  end;
end $$;
select pg_temp.reset_role();
do $$ begin
  if (select status from public.mentorship_requests
      where id = current_setting('test.request_id')::uuid) <> 'pending'
     or exists (select 1 from public.connections
                where request_id = current_setting('test.request_id')::uuid) then
    raise exception 'FAIL 11: unauthorized response changed the request or connections';
  end if;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$ begin
  begin
    perform public.respond_to_request(
      current_setting('test.request_id')::uuid, true);
    raise exception 'FAIL 11: non-recipient responded to request';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000002');
select public.respond_to_request(
  (select id from public.mentorship_requests where mentor_id = auth.uid()), true);
do $$ begin
  if not exists (select 1 from public.connections
                 where mentor_id = auth.uid()
                   and mentee_id = '00000000-0000-0000-0000-000000000001') then
    raise exception 'FAIL 11: accept did not create connection';
  end if;
end $$;

-- TEST 12: connection visible to parties, hidden from third parties;
-- direct inserts into connections are blocked.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$ begin
  if exists (select 1 from public.connections) then
    raise exception 'FAIL 12: third party sees others'' connections';
  end if;
  begin
    insert into public.connections (request_id, mentee_id, mentor_id)
    values ((select id from public.mentorship_requests limit 1),
            '00000000-0000-0000-0000-000000000006',
            '00000000-0000-0000-0000-000000000002');
    raise exception 'FAIL 12: direct connection insert allowed';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;
select pg_temp.reset_role();

-- TEST 13: match_mentors returns visible mentors ranked by cosine similarity.
update public.profiles set embedding = (
  select array_agg(case when i = 1 then 1.0 else 0.0 end)::extensions.vector(384)
  from generate_series(1, 384) i) where id = '00000000-0000-0000-0000-000000000002';
update public.profiles set embedding = (
  select array_agg(case when i = 2 then 1.0 else 0.0 end)::extensions.vector(384)
  from generate_series(1, 384) i) where id = '00000000-0000-0000-0000-000000000003';
select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
do $$
declare
  top uuid;
  sim float;
begin
  select id, similarity into top, sim from public.match_mentors(
    (select array_agg(case when i = 1 then 1.0 else 0.0 end)::extensions.vector(384)
     from generate_series(1, 384) i), 5) limit 1;
  if top <> '00000000-0000-0000-0000-000000000002' then
    raise exception 'FAIL 13: wrong top match';
  end if;
  if abs(sim - 1.0) > 0.001 then
    raise exception 'FAIL 13: identical vectors should have similarity ~1, got %', sim;
  end if;
end $$;
select pg_temp.reset_role();

-- TEST 14: full-text search over profile fields works.
update public.profiles set skills = '{Python,"Machine Learning"}' where id = '00000000-0000-0000-0000-000000000002';
do $$ begin
  if not exists (select 1 from public.profiles
                 where fts @@ websearch_to_tsquery('english', 'machine learning')) then
    raise exception 'FAIL 14: full-text search found nothing';
  end if;
end $$;

-- TEST 15: audit trail exists for role/visibility/request events;
-- readable by staff, invisible to regular users, not writable by clients.
do $$ begin
  if not exists (select 1 from public.audit_logs where action = 'role_changed') then
    raise exception 'FAIL 15: role change was not audited';
  end if;
  if not exists (select 1 from public.audit_logs where action = 'visibility_changed') then
    raise exception 'FAIL 15: visibility change was not audited';
  end if;
  if not exists (select 1 from public.audit_logs where action = 'request_created') then
    raise exception 'FAIL 15: request creation was not audited';
  end if;
  if not exists (select 1 from public.audit_logs where action = 'request_accepted') then
    raise exception 'FAIL 15: request acceptance was not audited';
  end if;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
do $$ begin
  if exists (select 1 from public.audit_logs) then
    raise exception 'FAIL 15: regular user can read audit logs';
  end if;
  begin
    insert into public.audit_logs (action, target_table) values ('forged', 'profiles');
    raise exception 'FAIL 15: client wrote an audit log';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000004');
do $$ begin
  if not exists (select 1 from public.audit_logs) then
    raise exception 'FAIL 15: moderator cannot read audit logs';
  end if;
end $$;
select pg_temp.reset_role();

-- ---------------------------------------------------------------------------
-- TEST 16: blocking controls, private block list, and self-block prevention.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
-- Mentee 1 blocks Mentor Nina (00000000-0000-0000-0000-000000000003)
insert into public.blocks (blocker_id, blocked_id)
values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000003');

-- Blocker can see own block and retrieve blocked details via get_my_blocks():
do $$ begin
  if not exists (select 1 from public.blocks
                 where blocker_id = auth.uid() and blocked_id = '00000000-0000-0000-0000-000000000003') then
    raise exception 'FAIL 16: blocker cannot see their own block';
  end if;
  if not exists (select 1 from public.get_my_blocks()
                 where blocked_id = '00000000-0000-0000-0000-000000000003' and full_name = 'Nina Mentor') then
    raise exception 'FAIL 16: get_my_blocks did not return blocked profile info';
  end if;
end $$;

-- Cannot self-block:
do $$ begin
  begin
    insert into public.blocks (blocker_id, blocked_id)
    values (auth.uid(), auth.uid());
    raise exception 'FAIL 16: self-block was permitted';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;

-- Blocked member NEVER sees who blocked them:
select pg_temp.impersonate('00000000-0000-0000-0000-000000000003');
do $$ begin
  if exists (select 1 from public.blocks) then
    raise exception 'FAIL 16: blocked member sees block records';
  end if;
end $$;
select pg_temp.reset_role();

-- ---------------------------------------------------------------------------
-- TEST 17: blocking impact across discovery, profiles, requests, and connections.
-- Ensure Nina's profile is visible in database so only blocking hides it from Mentee 1
update public.profiles set is_visible = true, member_visible = true, staff_hidden = false
where id = '00000000-0000-0000-0000-000000000003';

select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
-- Mentee 1 cannot see blocked Mentor Nina in profile queries:
do $$ begin
  if exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000003') then
    raise exception 'FAIL 17: blocked user profile is visible in direct queries';
  end if;
end $$;

-- Mentee 1 does not see blocked Mentor Nina in match_mentors:
do $$ begin
  if exists (
    select 1 from public.match_mentors(
      (select array_agg(case when i = 2 then 1.0 else 0.0 end)::extensions.vector(384)
       from generate_series(1, 384) i), 10
    ) where id = '00000000-0000-0000-0000-000000000003'
  ) then
    raise exception 'FAIL 17: blocked user appears in match_mentors';
  end if;
end $$;

-- Mentee 1 does not see blocked Mentor Nina in search_mentors:
do $$ begin
  if exists (
    select 1 from public.search_mentors('Nina', 10)
    where id = '00000000-0000-0000-0000-000000000003'
  ) then
    raise exception 'FAIL 17: blocked user appears in search_mentors';
  end if;
end $$;

-- Mentee 1 cannot create a mentorship request to blocked Nina:
do $$ begin
  begin
    insert into public.mentorship_requests (mentee_id, mentor_id, message)
    values (auth.uid(), '00000000-0000-0000-0000-000000000003', 'Should fail due to block');
    raise exception 'FAIL 17: request was created to blocked mentor';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;

-- Blocked user (Nina) ALSO cannot see the blocker (Mentee 1) in profile queries:
select pg_temp.impersonate('00000000-0000-0000-0000-000000000003');
do $$ begin
  if exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000001') then
    raise exception 'FAIL 17: blocked user can still read blocker profile';
  end if;
end $$;

-- Unblocking restores visibility:
select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
delete from public.blocks where blocker_id = auth.uid() and blocked_id = '00000000-0000-0000-0000-000000000003';
do $$ begin
  if not exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000003') then
    raise exception 'FAIL 17: unblocking did not restore profile visibility';
  end if;
end $$;

-- When Mentor Nina blocks Mentee 1 while a pending request exists, the pending request
-- is automatically cancelled and Mentee 1 (the blocked party) cannot see Nina in
-- profiles, match_mentors, search_mentors, or insert a new request to Nina:
insert into public.mentorship_requests (mentee_id, mentor_id, message)
values (auth.uid(), '00000000-0000-0000-0000-000000000003', 'Pending before mentor blocks mentee');

select pg_temp.impersonate('00000000-0000-0000-0000-000000000003');
insert into public.blocks (blocker_id, blocked_id)
values (auth.uid(), '00000000-0000-0000-0000-000000000001');

do $$ begin
  if exists (
    select 1 from public.mentorship_requests
    where mentee_id = '00000000-0000-0000-0000-000000000001'
      and mentor_id = '00000000-0000-0000-0000-000000000003'
      and status = 'pending'
  ) then
    raise exception 'FAIL 17: blocking did not auto-cancel pending mentorship request';
  end if;
end $$;

select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
do $$ begin
  if exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000003') then
    raise exception 'FAIL 17: blocked mentee can see blocker mentor profile';
  end if;
  if exists (
    select 1 from public.match_mentors(
      (select array_agg(case when i = 2 then 1.0 else 0.0 end)::extensions.vector(384)
       from generate_series(1, 384) i), 10
    ) where id = '00000000-0000-0000-0000-000000000003'
  ) then
    raise exception 'FAIL 17: blocker mentor appears in match_mentors for blocked mentee';
  end if;
  if exists (
    select 1 from public.search_mentors('Nina', 10)
    where id = '00000000-0000-0000-0000-000000000003'
  ) then
    raise exception 'FAIL 17: blocker mentor appears in search_mentors for blocked mentee';
  end if;
  begin
    insert into public.mentorship_requests (mentee_id, mentor_id, message)
    values (auth.uid(), '00000000-0000-0000-0000-000000000003', 'Blocked mentee trying to request blocker');
    raise exception 'FAIL 17: blocked mentee inserted request to blocker mentor';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;

select pg_temp.impersonate('00000000-0000-0000-0000-000000000003');
delete from public.blocks where blocker_id = auth.uid() and blocked_id = '00000000-0000-0000-0000-000000000001';
select pg_temp.reset_role();

-- ---------------------------------------------------------------------------
-- TEST 18: reporting system (public.reports) & staff review workflow.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
-- Submit report:
insert into public.reports (reporter_id, reported_id, reason, details)
values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002', 'spam', 'Sending spam');

select set_config('test.report_id', (
  select id::text from public.reports
  where reporter_id = auth.uid() and reported_id = '00000000-0000-0000-0000-000000000002' and status = 'pending'
), true);

-- Reporter can see their own report:
do $$ begin
  if not exists (select 1 from public.reports where id = current_setting('test.report_id')::uuid) then
    raise exception 'FAIL 18: reporter cannot see their submitted report';
  end if;
end $$;

-- Cannot submit duplicate pending report:
do $$ begin
  begin
    insert into public.reports (reporter_id, reported_id, reason, details)
    values (auth.uid(), '00000000-0000-0000-0000-000000000002', 'harassment', 'Duplicate report');
    raise exception 'FAIL 18: duplicate pending report was permitted';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;

-- Cannot self-report:
do $$ begin
  begin
    insert into public.reports (reporter_id, reported_id, reason, details)
    values (auth.uid(), auth.uid(), 'other', 'Self report');
    raise exception 'FAIL 18: self-report was permitted';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;

-- Reported target CANNOT see report against them:
select pg_temp.impersonate('00000000-0000-0000-0000-000000000002');
do $$ begin
  if exists (select 1 from public.reports where reported_id = auth.uid()) then
    raise exception 'FAIL 18: reported target can see reports against them';
  end if;
end $$;

-- Normal user cannot call review_report:
do $$ begin
  begin
    perform public.review_report(current_setting('test.report_id')::uuid, 'dismiss', 'Not allowed');
    raise exception 'FAIL 18: non-staff reviewed report';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;
select pg_temp.reset_role();

-- Staff reviews report with hide_profile:
select pg_temp.impersonate('00000000-0000-0000-0000-000000000004'); -- Moderator
do $$
declare res jsonb;
begin
  res := public.review_report(current_setting('test.report_id')::uuid, 'hide_profile', 'Spam confirmed');
  if res ->> 'status' <> 'actioned' then
    raise exception 'FAIL 18: review_report hide_profile did not return actioned status';
  end if;
end $$;
select pg_temp.reset_role();

-- Check that target profile is now staff_hidden and is_visible = false:
do $$ begin
  if (select is_visible from public.profiles where id = '00000000-0000-0000-0000-000000000002') is not false
     or (select staff_hidden from public.profiles where id = '00000000-0000-0000-0000-000000000002') is not true then
    raise exception 'FAIL 18: review_report did not set staff_hidden and hide profile';
  end if;
  if not exists (
    select 1 from public.audit_logs
    where action = 'report_actioned_hide_profile'
      and target_id = current_setting('test.report_id')::uuid
  ) then
    raise exception 'FAIL 18: staff review action was not recorded in audit log';
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- TEST 19: Mentor availability (#16). Mentor 3 (Nina) is visible again.
update public.profiles set is_visible = true, member_visible = true, staff_hidden = false,
  skills = '{Nina,Python}'
where id = '00000000-0000-0000-0000-000000000003';
-- Refresh inference after changing this synthetic fixture's matching inputs.
update public.profiles set embedding = (
  select array_agg(case when i = 2 then 1.0 else 0.0 end)::extensions.vector(384)
  from generate_series(1, 384) i) where id = '00000000-0000-0000-0000-000000000003';

-- Only the mentor may change their availability; moderators and other members may not.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000004');
do $$ begin
  begin
    update public.profiles set accepting_requests = false
      where id = '00000000-0000-0000-0000-000000000003';
    raise exception 'FAIL 19: moderator changed mentor availability';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000003');
update public.profiles set accepting_requests = false where id = auth.uid();
select pg_temp.reset_role();
do $$ begin
  if (select accepting_requests from public.profiles
      where id = '00000000-0000-0000-0000-000000000003') is not false then
    raise exception 'FAIL 19: mentor could not pause availability';
  end if;
end $$;

-- Unavailable mentors stay discoverable, report availability, and reject new requests.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$ begin
  if (select accepting_requests from public.search_mentors('Nina', 10)
      where id = '00000000-0000-0000-0000-000000000003') is not false then
    raise exception 'FAIL 19: search_mentors did not report the mentor as unavailable';
  end if;
  if (select accepting_requests from public.match_mentors(
        (select array_agg(case when i = 2 then 1.0 else 0.0 end)::extensions.vector(384)
         from generate_series(1, 384) i), 10)
      where id = '00000000-0000-0000-0000-000000000003') is not false then
    raise exception 'FAIL 19: match_mentors did not report the mentor as unavailable';
  end if;
  begin
    insert into public.mentorship_requests (mentee_id, mentor_id, message)
    values (auth.uid(), '00000000-0000-0000-0000-000000000003', 'should be rejected');
    raise exception 'FAIL 19: request created to an unavailable mentor';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;

-- Re-opening availability allows requests again.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000003');
update public.profiles set accepting_requests = true where id = auth.uid();
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
insert into public.mentorship_requests (mentee_id, mentor_id, message)
values (auth.uid(), '00000000-0000-0000-0000-000000000003', 'now accepted');
select pg_temp.reset_role();

-- ---------------------------------------------------------------------------
-- TEST 20: Hidden mentors are excluded by both discovery RPCs in the database (#16).
update public.profiles set is_visible = false where id = '00000000-0000-0000-0000-000000000003';
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$ begin
  if exists (select 1 from public.search_mentors('Nina', 10)
             where id = '00000000-0000-0000-0000-000000000003') then
    raise exception 'FAIL 20: hidden mentor returned by search_mentors';
  end if;
  if exists (select 1 from public.match_mentors(
        (select array_agg(case when i = 2 then 1.0 else 0.0 end)::extensions.vector(384)
         from generate_series(1, 384) i), 10)
      where id = '00000000-0000-0000-0000-000000000003') then
    raise exception 'FAIL 20: hidden mentor returned by match_mentors';
  end if;
end $$;
select pg_temp.reset_role();

-- ---------------------------------------------------------------------------
-- TEST 21: launch review hardening (20261123090000).
-- Fixtures are written as postgres so the scenarios do not depend on earlier state.
delete from public.mentorship_requests
where mentee_id = '00000000-0000-0000-0000-000000000006';
delete from public.reports where reporter_id = '00000000-0000-0000-0000-000000000006';
insert into public.mentorship_requests (id, mentee_id, mentor_id, message, status)
values ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-000000000006',
        '00000000-0000-0000-0000-000000000002', 'original message', 'pending');
insert into public.reports (id, reporter_id, reported_id, reason, details)
values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-000000000006',
        '00000000-0000-0000-0000-000000000001', 'spam', 'fixture');
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-0000-0000-000000000007', '00000000-0000-0000-0000-000000000000',
        'authenticated', 'authenticated', 'noprofile@test.local',
        '{"role":"mentee","full_name":"No Profile"}', now(), now());
delete from public.profiles where id = '00000000-0000-0000-0000-000000000007';

-- 21a: a signed-in account with no profile row is not treated as staff.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000007');
do $$ begin
  begin
    perform public.review_report('00000000-0000-0000-0000-0000000000b1', 'dismiss', 'no profile');
    raise exception 'FAIL 21a: account without a profile reviewed a report';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
    if sqlerrm not like 'only moderators or admins%' then
      raise exception 'FAIL 21a: unexpected error: %', sqlerrm;
    end if;
  end;
end $$;
select pg_temp.reset_role();
do $$ begin
  if (select status from public.reports where id = '00000000-0000-0000-0000-0000000000b1') <> 'pending' then
    raise exception 'FAIL 21a: report status changed';
  end if;
end $$;

-- 21b: a member cannot file a report that is already reviewed.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$ begin
  begin
    insert into public.reports (reporter_id, reported_id, reason, details, status, action_taken)
    values (auth.uid(), '00000000-0000-0000-0000-000000000003', 'spam', 'forged', 'actioned', 'profile_hidden');
    raise exception 'FAIL 21b: member forged a reviewed report';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.reports (reporter_id, reported_id, reason, details, reviewed_by)
    values (auth.uid(), '00000000-0000-0000-0000-000000000003', 'spam', 'forged', auth.uid());
    raise exception 'FAIL 21b: member forged the reviewer of a report';
  exception when insufficient_privilege then null;
  end;
  -- The normal submission still works.
  insert into public.reports (reporter_id, reported_id, reason, details)
  values (auth.uid(), '00000000-0000-0000-0000-000000000003', 'spam', 'genuine');
end $$;

-- 21c: a mentee cancelling a request can change the status and nothing else.
do $$
declare affected int;
begin
  begin
    update public.mentorship_requests set message = 'rewritten'
    where id = '00000000-0000-0000-0000-0000000000a1';
    raise exception 'FAIL 21c: mentee rewrote the request message';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.mentorship_requests
    set status = 'cancelled', mentor_id = '00000000-0000-0000-0000-000000000003'
    where id = '00000000-0000-0000-0000-0000000000a1';
    raise exception 'FAIL 21c: mentee redirected the request while cancelling';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.mentorship_requests (mentee_id, mentor_id, message, created_at)
    values (auth.uid(), '00000000-0000-0000-0000-000000000003', 'backdated', now() - interval '5 days');
    raise exception 'FAIL 21c: mentee backdated a new request';
  exception when insufficient_privilege then null;
  end;
  update public.mentorship_requests set status = 'cancelled'
  where id = '00000000-0000-0000-0000-0000000000a1';
  get diagnostics affected = row_count;
  if affected <> 1 then
    raise exception 'FAIL 21c: mentee could not cancel their own pending request';
  end if;
end $$;
select pg_temp.reset_role();
do $$ begin
  if not exists (
    select 1 from public.mentorship_requests
    where id = '00000000-0000-0000-0000-0000000000a1' and status = 'cancelled'
      and message = 'original message' and mentor_id = '00000000-0000-0000-0000-000000000002'
  ) then
    raise exception 'FAIL 21c: cancelled request does not hold its original fields';
  end if;
end $$;

-- 21d: staff change reports only through review_report().
select pg_temp.impersonate('00000000-0000-0000-0000-000000000004');
do $$ begin
  begin
    update public.reports set status = 'dismissed'
    where id = '00000000-0000-0000-0000-0000000000b1';
    raise exception 'FAIL 21d: moderator edited a report without the audited function';
  exception when insufficient_privilege then null;
  end;
  if (public.review_report('00000000-0000-0000-0000-0000000000b1', 'dismiss', 'reviewed') ->> 'status')
     <> 'dismissed' then
    raise exception 'FAIL 21d: moderator could not dismiss through review_report';
  end if;
end $$;
select pg_temp.reset_role();

-- 21e: the anonymous role holds no privilege on member tables.
do $$
declare t text;
begin
  foreach t in array array['profiles', 'mentorship_requests', 'connections',
                           'audit_logs', 'blocks', 'reports', 'connection_contacts'] loop
    if has_table_privilege('anon', 'public.' || t, 'select')
       or has_table_privilege('anon', 'public.' || t, 'insert')
       or has_table_privilege('anon', 'public.' || t, 'truncate') then
      raise exception 'FAIL 21e: anon holds a privilege on %', t;
    end if;
  end loop;
  if has_table_privilege('authenticated', 'public.audit_logs', 'insert')
     or has_table_privilege('authenticated', 'public.audit_logs', 'truncate')
     or has_table_privilege('authenticated', 'public.profiles', 'truncate') then
    raise exception 'FAIL 21e: authenticated holds an unused privilege';
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- TEST 22: mentorship plan objectives and milestones (#187).
-- Pat (mentee 8) has two connections: with Quinn (mentor 9) and with Nina (3).
-- Eve (6) is a third member and Moe (4) a moderator; neither is in them.
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000008', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'plan-mentee@test.local', '{"role":"mentee","full_name":"Pat Plan"}',   now(), now()),
  ('00000000-0000-0000-0000-000000000009', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'plan-mentor@test.local', '{"role":"mentor","full_name":"Quinn Plan"}', now(), now());
insert into public.mentorship_requests (id, mentee_id, mentor_id, message, status) values
  ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-000000000008', '00000000-0000-0000-0000-000000000009', 'plan fixture', 'accepted'),
  ('00000000-0000-0000-0000-0000000000c2', '00000000-0000-0000-0000-000000000008', '00000000-0000-0000-0000-000000000003', 'plan fixture', 'accepted');
insert into public.connections (id, request_id, mentee_id, mentor_id) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-000000000008', '00000000-0000-0000-0000-000000000009'),
  ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-0000000000c2', '00000000-0000-0000-0000-000000000008', '00000000-0000-0000-0000-000000000003');

-- 22a: the anonymous role holds no privilege on the plan tables and cannot read them.
do $$
declare t text;
begin
  foreach t in array array['mentorship_objectives', 'mentorship_milestones'] loop
    if has_table_privilege('anon', 'public.' || t, 'select')
       or has_table_privilege('anon', 'public.' || t, 'insert')
       or has_table_privilege('anon', 'public.' || t, 'update')
       or has_table_privilege('anon', 'public.' || t, 'delete')
       or has_table_privilege('authenticated', 'public.' || t, 'truncate') then
      raise exception 'FAIL 22a: unexpected privilege on %', t;
    end if;
  end loop;
end $$;
set local role anon;
do $$ begin
  begin
    perform 1 from public.mentorship_objectives;
    raise exception 'FAIL 22a: anon read mentorship objectives';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.mentorship_objectives (connection_id, title)
    values ('00000000-0000-0000-0000-0000000000d1', 'Anonymous objective');
    raise exception 'FAIL 22a: anon added a mentorship objective';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

-- 22b: the mentee adds an objective, the mentor adds a milestone, both read both.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000008');
do $$
declare v uuid;
begin
  insert into public.mentorship_objectives (connection_id, title)
  values ('00000000-0000-0000-0000-0000000000d1', '   Move into a data engineering role   ')
  returning id into v;
  perform set_config('test.objective_id', v::text, true);
  if (select title from public.mentorship_objectives where id = v) <> 'Move into a data engineering role' then
    raise exception 'FAIL 22b: objective title was not trimmed';
  end if;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000009');
do $$
declare v uuid;
begin
  insert into public.mentorship_milestones (objective_id, connection_id, title, target_date)
  values (current_setting('test.objective_id')::uuid, '00000000-0000-0000-0000-0000000000d1',
          'Finish a SQL course', current_date + 10)
  returning id into v;
  perform set_config('test.milestone_id', v::text, true);
  if not exists (select 1 from public.mentorship_objectives where id = current_setting('test.objective_id')::uuid) then
    raise exception 'FAIL 22b: mentor cannot read the objective';
  end if;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000008');
do $$ begin
  if not exists (select 1 from public.mentorship_milestones
                 where id = current_setting('test.milestone_id')::uuid
                   and completed_at is null and completed_by is null) then
    raise exception 'FAIL 22b: mentee cannot read the mentor milestone';
  end if;
end $$;

-- 22c: completing stamps the server time and the member; undoing clears both;
-- nobody can forge who completed it.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000009');
do $$
declare r record;
begin
  update public.mentorship_milestones set completed_at = now() - interval '1 year'
  where id = current_setting('test.milestone_id')::uuid;
  select completed_at, completed_by into r from public.mentorship_milestones
  where id = current_setting('test.milestone_id')::uuid;
  if r.completed_at is null or r.completed_at < now() - interval '1 minute'
     or r.completed_by is distinct from '00000000-0000-0000-0000-000000000009'::uuid then
    raise exception 'FAIL 22c: completion was not stamped by the server for the mentor';
  end if;
  begin
    update public.mentorship_milestones set completed_by = '00000000-0000-0000-0000-000000000008'
    where id = current_setting('test.milestone_id')::uuid;
    raise exception 'FAIL 22c: member forged who completed the milestone';
  exception when insufficient_privilege then null;
  end;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000008');
do $$
declare r record;
begin
  -- Marking it done again keeps the original record.
  update public.mentorship_milestones set completed_at = now()
  where id = current_setting('test.milestone_id')::uuid;
  if (select completed_by from public.mentorship_milestones
      where id = current_setting('test.milestone_id')::uuid)
     is distinct from '00000000-0000-0000-0000-000000000009'::uuid then
    raise exception 'FAIL 22c: repeat completion overwrote who completed it';
  end if;
  update public.mentorship_milestones set completed_at = null
  where id = current_setting('test.milestone_id')::uuid;
  select completed_at, completed_by into r from public.mentorship_milestones
  where id = current_setting('test.milestone_id')::uuid;
  if r.completed_at is not null or r.completed_by is not null then
    raise exception 'FAIL 22c: undo did not clear the completion';
  end if;
end $$;

-- 22d: participants edit titles and dates, and delete milestones.
do $$
declare affected int; v uuid;
begin
  update public.mentorship_objectives set title = 'Move into data engineering'
  where id = current_setting('test.objective_id')::uuid;
  get diagnostics affected = row_count;
  if affected <> 1 then raise exception 'FAIL 22d: mentee could not rename the objective'; end if;
  update public.mentorship_milestones set title = 'Finish two SQL courses', target_date = null
  where id = current_setting('test.milestone_id')::uuid;
  get diagnostics affected = row_count;
  if affected <> 1 then raise exception 'FAIL 22d: mentee could not edit the milestone'; end if;
  begin
    update public.mentorship_objectives set connection_id = '00000000-0000-0000-0000-0000000000d2'
    where id = current_setting('test.objective_id')::uuid;
    raise exception 'FAIL 22d: objective moved to another connection';
  exception when insufficient_privilege then null;
  end;
  insert into public.mentorship_milestones (objective_id, connection_id, title)
  values (current_setting('test.objective_id')::uuid, '00000000-0000-0000-0000-0000000000d1', 'Temporary step')
  returning id into v;
  delete from public.mentorship_milestones where id = v;
  get diagnostics affected = row_count;
  if affected <> 1 then raise exception 'FAIL 22d: mentee could not delete a milestone'; end if;
end $$;

-- 22e: a third member cannot read, add, change or delete any of it.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$
declare affected int;
begin
  if exists (select 1 from public.mentorship_objectives)
     or exists (select 1 from public.mentorship_milestones) then
    raise exception 'FAIL 22e: third member read the mentorship plan';
  end if;
  begin
    insert into public.mentorship_objectives (connection_id, title)
    values ('00000000-0000-0000-0000-0000000000d1', 'Intruder objective');
    raise exception 'FAIL 22e: third member added an objective';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.mentorship_milestones (objective_id, connection_id, title)
    values (current_setting('test.objective_id')::uuid, '00000000-0000-0000-0000-0000000000d1', 'Intruder step');
    raise exception 'FAIL 22e: third member added a milestone';
  exception when insufficient_privilege then null;
  end;
  update public.mentorship_objectives set title = 'Hijacked objective';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'FAIL 22e: third member renamed an objective'; end if;
  update public.mentorship_milestones set completed_at = now();
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'FAIL 22e: third member completed a milestone'; end if;
  delete from public.mentorship_milestones;
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'FAIL 22e: third member deleted a milestone'; end if;
  delete from public.mentorship_objectives;
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'FAIL 22e: third member deleted an objective'; end if;
end $$;

-- 22f: staff can still see the connection for moderation, but not the plan.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000004');
do $$
declare affected int;
begin
  if not exists (select 1 from public.connections where id = '00000000-0000-0000-0000-0000000000d1') then
    raise exception 'FAIL 22f: staff lost moderation read access to connections';
  end if;
  if exists (select 1 from public.mentorship_objectives)
     or exists (select 1 from public.mentorship_milestones) then
    raise exception 'FAIL 22f: staff read the mentorship plan';
  end if;
  begin
    insert into public.mentorship_objectives (connection_id, title)
    values ('00000000-0000-0000-0000-0000000000d1', 'Staff objective');
    raise exception 'FAIL 22f: staff added an objective';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.mentorship_milestones (objective_id, connection_id, title)
    values (current_setting('test.objective_id')::uuid, '00000000-0000-0000-0000-0000000000d1', 'Staff step');
    raise exception 'FAIL 22f: staff added a milestone';
  exception when insufficient_privilege then null;
  end;
  update public.mentorship_objectives set title = 'Staff rename';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'FAIL 22f: staff renamed an objective'; end if;
  update public.mentorship_milestones set completed_at = now();
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'FAIL 22f: staff completed a milestone'; end if;
  delete from public.mentorship_milestones;
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'FAIL 22f: staff deleted a milestone'; end if;
  delete from public.mentorship_objectives;
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'FAIL 22f: staff deleted an objective'; end if;
end $$;

-- 22g: lengths, hidden characters and dates are enforced.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000008');
do $$
declare bad text;
begin
  foreach bad in array array['ab', '   ab   ', repeat('x', 121), E'Disguised\u202etitle', E'Two\nlines'] loop
    begin
      insert into public.mentorship_objectives (connection_id, title)
      values ('00000000-0000-0000-0000-0000000000d2', bad);
      raise exception 'FAIL 22g: objective title % was accepted', quote_literal(bad);
    exception when check_violation then null;
    end;
    begin
      insert into public.mentorship_milestones (objective_id, connection_id, title)
      values (current_setting('test.objective_id')::uuid, '00000000-0000-0000-0000-0000000000d1', bad);
      raise exception 'FAIL 22g: milestone title % was accepted', quote_literal(bad);
    exception when check_violation then null;
    end;
  end loop;
  begin
    update public.mentorship_milestones set target_date = date '1999-12-31'
    where id = current_setting('test.milestone_id')::uuid;
    raise exception 'FAIL 22g: out-of-range target date was accepted';
  exception when check_violation then null;
  end;
  -- Exactly 3 and 120 characters are allowed.
  insert into public.mentorship_objectives (connection_id, title)
  values ('00000000-0000-0000-0000-0000000000d2', 'abc');
  insert into public.mentorship_objectives (connection_id, title)
  values ('00000000-0000-0000-0000-0000000000d2', repeat('y', 120));
end $$;

-- 22h: a milestone cannot point at an objective from a different connection.
do $$ begin
  begin
    insert into public.mentorship_milestones (objective_id, connection_id, title)
    values (current_setting('test.objective_id')::uuid, '00000000-0000-0000-0000-0000000000d2', 'Crossed wires');
    raise exception 'FAIL 22h: milestone attached across connections';
  exception when foreign_key_violation then null;
  end;
end $$;

-- 22i: at most 5 objectives per connection and 8 milestones per objective.
do $$
declare i int;
begin
  -- d1 holds one objective; four more reach the limit.
  for i in 2..5 loop
    insert into public.mentorship_objectives (connection_id, title)
    values ('00000000-0000-0000-0000-0000000000d1', 'Objective ' || i);
  end loop;
  begin
    insert into public.mentorship_objectives (connection_id, title)
    values ('00000000-0000-0000-0000-0000000000d1', 'Objective 6');
    raise exception 'FAIL 22i: sixth objective was accepted';
  exception when check_violation then
    if sqlerrm not like '%at most 5 objectives%' then
      raise exception 'FAIL 22i: unexpected error: %', sqlerrm;
    end if;
  end;
  -- The objective holds one milestone; seven more reach the limit.
  for i in 2..8 loop
    insert into public.mentorship_milestones (objective_id, connection_id, title)
    values (current_setting('test.objective_id')::uuid, '00000000-0000-0000-0000-0000000000d1', 'Step ' || i);
  end loop;
  begin
    insert into public.mentorship_milestones (objective_id, connection_id, title)
    values (current_setting('test.objective_id')::uuid, '00000000-0000-0000-0000-0000000000d1', 'Step 9');
    raise exception 'FAIL 22i: ninth milestone was accepted';
  exception when check_violation then
    if sqlerrm not like '%at most 8 milestones%' then
      raise exception 'FAIL 22i: unexpected error: %', sqlerrm;
    end if;
  end;
end $$;

-- An outsider probing a full plan gets a permission error, not the limit.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$ begin
  begin
    insert into public.mentorship_objectives (connection_id, title)
    values ('00000000-0000-0000-0000-0000000000d1', 'Probe objective');
    raise exception 'FAIL 22i: outsider insert was not refused';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.mentorship_milestones (objective_id, connection_id, title)
    values (current_setting('test.objective_id')::uuid, '00000000-0000-0000-0000-0000000000d1', 'Probe step');
    raise exception 'FAIL 22i: outsider milestone insert was not refused';
  exception when insufficient_privilege then null;
  end;
end $$;
-- A participant elsewhere aiming at a full objective from another connection
-- meets the foreign key, not the limit. Nina (3) is in d2 only.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000003');
do $$ begin
  begin
    insert into public.mentorship_milestones (objective_id, connection_id, title)
    values (current_setting('test.objective_id')::uuid, '00000000-0000-0000-0000-0000000000d2', 'Probe step');
    raise exception 'FAIL 22i: cross-connection probe was not refused';
  exception when foreign_key_violation then null;
  end;
end $$;

-- 22j: blocking hides the plan from both people until they unblock.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000009');
insert into public.blocks (blocker_id, blocked_id)
values (auth.uid(), '00000000-0000-0000-0000-000000000008');
select pg_temp.impersonate('00000000-0000-0000-0000-000000000008');
do $$ begin
  if exists (select 1 from public.mentorship_objectives
             where connection_id = '00000000-0000-0000-0000-0000000000d1') then
    raise exception 'FAIL 22j: blocked mentee still reads the plan';
  end if;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000009');
delete from public.blocks where blocker_id = auth.uid() and blocked_id = '00000000-0000-0000-0000-000000000008';
select pg_temp.impersonate('00000000-0000-0000-0000-000000000008');
do $$ begin
  if (select count(*) from public.mentorship_objectives
      where connection_id = '00000000-0000-0000-0000-0000000000d1') <> 5 then
    raise exception 'FAIL 22j: plan did not return after unblocking';
  end if;
end $$;

-- 22k: deleting an objective deletes its milestones; deleting the connection
-- deletes the whole plan.
do $$
declare v uuid;
begin
  select id into v from public.mentorship_objectives
  where connection_id = '00000000-0000-0000-0000-0000000000d1' and title = 'Objective 2';
  insert into public.mentorship_milestones (objective_id, connection_id, title)
  values (v, '00000000-0000-0000-0000-0000000000d1', 'Goes with its objective');
  delete from public.mentorship_objectives where id = v;
  if exists (select 1 from public.mentorship_milestones where objective_id = v) then
    raise exception 'FAIL 22k: milestones survived their objective';
  end if;
end $$;
select pg_temp.reset_role();
delete from public.connections where id = '00000000-0000-0000-0000-0000000000d1';
do $$ begin
  if exists (select 1 from public.mentorship_objectives where connection_id = '00000000-0000-0000-0000-0000000000d1')
     or exists (select 1 from public.mentorship_milestones where connection_id = '00000000-0000-0000-0000-0000000000d1') then
    raise exception 'FAIL 22k: plan survived the connection';
  end if;
  if not exists (select 1 from public.mentorship_objectives where connection_id = '00000000-0000-0000-0000-0000000000d2') then
    raise exception 'FAIL 22k: deleting one connection removed another plan';
  end if;
end $$;

-- 22l: deleting the profile that completed a milestone clears completed_by
-- (ON DELETE SET NULL) and keeps the completion time. Written as postgres,
-- since members can never name someone else as the completer.
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
values ('00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-000000000000', 'authenticated',
        'authenticated', 'plan-former@test.local', '{"role":"mentee","full_name":"Former Member"}', now(), now());
do $$
declare v uuid; r record;
begin
  insert into public.mentorship_milestones (objective_id, connection_id, title)
  select id, connection_id, 'Completed by a former member'
  from public.mentorship_objectives
  where connection_id = '00000000-0000-0000-0000-0000000000d2' and title = 'abc'
  returning id into v;
  update public.mentorship_milestones set completed_at = now() where id = v;
  update public.mentorship_milestones set completed_by = '00000000-0000-0000-0000-00000000000a' where id = v;
  delete from public.profiles where id = '00000000-0000-0000-0000-00000000000a';
  select completed_at, completed_by into r from public.mentorship_milestones where id = v;
  if r.completed_by is not null or r.completed_at is null then
    raise exception 'FAIL 22l: profile deletion did not clear completed_by cleanly';
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- TEST 23: the block helper is not an RPC (20261124090000, issue 147).
-- 23a: no block helper is left in the exposed public schema, and the private one
-- is closed to the anonymous role.
do $$ begin
  if to_regprocedure('public.is_blocked_with(uuid)') is not null then
    raise exception 'FAIL 23a: public.is_blocked_with is still callable through the Data API';
  end if;
  if to_regprocedure('private.is_blocked_with(uuid)') is null then
    raise exception 'FAIL 23a: private.is_blocked_with is missing';
  end if;
  if has_schema_privilege('anon', 'private', 'usage')
     or has_function_privilege('anon', 'private.is_blocked_with(uuid)', 'execute') then
    raise exception 'FAIL 23a: anon can reach the private block helper';
  end if;
  if not has_function_privilege('authenticated', 'private.is_blocked_with(uuid)', 'execute') then
    raise exception 'FAIL 23a: signed-in policies cannot evaluate the block helper';
  end if;
end $$;

-- 23b: the policies that hid blocked members now evaluate the private helper.
do $$
declare missing text;
begin
  select string_agg(p.polname, ', ') into missing
  from pg_policy p
  where p.polname in ('profiles: read visible, own, or staff',
                      'requests: insert as mentee',
                      'profile photos: members read')
    and coalesce(pg_get_expr(p.polqual, p.polrelid), '')
        || coalesce(pg_get_expr(p.polwithcheck, p.polrelid), '')
        not like '%private.is_blocked_with%';
  if missing is not null then
    raise exception 'FAIL 23b: policies no longer use the private block helper: %', missing;
  end if;
  if (select count(*) from pg_policy
      where polname in ('profiles: read visible, own, or staff',
                        'requests: insert as mentee',
                        'profile photos: members read')) <> 3 then
    raise exception 'FAIL 23b: a block-aware policy is missing';
  end if;
end $$;

-- 23c: blocking still hides both members from each other after the move.
update public.profiles set is_visible = true, member_visible = true, staff_hidden = false
where id = '00000000-0000-0000-0000-000000000002';
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$ begin
  if not exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000002') then
    raise exception 'FAIL 23c: member cannot read a visible mentor before any block';
  end if;
  if not exists (select 1 from public.search_mentors('Max', 10)
                 where id = '00000000-0000-0000-0000-000000000002') then
    raise exception 'FAIL 23c: search_mentors misses a visible mentor before any block';
  end if;
end $$;
select pg_temp.reset_role();
insert into public.blocks (blocker_id, blocked_id)
values ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000006');
select pg_temp.impersonate('00000000-0000-0000-0000-000000000006');
do $$ begin
  if exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000002') then
    raise exception 'FAIL 23c: blocked member still reads the blocker profile';
  end if;
  if exists (select 1 from public.search_mentors('Max', 10)
             where id = '00000000-0000-0000-0000-000000000002') then
    raise exception 'FAIL 23c: blocker returned by search_mentors';
  end if;
  begin
    insert into public.mentorship_requests (mentee_id, mentor_id, message)
    values (auth.uid(), '00000000-0000-0000-0000-000000000002', 'blocked request');
    raise exception 'FAIL 23c: blocked member sent a request to the blocker';
  exception when others then
    if sqlerrm like 'FAIL%' then raise; end if;
  end;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000002');
do $$ begin
  if exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000006') then
    raise exception 'FAIL 23c: blocker still reads the blocked member profile';
  end if;
end $$;
select pg_temp.reset_role();
delete from public.blocks
where blocker_id = '00000000-0000-0000-0000-000000000002'
  and blocked_id = '00000000-0000-0000-0000-000000000006';

-- ---------------------------------------------------------------------------
-- TEST 24: fictional demo accounts and real members are kept apart (#109).
-- 08 is a demo Mentee and 09 a demo Mentor (app_metadata.fictional = true);
-- 10 is a real Mentor. 01 (Mia) is the real Mentee.
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, raw_app_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000018', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'demo-mentee@test.local',
   '{"role":"mentee","full_name":"Dana Demo"}', '{"fictional":true}', now(), now()),
  ('00000000-0000-0000-0000-000000000019', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'demo-mentor@test.local',
   '{"role":"mentor","full_name":"Dex Demo"}', '{"fictional":true}', now(), now()),
  ('00000000-0000-0000-0000-000000000020', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'real-mentor@test.local',
   '{"role":"mentor","full_name":"Rae Real"}', '{}', now(), now());
-- Two statements: changing skills clears the embedding (zz_invalidate_profile_embedding).
update public.profiles set skills = '{Kestrel}'
where id in ('00000000-0000-0000-0000-000000000019', '00000000-0000-0000-0000-000000000020');
update public.profiles set embedding = (
  select array_agg(case when i = 3 then 1.0 else 0.0 end)::extensions.vector(384)
  from generate_series(1, 384) i)
where id in ('00000000-0000-0000-0000-000000000019', '00000000-0000-0000-0000-000000000020');

-- 24 (server side): callers with no signed-in member still see both kinds.
do $$ begin
  if (select count(*) from public.search_mentors('Kestrel', 10)) <> 2
     or (select count(*) from public.match_mentors(
           (select array_agg(case when i = 3 then 1.0 else 0.0 end)::extensions.vector(384)
            from generate_series(1, 384) i), 50)
         where id in ('00000000-0000-0000-0000-000000000019', '00000000-0000-0000-0000-000000000020')) <> 2 then
    raise exception 'FAIL 24 (server side): discovery without a signed-in member lost an account kind';
  end if;
end $$;

-- 24a: discovery offers only Mentors of the caller's kind.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
do $$ begin
  if exists (select 1 from public.search_mentors('Kestrel', 10)
             where id = '00000000-0000-0000-0000-000000000019')
     or exists (select 1 from public.match_mentors(
           (select array_agg(case when i = 3 then 1.0 else 0.0 end)::extensions.vector(384)
            from generate_series(1, 384) i), 50)
         where id = '00000000-0000-0000-0000-000000000019') then
    raise exception 'FAIL 24a: a real Mentee was offered a demo Mentor';
  end if;
  if not exists (select 1 from public.search_mentors('Kestrel', 10)
                 where id = '00000000-0000-0000-0000-000000000020')
     or not exists (select 1 from public.match_mentors(
           (select array_agg(case when i = 3 then 1.0 else 0.0 end)::extensions.vector(384)
            from generate_series(1, 384) i), 50)
         where id = '00000000-0000-0000-0000-000000000020') then
    raise exception 'FAIL 24a: a real Mentee was not offered a real Mentor';
  end if;
  if exists (select 1 from public.profiles p
             where p.id = '00000000-0000-0000-0000-000000000019' and p.same_account_kind)
     or not exists (select 1 from public.profiles p
                    where p.id = '00000000-0000-0000-0000-000000000020' and p.same_account_kind) then
    raise exception 'FAIL 24a: same_account_kind is wrong for a real Mentee';
  end if;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000018');
do $$ begin
  if exists (select 1 from public.search_mentors('Kestrel', 10)
             where id <> '00000000-0000-0000-0000-000000000019')
     or exists (select 1 from public.match_mentors(
           (select array_agg(case when i = 3 then 1.0 else 0.0 end)::extensions.vector(384)
            from generate_series(1, 384) i), 50)
         where id <> '00000000-0000-0000-0000-000000000019') then
    raise exception 'FAIL 24a: a demo Mentee was offered a real Mentor';
  end if;
  if not exists (select 1 from public.search_mentors('Kestrel', 10)
                 where id = '00000000-0000-0000-0000-000000000019')
     or not exists (select 1 from public.match_mentors(
           (select array_agg(case when i = 3 then 1.0 else 0.0 end)::extensions.vector(384)
            from generate_series(1, 384) i), 50)
         where id = '00000000-0000-0000-0000-000000000019') then
    raise exception 'FAIL 24a: a demo Mentee was not offered a demo Mentor';
  end if;
  if not exists (select 1 from public.profiles p
                 where p.id = '00000000-0000-0000-0000-000000000019' and p.same_account_kind)
     or exists (select 1 from public.profiles p
                where p.id = '00000000-0000-0000-0000-000000000020' and p.same_account_kind) then
    raise exception 'FAIL 24a: same_account_kind is wrong for a demo Mentee';
  end if;
end $$;

-- 24b: a request across the two kinds is refused in both directions, with
-- the exact message the app maps; same-kind requests still work.
do $$ begin
  begin
    insert into public.mentorship_requests (mentee_id, mentor_id, message)
    values (auth.uid(), '00000000-0000-0000-0000-000000000020', 'demo to real');
    raise exception 'FAIL 24b: a demo Mentee sent a request to a real Mentor';
  exception when check_violation then
    if sqlerrm <> 'demo accounts and members cannot be paired' then
      raise exception 'FAIL 24b: unexpected refusal: %', sqlerrm;
    end if;
  end;
end $$;
insert into public.mentorship_requests (id, mentee_id, mentor_id, message)
values ('00000000-0000-0000-0000-0000000000e1', auth.uid(), '00000000-0000-0000-0000-000000000019', 'demo to demo');
select pg_temp.impersonate('00000000-0000-0000-0000-000000000001');
do $$ begin
  begin
    insert into public.mentorship_requests (mentee_id, mentor_id, message)
    values (auth.uid(), '00000000-0000-0000-0000-000000000019', 'real to demo');
    raise exception 'FAIL 24b: a real Mentee sent a request to a demo Mentor';
  exception when check_violation then
    if sqlerrm <> 'demo accounts and members cannot be paired' then
      raise exception 'FAIL 24b: unexpected refusal: %', sqlerrm;
    end if;
  end;
end $$;
insert into public.mentorship_requests (id, mentee_id, mentor_id, message)
values ('00000000-0000-0000-0000-0000000000e2', auth.uid(), '00000000-0000-0000-0000-000000000020', 'real to real');
select pg_temp.reset_role();

-- 24c: the refusal holds for privileged callers too, on requests and connections.
do $$ begin
  begin
    insert into public.mentorship_requests (mentee_id, mentor_id, message)
    values ('00000000-0000-0000-0000-000000000018', '00000000-0000-0000-0000-000000000020', 'as postgres');
    raise exception 'FAIL 24c: postgres created a cross request';
  exception when check_violation then null;
  end;
  begin
    insert into public.connections (request_id, mentee_id, mentor_id)
    values ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-000000000001',
            '00000000-0000-0000-0000-000000000019');
    raise exception 'FAIL 24c: postgres created a cross connection';
  exception when check_violation then null;
  end;
  begin
    update public.mentorship_requests set mentor_id = '00000000-0000-0000-0000-000000000019'
    where id = '00000000-0000-0000-0000-0000000000e2';
    raise exception 'FAIL 24c: a request was moved across the two kinds';
  exception when check_violation then null;
  end;
end $$;

-- 24d: same-kind acceptance creates the connection for both kinds.
select pg_temp.impersonate('00000000-0000-0000-0000-000000000019');
select public.respond_to_request('00000000-0000-0000-0000-0000000000e1', true);
select pg_temp.impersonate('00000000-0000-0000-0000-000000000020');
select public.respond_to_request('00000000-0000-0000-0000-0000000000e2', true);
select pg_temp.reset_role();
do $$ begin
  if not exists (select 1 from public.connections where request_id = '00000000-0000-0000-0000-0000000000e1')
     or not exists (select 1 from public.connections where request_id = '00000000-0000-0000-0000-0000000000e2') then
    raise exception 'FAIL 24d: a same-kind acceptance did not create a connection';
  end if;
end $$;

-- 24e: a cross request created before the migration cannot be accepted, and
-- can still be declined. The trigger is switched off only to plant the fixture.
alter table public.mentorship_requests disable trigger enforce_same_account_kind;
insert into public.mentorship_requests (id, mentee_id, mentor_id, message)
values ('00000000-0000-0000-0000-0000000000e3', '00000000-0000-0000-0000-000000000001',
        '00000000-0000-0000-0000-000000000019', 'legacy cross request');
alter table public.mentorship_requests enable trigger enforce_same_account_kind;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000019');
do $$ begin
  begin
    perform public.respond_to_request('00000000-0000-0000-0000-0000000000e3', true);
    raise exception 'FAIL 24e: a legacy cross request was accepted';
  exception when check_violation then
    if sqlerrm <> 'demo accounts and members cannot be paired' then
      raise exception 'FAIL 24e: unexpected refusal: %', sqlerrm;
    end if;
  end;
end $$;
select pg_temp.reset_role();
do $$ begin
  if (select status from public.mentorship_requests
      where id = '00000000-0000-0000-0000-0000000000e3') <> 'pending'
     or exists (select 1 from public.connections
                where request_id = '00000000-0000-0000-0000-0000000000e3') then
    raise exception 'FAIL 24e: the refused acceptance changed the request or connections';
  end if;
end $$;
select pg_temp.impersonate('00000000-0000-0000-0000-000000000019');
select public.respond_to_request('00000000-0000-0000-0000-0000000000e3', false);
select pg_temp.reset_role();
do $$ begin
  if (select status from public.mentorship_requests
      where id = '00000000-0000-0000-0000-0000000000e3') <> 'declined' then
    raise exception 'FAIL 24e: a legacy cross request could not be declined';
  end if;
end $$;

-- 24f: clients cannot call the raw marker lookup, and anonymous callers
-- cannot compare account kinds.
do $$ begin
  if has_function_privilege('authenticated', 'public.is_fictional_account(uuid)', 'execute')
     or has_function_privilege('anon', 'public.is_fictional_account(uuid)', 'execute')
     or has_function_privilege('anon', 'public.shares_account_kind(uuid)', 'execute') then
    raise exception 'FAIL 24f: a client role can execute an account kind helper';
  end if;
end $$;

select 'ALL RLS TESTS PASSED' as result;

rollback;
