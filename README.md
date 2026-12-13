# Depo Stok Takip

CENG 409 Sistem Analizi ve Tasarımı dönem projesi. Hızlı teslimat market deposu için mobil uyumlu stok takip uygulaması: mal kabul, stok çıkışı, konumlar arası transfer, sayım ve stok sorgulama.

- **Canlı uygulama:** https://depo-stok-takip-nine.vercel.app/
- **Test hesapları:** iki rol vardır (depo personeli, depo sorumlusu). Giriş bilgileri öğretim elemanına ayrıca iletilir.

## Kullanılan teknoloji

| Katman | Araç |
|---|---|
| Arayüz | HTML, CSS, JavaScript (derleme adımı yok) |
| Veritabanı ve kullanıcı girişi | Supabase (PostgreSQL, Auth, Row Level Security) |
| Yayın | Vercel |
| Yapay zekâ desteği | Claude |

## Dosyalar

| Dosya | İçerik |
|---|---|
| `index.html`, `style.css`, `app.js` | Arayüz. Yalnızca ekranları çizer ve işlemi veritabanına iletir. |
| `config.js` | Supabase adresi ve yayınlanabilir anahtar. |
| `sql/01_sema.sql` | Tablolar, bütünlük kuralları, erişim politikaları. |
| `sql/02_fonksiyonlar.sql` | Stok işlemleri ve iş kuralları. |
| `sql/03_ornek_veri.sql` | Sentetik konum, ürün ve açılış stoku. |
| `test/` | İş kuralı testleri (yerel PostgreSQL üzerinde çalışır). |

## İş kuralları nerede uygulanıyor?

Stoku değiştiren her işlem veritabanındaki bir fonksiyondan geçer (`mal_kabul`, `stok_cikis`, `stok_transfer`, `sayim_gir`, `sayim_karar`, `hareket_iptal`). Tablolara doğrudan yazma izni yoktur. Bu yüzden kurallar arayüz atlatılsa bile geçerlidir:

- Stok eksiye düşemez; stoktan fazla çıkış reddedilir.
- Her işlem tek kullanımlık bir işlem anahtarı taşır; aynı işlem iki kez gönderilirse ikincisi kaydedilmez.
- Stok satırı işlem süresince kilitlenir; aynı anda gelen iki çıkıştan yalnızca yeterli stoku bulan kabul edilir.
- Ürün, saklama koşuluna (kuru, soğuk, donuk) uymayan konuma konulamaz.
- Sayım farkını onaylamak ve hareketi iptal etmek yalnızca depo sorumlusuna açıktır.
- Hareket kayıtları silinmez; hata ters kayıtla düzeltilir.

## Güvenlik

- Depoda yalnızca Supabase **yayınlanabilir** anahtarı bulunur. Gizli (secret / service_role) anahtar hiçbir dosyada yoktur.
- Tüm tablolarda Row Level Security açıktır. Giriş yapmamış ziyaretçi hiçbir veriye erişemez.
- Giriş yapan kullanıcı tabloları okuyabilir; ürün kartı (yalnızca sorumlu) dışında doğrudan yazamaz.
- Veriler sentetiktir; gerçek işletme verisi ve kişisel veri içermez.

## Kurulum

1. Supabase'de yeni proje açın. SQL Editor'de sırasıyla `sql/01_sema.sql`, `sql/02_fonksiyonlar.sql`, `sql/03_ornek_veri.sql` dosyalarını çalıştırın.
2. Authentication bölümünden kullanıcıları oluşturun. Depo sorumlusu için:
   `update public.kullanicilar set rol = 'SORUMLU' where id = (select id from auth.users where email = '...');`
3. `config.js` içine proje adresini ve yayınlanabilir anahtarı yazın.
4. Depoyu Vercel'e bağlayın (framework: Other, derleme komutu yok). Yerelde denemek için klasörde `python -m http.server` yeterlidir.

## Testler

```
PGHOST=... PGPORT=... PGUSER=postgres test/calistir.sh
```

Yerel bir PostgreSQL üzerinde Supabase ortamını taklit eder; 34 iş kuralı testini ve bir eşzamanlılık testini çalıştırır.
