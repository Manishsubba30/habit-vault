create role anon nologin; create role authenticated nologin; create schema extensions;
grant usage on schema public, extensions to anon, authenticated;
