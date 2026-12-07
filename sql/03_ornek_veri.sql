-- =====================================================================
-- 03_ornek_veri.sql  |  Ornek konumlar, urunler ve acilis stoku
-- Tum veriler sentetiktir; gercek isletme verisi icermez.
-- =====================================================================

insert into public.konumlar (kod, ad, tur, saklama_kosulu) values
  ('R1', 'Raf 1 - Atıştırmalık',      'RAF',       'KURU'),
  ('R2', 'Raf 2 - Kahve ve çay',      'RAF',       'KURU'),
  ('R3', 'Raf 3 - Konserve ve turşu', 'RAF',       'KURU'),
  ('R4', 'Raf 4 - Makarna ve bakliyat','RAF',      'KURU'),
  ('R5', 'Raf 5 - Ekmek ve unlu mamul','RAF',      'KURU'),
  ('D1', 'Soğuk dolap 1',             'DOLAP',     'SOGUK'),
  ('D2', 'Soğuk dolap 2',             'DOLAP',     'SOGUK'),
  ('F1', 'Dondurucu 1',               'DONDURUCU', 'DONUK'),
  ('F2', 'Dondurucu 2',               'DONDURUCU', 'DONUK');

insert into public.urunler (kod, ad, kategori, birim, koli_ici_adet, saklama_kosulu, kritik_seviye) values
  ('ATS-001', 'Sütlü çikolata 80 g',         'Atıştırmalık', 'ADET', 24, 'KURU', 20),
  ('ATS-002', 'Bitter çikolata 80 g',        'Atıştırmalık', 'ADET', 24, 'KURU', 15),
  ('ATS-003', 'Fındıklı gofret 35 g',        'Atıştırmalık', 'ADET', 36, 'KURU', 30),
  ('ATS-004', 'Patates cipsi 150 g',         'Atıştırmalık', 'ADET', 12, 'KURU', 15),
  ('ATS-005', 'Mısır cipsi 120 g',           'Atıştırmalık', 'ADET', 12, 'KURU', 12),
  ('ATS-006', 'Kavrulmuş fındık 150 g',      'Atıştırmalık', 'ADET', 10, 'KURU', 8),
  ('ATS-007', 'Tuzlu kraker 100 g',          'Atıştırmalık', 'ADET', 24, 'KURU', 15),
  ('KHV-001', 'Türk kahvesi 100 g',          'Kahve ve çay', 'ADET', 12, 'KURU', 10),
  ('KHV-002', 'Filtre kahve 250 g',          'Kahve ve çay', 'ADET', 6,  'KURU', 6),
  ('KHV-003', 'Hazır kahve 3ü1 arada 10''lu','Kahve ve çay', 'ADET', 12, 'KURU', 10),
  ('KHV-004', 'Siyah çay 500 g',             'Kahve ve çay', 'ADET', 12, 'KURU', 10),
  ('KHV-005', 'Yeşil çay 20''li poşet',      'Kahve ve çay', 'ADET', 12, 'KURU', 6),
  ('KNS-001', 'Domates salçası 700 g',       'Konserve',     'ADET', 12, 'KURU', 10),
  ('KNS-002', 'Salatalık turşusu 680 g',     'Konserve',     'ADET', 12, 'KURU', 8),
  ('KNS-003', 'Haşlanmış nohut konserve 400 g','Konserve',   'ADET', 12, 'KURU', 8),
  ('KNS-004', 'Ton balığı 160 g',            'Konserve',     'ADET', 24, 'KURU', 12),
  ('KNS-005', 'Bezelye konserve 400 g',      'Konserve',     'ADET', 12, 'KURU', 8),
  ('MKR-001', 'Burgu makarna 500 g',         'Makarna ve bakliyat', 'ADET', 20, 'KURU', 15),
  ('MKR-002', 'Spagetti 500 g',              'Makarna ve bakliyat', 'ADET', 20, 'KURU', 15),
  ('MKR-003', 'Pilavlık bulgur 1 kg',        'Makarna ve bakliyat', 'ADET', 10, 'KURU', 8),
  ('MKR-004', 'Kırmızı mercimek 1 kg',       'Makarna ve bakliyat', 'ADET', 10, 'KURU', 8),
  ('MKR-005', 'Baldo pirinç 1 kg',           'Makarna ve bakliyat', 'ADET', 10, 'KURU', 10),
  ('EKM-001', 'Tost ekmeği 450 g',           'Ekmek ve unlu mamul', 'ADET', 8,  'KURU', 10),
  ('EKM-002', 'Tam buğday ekmeği 400 g',     'Ekmek ve unlu mamul', 'ADET', 8,  'KURU', 8),
  ('EKM-003', 'Lavaş 5''li',                 'Ekmek ve unlu mamul', 'ADET', 10, 'KURU', 8),
  ('SUT-001', 'Tam yağlı süt 1 L',           'Süt ürünleri', 'ADET', 12, 'SOGUK', 20),
  ('SUT-002', 'Yoğurt 1 kg',                 'Süt ürünleri', 'ADET', 6,  'SOGUK', 10),
  ('SUT-003', 'Beyaz peynir 500 g',          'Süt ürünleri', 'ADET', 8,  'SOGUK', 8),
  ('SUT-004', 'Tereyağı 250 g',              'Süt ürünleri', 'ADET', 20, 'SOGUK', 8),
  ('SUT-005', 'Ayran 1 L',                   'Süt ürünleri', 'ADET', 12, 'SOGUK', 12),
  ('SUT-006', 'Kaşar peyniri (tartılır)',    'Süt ürünleri', 'KG',   1,  'SOGUK', 3),
  ('DON-001', 'Vanilyalı dondurma 500 ml',   'Donuk ürünler', 'ADET', 6,  'DONUK', 6),
  ('DON-002', 'Çubuk dondurma 6''lı',        'Donuk ürünler', 'ADET', 8,  'DONUK', 6),
  ('DON-003', 'Dondurulmuş bezelye 450 g',   'Donuk ürünler', 'ADET', 12, 'DONUK', 6),
  ('DON-004', 'Dondurulmuş pizza 400 g',     'Donuk ürünler', 'ADET', 10, 'DONUK', 5);

