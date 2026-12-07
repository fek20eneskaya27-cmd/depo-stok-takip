-- =====================================================================
-- 02_fonksiyonlar.sql  |  Stok islemleri ve is kurallari
-- Stoku degistiren her sey buradan gecer. Her fonksiyon tek bir veritabani
-- islemi (transaction) olarak calisir: ya tamami kaydedilir ya hicbiri.
-- =====================================================================

-- Kullaniciya gosterilecek hata. kod, arayuzun hatayi tanimasi icindir.
create function public._hata(kod text, mesaj text) returns void
language plpgsql as $$
begin
  raise exception '%', mesaj using errcode = 'P0001', hint = kod;
end $$;

-- Giris yapmis ve aktif kullaniciyi dogrular, rolunu dondurur.
create function public._kullanici() returns text
language plpgsql stable security definer set search_path = public as $$
declare v_rol text;
begin
  v_rol := public.rolum();
  if v_rol is null then
    perform public._hata('GIRIS_GEREKLI', 'Bu işlem için giriş yapmış aktif bir kullanıcı gerekir.');
  end if;
  return v_rol;
end $$;

-- Yalnizca depo sorumlusunun yapabilecegi islemlerin basinda cagrilir.
create function public._sorumlu_olmali() returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if public._kullanici() <> 'SORUMLU' then
    perform public._hata('YETKI_YOK', 'Bu işlem için yetkiniz yok. Yalnızca depo sorumlusu yapabilir.');
  end if;
end $$;

-- Urun ve miktar kontrolu; urun satirini dondurur.
create function public._urun_kontrol(p_urun bigint, p_miktar numeric) returns public.urunler
language plpgsql stable security definer set search_path = public as $$
declare u public.urunler;
begin
  select * into u from public.urunler where id = p_urun;
  if not found or not u.aktif then
    perform public._hata('URUN_YOK', 'Ürün bulunamadı veya kullanım dışı.');
  end if;
  if p_miktar is null or p_miktar <= 0 then
    perform public._hata('MIKTAR_GECERSIZ', 'Miktar sıfırdan büyük olmalıdır.');
  end if;
  if u.birim = 'ADET' and p_miktar <> trunc(p_miktar) then
    perform public._hata('MIKTAR_GECERSIZ', 'Bu ürün adetle sayılır; küsuratlı miktar girilemez.');
  end if;
  return u;
end $$;

-- Urunun bu konumda tutulup tutulamayacagini kontrol eder (saklama kosulu).
create function public._konum_uygun_mu(u public.urunler, p_konum bigint) returns void
language plpgsql stable security definer set search_path = public as $$
declare k public.konumlar;
begin
  select * into k from public.konumlar where id = p_konum;
  if not found then
    perform public._hata('KONUM_YOK', 'Konum bulunamadı.');
  end if;
  if k.saklama_kosulu <> u.saklama_kosulu then
    perform public._hata('KONUM_UYGUN_DEGIL',
      format('%s yalnızca %s konumlarda tutulabilir; %s uygun değil.', u.ad,
             case u.saklama_kosulu when 'KURU' then 'kuru' when 'SOGUK' then 'soğuk' else 'donuk' end, k.ad));
  end if;
end $$;

-- Stok satirini kilitler ve miktari degistirir. Eksiye dusecekse islemi durdurur.
-- Kilit sayesinde ayni urune ayni anda gelen iki islem sirayla calisir.
create function public._stok_degistir(p_urun bigint, p_konum bigint, p_delta numeric) returns numeric
language plpgsql security definer set search_path = public as $$
declare v_mevcut numeric; v_birim text;
begin
  insert into public.stok (urun_id, konum_id, miktar) values (p_urun, p_konum, 0)
    on conflict do nothing;
  select miktar into v_mevcut from public.stok
    where urun_id = p_urun and konum_id = p_konum for update;
  if v_mevcut + p_delta < 0 then
    select lower(birim) into v_birim from public.urunler where id = p_urun;
    perform public._hata('YETERSIZ_STOK',
      format('Yetersiz stok: bu konumda yalnızca %s %s var.', trim_scale(v_mevcut), v_birim));
  end if;
  update public.stok set miktar = v_mevcut + p_delta
    where urun_id = p_urun and konum_id = p_konum;
  return v_mevcut + p_delta;
end $$;

-- Islem sonucu: guncel miktar ve urunun kritik seviyenin altina dusup dusmedigi.
create function public._sonuc(p_hareket bigint, p_urun bigint, p_yeni numeric) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'durum', 'OK', 'hareket_id', p_hareket, 'yeni_miktar', p_yeni,
    'kritik', exists (select 1 from public.kritik_stok where id = p_urun))
$$;

