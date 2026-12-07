-- Yerel Postgres'te test icin Supabase ortamini taklit eder.
-- Supabase'de CALISTIRILMAZ; orada bunlar zaten vardir.
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin; end if;
end $$;
create schema auth;
create table auth.users (
  id uuid primary key default gen_random_uuid(),
  email text,
  raw_user_meta_data jsonb default '{}'
);
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
grant usage on schema public, auth to anon, authenticated;
-- Yeni Supabase projelerinde "yeni tablolara otomatik API erisimi" kapali olabilir;
-- bu yuzden burada varsayilan izin verilmez. Gereken izinler 01_sema.sql icinde acikca tanimlidir.
