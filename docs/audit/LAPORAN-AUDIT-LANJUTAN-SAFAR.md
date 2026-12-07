# Laporan Audit Lanjutan Database Supabase SAFAR

**Tanggal:** 7 Desember 2026
**Mode:** Read-only
**Cakupan:** Bukti Remote yang sudah diberikan, laporan audit sebelumnya, file query audit lokal, dan migration repository. Tidak ada koneksi ke Supabase Remote.

> **Pemisahan bukti:** “Remote” di bawah hanya menyatakan hasil yang diberikan pemilik proyek. Isi migration menunjukkan rancangan lokal, bukan penerapan di produksi. Risiko yang bergantung pada migration lokal aktif diberi label bersyarat.

## 1. Ringkasan eksekutif

Audit Remote belum lengkap untuk membuktikan schema, foreign key, index, function, trigger, dan policy per objek. Bukti yang diberikan menunjukkan enum role Remote `admin`/`jamaah`, 11 versi migration, serta bucket `documents` dan `payment-proofs` yang privat. Hasil Query 7–9 dan 16 pernah tersedia tetapi ringkasan hasilnya terpotong; laporan final sebelumnya juga mencatat keterbatasan ini.

Migration lokal menunjukkan kontrol tenant pada tabel inti dan Storage, perlindungan perubahan status dokumen, serta penghitungan tagihan berdasarkan pembayaran `verified`. Namun, jika diterapkan, `authenticated` mempunyai grant SELECT tabel `travels` dan policy yang mengizinkan pembacaan semua baris Travel `verified`; kebijakan baris tersebut tidak membatasi kolom. Policy `FOR ALL` lokal juga memungkinkan Travel menghapus objek dokumen/bukti pada path tenant yang cocok, meski grant tabel `payments` sendiri tidak memberi hak DELETE.

Perbandingan versi belum dapat diselesaikan: repository berisi 15 migration, sedangkan Remote dilaporkan memiliki 11 versi, tetapi daftar versi Remote tidak tersedia untuk pemetaan. Tidak ada query Remote yang dijalankan untuk melengkapi kekosongan ini.

## 2. Daftar bukti yang benar-benar tersedia

### Bukti Remote yang diberikan

- **Query 6 — enum:** `user_role` berisi `admin`, `jamaah`. Nilai `document_status`, `document_type`, dan `jamaah_status` tersedia; enum pembayaran dan ML juga dilaporkan ada.
- **Query 7–9 — policy dan GRANT:** query telah dijalankan. Namun, detail tabel hasil yang dapat ditinjau tidak lengkap; tidak digunakan untuk menyimpulkan baris/privilege yang tidak terlihat.
- **Query 13–14 — migration history:** ditemukan 11 versi migration. Daftar nomor/versi individual tidak ada di bukti yang tersedia.
- **Query 15 — Storage:** bucket `documents` dan `payment-proofs` dilaporkan privat. Tidak diasumsikan sebagai daftar lengkap bucket.
- **Query 16 — relasi/status RLS:** inventaris telah dijalankan, tetapi baris hasil per tabel tidak tersedia secara utuh.
- Tidak ada hasil Remote lengkap untuk Query 1–5 dan Query 10–12.
- Tidak ditemukan ekspor hasil query Remote lain di `docs/audit/`; yang tersedia adalah query SQL dan ringkasan audit, bukan dump hasil metadata lengkap.

### Bukti lokal

