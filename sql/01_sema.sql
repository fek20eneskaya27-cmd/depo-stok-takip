-- =====================================================================
-- 01_sema.sql  |  Tablolar, butunluk kurallari ve erisim politikalari
-- Rapordaki veri modeliyle (bolum 3.4) bire bir eslesir.
-- Supabase > SQL Editor icinde bir kez calistirilir.
-- =====================================================================

-- KULLANICI: Supabase Auth'taki her hesap icin bir satir. Rol burada tutulur.
create table public.kullanicilar (
  id        uuid primary key references auth.users (id) on delete cascade,
  ad_soyad  text not null,
  rol       text not null default 'PERSONEL' check (rol in ('PERSONEL', 'SORUMLU')),
  aktif     boolean not null default true
);

-- URUN
create table public.urunler (
  id              bigint generated always as identity primary key,
  kod             text not null unique,
  ad              text not null,
  kategori        text not null,
  birim           text not null default 'ADET' check (birim in ('ADET', 'KG')),
  koli_ici_adet   integer not null default 1 check (koli_ici_adet > 0),
  saklama_kosulu  text not null check (saklama_kosulu in ('KURU', 'SOGUK', 'DONUK')),
  kritik_seviye   numeric(12,3) not null default 0 check (kritik_seviye >= 0),
  aktif           boolean not null default true
);

-- KONUM
create table public.konumlar (
  id              bigint generated always as identity primary key,
  kod             text not null unique,
  ad              text not null,
  tur             text not null check (tur in ('RAF', 'DOLAP', 'DONDURUCU')),
  saklama_kosulu  text not null check (saklama_kosulu in ('KURU', 'SOGUK', 'DONUK'))
);

-- STOK: bir urunun bir konumdaki miktari. Miktar eksiye dusemez.
create table public.stok (
  urun_id           bigint not null references public.urunler (id),
  konum_id          bigint not null references public.konumlar (id),
  miktar            numeric(12,3) not null default 0 check (miktar >= 0),
  son_sayim_tarihi  timestamptz,
  primary key (urun_id, konum_id)
);

-- STOK HAREKETI: her stok degisikliginin kaydi. Silinmez, degistirilmez.
-- Kural: kaynak_konum doluysa o konumdan duser, hedef_konum doluysa o konuma eklenir.
create table public.stok_hareketleri (
  id                       bigint generated always as identity primary key,
  islem_anahtari           uuid not null unique,
  tur                      text not null check (tur in ('GIRIS', 'CIKIS', 'TRANSFER', 'DUZELTME', 'IPTAL')),
  urun_id                  bigint not null references public.urunler (id),
  kaynak_konum_id          bigint references public.konumlar (id),
  hedef_konum_id           bigint references public.konumlar (id),
  miktar                   numeric(12,3) not null check (miktar > 0),
  neden                    text not null,
  aciklama                 text,
  eksik_adet               numeric(12,3) not null default 0 check (eksik_adet >= 0),
  hasarli_adet             numeric(12,3) not null default 0 check (hasarli_adet >= 0),
  iptal_edilen_hareket_id  bigint unique references public.stok_hareketleri (id),
  kullanici_id             uuid not null references public.kullanicilar (id),
  olusturma_zamani         timestamptz not null default now(),
  check (kaynak_konum_id is not null or hedef_konum_id is not null),
  check (kaynak_konum_id is distinct from hedef_konum_id)
);
create index on public.stok_hareketleri (urun_id, olusturma_zamani desc);
create index on public.stok_hareketleri (kullanici_id, olusturma_zamani desc);

-- SAYIM
create table public.sayimlar (
  id              bigint generated always as identity primary key,
  urun_id         bigint not null,
  konum_id        bigint not null,
  sistem_miktari  numeric(12,3) not null,
  sayilan_miktar  numeric(12,3) not null check (sayilan_miktar >= 0),
  durum           text not null check (durum in ('BEKLIYOR', 'ONAYLANDI', 'REDDEDILDI')),
  sayan_id        uuid not null references public.kullanicilar (id),
  onaylayan_id    uuid references public.kullanicilar (id),
  sayim_zamani    timestamptz not null default now(),
  karar_zamani    timestamptz,
  foreign key (urun_id, konum_id) references public.stok (urun_id, konum_id)
);
-- Ayni urun + konum icin ayni anda yalnizca bir sayim onay bekleyebilir.
create unique index sayim_tek_bekleyen on public.sayimlar (urun_id, konum_id) where durum = 'BEKLIYOR';

-- Yeni Auth hesabi acilinca kullanicilar tablosuna PERSONEL olarak eklenir.
create function public.yeni_kullanici() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.kullanicilar (id, ad_soyad)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'ad_soyad', split_part(new.email, '@', 1)));
  return new;
end $$;
create trigger auth_yeni_kullanici after insert on auth.users
  for each row execute function public.yeni_kullanici();

-- Giris yapan kullanicinin rolu (pasif ya da tanimsizsa null).
create function public.rolum() returns text
language sql stable security definer set search_path = public as $$
  select rol from public.kullanicilar where id = auth.uid() and aktif
$$;

-- ---------------------------------------------------------------------
-- ERISIM POLITIKALARI (Row Level Security)
-- Giris yapan herkes okuyabilir. Stok, hareket ve sayim tablolarina
-- dogrudan yazma yoktur; yalnizca 02_fonksiyonlar.sql icindeki islemler yazar.
-- ---------------------------------------------------------------------
alter table public.kullanicilar     enable row level security;
alter table public.urunler          enable row level security;
alter table public.konumlar         enable row level security;
alter table public.stok             enable row level security;
alter table public.stok_hareketleri enable row level security;
alter table public.sayimlar         enable row level security;

create policy oku on public.kullanicilar     for select to authenticated using (true);
create policy oku on public.urunler          for select to authenticated using (true);
create policy oku on public.konumlar         for select to authenticated using (true);
create policy oku on public.stok             for select to authenticated using (true);
create policy oku on public.stok_hareketleri for select to authenticated using (true);
create policy oku on public.sayimlar         for select to authenticated using (true);

-- Urun karti tanimlama ve guncelleme yalnizca depo sorumlusuna aciktir.
create policy sorumlu_ekler on public.urunler for insert to authenticated
  with check (public.rolum() = 'SORUMLU');
create policy sorumlu_gunceller on public.urunler for update to authenticated
  using (public.rolum() = 'SORUMLU') with check (public.rolum() = 'SORUMLU');

-- Giris yapmamis ziyaretci hicbir tabloya erisemez.
revoke all on all tables in schema public from anon;

-- Kritik stok: toplam stoku kritik seviyenin altinda olan urunler.
create view public.kritik_stok with (security_invoker = true) as
  select u.id, u.kod, u.ad, u.birim, u.kritik_seviye, coalesce(sum(s.miktar), 0) as toplam
  from public.urunler u
  left join public.stok s on s.urun_id = u.id
  where u.aktif
  group by u.id
  having coalesce(sum(s.miktar), 0) < u.kritik_seviye;
revoke all on public.kritik_stok from anon;

-- ---------------------------------------------------------------------
-- TABLO IZINLERI (en az yetki): giris yapan kullanici tablolari yalnizca
-- okuyabilir; urun karti disinda hicbir tabloya dogrudan yazamaz.
-- Urun kartinda da yazmayi yukaridaki politika sorumluyla sinirlar.
-- ---------------------------------------------------------------------
grant select on public.kullanicilar, public.urunler, public.konumlar, public.stok,
                public.stok_hareketleri, public.sayimlar, public.kritik_stok to authenticated;
grant insert, update on public.urunler to authenticated;
