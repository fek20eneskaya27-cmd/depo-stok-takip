-- Is kurallari testleri. Her satir "GECTI" ya da "KALDI" yazar.
-- Calistirma: psql -f test/test_is_kurallari.sql  (00_supabase_taklit + sql/01..03 yuklendikten sonra)
\set QUIET on
\pset tuples_only on
\pset format unaligned

create schema if not exists t;
grant usage on schema t to authenticated, anon;
create table if not exists t.sonuc (sira serial, ad text, gecti boolean, detay text);
grant all on t.sonuc, t.sonuc_sira_seq to authenticated, anon;

-- Bir SQL'in belirli bir hata koduyla (hint) reddedildigini dogrular.
create or replace function t.hata_bekle(p_ad text, p_sql text, p_kod text) returns void
language plpgsql as $$
declare v_hint text; v_msg text; v_state text;
begin
  begin
    execute p_sql;
    insert into t.sonuc (ad, gecti, detay) values (p_ad, false, 'hata bekleniyordu, islem kabul edildi');
  exception when others then
    get stacked diagnostics v_hint = pg_exception_hint, v_msg = message_text, v_state = returned_sqlstate;
    insert into t.sonuc (ad, gecti, detay) values (p_ad, coalesce(nullif(v_hint, ''), v_state) = p_kod, v_msg);
  end;
end $$;
create or replace function t.esit(p_ad text, p_gercek anyelement, p_beklenen anyelement) returns void
language sql as $$
  insert into t.sonuc (ad, gecti, detay)
  values (p_ad, p_gercek is not distinct from p_beklenen, format('beklenen %s, gerceklesen %s', p_beklenen, p_gercek))
$$;
create or replace function t.stok(p_kod text, p_konum text) returns numeric language sql as $$
  select coalesce((select s.miktar from public.stok s join public.urunler u on u.id = s.urun_id
          join public.konumlar k on k.id = s.konum_id where u.kod = p_kod and k.kod = p_konum), 0)
$$;
create or replace function t.u(p_kod text) returns bigint language sql as $$ select id from public.urunler where kod = p_kod $$;
create or replace function t.k(p_kod text) returns bigint language sql as $$ select id from public.konumlar where kod = p_kod $$;

-- Test kullanicilari (sentetik)
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-000000000001', 'personel@ornek.test'),
  ('00000000-0000-0000-0000-000000000002', 'sorumlu@ornek.test');
update public.kullanicilar set rol = 'SORUMLU' where id = '00000000-0000-0000-0000-000000000002';

-- ================= PERSONEL OLARAK =================
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);

-- 1. Mal kabul: stok artar, eksik/hasarli stoka girmez
select public.mal_kabul(gen_random_uuid(), t.u('ATS-001'), t.k('R1'), 20, 2, 2, 'koli ezik geldi');
select t.esit('01 mal kabul stoku artirir (48 + 20)', t.stok('ATS-001','R1'), 68::numeric);

-- 2. Stoktan fazla cikis engellenir, stok degismez
select t.hata_bekle('02 stoktan fazla cikis engellenir',
  $$select public.stok_cikis(gen_random_uuid(), t.u('KNS-005'), t.k('R3'), 7, 'SIPARIS')$$, 'YETERSIZ_STOK');
select t.esit('02b reddedilen cikista stok degismez', t.stok('KNS-005','R3'), 6::numeric);

-- 3. Normal cikis
select public.stok_cikis(gen_random_uuid(), t.u('KNS-005'), t.k('R3'), 2, 'SIPARIS');
select t.esit('03 cikis stoku dusurur (6 - 2)', t.stok('KNS-005','R3'), 4::numeric);

-- 4. Transfer: kaynak azalir, hedef artar
select public.stok_transfer(gen_random_uuid(), t.u('SUT-001'), t.k('D1'), t.k('D2'), 12);
select t.esit('04 transfer kaynagi azaltir (36 - 12)', t.stok('SUT-001','D1'), 24::numeric);
select t.esit('04b transfer hedefi artirir (0 + 12)', t.stok('SUT-001','D2'), 12::numeric);

-- 5. Ayni islem iki kez gonderilir: ikincisi kaydedilmez
select public.stok_cikis('11111111-1111-1111-1111-111111111111', t.u('MKR-001'), t.k('R4'), 5, 'SIPARIS');
select t.esit('05 ikinci gonderim MUKERRER doner',
  public.stok_cikis('11111111-1111-1111-1111-111111111111', t.u('MKR-001'), t.k('R4'), 5, 'SIPARIS') ->> 'durum', 'MUKERRER');
select t.esit('05b stok yalnizca bir kez duser (40 - 5)', t.stok('MKR-001','R4'), 35::numeric);

-- 6. Saklama kosuluna uymayan konuma transfer engellenir
select t.hata_bekle('06 dondurma kuru rafa transfer edilemez',
  $$select public.stok_transfer(gen_random_uuid(), t.u('DON-001'), t.k('F1'), t.k('R1'), 1)$$, 'KONUM_UYGUN_DEGIL');
select t.esit('06b reddedilen transferde kaynak degismez', t.stok('DON-001','F1'), 12::numeric);

-- 7. Girdi dogrulama
select t.hata_bekle('07 SKT cikisinda aciklama zorunlu',
  $$select public.stok_cikis(gen_random_uuid(), t.u('SUT-002'), t.k('D1'), 1, 'SKT', '  ')$$, 'ACIKLAMA_GEREKLI');
select t.hata_bekle('07b sifir miktar reddedilir',
  $$select public.stok_cikis(gen_random_uuid(), t.u('SUT-002'), t.k('D1'), 0, 'SIPARIS')$$, 'MIKTAR_GECERSIZ');