- [LAPORAN-AUDIT-FINAL-SAFAR.md](./LAPORAN-AUDIT-FINAL-SAFAR.md) — dibaca; tidak diubah.
- [M6-1-supabase-remote-readonly-pending.sql](./M6-1-supabase-remote-readonly-pending.sql) — berisi query SELECT bernomor 1–6 dan 10–14. Query 7–9, 15, dan 16 sengaja tidak disertakan karena hasilnya telah dilaporkan tersedia.
- 15 file pada [supabase/migrations/](../../supabase/migrations/). Migration inti yang diperiksa meliputi [core schema](../../supabase/migrations/20261205120000_safar_core_schema.sql), [triggers/functions](../../supabase/migrations/20261205120100_safar_triggers_functions.sql), [RLS/Storage](../../supabase/migrations/20261205120200_safar_rls_storage.sql), dan [public catalog](../../supabase/migrations/20261205120300_safar_public_catalog.sql). Audit fungsi cicilan juga memeriksa [migration reminder lama](../../supabase/migrations/20261025100000_create_installment_reminder_function.sql) dan [payment integrity](../../supabase/migrations/20261101120000_create_payment_term_integrity_trigger.sql).

## 3. Daftar bukti yang masih kurang

1. Hasil lengkap Query 1–5: relasi, kolom, constraint/FK, dan index Remote.
2. Baris lengkap Query 7–9 dan Query 16. Hasil sebelumnya tidak diminta untuk dijalankan ulang; detail yang terpotong tetap dinilai belum dapat diverifikasi.
3. Hasil Query 10–12: function/signature, EXECUTE grants, SECURITY DEFINER, search_path, dan trigger Remote.
4. Daftar lengkap 11 versi migration Remote untuk dipetakan ke 15 file lokal.
5. Policy `storage.objects` lengkap per bucket/operasi, termasuk batas path dan hak hapus.
6. Konfigurasi/masa berlaku signed URL. Status bucket privat saja tidak membuktikan pembatasan akses objek.
7. Tidak ada pengujian lintas role/tenant atau transaksi konkuren yang dilakukan pada Remote.

## 4. Matriks perbandingan Remote dan lokal

