"use strict";
/* =====================================================================
   Depo Stok Takip - arayüz
   Bu dosya yalnızca ekranları çizer ve kullanıcının girdiğini veritabanındaki
   işlem fonksiyonlarına iletir. İş kuralları (yeterli stok, yetki, mükerrer
   kayıt, saklama koşulu) veritabanında uygulanır; arayüz atlatılsa bile geçerlidir.
   ===================================================================== */

const sb = supabase.createClient(CONFIG.SUPABASE_URL, CONFIG.SUPABASE_KEY);
const app = document.getElementById("app");

// Oturum boyunca bellekte tutulan veriler (küçük tablolar bir kez okunur).
const D = { profil: null, urunler: [], konumlar: [], kullanicilar: [], stok: [] };
let ekran = { ad: "giris", p: {} };
let gecmisListe = [];

/* ---------------- Yardımcılar ---------------- */
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const fmt = (n) => Number(n).toLocaleString("tr-TR", { maximumFractionDigits: 3 });
const tarih = (t) => new Date(t).toLocaleString("tr-TR", { day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" });
const kucuk = (s) => String(s).toLocaleLowerCase("tr");
const urunBul = (id) => D.urunler.find((u) => u.id === Number(id));
const konumBul = (id) => D.konumlar.find((k) => k.id === Number(id));
const kisiAd = (id) => D.kullanicilar.find((k) => k.id === id)?.ad_soyad ?? "?";
const sorumluMu = () => D.profil?.rol === "SORUMLU";
const birimAd = (u) => (u.birim === "KG" ? "kg" : "adet");
const toplamStok = (urunId) => D.stok.filter((s) => s.urun_id === urunId).reduce((t, s) => t + Number(s.miktar), 0);
const stokMiktar = (urunId, konumId) => Number(D.stok.find((s) => s.urun_id === urunId && s.konum_id === konumId)?.miktar ?? 0);
const yeniAnahtar = () => (crypto.randomUUID ? crypto.randomUUID() :
  "10000000-1000-4000-8000-100000000000".replace(/[018]/g, (c) => (c ^ (crypto.getRandomValues(new Uint8Array(1))[0] & (15 >> (c / 4)))).toString(16)));

const SAKLAMA = { KURU: "Kuru", SOGUK: "Soğuk", DONUK: "Donuk" };
const NEDEN = { MAL_KABUL: "Mal kabul", SIPARIS: "Sipariş", SKT: "SKT geçmiş", HASAR: "Hasarlı", TRANSFER: "Transfer", SAYIM_FARKI: "Sayım farkı", IPTAL: "İptal" };
const TUR = { GIRIS: "Giriş", CIKIS: "Çıkış", TRANSFER: "Transfer", DUZELTME: "Düzeltme", IPTAL: "İptal" };
const ISLEM_AD = { kabul: "Mal kabul", cikis: "Stok çıkışı", transfer: "Transfer" };
const AG_MESAJI = "Kaydedilemedi: internet bağlantısı yok ya da sunucu yanıt vermedi. Bağlantıyı kontrol edip tekrar deneyin. Girdiğiniz bilgiler duruyor; tekrar denediğinizde işlem iki kez kaydedilmez.";

// Yanıt gecikirse beklemeyi keser; kullanıcı belirsizlikte kalmaz.
function zamanAsimi(soz, ms = CONFIG.ISTEK_ZAMAN_ASIMI_MS) {
  return Promise.race([soz, new Promise((_, ret) => setTimeout(() => ret({ ag: true }), ms))]);
}
function hataCevir(error) {
  // Kod yoksa ya da "fetch" hatasıysa sorun ağdadır; aksi halde veritabanının verdiği iş kuralı mesajıdır.
  if (!error.code || /fetch|network/i.test(error.message)) return { ag: true, mesaj: AG_MESAJI };
  if (error.code === "42501") return { mesaj: "Bu işlem için yetkiniz yok.", kod: "YETKI_YOK" };
  return { mesaj: error.message, kod: error.hint || error.code };
}
// Okuma sorgusu
async function oku(sorgu) {
  let r;
  try { r = await zamanAsimi(sorgu); } catch { throw { ag: true, mesaj: AG_MESAJI }; }
  if (r.error) throw hataCevir(r.error);
  return r.data;
}
// Veritabanı işlem fonksiyonu çağrısı (mal_kabul, stok_cikis, ...)
async function islemCagir(ad, args) {
  if (!navigator.onLine) throw { ag: true, mesaj: AG_MESAJI };
  return oku(sb.rpc(ad, args));
}
const mesajKutu = (tur, metin) => `<div class="mesaj ${tur}" role="alert">${esc(metin)}</div>`;

async function stokYenile() { D.stok = await oku(sb.from("stok").select("*")); }
async function veriYukle() {
  [D.urunler, D.konumlar, D.kullanicilar] = await Promise.all([
    oku(sb.from("urunler").select("*").order("kod")),
    oku(sb.from("konumlar").select("*").order("kod")),
    oku(sb.from("kullanicilar").select("id, ad_soyad, rol")),
  ]);
  await stokYenile();
}

/* ---------------- Gezinme ---------------- */
function git(ad, p = {}) { ekran = { ad, p }; ciz(); window.scrollTo(0, 0); }
async function ciz() {
  const hedef = ekran;
  try {
    const html = await EKRAN[hedef.ad](hedef.p);
    if (hedef === ekran) app.innerHTML = html;
  } catch (e) {
    app.innerHTML = ust("Hata") + mesajKutu("hata", e.mesaj || "Beklenmeyen bir hata oluştu.") +
      `<button class="ana" data-eylem="yenidenDene">Tekrar dene</button>`;
  }
}
function ust(baslik, geri = "ana") {
  const g = geri ? `<button class="geri" data-git="${geri}" aria-label="Geri">‹ Geri</button>` : "";
  const kim = D.profil ? `<div class="kim">${esc(D.profil.ad_soyad)}<br>${sorumluMu() ? "Depo sorumlusu" : "Depo personeli"}</div>` : "";
  return `<header class="ust">${g}<h1>${esc(baslik)}</h1>${kim}</header>`;
}

/* ---------------- Oturum ---------------- */
async function oturumAc() {
  const { data } = await sb.auth.getUser();
  if (!data?.user) return git("giris");
  const satir = await oku(sb.from("kullanicilar").select("*").eq("id", data.user.id).maybeSingle());
  if (!satir || !satir.aktif) {
    await sb.auth.signOut();
    return git("giris", { hata: "Bu hesap sistemde tanımlı değil ya da pasif. Depo sorumlusuna başvurun." });
  }
  D.profil = satir;
  await veriYukle();
  git("ana");
}

/* ---------------- Ekranlar ---------------- */
const EKRAN = {
  giris(p) {
    return `<div class="kart"><h1>Depo Stok Takip</h1>
      <p class="alt">Hızlı teslimat market deposu için mobil stok takip uygulaması</p>
      ${p.hata ? mesajKutu("hata", p.hata) : ""}
      <form data-form="giris">
        <label for="eposta">E-posta</label><input id="eposta" name="eposta" type="email" autocomplete="username" required>
        <label for="sifre">Şifre</label><input id="sifre" name="sifre" type="password" autocomplete="current-password" required>
        <div class="bosluk"></div><button class="ana" type="submit">Giriş yap</button>
      </form></div>`;
  },

  async ana() {
    let rozet = "";
    if (sorumluMu()) {
      const [kritik, bekleyen] = await Promise.all([
        oku(sb.from("kritik_stok").select("id")),
        oku(sb.from("sayimlar").select("id").eq("durum", "BEKLIYOR")),
      ]);
      const n = kritik.length + bekleyen.length;
      if (n) rozet = `<span class="rozet">${n}</span>`;
    }
    return `<header class="ust"><h1>Depo Stok Takip</h1>
        <div class="kim">${esc(D.profil.ad_soyad)}<br>${sorumluMu() ? "Depo sorumlusu" : "Depo personeli"}</div></header>
      <div class="menu">
        <button data-git="ara" data-amac="detay">Ürün ara<small>Stok ve konum sorgula</small></button>
        <button data-git="ara" data-amac="kabul">Mal kabul<small>Gelen ürünü stoka al</small></button>
        <button data-git="ara" data-amac="cikis">Stok çıkışı<small>Sipariş, SKT, hasar</small></button>
        <button data-git="ara" data-amac="transfer">Transfer<small>Konumlar arası taşı</small></button>
        <button data-git="sayim">Sayım<small>Günün sayım listesi</small></button>
        <button data-git="gecmis">Hareket geçmişi<small>Kim, ne zaman, ne yaptı</small></button>
        ${sorumluMu() ? `<button data-git="uyarilar">Uyarılar ve onaylar${rozet}<small>Kritik stok, sayım farkı</small></button>
        <button data-git="urunEkle">Ürün kartı ekle<small>Yeni ürün tanımla</small></button>` : ""}
      </div>
      <div class="bosluk"></div><button data-eylem="cikisYap">Oturumu kapat</button>`;
  },

  // Ürün arama: hem stok sorgulama hem de işlem öncesi ürün seçimi için kullanılır.
  ara(p) {
    const amac = p.amac || "detay";
    const baslik = amac === "detay" ? "Ürün ara" : `${ISLEM_AD[amac]}: ürün seç`;
    return ust(baslik) + `<div class="kart">
        <label for="ara">Ürün kodu veya adı</label>
        <input id="ara" data-girdi="ara" data-amac="${amac}" type="search" placeholder="Örn. SUT-001 ya da süt" autocomplete="off" autofocus>
        <ul class="liste" id="araSonuc">${araListe("", amac)}</ul></div>`;
  },

  async urun(p) {
    await stokYenile();
    const u = urunBul(p.id);
    const satirlar = D.stok.filter((s) => s.urun_id === u.id && Number(s.miktar) > 0);
    const toplam = toplamStok(u.id);
    const hareketler = await oku(sb.from("stok_hareketleri").select("*").eq("urun_id", u.id)
      .order("olusturma_zamani", { ascending: false }).limit(8));
    return ust("Ürün ve stok", "ara") + `<div class="kart">
        <div class="kod">${esc(u.kod)}</div><h2>${esc(u.ad)}</h2>
        <div class="alt">${esc(u.kategori)} · ${SAKLAMA[u.saklama_kosulu]} saklanır${u.birim === "ADET" && u.koli_ici_adet > 1 ? ` · 1 koli = ${u.koli_ici_adet} adet` : ""}</div>
        <div class="bosluk"></div>
        <div class="satir"><span>Toplam stok</span><span class="buyuk">${fmt(toplam)} <small>${birimAd(u)}</small></span></div>
        ${toplam < Number(u.kritik_seviye) ? mesajKutu("uyari", `Kritik stok: toplam ${fmt(toplam)}, kritik seviye ${fmt(u.kritik_seviye)}.`) : ""}
      </div>
      <div class="kart"><h2>Konumlara göre stok</h2>
        ${satirlar.length ? `<ul class="liste">${satirlar.map((s) => `<li><div class="satir">
            <span>${esc(konumBul(s.konum_id).ad)}<div class="alt">Son sayım: ${s.son_sayim_tarihi ? tarih(s.son_sayim_tarihi) : "yok"}</div></span>
            <span class="sag">${fmt(s.miktar)} ${birimAd(u)}
              <button class="kucuk" data-git="sayimTek" data-urun="${u.id}" data-konum="${s.konum_id}">Say</button></span>
          </div></li>`).join("")}</ul>` : `<p class="bos">Bu ürün hiçbir konumda yok.</p>`}
      </div>
      <div class="yan">
        <button data-git="islem" data-tur="kabul" data-urun="${u.id}">Mal kabul</button>
        <button data-git="islem" data-tur="cikis" data-urun="${u.id}">Çıkış</button>
        <button data-git="islem" data-tur="transfer" data-urun="${u.id}">Transfer</button>
      </div>
      <div class="bosluk"></div>
      <div class="kart"><h2>Son hareketler</h2>
        ${hareketler.length ? `<ul class="liste">${hareketler.map((h) => hareketSatir(h, new Set(), false)).join("")}</ul>` : `<p class="bos">Hareket yok.</p>`}
      </div>`;
  },

  // Mal kabul / çıkış / transfer formu
  islem(p) {
    const u = urunBul(p.urunId);
    const t = p.taslak || {};
    const koliVar = u.birim === "ADET" && u.koli_ici_adet > 1;
    const stoklu = D.stok.filter((s) => s.urun_id === u.id && Number(s.miktar) > 0);
    const kaynakSec = `<label for="kaynak">${p.tur === "transfer" ? "Kaynak konum" : "Çıkış yapılacak konum"}</label>
      <select id="kaynak" name="kaynak" required><option value="">Seçin</option>
      ${stoklu.map((s) => `<option value="${s.konum_id}" ${Number(t.kaynak) === s.konum_id ? "selected" : ""}>${esc(konumBul(s.konum_id).ad)} (${fmt(s.miktar)} ${birimAd(u)})</option>`).join("")}</select>`;
    const hedefSec = `<label for="hedef">${p.tur === "transfer" ? "Hedef konum" : "Ürünün konulacağı konum"}</label>
      <select id="hedef" name="hedef" required><option value="">Seçin</option>
      ${D.konumlar.map((k) => `<option value="${k.id}" ${Number(t.hedef) === k.id ? "selected" : ""}>${esc(k.ad)} (${SAKLAMA[k.saklama_kosulu]})</option>`).join("")}</select>`;
    const miktarAlan = `<div class="yan"><div><label for="miktar">${p.tur === "kabul" ? "Sağlam miktar" : "Miktar"}</label>
        <input id="miktar" name="miktar" type="number" inputmode="decimal" min="0" step="${u.birim === "KG" ? "0.001" : "1"}" value="${esc(t.miktar ?? "")}" required></div>
      <div><label for="birimSecim">Birim</label><select id="birimSecim" name="birimSecim">
        <option value="TEK">${birimAd(u)}</option>
        ${koliVar ? `<option value="KOLI" ${t.birimSecim === "KOLI" ? "selected" : ""}>koli (${u.koli_ici_adet} adet)</option>` : ""}</select></div></div>`;
    let ozel = "";
    if (p.tur === "kabul") {
      ozel = hedefSec + miktarAlan + `<div class="yan">
          <div><label for="eksik">Eksik gelen (${birimAd(u)})</label><input id="eksik" name="eksik" type="number" inputmode="decimal" min="0" value="${esc(t.eksik ?? 0)}"></div>
          <div><label for="hasarli">Hasarlı gelen (${birimAd(u)})</label><input id="hasarli" name="hasarli" type="number" inputmode="decimal" min="0" value="${esc(t.hasarli ?? 0)}"></div></div>
        <label for="aciklama">Açıklama (isteğe bağlı)</label><textarea id="aciklama" name="aciklama">${esc(t.aciklama ?? "")}</textarea>`;
    } else if (p.tur === "cikis") {
      ozel = kaynakSec + miktarAlan + `<label for="neden">Çıkış nedeni</label>
        <select id="neden" name="neden" required><option value="">Seçin</option>
          ${["SIPARIS", "SKT", "HASAR"].map((n) => `<option value="${n}" ${t.neden === n ? "selected" : ""}>${NEDEN[n]}</option>`).join("")}</select>
        <label for="aciklama">Açıklama (SKT ve hasarda zorunlu)</label><textarea id="aciklama" name="aciklama">${esc(t.aciklama ?? "")}</textarea>`;
    } else {
      ozel = kaynakSec + hedefSec + miktarAlan;
    }
    return ust(ISLEM_AD[p.tur], "ara") + `<div class="kart">
        <div class="kod">${esc(u.kod)}</div><h2>${esc(u.ad)}</h2>
        <div class="alt">Toplam stok: ${fmt(toplamStok(u.id))} ${birimAd(u)} · ${SAKLAMA[u.saklama_kosulu]} saklanır</div>
        ${p.hata ? mesajKutu("hata", p.hata) : ""}
        <form data-form="islem" data-tur="${p.tur}" data-urun="${u.id}" novalidate>${ozel}
          <div class="bosluk"></div><button class="ana" type="submit">Devam: özeti gör</button></form></div>`;
  },

  // Kayıttan önce özet: yanlış adet ve yanlış konum burada yakalanır.
  ozet(p) {
    const u = urunBul(p.urunId), t = p.taslak;
    const koli = t.birimSecim === "KOLI";
    const satir = (a, b) => `<dt>${a}</dt><dd>${b}</dd>`;
    let s = satir("İşlem", ISLEM_AD[p.tur]) + satir("Ürün", `${esc(u.ad)}<div class="kod">${esc(u.kod)}</div>`);
    if (t.kaynak) s += satir(p.tur === "transfer" ? "Kaynak" : "Konum", `${esc(konumBul(t.kaynak).ad)}<div class="alt">Şu an: ${fmt(stokMiktar(u.id, Number(t.kaynak)))} ${birimAd(u)}</div>`);
    if (t.hedef) s += satir(p.tur === "transfer" ? "Hedef" : "Konum", esc(konumBul(t.hedef).ad));
    s += satir("Miktar", `<span class="buyuk">${fmt(t.adet)}</span> ${birimAd(u)}${koli ? `<div class="alt">${fmt(t.miktar)} koli × ${u.koli_ici_adet} adet</div>` : ""}`);
    if (p.tur === "kabul" && (t.eksik > 0 || t.hasarli > 0)) s += satir("Eksik / hasarlı", `${fmt(t.eksik)} / ${fmt(t.hasarli)} ${birimAd(u)}<div class="alt">Stoka eklenmez</div>`);
    if (t.neden) s += satir("Neden", NEDEN[t.neden]);
    if (t.aciklama) s += satir("Açıklama", esc(t.aciklama));
    return ust("Özet ve onay", null) + `<div class="kart"><dl class="ozet">${s}</dl>
        ${t.olagandisi ? mesajKutu("uyari", `Girilen miktar (${fmt(t.adet)} adet) bu ürün için alışılmadık derecede yüksek. Lütfen adedi kontrol edin.`) +
          `<label class="onay-satir"><input type="checkbox" id="kontrolEttim"> Miktarı kontrol ettim, ${fmt(t.adet)} adet doğru.</label>` : ""}
        <div id="ozetMesaj">${p.hata ? mesajKutu("hata", p.hata) : ""}</div>
        <button class="ana" data-eylem="kaydet">Onayla ve kaydet</button>
        <div class="bosluk"></div><button data-eylem="ozettenGeri" style="width:100%">Geri dön ve düzelt</button></div>`;
  },

  sonuc(p) {
    const u = urunBul(p.urunId);
    return ust("İşlem sonucu") + `<div class="kart">
        ${p.mukerrer ? mesajKutu("uyari", "Bu işlem zaten kaydedilmişti; ikinci kez işlenmedi. Stok yalnızca bir kez değişti.")
          : mesajKutu("tamam", `${ISLEM_AD[p.tur]} kaydedildi.`)}
        <div class="kod">${esc(u.kod)}</div><h2>${esc(u.ad)}</h2>
        <div class="satir"><span>Toplam güncel stok</span><span class="buyuk">${fmt(toplamStok(u.id))} <small>${birimAd(u)}</small></span></div>
        ${p.kritik ? mesajKutu("uyari", `Bu ürün kritik stok seviyesinin (${fmt(u.kritik_seviye)}) altında. Depo sorumlusunun uyarı listesine eklendi.`) : ""}
      </div>
      <button class="ana" data-git="urun" data-id="${u.id}">Ürünün stokunu gör</button>
      <div class="bosluk"></div><button data-git="ana" style="width:100%">Ana ekran</button>`;
  },

  async sayim() {
    const liste = await islemCagir("gunluk_sayim_listesi", { p_adet: CONFIG.GUNLUK_SAYIM_ADEDI });
    return ust("Günün sayım listesi") + `<div class="kart">
        <p class="alt">En uzun süredir sayılmamış ürünler. Raftaki miktarı sayıp girin; sistemdeki miktar bilerek gösterilmez.</p>
        ${liste.length ? `<ul class="liste">${liste.map((s) => `<li>${sayimForm(s.urun_id, s.konum_id)}</li>`).join("")}</ul>`
          : `<p class="bos">Bugünün sayım listesi tamamlandı.</p>`}</div>`;
  },

  sayimTek(p) {
    return ust("Sayım gir", "ara") + `<div class="kart">${sayimForm(Number(p.urunId), Number(p.konumId))}</div>`;
  },

  async gecmis() {
    gecmisListe = await oku(sb.from("stok_hareketleri").select("*").order("olusturma_zamani", { ascending: false }).limit(100));
    return ust("Hareket geçmişi") + `<div class="kart">
        <div class="yan">
          <div><label for="gTur">İşlem türü</label><select id="gTur" data-girdi="gecmis"><option value="">Tümü</option>
            ${Object.entries(TUR).map(([k, v]) => `<option value="${k}">${v}</option>`).join("")}</select></div>
          <div><label for="gKisi">Kullanıcı</label><select id="gKisi" data-girdi="gecmis"><option value="">Tümü</option>
            ${D.kullanicilar.map((k) => `<option value="${k.id}">${esc(k.ad_soyad)}</option>`).join("")}</select></div>
        </div>
        <label for="gAra">Ürün kodu veya adı</label><input id="gAra" data-girdi="gecmis" type="search" autocomplete="off">
        <ul class="liste" id="gecmisSonuc">${gecmisHtml()}</ul></div>`;
  },

  async uyarilar() {
    if (!sorumluMu()) return ust("Uyarılar") + mesajKutu("hata", "Bu ekran yalnızca depo sorumlusuna açıktır.");
    await stokYenile();
    const [kritik, bekleyen, farkli] = await Promise.all([
      oku(sb.from("kritik_stok").select("*").order("kod")),
      oku(sb.from("sayimlar").select("*").eq("durum", "BEKLIYOR").order("sayim_zamani")),
      oku(sb.from("stok_hareketleri").select("*").eq("tur", "GIRIS").or("eksik_adet.gt.0,hasarli_adet.gt.0")
        .order("olusturma_zamani", { ascending: false }).limit(15)),
    ]);
    return ust("Uyarılar ve onaylar") + `
      <div class="kart"><h2>Onay bekleyen sayım farkları (${bekleyen.length})</h2><div id="uyariMesaj"></div>
        ${bekleyen.length ? `<ul class="liste">${bekleyen.map((s) => { const u = urunBul(s.urun_id); const fark = Number(s.sayilan_miktar) - Number(s.sistem_miktari);
          return `<li><div class="satir"><span>${esc(u.ad)}<div class="alt">${esc(konumBul(s.konum_id).ad)} · ${esc(kisiAd(s.sayan_id))} · ${tarih(s.sayim_zamani)}</div></span>
            <span class="sag"><span class="etiket ${fark < 0 ? "kirmizi" : "sari"}">${fark > 0 ? "+" : ""}${fmt(fark)}</span></span></div>
            <div class="alt">Sistem: ${fmt(s.sistem_miktari)} · Sayılan: ${fmt(s.sayilan_miktar)} ${birimAd(u)}</div>
            <div class="yan" style="margin-top:8px"><button class="kucuk" data-eylem="sayimKarar" data-id="${s.id}" data-onay="1">Onayla, stoku düzelt</button>
            <button class="kucuk tehlike" data-eylem="sayimKarar" data-id="${s.id}" data-onay="0">Reddet</button></div></li>`; }).join("")}</ul>`
          : `<p class="bos">Bekleyen sayım yok.</p>`}</div>
      <div class="kart"><h2>Kritik stok (${kritik.length})</h2>
        ${kritik.length ? `<ul class="liste">${kritik.map((k) => `<li class="tikla" data-git="urun" data-id="${k.id}"><div class="satir">
            <span>${esc(k.ad)}<div class="kod">${esc(k.kod)}</div></span>
            <span class="sag">${fmt(k.toplam)} / ${fmt(k.kritik_seviye)}</span></div></li>`).join("")}</ul>` : `<p class="bos">Kritik seviyenin altında ürün yok.</p>`}</div>
      <div class="kart"><h2>Eksik veya hasarlı gelen mallar</h2>
        ${farkli.length ? `<ul class="liste">${farkli.map((h) => { const u = urunBul(h.urun_id);
          return `<li><div class="satir"><span>${esc(u.ad)}<div class="alt">${esc(kisiAd(h.kullanici_id))} · ${tarih(h.olusturma_zamani)}${h.aciklama ? " · " + esc(h.aciklama) : ""}</div></span>
            <span class="sag"><span class="etiket sari">eksik ${fmt(h.eksik_adet)}</span> <span class="etiket kirmizi">hasarlı ${fmt(h.hasarli_adet)}</span></span></div></li>`; }).join("")}</ul>`
          : `<p class="bos">Kayıt yok.</p>`}</div>`;
  },

  urunEkle(p) {
    if (!sorumluMu()) return ust("Ürün kartı") + mesajKutu("hata", "Bu ekran yalnızca depo sorumlusuna açıktır.");
    return ust("Ürün kartı ekle") + `<div class="kart">${p.hata ? mesajKutu("hata", p.hata) : ""}${p.tamam ? mesajKutu("tamam", p.tamam) : ""}
      <form data-form="urunEkle">
        <label for="kod">Ürün kodu</label><input id="kod" name="kod" required maxlength="20" placeholder="Örn. ATS-008">
        <label for="ad">Ürün adı</label><input id="ad" name="ad" required maxlength="80">
        <label for="kategori">Kategori</label><input id="kategori" name="kategori" required maxlength="40">
        <div class="yan"><div><label for="birim">Birim</label><select id="birim" name="birim"><option value="ADET">adet</option><option value="KG">kg</option></select></div>
        <div><label for="koli">Koli içi adet</label><input id="koli" name="koli" type="number" min="1" value="1" required></div></div>
        <div class="yan"><div><label for="saklama">Saklama koşulu</label><select id="saklama" name="saklama">
          ${Object.entries(SAKLAMA).map(([k, v]) => `<option value="${k}">${v}</option>`).join("")}</select></div>
        <div><label for="kritik">Kritik seviye</label><input id="kritik" name="kritik" type="number" min="0" value="0" required></div></div>
        <div class="bosluk"></div><button class="ana" type="submit">Ürünü kaydet</button></form></div>`;
  },
};

/* ---------------- Ekran parçaları ---------------- */
function araListe(q, amac) {
  const a = kucuk(q.trim());
  const bulunan = D.urunler.filter((u) => u.aktif && (!a || kucuk(u.kod).includes(a) || kucuk(u.ad).includes(a)));
  if (!bulunan.length) return `<li>${mesajKutu("uyari", `"${q}" ile eşleşen ürün bulunamadı. Kodu ya da adı kontrol edin.`)}</li>`;
  return bulunan.slice(0, 40).map((u) => {
    const t = toplamStok(u.id);
    const hedef = amac === "detay" ? `data-git="urun" data-id="${u.id}"` : `data-git="islem" data-tur="${amac}" data-urun="${u.id}"`;
    return `<li class="tikla" ${hedef}><div class="satir"><span>${esc(u.ad)}<div class="kod">${esc(u.kod)}</div></span>
      <span class="sag">${fmt(t)} ${birimAd(u)}${t < Number(u.kritik_seviye) ? ` <span class="etiket kirmizi">kritik</span>` : ""}</span></div></li>`;
  }).join("");
}

function hareketSatir(h, iptalEdilenler, iptalDugmesi) {
  const u = urunBul(h.urun_id);
  const k = h.kaynak_konum_id ? konumBul(h.kaynak_konum_id).ad : null;
  const d = h.hedef_konum_id ? konumBul(h.hedef_konum_id).ad : null;
  const yon = k && d ? `${esc(k)} → ${esc(d)}` : d ? `+ ${esc(d)}` : `− ${esc(k)}`;
  const iptalli = iptalEdilenler.has(h.id);
  const renk = { GIRIS: "yesil", CIKIS: "", TRANSFER: "", DUZELTME: "sari", IPTAL: "kirmizi" }[h.tur];
  const ek = h.tur === "GIRIS" && (Number(h.eksik_adet) > 0 || Number(h.hasarli_adet) > 0) ? ` · eksik ${fmt(h.eksik_adet)}, hasarlı ${fmt(h.hasarli_adet)}` : "";
  return `<li><div class="satir"><span class="${iptalli ? "iptalli" : ""}"><span class="etiket ${renk}">${TUR[h.tur]}</span> ${esc(u.ad)}
        <div class="alt">${yon} · ${NEDEN[h.neden] ?? esc(h.neden)}${ek}${h.aciklama ? " · " + esc(h.aciklama) : ""}</div>
        <div class="alt">#${h.id} · ${esc(kisiAd(h.kullanici_id))} · ${tarih(h.olusturma_zamani)}${iptalli ? " · iptal edildi" : ""}</div></span>
      <span class="sag ${iptalli ? "iptalli" : ""}">${fmt(h.miktar)} ${birimAd(u)}</span></div>
      ${iptalDugmesi && sorumluMu() && h.tur !== "IPTAL" && !iptalli ? `<div id="iptal-${h.id}"><button class="kucuk tehlike" data-eylem="iptalAc" data-id="${h.id}">İptal et</button></div>` : ""}</li>`;
}

function gecmisHtml() {
  const tur = document.getElementById("gTur")?.value || "";
  const kisi = document.getElementById("gKisi")?.value || "";
  const a = kucuk(document.getElementById("gAra")?.value.trim() || "");
  const iptalEdilenler = new Set(gecmisListe.filter((h) => h.iptal_edilen_hareket_id).map((h) => h.iptal_edilen_hareket_id));
  const liste = gecmisListe.filter((h) => {
    const u = urunBul(h.urun_id);
    return (!tur || h.tur === tur) && (!kisi || h.kullanici_id === kisi) && (!a || kucuk(u.kod).includes(a) || kucuk(u.ad).includes(a));
  });
  return liste.length ? liste.map((h) => hareketSatir(h, iptalEdilenler, true)).join("") : `<li class="bos">Bu ölçütlere uyan hareket yok.</li>`;
}

function sayimForm(urunId, konumId) {
  const u = urunBul(urunId);
  return `<form data-form="sayim" data-urun="${urunId}" data-konum="${konumId}">
      <div>${esc(u.ad)}<div class="alt"><span class="kod">${esc(u.kod)}</span> · ${esc(konumBul(konumId).ad)}</div></div>
      <div class="yan" style="align-items:flex-end"><div><label>Sayılan miktar (${birimAd(u)})</label>
        <input name="sayilan" type="number" inputmode="decimal" min="0" step="${u.birim === "KG" ? "0.001" : "1"}" required></div>
        <button type="submit">Kaydet</button></div><div class="sonuc"></div></form>`;
}

/* ---------------- Form gönderimleri ---------------- */
const FORM = {
  async giris(f) {
    const dugme = f.querySelector("button"); dugme.disabled = true;
    let r;
    try { r = await zamanAsimi(sb.auth.signInWithPassword({ email: f.eposta.value.trim(), password: f.sifre.value })); }
    catch { return git("giris", { hata: "Sunucuya ulaşılamadı. İnternet bağlantınızı kontrol edip tekrar deneyin." }); }
    if (r.error) {
      const ag = !r.error.status;
      return git("giris", { hata: ag ? "Sunucuya ulaşılamadı. İnternet bağlantınızı kontrol edip tekrar deneyin." : "E-posta veya şifre hatalı." });
    }
    await oturumAc();
  },

  // İşlem formu: önce arayüzde temel doğrulama, sonra özet ekranı.
  islem(f) {
    const tur = f.dataset.tur, u = urunBul(f.dataset.urun);
    const t = Object.fromEntries(new FormData(f).entries());
    const miktar = Number(String(t.miktar).replace(",", "."));
    const geri = (hata) => git("islem", { tur, urunId: u.id, taslak: t, hata });
    if ((tur !== "kabul" && !t.kaynak) || (tur !== "cikis" && !t.hedef)) return geri("Konum seçilmelidir.");
    if (tur === "transfer" && t.kaynak === t.hedef) return geri("Kaynak ve hedef konum farklı olmalıdır.");
    if (!t.miktar || !(miktar > 0)) return geri("Miktar sıfırdan büyük olmalıdır.");
    if (u.birim === "ADET" && !Number.isInteger(miktar)) return geri("Bu ürün adetle sayılır; küsuratlı miktar girilemez.");
    if (tur === "cikis" && !t.neden) return geri("Çıkış nedeni seçilmelidir.");
    if (tur === "cikis" && t.neden !== "SIPARIS" && !String(t.aciklama).trim()) return geri("SKT ve hasar çıkışlarında açıklama zorunludur.");
    t.miktar = miktar;
    t.adet = t.birimSecim === "KOLI" ? miktar * u.koli_ici_adet : miktar;
    t.eksik = Number(t.eksik || 0); t.hasarli = Number(t.hasarli || 0);
    if (t.eksik < 0 || t.hasarli < 0) return geri("Eksik ve hasarlı miktar eksi olamaz.");
    // Adet hatasına karşı: çıkışta koli içi adedin iki katını aşan miktar için ek onay istenir.
    t.olagandisi = tur === "cikis" && u.birim === "ADET" && t.adet > 2 * u.koli_ici_adet;
    // Her özet ekranı tek kullanımlık bir işlem anahtarı alır; tekrar denemede aynı anahtar gider.
    git("ozet", { tur, urunId: u.id, taslak: t, anahtar: yeniAnahtar() });
  },

  async sayim(f) {
    const kutu = f.querySelector(".sonuc"), dugme = f.querySelector("button");
    const sayilan = Number(String(f.sayilan.value).replace(",", "."));
    if (f.sayilan.value === "" || sayilan < 0) { kutu.innerHTML = mesajKutu("hata", "Sayılan miktarı girin."); return; }
    dugme.disabled = true;
    try {
      const r = await islemCagir("sayim_gir", { p_urun: Number(f.dataset.urun), p_konum: Number(f.dataset.konum), p_sayilan: sayilan });
      f.sayilan.disabled = true;
      kutu.innerHTML = r.sayim_durumu === "ONAYLANDI"
        ? mesajKutu("tamam", "Sayım kaydedildi. Sistemle uyumlu, fark yok.")
        : mesajKutu("uyari", `Sayım kaydedildi. Sistemdeki miktardan farklı (fark: ${r.fark > 0 ? "+" : ""}${fmt(r.fark)}). Stok değişmedi; depo sorumlusunun onayı bekleniyor.`);
    } catch (e) { dugme.disabled = false; kutu.innerHTML = mesajKutu("hata", e.mesaj); }
  },

  async urunEkle(f) {
    const dugme = f.querySelector("button"); dugme.disabled = true;
    const r = await zamanAsimi(sb.from("urunler").insert({
      kod: f.kod.value.trim().toLocaleUpperCase("tr"), ad: f.ad.value.trim(), kategori: f.kategori.value.trim(),
      birim: f.birim.value, koli_ici_adet: Number(f.koli.value), saklama_kosulu: f.saklama.value, kritik_seviye: Number(f.kritik.value),
    })).catch(() => ({ error: { message: "fetch" } }));
    if (r.error) {
      const h = r.error.code === "23505" ? "Bu ürün kodu zaten kullanılıyor." : hataCevir(r.error).mesaj;
      return git("urunEkle", { hata: h });
    }
    await veriYukle();
    git("urunEkle", { tamam: "Ürün kartı eklendi." });
  },
};

/* ---------------- Düğme eylemleri ---------------- */
const EYLEM = {
  yenidenDene() { ciz(); },
  async cikisYap() { await sb.auth.signOut(); D.profil = null; git("giris"); },
  ozettenGeri() { git("islem", { tur: ekran.p.tur, urunId: ekran.p.urunId, taslak: ekran.p.taslak }); },

  // Özet onaylandı: veritabanı işlemini çağır.
  async kaydet(dugme) {
    const p = ekran.p, t = p.taslak, kutu = document.getElementById("ozetMesaj");
    if (t.olagandisi && !document.getElementById("kontrolEttim").checked) {
      kutu.innerHTML = mesajKutu("hata", "Devam etmek için miktarı kontrol ettiğinizi işaretleyin."); return;
    }
    dugme.disabled = true; dugme.textContent = "Kaydediliyor…"; // çift dokunmaya karşı
    const ortak = { p_anahtar: p.anahtar, p_urun: p.urunId };
    const cagri = {
      kabul: ["mal_kabul", { ...ortak, p_konum: Number(t.hedef), p_saglam: t.adet, p_eksik: t.eksik, p_hasarli: t.hasarli, p_aciklama: t.aciklama || null }],
      cikis: ["stok_cikis", { ...ortak, p_konum: Number(t.kaynak), p_miktar: t.adet, p_neden: t.neden, p_aciklama: t.aciklama || null }],
      transfer: ["stok_transfer", { ...ortak, p_kaynak: Number(t.kaynak), p_hedef: Number(t.hedef), p_miktar: t.adet }],
    }[p.tur];
    try {
      const r = await islemCagir(...cagri);
      await stokYenile().catch(() => {});
      git("sonuc", { tur: p.tur, urunId: p.urunId, mukerrer: r.durum === "MUKERRER", kritik: r.kritik });
    } catch (e) {
      // Ağ hatasında aynı ekranda ve aynı işlem anahtarıyla kalınır; iş kuralı hatasında da mesaj gösterilir.
      dugme.disabled = false; dugme.textContent = e.ag ? "Tekrar dene" : "Onayla ve kaydet";
      kutu.innerHTML = mesajKutu("hata", e.mesaj);
      if (!e.ag) stokYenile().catch(() => {});
    }
  },

  async sayimKarar(dugme) {
    dugme.disabled = true;
    try {
      await islemCagir("sayim_karar", { p_sayim: Number(dugme.dataset.id), p_onay: dugme.dataset.onay === "1" });
      ciz();
    } catch (e) { dugme.disabled = false; document.getElementById("uyariMesaj").innerHTML = mesajKutu("hata", e.mesaj); }
  },

  iptalAc(dugme) {
    const id = dugme.dataset.id;
    document.getElementById(`iptal-${id}`).innerHTML = `<label>İptal nedeni</label><input id="iptalNeden-${id}" maxlength="120" placeholder="Örn. 10 yerine 9 olacaktı">
      <div class="bosluk"></div><button class="kucuk tehlike" data-eylem="iptalKaydet" data-id="${id}">Ters kayıtla iptal et</button><div class="sonuc"></div>`;
  },
  async iptalKaydet(dugme) {
    const id = dugme.dataset.id, kutu = dugme.parentElement.querySelector(".sonuc");
    dugme.disabled = true;
    try {
      await islemCagir("hareket_iptal", { p_hareket: Number(id), p_aciklama: document.getElementById(`iptalNeden-${id}`).value });
      await stokYenile(); ciz();
    } catch (e) { dugme.disabled = false; kutu.innerHTML = mesajKutu("hata", e.mesaj); }
  },
};

/* ---------------- Olay dinleyicileri ---------------- */
document.addEventListener("click", (o) => {
  const g = o.target.closest("[data-git]");
  const e = o.target.closest("[data-eylem]");
  if (e && (!g || g.contains(e))) return EYLEM[e.dataset.eylem](e);
  if (g) {
    const d = g.dataset;
    git(d.git, { amac: d.amac, id: d.id && Number(d.id), tur: d.tur, urunId: d.urun && Number(d.urun), konumId: d.konum && Number(d.konum) });
  }
});
document.addEventListener("submit", (o) => {
  const f = o.target.closest("[data-form]");
  if (!f) return;
  o.preventDefault();
  Promise.resolve(FORM[f.dataset.form](f)).catch((e) => { app.insertAdjacentHTML("afterbegin", mesajKutu("hata", e.mesaj || "Beklenmeyen bir hata oluştu.")); });
});
document.addEventListener("input", (o) => {
  const t = o.target.dataset.girdi;
  if (t === "ara") document.getElementById("araSonuc").innerHTML = araListe(o.target.value, o.target.dataset.amac);
  if (t === "gecmis") document.getElementById("gecmisSonuc").innerHTML = gecmisHtml();
});

/* ---------------- Başlangıç ---------------- */
(async () => {
  try {
    const { data } = await zamanAsimi(sb.auth.getSession());
    if (data?.session) await oturumAc(); else git("giris");
  } catch (e) {
    git("giris", { hata: "Sunucuya ulaşılamadı. İnternet bağlantınızı kontrol edin." });
  }
})();
