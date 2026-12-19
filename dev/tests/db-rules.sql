\set ON_ERROR_STOP 0
set role anon;
\echo '--- direct table access (must fail)'
select * from public.hv_vaults;
insert into public.hv_vaults values ('u'||repeat('a',24),'x',1,'d');
\echo '--- create'
select public.hv_exists('u'||repeat('a',24)) as exists_before;
select public.hv_put('u'||repeat('a',24), repeat('1',64), 'CIPHERTEXT-1', 0) as rev_created;
select public.hv_exists('u'||repeat('a',24)) as exists_after;
\echo '--- create again same name (must fail: exists)'
select public.hv_put('u'||repeat('a',24), repeat('2',64), 'X', 0);
\echo '--- get with right token / wrong token'
select public.hv_get('u'||repeat('a',24), repeat('1',64));
select public.hv_get('u'||repeat('a',24), repeat('2',64));
\echo '--- update with base 1 ok, stale base 1 again -> conflict'
select public.hv_put('u'||repeat('a',24), repeat('1',64), 'CIPHERTEXT-2', 1);
select public.hv_put('u'||repeat('a',24), repeat('1',64), 'CIPHERTEXT-STALE', 1);
\echo '--- wrong token update'
select public.hv_put('u'||repeat('a',24), repeat('9',64), 'HACK', 2);
\echo '--- photos'
select public.hv_photo_put('u'||repeat('a',24), repeat('1',64), 'abcdef0123456789', 'PHOTO');
select public.hv_photo_list('u'||repeat('a',24), repeat('1',64));
select public.hv_photo_get('u'||repeat('a',24), repeat('9',64), 'abcdef0123456789');
select public.hv_photo_get('u'||repeat('a',24), repeat('1',64), 'abcdef0123456789');
\echo '--- rekey then old token fails, new works'
select public.hv_rekey('u'||repeat('a',24), repeat('1',64), repeat('3',64), 'CIPHERTEXT-3');
select public.hv_get('u'||repeat('a',24), repeat('1',64));
select public.hv_get('u'||repeat('a',24), repeat('3',64));
\echo '--- internal helper not callable'
select public.hv_auth('u'||repeat('a',24), repeat('3',64));
\echo '--- delete (wrong token fails, right works, photos cascade)'
select public.hv_delete('u'||repeat('a',24), repeat('1',64));
select public.hv_delete('u'||repeat('a',24), repeat('3',64));
reset role;
select count(*) as vaults_left from public.hv_vaults; select count(*) as photos_left from public.hv_photos;
select auth_hash from public.hv_vaults;