-- Acilis stoku: her urun kategorisine uygun konuma yerlestirilir.
insert into public.stok (urun_id, konum_id, miktar)
select u.id, k.id, v.miktar
from (values
  ('ATS-001','R1',48), ('ATS-002','R1',30), ('ATS-003','R1',72), ('ATS-004','R1',24),
  ('ATS-005','R1',10), ('ATS-006','R1',20), ('ATS-007','R1',36),
  ('KHV-001','R2',24), ('KHV-002','R2',12), ('KHV-003','R2',8),  ('KHV-004','R2',24), ('KHV-005','R2',12),
  ('KNS-001','R3',24), ('KNS-002','R3',18), ('KNS-003','R3',12), ('KNS-004','R3',48), ('KNS-005','R3',6),
  ('MKR-001','R4',40), ('MKR-002','R4',40), ('MKR-003','R4',20), ('MKR-004','R4',15), ('MKR-005','R4',20),
  ('EKM-001','R5',16), ('EKM-002','R5',6),  ('EKM-003','R5',20),
  ('SUT-001','D1',36), ('SUT-002','D1',18), ('SUT-003','D1',16), ('SUT-004','D2',20),
  ('SUT-005','D2',10), ('SUT-006','D2',4.5),
  ('DON-001','F1',12), ('DON-002','F1',16), ('DON-003','F2',5),  ('DON-004','F2',10)
) as v (urun_kod, konum_kod, miktar)
join public.urunler u on u.kod = v.urun_kod
join public.konumlar k on k.kod = v.konum_kod;