| Objek database | Kondisi Remote berdasarkan bukti | Definisi migration lokal | Status | Risiko | Rekomendasi |
|---|---|---|---|---|---|
| `user_role` dan admin lama | Query 6 melaporkan `admin`, `jamaah`. Profil/role akun tidak diperiksa. | Enum terbaru: `platform_admin`, `travel`, `jamaah`. `provision_travel_role` hanya mengubah profil `jamaah` menjadi `travel`; helper tenant mensyaratkan `role = 'travel'`. | **Berbeda** | Admin legacy yang direncanakan menjadi Travel pertama tidak terpetakan oleh fungsi provisioning lokal; hak dapat gagal atau salah bila dipetakan di luar jalur teruji. | Tetapkan pemetaan resmi dan uji tanpa mempromosikan admin legacy menjadi `platform_admin`. Jangan mengubah role Remote tanpa persetujuan. Bukti: [core](../../supabase/migrations/20261205120000_safar_core_schema.sql#L21), [provisioning](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L121). |
| `profiles` dan `travels` | Keberadaan/kolom, constraint, grant, dan RLS per tabel belum dapat dipastikan dari hasil yang terlihat. | `profiles.id` FK ke `auth.users`; Travel punya satu `owner_profile_id` unik. Ada grant SELECT tabel `travels` ke `authenticated` dan policy SELECT semua baris `verified`. | **Belum Terverifikasi** | Jika grant/policy lokal aktif, semua kolom baris Travel verified dapat dibaca oleh authenticated, termasuk kolom internal. | Cocokkan Query 1–3 dan 7–9; batasi permukaan publik ke proyeksi view/RPC dan privilege kolom yang sesuai. Bukti lokal: [profiles/travels](../../supabase/migrations/20261205120000_safar_core_schema.sql#L112), [grant/policy](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L34). |
| `jamaah.travel_id` dan isolasi tenant | RLS/policy tenant Remote tidak dapat dievaluasi baris demi baris dari Query 7/16 yang tersedia. | `travel_id` nullable dan FK ke `travels`; trigger mengisi/mencocokkan tenant dari paket. Policy operasional Travel umumnya memeriksa `is_travel_owner(j.travel_id)`; jamaah dibatasi dengan `profile_id = auth.uid()`. | **Belum Terverifikasi** | Pola lokal bergantung pada keberadaan trigger dan relasi yang konsisten; jika objek/policy tidak diterapkan atau berbeda di Remote, isolasi tidak terbukti. | Cocokkan schema/policy/trigger lalu uji matriks Travel A/B dan Jamaah A/B di staging. Bukti lokal: [jamaah](../../supabase/migrations/20261205120000_safar_core_schema.sql#L197), [sync tenant](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L360). |
| `documents` dan status verifikasi | Enum Remote yang diberikan cocok dengan label lokal (`Belum Ada`, `Menunggu Verifikasi`, `Lengkap`, `Ditolak`); policy/trigger Remote tidak terverifikasi penuh. | Satu dokumen per jamaah/jenis; trigger membatasi jamaah untuk status belum diverifikasi dan mempertahankan `verified_at`/`notes`; Travel tenant dapat mengelola dokumen. | **Cocok (label enum saja)** | Status label yang cocok tidak membuktikan RLS atau trigger aktif di Remote. Pada rancangan lokal, dokumen dapat dihapus Travel. | Verifikasi Query 7–9/12 dari hasil yang sudah ada; tinjau retensi/audit delete. Bukti lokal: [documents](../../supabase/migrations/20261205120000_safar_core_schema.sql#L221), [trigger status](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L453). |
| `payments` dan `installment_terms` | Enum pembayaran dilaporkan tersedia, tetapi label, relasi, trigger, dan policy Remote belum lengkap. | FK pembayaran ke jamaah/termin; trigger memeriksa identitas jamaah-termin dan batas jumlah pending+verified. `installment_term_id` nullable. View tagihan menghitung lunas dari jumlah `verified`, bukan `pending`. | **Belum Terverifikasi** | Instalment tanpa termin dapat tidak masuk rekonsiliasi jatuh tempo; tidak ada bukti perilaku produksi atau pengujian konkurensi. | Cocokkan Query 1–5, 7–12 dan tentukan apakah setiap cicilan wajib punya termin. Bukti lokal: [payments/terms](../../supabase/migrations/20261205120000_safar_core_schema.sql#L237), [payment trigger](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L503), [billing view](../../supabase/migrations/20261205120000_safar_core_schema.sql#L371). |
| `storage.objects` dan bucket | `documents` dan `payment-proofs` dilaporkan privat. Policy objek dan daftar bucket lengkap belum terlihat. | Empat bucket lokal: documents/payment-proofs/travel-assets privat; travel-logos publik. Policy Travel dan jamaah pada documents/payment-proofs memakai `FOR ALL` dan path berbasis ID. | **Cocok (dua flag privat yang diketahui saja)** | `FOR ALL` mencakup DELETE untuk objek di path tenant yang lolos; bucket privat tidak membatasi siapa yang berhak menerbitkan signed URL. | Cocokkan Query 7/15 per bucket dan operasi; uji create/read/update/delete dengan role sintetis. Jangan menganggap bucket lokal ada di Remote. Bukti lokal: [bucket/policy Storage](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L455). |
| Function pengingat cicilan | Query 10–12 belum tersedia lengkap. | Ada signature legacy tanpa argumen dengan `search_path = public, pg_temp`, dan signature baru berargumen tenant dengan `search_path = ''`; signature lama tidak dihapus oleh migration baru. | **Belum Terverifikasi** | Jika kedua signature aktif, jalur lama dan baru memiliki aturan otorisasi berbeda; pemanggilan API perlu dipastikan tidak ambigu. | Inventarisasi signature dan ACL aktual; gunakan satu jalur yang jelas dan aman setelah tinjauan/approval. Bukti lokal: [reminder lama](../../supabase/migrations/20261025100000_create_installment_reminder_function.sql#L22), [reminder baru](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L865). |
| Booking, jadwal, dan kuota paket | Keberadaan tabel/constraint Remote belum bisa dipastikan; Query 1–5 belum tersedia. | Tidak ditemukan tabel booking pada 15 migration. `quota` nullable dengan batas positif; pendaftaran ditautkan langsung melalui `jamaah.package_id`. Tidak ditemukan reservasi kursi atomik. | **Belum Terverifikasi** | Pendaftaran bersamaan berpotensi melampaui kuota; tidak ada lifecycle reservasi/pembatalan lokal yang dapat diaudit. | Periksa Query 1–5 yang belum ada; jika belum ada sistem booking Remote, rancang booking dan alokasi kuota transaksional sebelum klaim pemesanan penuh. Bukti lokal: [packages/jamaah](../../supabase/migrations/20261205120000_safar_core_schema.sql#L147). |
| Migration history | 11 versi tercatat. Versi individual tidak tersedia dalam bukti yang dapat ditinjau. | 15 file migration ditemukan di repository. | **Belum Terverifikasi** | Tidak dapat menyimpulkan 4 file tertinggal hanya dari perbandingan jumlah; versi dapat berbeda atau Remote dapat memiliki migration lain. | Cocokkan daftar versi Query 14 dengan timestamp/nama file sebelum menyusun rencana perubahan. |

## 5. Temuan keamanan berdasarkan tingkat risiko

### Tinggi — Potensi pembacaan kolom internal Travel (bersyarat pada migration lokal aktif)

- **Terbukti lokal:** `authenticated` mendapat SELECT tabel `travels`; policy SELECT mengizinkan semua baris `verification_status = 'verified'`. RLS membatasi baris, bukan kolom. Tabel lokal memuat `legal_doc_path`, `rejection_reason`, `email`, dan `verified_by`.
- **Belum terbukti Remote:** hasil Query 7–9 yang tersedia tidak cukup utuh untuk memastikan grant/policy produksi sama.
- **Dampak:** Pengguna authenticated dapat memperoleh kolom internal Travel melalui query tabel langsung, bukan hanya RPC katalog yang terproyeksi.
- **Rekomendasi:** Pastikan akses publik hanya melalui proyeksi kolom katalog dan batasi/cabut grant kolom sensitif sesuai rancangan otorisasi.

### Tinggi — Role lama dan model tenant Travel tidak kompatibel langsung (sebagian fakta Remote, risiko implementasi bersyarat)

- **Terbukti Remote:** enum `user_role` yang dilaporkan hanya `admin`, `jamaah`; keputusan proyek menyebut Admin legacy menjadi Travel pertama.
- **Terbukti lokal:** provisioning hanya memetakan `jamaah` ke `travel`, sedangkan `is_travel_owner` mensyaratkan role `travel`; tidak ada role `travel_admin/staff`.
- **Dampak:** Tenant pertama atau staff Travel tidak otomatis mendapat akses yang dimaksud; pengubahan manual tanpa prosedur dapat menyebabkan kehilangan/kelebihan hak.
- **Rekomendasi:** Definisikan satu jalur mapping yang disetujui dan uji semua role sebelum perubahan Remote. Jangan menyimpulkan ada akun tertentu dari enum.

### Sedang — Permissive RLS policy dapat saling memperluas akses

- **Terbukti lokal:** Policy PostgreSQL yang dibuat tanpa `AS RESTRICTIVE` bersifat permissive; beberapa policy yang berlaku untuk operasi/role sama digabung dengan OR. Pada `travels`, akses verified global berdampingan dengan akses owner/admin.
- **Dampak:** Policy yang tampak sempit tidak otomatis menambahkan pembatas jika policy permissive lain sudah mengizinkan baris; risiko paling nyata di rancangan ini adalah SELECT global atas baris verified yang membuka kolom internal melalui grant tabel.
- **Status Remote:** Isi policy Query 7 tidak cukup lengkap untuk menilai efek OR per tabel.
- **Rekomendasi:** Evaluasi gabungan semua policy per tabel/perintah, bukan menilai satu policy terpisah; lakukan matriks akses setelah definisi Remote lengkap tersedia.

### Sedang — Penghapusan dokumen dan bukti pembayaran di Storage (bersyarat pada policy lokal aktif)

- **Terbukti lokal:** grant `DELETE` tabel `documents` dan policy Travel `FOR ALL` dokumen tenant; policy Storage `FOR ALL` juga dipakai pada `documents` dan `payment-proofs`. `payments` tidak mendapat grant tabel DELETE.
- **Dampak:** Travel yang lolos path/tenant check dapat menghapus objek dokumen atau bukti transfer tenant sendiri; ini dapat menghilangkan bukti audit. Kesimpulan ini tidak berarti Travel dapat menghapus row `payments`.
- **Status Remote:** Policy object dan grant Remote belum diketahui secara lengkap.
- **Rekomendasi:** Tentukan retensi; jika penghapusan tidak diperlukan, pisahkan operasi atau gunakan soft-delete/audit log; pertahankan bukti transaksi.

### Sedang — Kuota paket tidak memiliki alokasi kursi atomik lokal

- **Terbukti lokal:** kuota boleh NULL dan tidak ditemukan trigger/booking yang mengunci kapasitas; fungsi agregat hitung pendaftar bukan reservasi.
- **Dampak:** Risiko overselling ketika pendaftaran terjadi bersamaan.
- **Status Remote:** Belum diverifikasi.
- **Rekomendasi:** Gunakan transaksi/locking untuk pemesanan dan uji konkurensi sebelum mengklaim kuota real-time.

### Kontrol lokal yang tampak benar, tetapi belum dibuktikan Remote

- **Pembayaran pending bukan lunas:** view billing lokal menjumlahkan hanya `status = 'verified'` sebagai pembayaran terbayar; `pending` ditampilkan terpisah. Ini mendukung aturan bahwa upload bukti tidak otomatis membuat jamaah lunas.
- **Jamaah tidak dapat memverifikasi dokumen sendiri:** policy memberi jamaah update dokumen miliknya, tetapi trigger menolak status selain `Belum Ada`/`Menunggu Verifikasi` dan mempertahankan `verified_at` serta `notes`. Trigger tidak melindungi DELETE.
- **Tenant core:** policy lokal menautkan jamaah/dokumen/termin/pembayaran melalui `travel_id` atau jamaah milik pengguna, dan Storage memeriksa path/tenant. Ini bukan uji isolasi produksi; beberapa objek memang global (misalnya katalog verified dan model aktif).

## 6. Rekomendasi perbaikan berurutan

1. Pulihkan/lihat hasil lengkap Query 7–9 dan 16 yang sudah pernah dijalankan; jangan mengeksekusi ulang bila hasil lengkapnya masih tersimpan.
2. Jalankan manual hanya query SELECT 1–5 dan 10–12 yang hasilnya belum tersedia, setelah memastikan proyek pada SQL Editor benar. Query 6 dan 13–15 tidak perlu diulang berdasarkan bukti yang sudah diberikan.
3. Cocokkan role `admin` lama dan target role Travel tanpa mempromosikan Admin legacy menjadi Platform Admin; validasi helper, provisioning, owner tenant, dan skenario staff.
4. Tinjau gabungan policy permissive dan grant kolom pada `travels`, dokumen, payments, dan Storage; pastikan RLS serta FORCE RLS sesuai kebutuhan owner/service.
5. Pertahankan rule status: pending bukan lunas; jamaah tidak dapat memverifikasi dokumen sendiri; bukti transfer tidak mengubah status pembayaran tanpa verifikasi.
6. Pastikan hak delete dokumen/bukti sesuai kebijakan retensi dan kebutuhan audit; bedakan penghapusan objek Storage dari row pembayaran.
7. Petakan 11 versi Remote ke 15 migration lokal; jangan menyimpulkan migration mana yang belum diterapkan berdasarkan jumlah saja.
8. Rancang booking/kuota atomik dan uji akses multi-role serta transaksi bersamaan hanya di lingkungan staging dengan data sintetis.

## 7. Query SELECT yang perlu dijalankan manual

Gunakan query bernomor pada [M6-1-supabase-remote-readonly-pending.sql](./M6-1-supabase-remote-readonly-pending.sql). Untuk melengkapi bukti yang belum tersedia, jalankan **hanya**:

| Query | Tujuan |
|---|---|
| 1 | Daftar tabel/view/materialized view pada schema terkait. |
| 2 | Nama kolom dan tipe data tanpa membaca nilai atau default kolom. |
| 3 | Constraint tabel. |
| 4 | Foreign key dan kolom yang dirujuk. |
| 5 | Index dan status validitas/uniknya. |
| 10 | Signature, result type, SECURITY DEFINER, dan ACL function. |
| 11 | Hak EXECUTE yang terlihat pada role sesi. |
| 12 | Metadata trigger tanpa membaca isi tabel Auth atau definisi/source function. |

Query 10 pada file pending tidak memilih `search_path`. Untuk memeriksanya tanpa menampilkan seluruh `proconfig`, gunakan SELECT terpisah berikut; hasil hanya mengembalikan entri search_path:

```sql
SELECT
    ns.nspname AS schema_name,
    proc.proname AS function_name,
    pg_get_function_identity_arguments(proc.oid) AS arguments,
    cfg.setting AS search_path_setting
FROM pg_proc AS proc
JOIN pg_namespace AS ns
  ON ns.oid = proc.pronamespace
LEFT JOIN LATERAL
    unnest(COALESCE(proc.proconfig, ARRAY[]::text[])) AS cfg(setting)
    ON cfg.setting LIKE 'search_path=%'
WHERE ns.nspname = 'public'
ORDER BY ns.nspname, proc.proname, pg_get_function_identity_arguments(proc.oid);
```

Semua query di atas hanya membaca metadata PostgreSQL. Query 6 (enum), 13–14 (migration history), 15 (bucket), serta 7–9 dan 16 yang sudah pernah dijalankan tidak diminta untuk dijalankan ulang. Untuk 7–9 dan 16, gunakan hasil lengkap terdahulu bila masih tersimpan; bila tidak, rincian yang hilang tetap menjadi batas audit ini.

## 8. Verifikasi akhir dan batas audit

- **File dibaca:** laporan audit final sebelumnya (tidak diubah), file query pending M6.1, dan 15 file di `supabase/migrations/` (nama seluruhnya diinventaris; migration inti serta migration payment/reminder dibaca untuk detail).
- **File dibuat:** `docs/audit/LAPORAN-AUDIT-LANJUTAN-SAFAR.md`.
- **File lain berubah:** tidak ada yang diubah oleh audit ini.
- **Koneksi/query ke Supabase Remote:** tidak ada.
- **Perubahan database/migration/kode:** tidak ada.
- **Rahasia/akun/data Storage:** tidak dibaca; tidak ada `.env`, password, token, service-role key, data Auth, atau isi objek Storage yang diakses.
- **Keterbatasan:** Query 7–9 dan 16 hanya diketahui pernah dijalankan, tetapi detail lengkap tidak tersedia dalam bukti yang dapat ditinjau. Tidak ada uji runtime atau matriks akun di Remote.

## 9. Kesimpulan

**Fakta Remote:** 11 versi migration dilaporkan; enum role `admin`/`jamaah`; bucket `documents` dan `payment-proofs` privat; beberapa hasil policy/privilege/RLS pernah diperoleh tetapi tidak lengkap di bukti saat ini.

**Rancangan lokal:** migration mendefinisikan role tiga jenis, kontrol tenant, trigger dokumen/pembayaran, view billing, policy Storage privat untuk dokumen/bukti, dan tidak menunjukkan tabel booking atau alokasi kuota atomik.

**Risiko bersyarat:** akses kolom internal Travel dan hak hapus dokumen/bukti berlaku jika definisi lokal tersebut aktif di Remote. Tanpa hasil metadata lengkap, tidak dapat dinyatakan bahwa database produksi aman, tidak aman, atau telah cocok sepenuhnya dengan migration lokal.