create function public._mukerrer() returns jsonb language sql immutable as $$
  select jsonb_build_object('durum', 'MUKERRER', 'mesaj', 'Bu işlem zaten kaydedildi; ikinci kez işlenmedi.')
$$;

-- ---------------------------------------------------------------------
-- MAL KABUL (stok girisi): yalnizca saglam adet stoka eklenir.
-- ---------------------------------------------------------------------
create function public.mal_kabul(
  p_anahtar uuid, p_urun bigint, p_konum bigint, p_saglam numeric,
  p_eksik numeric default 0, p_hasarli numeric default 0, p_aciklama text default null
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare u public.urunler; v_yeni numeric; v_id bigint;
begin
  perform public._kullanici();
  if exists (select 1 from public.stok_hareketleri where islem_anahtari = p_anahtar) then
    return public._mukerrer();
  end if;
  u := public._urun_kontrol(p_urun, p_saglam);
  if coalesce(p_eksik, 0) < 0 or coalesce(p_hasarli, 0) < 0 then
    perform public._hata('MIKTAR_GECERSIZ', 'Eksik ve hasarlı adet eksi olamaz.');
  end if;
  perform public._konum_uygun_mu(u, p_konum);
  v_yeni := public._stok_degistir(p_urun, p_konum, p_saglam);
  insert into public.stok_hareketleri
    (islem_anahtari, tur, urun_id, hedef_konum_id, miktar, neden, aciklama, eksik_adet, hasarli_adet, kullanici_id)
  values (p_anahtar, 'GIRIS', p_urun, p_konum, p_saglam, 'MAL_KABUL', nullif(trim(p_aciklama), ''),
          coalesce(p_eksik, 0), coalesce(p_hasarli, 0), auth.uid())
  returning id into v_id;
  return public._sonuc(v_id, p_urun, v_yeni);
exception when unique_violation then
  return public._mukerrer();
end $$;

-- ---------------------------------------------------------------------
-- STOK CIKISI: siparis, SKT veya hasar. SKT ve hasarda aciklama zorunlu.
-- ---------------------------------------------------------------------
create function public.stok_cikis(
  p_anahtar uuid, p_urun bigint, p_konum bigint, p_miktar numeric,
  p_neden text, p_aciklama text default null
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_yeni numeric; v_id bigint;
begin
  perform public._kullanici();
  if exists (select 1 from public.stok_hareketleri where islem_anahtari = p_anahtar) then
    return public._mukerrer();
  end if;
  perform public._urun_kontrol(p_urun, p_miktar);
  if p_neden is null or p_neden not in ('SIPARIS', 'SKT', 'HASAR') then
    perform public._hata('NEDEN_GECERSIZ', 'Çıkış nedeni seçilmelidir: sipariş, SKT veya hasar.');
  end if;
  if p_neden in ('SKT', 'HASAR') and coalesce(trim(p_aciklama), '') = '' then
    perform public._hata('ACIKLAMA_GEREKLI', 'SKT ve hasar çıkışlarında açıklama zorunludur.');
  end if;
  if not exists (select 1 from public.konumlar where id = p_konum) then
    perform public._hata('KONUM_YOK', 'Konum bulunamadı.');
  end if;
  v_yeni := public._stok_degistir(p_urun, p_konum, -p_miktar);
  insert into public.stok_hareketleri
    (islem_anahtari, tur, urun_id, kaynak_konum_id, miktar, neden, aciklama, kullanici_id)
  values (p_anahtar, 'CIKIS', p_urun, p_konum, p_miktar, p_neden, nullif(trim(p_aciklama), ''), auth.uid())
  returning id into v_id;
  return public._sonuc(v_id, p_urun, v_yeni);
exception when unique_violation then
  return public._mukerrer();
end $$;

-- ---------------------------------------------------------------------
-- TRANSFER: kaynak azalir, hedef artar; ikisi tek islemdir.
-- ---------------------------------------------------------------------
create function public.stok_transfer(
  p_anahtar uuid, p_urun bigint, p_kaynak bigint, p_hedef bigint, p_miktar numeric
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare u public.urunler; v_kaynak numeric; v_id bigint;
begin
  perform public._kullanici();
  if exists (select 1 from public.stok_hareketleri where islem_anahtari = p_anahtar) then
    return public._mukerrer();
  end if;
  u := public._urun_kontrol(p_urun, p_miktar);
  if p_kaynak is null or p_hedef is null or p_kaynak = p_hedef then
    perform public._hata('KONUM_AYNI', 'Kaynak ve hedef konum farklı olmalıdır.');
  end if;
  if not exists (select 1 from public.konumlar where id = p_kaynak) then
    perform public._hata('KONUM_YOK', 'Kaynak konum bulunamadı.');
  end if;
  perform public._konum_uygun_mu(u, p_hedef);
  -- Kilitler hep kucuk konum numarasindan baslar; karsilikli iki transfer birbirini kilitlemez.
  if p_kaynak < p_hedef then
    v_kaynak := public._stok_degistir(p_urun, p_kaynak, -p_miktar);
    perform public._stok_degistir(p_urun, p_hedef, p_miktar);
  else
    perform public._stok_degistir(p_urun, p_hedef, p_miktar);
    v_kaynak := public._stok_degistir(p_urun, p_kaynak, -p_miktar);
  end if;
  insert into public.stok_hareketleri
    (islem_anahtari, tur, urun_id, kaynak_konum_id, hedef_konum_id, miktar, neden, kullanici_id)
  values (p_anahtar, 'TRANSFER', p_urun, p_kaynak, p_hedef, p_miktar, 'TRANSFER', auth.uid())
  returning id into v_id;
  return public._sonuc(v_id, p_urun, v_kaynak);
exception when unique_violation then
  return public._mukerrer();
end $$;

-- ---------------------------------------------------------------------
-- SAYIM GIRISI: herkes sayar. Fark yoksa sayim kapanir; fark varsa
-- stok DEGISMEZ, sayim sorumlunun onayini bekler.
-- ---------------------------------------------------------------------
create function public.sayim_gir(p_urun bigint, p_konum bigint, p_sayilan numeric) returns jsonb
language plpgsql security definer set search_path = public as $$
declare u public.urunler; v_sistem numeric; v_id bigint; v_durum text;
begin
  perform public._kullanici();
  select * into u from public.urunler where id = p_urun;
  if not found then perform public._hata('URUN_YOK', 'Ürün bulunamadı.'); end if;
  if p_sayilan is null or p_sayilan < 0 then
    perform public._hata('MIKTAR_GECERSIZ', 'Sayılan miktar eksi olamaz.');
  end if;
  if u.birim = 'ADET' and p_sayilan <> trunc(p_sayilan) then
    perform public._hata('MIKTAR_GECERSIZ', 'Bu ürün adetle sayılır; küsuratlı miktar girilemez.');
  end if;
  select miktar into v_sistem from public.stok
    where urun_id = p_urun and konum_id = p_konum for update;
  if not found then
    perform public._hata('STOK_YOK', 'Bu ürün bu konumda kayıtlı değil.');
  end if;
  if exists (select 1 from public.sayimlar
             where urun_id = p_urun and konum_id = p_konum and durum = 'BEKLIYOR') then
    perform public._hata('SAYIM_BEKLIYOR', 'Bu ürün için onay bekleyen bir sayım var.');
  end if;
  v_durum := case when p_sayilan = v_sistem then 'ONAYLANDI' else 'BEKLIYOR' end;
  insert into public.sayimlar (urun_id, konum_id, sistem_miktari, sayilan_miktar, durum, sayan_id, karar_zamani)
  values (p_urun, p_konum, v_sistem, p_sayilan, v_durum, auth.uid(),
          case when v_durum = 'ONAYLANDI' then now() end)
  returning id into v_id;
  if v_durum = 'ONAYLANDI' then
    update public.stok set son_sayim_tarihi = now() where urun_id = p_urun and konum_id = p_konum;
  end if;
  return jsonb_build_object('durum', 'OK', 'sayim_id', v_id, 'sayim_durumu', v_durum,
                            'fark', p_sayilan - v_sistem);
end $$;

-- ---------------------------------------------------------------------
-- SAYIM KARARI: yalnizca depo sorumlusu. Onayda fark, DUZELTME hareketi
-- olarak stoka islenir; rette stok degismez.
-- ---------------------------------------------------------------------
create function public.sayim_karar(p_sayim bigint, p_onay boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.sayimlar; v_fark numeric; v_yeni numeric;
begin
  perform public._sorumlu_olmali();
  select * into s from public.sayimlar where id = p_sayim for update;
  if not found then perform public._hata('SAYIM_YOK', 'Sayım kaydı bulunamadı.'); end if;
  if s.durum <> 'BEKLIYOR' then
    perform public._hata('SAYIM_KAPALI', 'Bu sayım için daha önce karar verilmiş.');
  end if;
  if p_onay then
    v_fark := s.sayilan_miktar - s.sistem_miktari;
    v_yeni := public._stok_degistir(s.urun_id, s.konum_id, v_fark);
    insert into public.stok_hareketleri
      (islem_anahtari, tur, urun_id, kaynak_konum_id, hedef_konum_id, miktar, neden, aciklama, kullanici_id)
    values (gen_random_uuid(), 'DUZELTME', s.urun_id,
            case when v_fark < 0 then s.konum_id end, case when v_fark > 0 then s.konum_id end,
            abs(v_fark), 'SAYIM_FARKI', format('Sayım no %s', s.id), auth.uid());
    update public.stok set son_sayim_tarihi = now()
      where urun_id = s.urun_id and konum_id = s.konum_id;
  end if;
  update public.sayimlar
    set durum = case when p_onay then 'ONAYLANDI' else 'REDDEDILDI' end,
        onaylayan_id = auth.uid(), karar_zamani = now()
    where id = p_sayim;
  return jsonb_build_object('durum', 'OK', 'yeni_miktar', v_yeni);
end $$;

-- ---------------------------------------------------------------------
-- HAREKET IPTALI: yalnizca depo sorumlusu. Kayit silinmez; ters yonde
-- yeni bir IPTAL hareketi olusur. Bir hareket yalnizca bir kez iptal edilir.
-- ---------------------------------------------------------------------
create function public.hareket_iptal(p_hareket bigint, p_aciklama text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare h public.stok_hareketleri; v_id bigint;
begin
  perform public._sorumlu_olmali();
  if coalesce(trim(p_aciklama), '') = '' then
    perform public._hata('ACIKLAMA_GEREKLI', 'İptal nedeni yazılmalıdır.');
  end if;
  select * into h from public.stok_hareketleri where id = p_hareket for update;
  if not found then perform public._hata('HAREKET_YOK', 'Hareket bulunamadı.'); end if;
  if h.tur = 'IPTAL' then
    perform public._hata('IPTAL_EDILEMEZ', 'İptal kaydı iptal edilemez.');
  end if;
  if exists (select 1 from public.stok_hareketleri where iptal_edilen_hareket_id = p_hareket) then
    perform public._hata('ZATEN_IPTAL', 'Bu hareket daha önce iptal edilmiş.');
  end if;
  -- Ters kayit: hareketin ekledigi yerden duser, dustugu yere ekler.
  if h.hedef_konum_id is not null then
    perform public._stok_degistir(h.urun_id, h.hedef_konum_id, -h.miktar);
  end if;
  if h.kaynak_konum_id is not null then
    perform public._stok_degistir(h.urun_id, h.kaynak_konum_id, h.miktar);
  end if;
  insert into public.stok_hareketleri
    (islem_anahtari, tur, urun_id, kaynak_konum_id, hedef_konum_id, miktar, neden, aciklama,
     iptal_edilen_hareket_id, kullanici_id)
  values (gen_random_uuid(), 'IPTAL', h.urun_id, h.hedef_konum_id, h.kaynak_konum_id, h.miktar,
          'IPTAL', trim(p_aciklama), h.id, auth.uid())
  returning id into v_id;
  return jsonb_build_object('durum', 'OK', 'hareket_id', v_id);
exception when unique_violation then
  perform public._hata('ZATEN_IPTAL', 'Bu hareket daha önce iptal edilmiş.');
end $$;

-- ---------------------------------------------------------------------
-- GUNUN SAYIM LISTESI: en uzun suredir sayilmamis urun-konumlar.
-- Bugun sayilanlar gunluk hedeften dusulur.
-- ---------------------------------------------------------------------
create function public.gunluk_sayim_listesi(p_adet integer default 5)
returns table (urun_id bigint, konum_id bigint, kod text, ad text, konum text, birim text, son_sayim_tarihi timestamptz)
language sql stable security definer set search_path = public as $$
  select s.urun_id, s.konum_id, u.kod, u.ad, k.ad, u.birim, s.son_sayim_tarihi
  from public.stok s
  join public.urunler u on u.id = s.urun_id and u.aktif
  join public.konumlar k on k.id = s.konum_id
  where public.rolum() is not null
    and not exists (select 1 from public.sayimlar y
                    where y.urun_id = s.urun_id and y.konum_id = s.konum_id
                      and (y.durum = 'BEKLIYOR' or y.sayim_zamani >= date_trunc('day', now())))
  order by s.son_sayim_tarihi nulls first, u.kod
  limit greatest(p_adet - (select count(*) from public.sayimlar
                           where sayim_zamani >= date_trunc('day', now())), 0)
$$;

-- ---------------------------------------------------------------------
-- CALISTIRMA IZINLERI: yardimci (_ ile baslayan) fonksiyonlar disaridan
-- cagrilamaz; islem fonksiyonlarini yalnizca giris yapmis kullanici cagirir.
-- ---------------------------------------------------------------------
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.rolum(),
  public.mal_kabul(uuid, bigint, bigint, numeric, numeric, numeric, text),
  public.stok_cikis(uuid, bigint, bigint, numeric, text, text),
  public.stok_transfer(uuid, bigint, bigint, bigint, numeric),
  public.sayim_gir(bigint, bigint, numeric),
  public.sayim_karar(bigint, boolean),
  public.hareket_iptal(bigint, text),
  public.gunluk_sayim_listesi(integer)
to authenticated;