select t.hata_bekle('07c adetli urunde kusurat reddedilir',
  $$select public.stok_cikis(gen_random_uuid(), t.u('SUT-002'), t.k('D1'), 1.5, 'SIPARIS')$$, 'MIKTAR_GECERSIZ');
select t.hata_bekle('07d ayni konuma transfer reddedilir',
  $$select public.stok_transfer(gen_random_uuid(), t.u('SUT-002'), t.k('D1'), t.k('D1'), 1)$$, 'KONUM_AYNI');
select public.stok_cikis(gen_random_uuid(), t.u('SUT-006'), t.k('D2'), 0.75, 'SIPARIS');
select t.esit('07e kg ile satilan urunde kusurat kabul edilir (4.5 - 0.75)', t.stok('SUT-006','D2'), 3.75::numeric);

-- 8. Sayim farki: personel sayar, stok DEGISMEZ, onay bekler
select t.esit('08 farkli sayim BEKLIYOR olur',
  public.sayim_gir(t.u('EKM-002'), t.k('R5'), 4) ->> 'sayim_durumu', 'BEKLIYOR');
select t.esit('08b onaydan once stok degismez', t.stok('EKM-002','R5'), 6::numeric);

-- 9. Yetkisiz islemler
select t.hata_bekle('09 personel sayim farkini onaylayamaz',
  $$select public.sayim_karar((select max(id) from public.sayimlar), true)$$, 'YETKI_YOK');
select t.hata_bekle('09b personel hareket iptal edemez',
  $$select public.hareket_iptal((select max(id) from public.stok_hareketleri), 'deneme')$$, 'YETKI_YOK');
select t.hata_bekle('09c personel urun karti ekleyemez',
  $$insert into public.urunler (kod, ad, kategori, saklama_kosulu) values ('X', 'x', 'x', 'KURU')$$, '42501');
select t.hata_bekle('09d stok hareketine dogrudan kayit atilamaz',
  $$insert into public.stok_hareketleri (islem_anahtari, tur, urun_id, hedef_konum_id, miktar, neden, kullanici_id)
    values (gen_random_uuid(), 'GIRIS', 1, 1, 999, 'x', auth.uid())$$, '42501');
update public.stok set miktar = 9999;
select t.esit('09e stok tablosu dogrudan guncellenemez', (select count(*) from public.stok where miktar = 9999), 0::bigint);
update public.kullanicilar set rol = 'SORUMLU' where id = auth.uid();
select t.esit('09f personel kendi rolunu yukseltemez', public.rolum(), 'PERSONEL');
select t.hata_bekle('09g yardimci fonksiyon disaridan cagrilamaz',
  $$select public._stok_degistir(1, 1, 500)$$, '42501');

-- ================= SORUMLU OLARAK =================
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', false);

-- 10. Sorumlu sayim farkini onaylar: stok sayilana cekilir, DUZELTME hareketi olusur
select public.sayim_karar((select max(id) from public.sayimlar), true);
select t.esit('10 onay sonrasi stok sayilan miktara cekilir', t.stok('EKM-002','R5'), 4::numeric);
select t.esit('10b DUZELTME hareketi olusur',
  (select count(*) from public.stok_hareketleri where tur = 'DUZELTME' and miktar = 2), 1::bigint);

-- 11. Hareket iptali: ters kayit, tek sefer
select public.hareket_iptal((select id from public.stok_hareketleri where islem_anahtari = '11111111-1111-1111-1111-111111111111'), '5 yerine 4 olacakti');
select t.esit('11 iptal stoku geri getirir (35 + 5)', t.stok('MKR-001','R4'), 40::numeric);
select t.hata_bekle('11b ayni hareket ikinci kez iptal edilemez',
  $$select public.hareket_iptal((select id from public.stok_hareketleri where islem_anahtari = '11111111-1111-1111-1111-111111111111'), 'tekrar')$$, 'ZATEN_IPTAL');
select t.esit('11c ilk kayit silinmez, iki kayit da durur',
  (select count(*) from public.stok_hareketleri where urun_id = t.u('MKR-001')), 2::bigint);

insert into public.urunler (kod, ad, kategori, saklama_kosulu) values ('TST-001', 'Test ürünü', 'Test', 'KURU');
select t.esit('11d sorumlu urun karti ekleyebilir', (select count(*) from public.urunler where kod = 'TST-001'), 1::bigint);

-- 12. Kritik stok ve gunluk sayim listesi
select t.esit('12 kritik seviyenin altindaki urun listede (KNS-005: 4 < 8)',
  (select count(*) from public.kritik_stok where kod = 'KNS-005'), 1::bigint);
select t.esit('12b gunluk sayim listesi hedeften bugun sayilani duser (5 - 1)',
  (select count(*) from public.gunluk_sayim_listesi(5)), 4::bigint);

-- ================= GIRIS YAPMAMIS ZIYARETCI =================
reset role;
set role anon;
select set_config('request.jwt.claim.sub', '', false);
select t.hata_bekle('13 giris yapmayan stok okuyamaz', $$select count(*) from public.stok$$, '42501');
select t.hata_bekle('13b giris yapmayan islem yapamaz',
  $$select public.stok_cikis(gen_random_uuid(), 1, 1, 1, 'SIPARIS')$$, '42501');
reset role;

select case when gecti then 'GECTI  ' else 'KALDI  ' end || ad || case when gecti then '' else '   -> ' || detay end
from t.sonuc order by sira;
select format('TOPLAM: %s test, %s gecti, %s kaldi', count(*), count(*) filter (where gecti), count(*) filter (where not gecti)) from t.sonuc;
