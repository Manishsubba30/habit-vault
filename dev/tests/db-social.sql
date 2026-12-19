-- Checks the Friends functions as the public role. Run after supabase-setup.sql on a scratch database.
\set ON_ERROR_STOP 0
set role anon;
-- two vaults (tokens are 64 hex chars)
select public.hv_put('u' || repeat('a', 24), repeat('1', 64), 'x', 0);
select public.hv_put('u' || repeat('b', 24), repeat('2', 64), 'y', 0);
select public.hv_put('u' || repeat('c', 24), repeat('3', 64), 'z', 0);
-- tables stay closed
select * from public.hv_profiles;
-- helpers stay internal
select public.hv_code();
select public.hv_me('u' || repeat('a', 24), repeat('1', 64));
-- wrong token
select public.hv_social_put('u' || repeat('a', 24), repeat('9', 64), 'A', '{}', null);
-- before joining
select public.hv_social_get('u' || repeat('a', 24), repeat('1', 64)) is null as get_null_before_join;
select public.hv_friend_add('u' || repeat('a', 24), repeat('1', 64), 'AAAAAAAA');
-- join
select public.hv_social_put('u' || repeat('a', 24), repeat('1', 64), '  Asha  ', '{"level":3}', null) ->> 'code' as a_code \gset
select public.hv_social_put('u' || repeat('b', 24), repeat('2', 64), 'Bikash', '{"level":5}', null) ->> 'code' as b_code \gset
select public.hv_social_put('u' || repeat('c', 24), repeat('3', 64), 'Chime', '{}', null) ->> 'code' as c_code \gset
select public.hv_social_put('u' || repeat('a', 24), repeat('1', 64), '   ', '{}', null);
select public.hv_friend_add('u' || repeat('a', 24), repeat('1', 64), :'a_code');
select public.hv_friend_add('u' || repeat('a', 24), repeat('1', 64), 'ZZZZZZZZ');
select public.hv_friend_add('u' || repeat('a', 24), repeat('1', 64), lower(:'b_code')) ->> 'name' as added;
select json_array_length(public.hv_social_get('u' || repeat('b', 24), repeat('2', 64)) -> 'friends') as b_friend_count;
-- cheers: friends ok, strangers not
select public.hv_cheer('u' || repeat('a', 24), repeat('1', 64), (public.hv_social_get('u' || repeat('b', 24), repeat('2', 64)) -> 'me' ->> 'pid'), 'fire');
select public.hv_cheer('u' || repeat('a', 24), repeat('1', 64), (public.hv_social_get('u' || repeat('b', 24), repeat('2', 64)) -> 'me' ->> 'pid'), 'clap');
select public.hv_cheer('u' || repeat('a', 24), repeat('1', 64), (public.hv_social_get('u' || repeat('b', 24), repeat('2', 64)) -> 'me' ->> 'pid'), 'evil');
select public.hv_cheer('u' || repeat('c', 24), repeat('3', 64), (public.hv_social_get('u' || repeat('b', 24), repeat('2', 64)) -> 'me' ->> 'pid'), 'fire');
select public.hv_social_get('u' || repeat('b', 24), repeat('2', 64)) -> 'cheers' as b_cheers;
-- challenge: create, join by code, progress, co-member cheer
select public.hv_challenge_new('u' || repeat('a', 24), repeat('1', 64), '30 days of gym', 20, current_date, current_date + 29) ->> 'code' as ch_code \gset
select public.hv_challenge_new('u' || repeat('a', 24), repeat('1', 64), 'bad', 40, current_date, current_date + 29);
select public.hv_challenge_join('u' || repeat('c', 24), repeat('3', 64), :'ch_code') ->> 'title' as joined;
select (public.hv_social_get('u' || repeat('a', 24), repeat('1', 64)) -> 'challenges' -> 0 ->> 'cid') as cid \gset
select public.hv_social_put('u' || repeat('c', 24), repeat('3', 64), 'Chime', '{}', json_build_object(:'cid', 7, 'cnotmine', 3)::jsonb) is not null;
select public.hv_social_put('u' || repeat('a', 24), repeat('1', 64), 'Asha', '{}', json_build_object(:'cid', 9999)::jsonb) is not null;
select public.hv_cheer('u' || repeat('c', 24), repeat('3', 64), (public.hv_social_get('u' || repeat('a', 24), repeat('1', 64)) -> 'me' ->> 'pid'), 'muscle');
select public.hv_social_get('u' || repeat('a', 24), repeat('1', 64)) -> 'challenges' -> 0 -> 'members' as members;
-- new code: the old one stops working
select public.hv_code_new('u' || repeat('b', 24), repeat('2', 64)) <> :'b_code' as code_changed;
select public.hv_friend_add('u' || repeat('c', 24), repeat('3', 64), :'b_code');
-- owner leaves Friends: challenge stays for the others
select public.hv_social_off('u' || repeat('a', 24), repeat('1', 64));
select json_array_length(public.hv_social_get('u' || repeat('c', 24), repeat('3', 64)) -> 'challenges') as c_still_in_challenge;
select json_array_length(public.hv_social_get('u' || repeat('b', 24), repeat('2', 64)) -> 'friends') as b_friends_after;
-- deleting a vault removes its card too
select public.hv_delete('u' || repeat('c', 24), repeat('3', 64));
reset role;
select count(*) as profiles_left, (select count(*) from public.hv_challenges) as challenges_left from public.hv_profiles;
