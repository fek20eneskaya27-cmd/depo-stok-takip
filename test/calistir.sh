#!/bin/bash
# Yerel Postgres'te tum testleri calistirir. Kullanim: PGHOST=... PGPORT=... PGUSER=postgres test/calistir.sh
set -e
cd "$(dirname "$0")/.."
psql -q -d postgres -c "drop database if exists depo_test" -c "create database depo_test"
for f in test/00_supabase_taklit.sql sql/01_sema.sql sql/02_fonksiyonlar.sql sql/03_ornek_veri.sql; do
  psql -q -v ON_ERROR_STOP=1 -d depo_test -f "$f"
done
psql -d depo_test -f test/test_is_kurallari.sql | grep -E "GECTI|KALDI|TOPLAM"

# Eszamanlilik: iki oturum ayni anda ayni urunun son 3 adedini dusmeye calisir.
# Birinci oturum islemi 2 saniye acik tutar; ikincisi kilidi bekler ve guncel stoku gorur.
U="select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false); set role authenticated;"
psql -q -d depo_test -c "update stok set miktar = 3 where urun_id = (select id from urunler where kod='DON-003')"
( psql -q -d depo_test -c "$U begin; select stok_cikis(gen_random_uuid(), t.u('DON-003'), t.k('F2'), 3, 'SIPARIS'); select pg_sleep(2); commit;" > /tmp/es1.txt 2>&1 ) &
sleep 0.5
psql -q -d depo_test -c "$U select stok_cikis(gen_random_uuid(), t.u('DON-003'), t.k('F2'), 3, 'SIPARIS');" > /tmp/es2.txt 2>&1 || true
wait
KALAN=$(psql -qtA -d depo_test -c "select t.stok('DON-003','F2')")
if grep -q "Yetersiz stok" /tmp/es2.txt && [ "$KALAN" = "0.000" ]; then
  echo "GECTI  14 eszamanli iki cikistan yalnizca biri kabul edilir, stok eksiye dusmez (kalan $KALAN)"
else
  echo "KALDI  14 eszamanlilik (kalan $KALAN)"; cat /tmp/es2.txt
fi
