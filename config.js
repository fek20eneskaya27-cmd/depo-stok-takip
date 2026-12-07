// Supabase bağlantı ayarları.
// Buradaki anahtar "yayınlanabilir" (publishable) anahtardır: tarayıcıda görünmek üzere
// tasarlanmıştır ve tek başına hiçbir yetki vermez. Veriye erişimi veritabanındaki
// RLS politikaları ve kullanıcı girişi belirler.
// Gizli (secret / service_role) anahtar bu projede HİÇBİR dosyada bulunmaz.
const CONFIG = {
  SUPABASE_URL: "https://vjfvmoyuytamqltbmtpe.supabase.co",
  SUPABASE_KEY: "sb_publishable_NTH90O0zHJTOliw6bxqGtA_8yKuMdpf",
  GUNLUK_SAYIM_ADEDI: 5,
  ISTEK_ZAMAN_ASIMI_MS: 12000
};
