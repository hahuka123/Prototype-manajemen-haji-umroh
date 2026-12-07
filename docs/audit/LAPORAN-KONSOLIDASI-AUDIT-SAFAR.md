# Laporan Konsolidasi Audit Keamanan Supabase SAFAR

**Tanggal:** 7 Desember 2026
**Mode:** Read-only
**Cakupan:** Bukti Remote yang tersedia di repository/catatan audit, 15 migration SQL lokal, serta query dan panduan M6-2. Tidak ada koneksi ke Supabase Remote.

> **Aturan evidensi:** Hasil migration hanya membuktikan rancangan lokal. Ringkasan Query 2, 3, 4, 10, 11, dan 12 telah diberikan dalam percakapan proyek ChatGPT, tetapi hasil rinci tidak tersedia di repository Antigravity. Laporan ini mencatat hanya ringkasan yang diberikan dan tidak mengarang baris/kolom yang tidak tersedia.

## 1. Ringkasan eksekutif

Belum cukup bukti untuk menyatakan database produksi SAFAR aman atau cocok dengan rancangan marketplace multi-Travel. Bukti Remote yang dilaporkan mencakup enum `user_role` berisi `admin` dan `jamaah`; 11 versi migration; bucket `documents` dan `payment-proofs` yang privat; struktur kolom, constraint, dan FK; function/ACL; serta trigger aktif. Hasil Query 7–9 dan 16 juga pernah dijalankan. Rincian Query 2, 3, 4, 10, 11, dan 12 tersedia dalam percakapan ChatGPT tetapi tidak tersimpan sebagai output di repository Antigravity.

Migration lokal terbaru merancang role `platform_admin`, `travel`, dan `jamaah`, RLS tenant, trigger dokumen/pembayaran, serta RPC katalog publik. Ada risiko lokal penting yang bergantung pada versi migration Remote:

- Migration lama memberikan akses `anon` ke view `v_jamaah_billing_summary` yang memuat PII dan ringkasan pembayaran. Migration terbaru mengubah view menjadi `security_invoker` dan mencabut akses `anon`; belum ada bukti versi terbaru tersebut aktif di Remote.
- Tabel `travels` memberi `authenticated` grant `SELECT` dengan policy yang membuka semua baris Travel terverifikasi. Jika aktif, RLS membatasi baris, bukan kolom, sehingga kolom internal dapat diminta langsung.
- Nilai role `admin` Remote yang dilaporkan tidak otomatis dipetakan menjadi `platform_admin`; sejumlah migration lama juga mengandalkan helper `public.is_admin()` yang definisinya tidak ditemukan pada 15 migration repository.
- Ada function `SECURITY DEFINER` legacy, termasuk overload pengingat tanpa argumen, dengan `search_path` dan pemeriksaan role berbeda dari function terbaru.
- Query Remote melaporkan function `SECURITY DEFINER` dengan EXECUTE untuk `anon`/`authenticated`. Tanpa memeriksa isi function, ini adalah prioritas peninjauan dan bukan bukti eksploitasi.

Semua temuan tersebut mengenai desain lokal atau risiko bersyarat, bukan bukti akses tidak sah atau kebocoran yang telah diuji di produksi.

## 2. Daftar bukti Remote yang tersedia

| Bukti | Fakta yang dapat digunakan | Batas |
|---|---|---|
| Query 2 — kolom | Struktur kolom tabel/view tersedia dalam percakapan; `v_jamaah_billing_summary` memuat kolom NIK dan nomor telepon. | Keberadaan kolom tidak membuktikan siapa yang dapat membaca nilainya atau grant/security view saat ini. |
| Query 3 — constraint | Hasil melaporkan constraint PK, FK, UNIQUE, dan CHECK. | Ringkasan yang tersimpan di sini tidak memuat daftar nama/definisi setiap constraint. |
| Query 4 — foreign key | Relasi FK antar tabel dilaporkan tersedia. `payments.jamaah_id` dan `payments.installment_term_id` masing-masing mengarah ke relasi Jamaah dan termin. | Kedua FK itu sendiri tidak membuktikan termin yang dirujuk milik Jamaah yang sama; konsistensi lintas relasi bergantung pada constraint gabungan atau validasi trigger. |
| Query 10 — function | Metadata function, `SECURITY DEFINER`, `search_path`, dan ACL tersedia dalam percakapan. | Isi/source function tidak diperiksa; nilai rinci per function tidak tersimpan dalam repository Antigravity. |
| Query 11 — EXECUTE | Hak EXECUTE yang dilaporkan: `get_package_registered_count()` dan `get_packages_registered_counts()` serta `is_admin()` dapat dieksekusi `anon`; `mark_notification_as_read()` dan `mark_all_notifications_as_read()` dapat dieksekusi `anon`/`authenticated`; `notify_admins()` dan `process_installment_reminders()` dapat dieksekusi `authenticated`. | EXECUTE menunjukkan izin pemanggilan, bukan bahwa fungsi dapat dieksploitasi; tinjau guard, isi, search path, dan tipe return. |
| Query 12 — trigger | Trigger aktif dilaporkan untuk dokumen, pembayaran, pencegahan perubahan status, dan validasi integritas pembayaran. | Status aktif tidak membuktikan isi logika benar, scope tepat, atau trigger terpasang pada objek yang dimaksud; source function belum diperiksa. |
| Query 6 — enum | `user_role`: `admin`, `jamaah`. Label enum `document_status`, `document_type`, dan `jamaah_status` dilaporkan; enum pembayaran dan ML juga dilaporkan tersedia ([audit final](./LAPORAN-AUDIT-FINAL-SAFAR.md#L22)). | Label lengkap enum pembayaran/ML tidak ada. Enum tidak menunjukkan role pada profil atau jumlah akun. |
| Query 7–9 — policy dan GRANT | Dilaporkan pernah dijalankan ([audit final](./LAPORAN-AUDIT-FINAL-SAFAR.md#L24)). | Baris policy, table privilege, dan column privilege tidak tersedia utuh; tidak dapat disimpulkan kebijakan Remote per tabel/kolom. |
| Query 13–14 — migration history | Dilaporkan ada 11 versi migration ([audit final](./LAPORAN-AUDIT-FINAL-SAFAR.md#L21)). | Daftar versi individual tidak tersedia untuk pemetaan ke file lokal. |
| Query 15 — Storage | Bucket `documents` dan `payment-proofs` dilaporkan `private` ([audit final](./LAPORAN-AUDIT-FINAL-SAFAR.md#L25)). | Tidak membuktikan keduanya adalah semua bucket, atau bahwa policy objek/signed URL aman. |
| Query 16 — relasi dan RLS | Dilaporkan pernah dijalankan ([audit final](./LAPORAN-AUDIT-FINAL-SAFAR.md#L24)). | Rincian per relasi, termasuk RLS/FORCE RLS, tidak tersedia utuh. |

File audit yang diperiksa: [LAPORAN-AUDIT-FINAL-SAFAR.md](./LAPORAN-AUDIT-FINAL-SAFAR.md), [LAPORAN-AUDIT-LANJUTAN-SAFAR.md](./LAPORAN-AUDIT-LANJUTAN-SAFAR.md), [M6-2-supabase-remote-readonly.sql](./M6-2-supabase-remote-readonly.sql), dan [PANDUAN-M6-2-AUDIT-REMOTE.md](./PANDUAN-M6-2-AUDIT-REMOTE.md). Query 1 M6-2 saat ini menggunakan `pg_class`/`pg_namespace` untuk membedakan ordinary table, partitioned table, view, materialized view, dan foreign table. Ringkasan hasil Query 2, 3, 4, 10, 11, dan 12 di atas berasal dari percakapan ChatGPT; hasil baris lengkapnya tidak tersedia di repository Antigravity.

## 3. Perbandingan Remote dengan migration lokal

Status “belum terverifikasi” berarti tidak ada bukti Remote lengkap; bukan berarti objek tidak ada.

| Objek | Remote berdasarkan bukti | Migration lokal | Penilaian |
|---|---|---|---|
| Role/admin lama | Enum dilaporkan `admin`, `jamaah`. | Enum terbaru mendefinisikan `platform_admin`, `travel`, `jamaah`; migration menambah dua nilai baru tetapi tidak memetakan baris profil lama dari `admin`. | **Berbeda.** Dampak pada akun dan otorisasi belum dapat dipastikan tanpa profil/policy Remote. |
| `profiles` dan `travels` | Struktur kolom masuk dalam hasil Query 2; rincian grant/policy Remote tetap tidak lengkap. | `profiles.id` merujuk `auth.users`; Travel punya `owner_profile_id` unik. Helper tenant mengharuskan role `travel`. | **Struktur kolom dilaporkan; isolasi/grant belum terverifikasi lengkap.** Grant/policy lokal memberi risiko pembacaan kolom internal Travel (lihat temuan). |
| `jamaah` dan isolasi tenant | Hasil policy/RLS Query 7/16 tidak lengkap. | `jamaah.travel_id` merujuk Travel; trigger mengisi tenant dari paket, melindungi perubahan status/paket/profil. RLS membatasi Jamaah ke `profile_id = auth.uid()` dan Travel ke tenant pemiliknya. | **Belum terverifikasi di Remote.** Peran Travel yang tersedia lokal adalah pemilik Travel; tidak terlihat model staff/keanggotaan tenant. |
| Dokumen | Query 12 melaporkan trigger dokumen dan pencegahan perubahan status aktif; Query 3 mencakup constraint. | Satu dokumen per jamaah/jenis; trigger lokal mencegah Jamaah mengubah status menjadi `Lengkap`/`Ditolak`, dan Travel pemilik dapat mengelola dokumen. Grant dan policy lokal mengizinkan Travel menghapus record dokumen tenant-nya. | **Status trigger aktif dilaporkan; logika dan otorisasi Remote belum dibuktikan.** |
| Pembayaran/cicilan | Query 4 melaporkan FK `payments.jamaah_id` dan `payments.installment_term_id`; Query 12 melaporkan trigger validasi integritas aktif. | Trigger terbaru memeriksa kesamaan Jamaah dengan pemilik termin, mengunci Jamaah/termin, memvalidasi nilai dan akumulasi `pending` + `verified`; view hanya menghitung `verified` sebagai dibayar. `installment_term_id` nullable. | **FK dan trigger dilaporkan; belum membuktikan hubungan silang bahwa termin milik Jamaah pembayaran.** Logika trigger Remote perlu ditinjau. |
| Views tagihan | Query 2 melaporkan `v_jamaah_billing_summary` memuat kolom NIK dan nomor telepon. ACL dan opsi security view Remote tidak dapat dipastikan dari ringkasan yang tersimpan di repository. | Migration lama membuat view tanpa `security_invoker` dan memberi `SELECT` ke `anon`; migration terbaru mengubahnya ke `security_invoker = true` dan mencabut `PUBLIC`/`anon`. View termin terbaru juga memakai `security_invoker`. | **Kolom Remote diketahui dari percakapan; akses dan mitigasi Remote belum dapat dipastikan.** |
| Function dan hak EXECUTE | Query 10/11 melaporkan metadata function, `SECURITY DEFINER`, `search_path`, ACL dan hak EXECUTE. Beberapa function dapat dieksekusi `anon`/`authenticated` (lihat temuan). | RPC katalog publik memberi proyeksi terbatas dan filter Travel verified/paket published. Function lama/baru punya ACL/search path berbeda; helper `is_admin()` tidak didefinisikan dalam 15 migration ini. | **Hak EXECUTE/metadata dilaporkan; isi function Remote belum diperiksa.** |
| Trigger | Query 12 melaporkan trigger dokumen, pembayaran, pencegahan perubahan status, dan validasi integritas pembayaran aktif. | Trigger terbaru melindungi profil/role, verifikasi Travel, tenant Jamaah, status dokumen, integritas pembayaran, dan notifikasi. | **Aktif menurut Query 12; kebenaran logic dan konfigurasi belum disimpulkan.** |
| RLS/GRANT/Storage | Dua bucket diketahui privat; detail policy/grant dan daftar bucket lengkap tidak tersedia. | RLS diaktifkan, bukan `FORCE ROW LEVEL SECURITY`; tabel internal mencabut `PUBLIC`/`anon`, lalu memberi grant `authenticated`. Bucket lokal: `documents`, `payment-proofs`, `travel-assets` privat; `travel-logos` publik. | **Belum terverifikasi di Remote.** `FOR ALL` Storage mencakup hapus untuk path yang cocok. |
| Migration history | 11 versi dilaporkan. | Repository berisi 15 migration SQL. | **Belum dapat dibandingkan.** Tidak boleh menyimpulkan empat migration belum diterapkan hanya dari jumlah. |
| Booking/kuota | Struktur Remote tidak diketahui. | Tidak ditemukan tabel `bookings`; pendaftaran ditautkan melalui `jamaah.package_id`. Kuota paket nullable dan positif bila diisi; tidak ditemukan reservasi kursi atomik. | **Belum terverifikasi di Remote; gap desain lokal.** |

### Batas akses Admin, Travel, dan Jamaah pada rancangan lokal

- **Platform Admin:** policy memberi akses semua profil, Travel, paket, dan jadwal; akses baca seluruh jamaah, dokumen, termin, dan pembayaran; policy notifikasi memberi hak hapus, tetapi pembacaan notifikasi tetap berbasis pemilik `profile_id` ([profil](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L53), [jamaah](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L209), [notifikasi](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L398)).
- **Travel:** policy tenant memakai `is_travel_owner(travel_id)` untuk mengelola data jamaah, dokumen, termin, pembayaran, paket/jadwal, dan objek Storage dalam tenant ([policy paket](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L132), [policy Storage](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L483)). `payments` tidak mendapat grant tabel DELETE, sedangkan `documents` mendapat ([grant](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L38)).
- **Jamaah:** policy membatasi baris operasional melalui `profile_id = auth.uid()` ([policy Jamaah](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L220)). Trigger membatasi perubahan status administrasi dan mencegah verifikasi dokumen sendiri ([tenant/status](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L360), [dokumen](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L453)).
- **Semua pernyataan ini hanya rancangan lokal.** Policy RLS PostgreSQL bersifat permissive kecuali dinyatakan restrictive; beberapa policy permissive untuk perintah/role yang sama digabung dengan OR. Pada `travels`, policy SELECT semua baris terverifikasi memang memperluas pembacaan di luar Travel pemilik. Migration mengaktifkan RLS, tetapi tidak menetapkan `FORCE ROW LEVEL SECURITY`; pemilik tabel dapat melewati RLS, sedangkan role API dan perilaku Remote harus diverifikasi terpisah.

### Cakupan migration lokal

Ditelaah semua 15 file di [supabase/migrations/](../../supabase/migrations/): penambahan kuota dan fungsi statistik; perubahan view/status dokumen; skema termin/notifikasi; pengingat cicilan; trigger notifikasi; pengamanan `notify_admins`; integritas pembayaran; ML; onboarding Jamaah; serta empat migration SAFAR core, triggers/functions, RLS/Storage, dan public catalog. Contoh bukti rinci ada pada [core schema](../../supabase/migrations/20261205120000_safar_core_schema.sql), [triggers/functions](../../supabase/migrations/20261205120100_safar_triggers_functions.sql), [RLS/Storage](../../supabase/migrations/20261205120200_safar_rls_storage.sql), dan [public catalog](../../supabase/migrations/20261205120300_safar_public_catalog.sql).

## 4. Temuan keamanan berdasarkan tingkat risiko

### KRITIS — View tagihan lama berpotensi membuka PII (bersyarat)

- **Fakta Remote dari Query 2:** `v_jamaah_billing_summary` mempunyai kolom NIK dan nomor telepon. Keberadaan kolom tidak membuktikan anon atau role lain dapat membacanya.
- **Fakta lokal:** [20261021100000_update_jamaah_document_verification_status.sql](../../supabase/migrations/20261021100000_update_jamaah_document_verification_status.sql#L39) membuat `v_jamaah_billing_summary` tanpa opsi `security_invoker`; proyeksi mencakup nama, NIK, telepon, harga dan ringkasan pembayaran, lalu memberi `SELECT` ke `anon` pada [baris grant](../../supabase/migrations/20261021100000_update_jamaah_document_verification_status.sql#L95).
- **Mitigasi lokal yang lebih baru:** [core schema](../../supabase/migrations/20261205120000_safar_core_schema.sql#L371) mendefinisikan ulang view dengan `security_invoker = true`; [baris 429–430](../../supabase/migrations/20261205120000_safar_core_schema.sql#L429) mencabut akses `PUBLIC`/`anon` dan memberi akses `authenticated`.
- **Risiko/dampak:** Jika Remote masih memakai definisi lama dan view berjalan sebagai pemilik yang melewati RLS, akses anon dapat membuka data pribadi dan finansial Jamaah. Ini **bukan bukti kebocoran Remote**; migration history dan definisi/grant view Remote belum diperoleh.
- **Tindakan minimal:** Pastikan definisi, opsi security, owner, dan ACL view Remote sesuai mitigasi terbaru sebelum menyatakan aman. Jangan mengubahnya tanpa persetujuan perubahan database.

### TINGGI — Pembacaan kolom internal Travel melalui tabel langsung (bersyarat)

- **Fakta lokal:** [RLS/Storage](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L34) memberi `authenticated` `SELECT` pada tabel `travels`; policy [baris 114–117](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L114) mengizinkan semua baris `verification_status = 'verified'`. Tabel menyimpan antara lain `legal_doc_path`, `rejection_reason`, `email`, dan `verified_by` di [core schema](../../supabase/migrations/20261205120000_safar_core_schema.sql#L112).
- **Risiko/dampak:** RLS membatasi baris, bukan kolom. Jika grant/policy ini aktif di Remote, pengguna authenticated dapat meminta kolom internal melalui akses tabel langsung, walaupun RPC katalog memilih proyeksi lebih sempit.
- **Tindakan minimal:** Verifikasi grant tingkat kolom dan policy Remote. Jadikan proyeksi katalog sebagai satu-satunya jalur baca publik serta lindungi field legalitas/internal.

### TINGGI — Ketidakcocokan role dan helper legacy

- **Fakta Remote:** Enum `admin`/`jamaah` dilaporkan pada Query 6.
- **Fakta lokal:** Migration terbaru memeriksa `platform_admin`/`travel`; provisioning hanya mengubah profil `jamaah` menjadi `travel` ([provisioning](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L121)). Tidak ditemukan definisi `public.is_admin()` dalam 15 migration, tetapi sejumlah migration lama masih memanggil helper tersebut (misalnya [reminder legacy](../../supabase/migrations/20261025100000_create_installment_reminder_function.sql#L56) dan [notify_admins](../../supabase/migrations/20261030100000_update_notifications_constraint_and_secure_notify_admins.sql#L105)).
- **Risiko/dampak:** Profil lama `admin` tidak otomatis menjadi `platform_admin`; fungsi/policy legacy bergantung pada helper eksternal atau baseline yang tidak didokumentasikan di kumpulan migration. Hal ini dapat menyebabkan kegagalan otorisasi atau interpretasi role tidak konsisten.
- **Tindakan minimal:** Petakan role lama dan dependensi helper sebelum perubahan. Cocokkan hasil Query 10/11 yang sudah diberikan dan hasil enum; jangan meminta pengulangan atau mengubah enum/role berdasarkan asumsi.

### TINGGI — Function `SECURITY DEFINER` legacy belum terkonsolidasi (bersyarat)

- **Fakta Remote Query 10/11 yang diberikan:** `get_package_registered_count()`, `get_packages_registered_counts()`, dan `is_admin()` dilaporkan `SECURITY DEFINER` serta dapat dieksekusi `anon`. `mark_notification_as_read()` dan `mark_all_notifications_as_read()` dilaporkan dapat dieksekusi `anon`/`authenticated`; `notify_admins()` dan `process_installment_reminders()` dapat dieksekusi `authenticated`.
- **Fakta lokal:** Migration katalog terbaru mencabut EXECUTE anon dari `get_packages_registered_counts()` dan dari overload lokal `get_package_registered_count(UUID)`, lalu memberikan akses terukur ke `authenticated` ([fungsi count](../../supabase/migrations/20261205120300_safar_public_catalog.sql#L192)). Ini tidak membuktikan overload Remote `get_package_registered_count()` tanpa argumen yang dilaporkan memiliki grant yang sama atau telah dicabut. Migration lokal menggunakan `is_platform_admin()`; helper `is_admin()` tidak didefinisikan dalam 15 migration. RPC mark-notification terbaru mencabut anon dan memberikan EXECUTE kepada `authenticated` ([fungsi notifikasi](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L657)). Migration lokal lama dan baru memberi EXECUTE authenticated untuk `notify_admins`/reminder, dengan guard dan search path berbeda.
- **Risiko/dampak:** Hak EXECUTE pada `SECURITY DEFINER` meningkatkan pentingnya memeriksa guard, input, search path, dan operasi yang dilakukan. Namun isi function Remote belum diperiksa; daftar privilege bukan bukti fungsi dapat dieksploitasi atau membocorkan/mengubah data.
- **Batas interpretasi trigger:** Function berjenis trigger yang ditampilkan Query 10/12 berbeda dari RPC yang dapat dipanggil langsung. EXECUTE privilege pada trigger function saja tidak membuktikan bahwa fungsi tersebut dapat dipanggil sebagai RPC atau menjadi celah; perlu cocokkan tipe return dan trigger yang menggunakannya.
- **Tindakan minimal:** Cocokkan detail ACL dan search_path per signature dengan hasil percakapan, tinjau source function melalui prosedur yang disetujui, serta pastikan perbedaan Remote/lokal disengaja. Tidak ada uji runtime yang dilakukan.

### SEDANG — Penghapusan dokumen dan objek Storage tenant

- **Fakta lokal:** Grant tabel `documents` mencakup `DELETE` ([RLS/Storage](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L38)); policy Travel dokumen memakai `FOR ALL` ([baris 252](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L252)); bucket `documents` dan `payment-proofs` juga memiliki policy `FOR ALL` untuk path tenant ([policy Storage](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L483)).
- **Risiko/dampak:** Travel yang lolos pemeriksaan tenant dapat menghapus record dokumen dan objek file tenant-nya sendiri, mengurangi jejak audit. Ini tidak berarti hak menghapus row `payments` diberikan; grant tabel payments lokal tidak mencakup DELETE ([baris 40](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L40)).
- **Tindakan minimal:** Tetapkan retensi, audit log/soft-delete, dan kesesuaian penghapusan row dengan objek Storage; verifikasi policy Remote sebelum keputusan.

### SEDANG — Cicilan dapat tidak terhubung ke termin/paket

- **Fakta Remote dari Query 4:** Ada FK terpisah dari `payments.jamaah_id` ke Jamaah dan `payments.installment_term_id` ke termin. Kedua FK tersebut tidak secara langsung menjamin bahwa Jamaah pemilik termin sama dengan `payments.jamaah_id`.
- **Fakta Remote dari Query 12:** Trigger validasi integritas pembayaran dilaporkan aktif, tetapi status aktif tidak membuktikan fungsi pemicunya melakukan pemeriksaan silang tersebut.
- **Fakta lokal:** `installment_term_id` nullable pada [payments schema](../../supabase/migrations/20261205120000_safar_core_schema.sql#L237). Trigger lokal membandingkan `NEW.jamaah_id` dengan Jamaah pemilik termin dan mengunci row termin; tipe `installment` tanpa termin dapat lolos, dan bila Jamaah belum memiliki paket pembatas nominal paket tidak berlaku ([validasi pembayaran](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L503)).
- **Risiko/dampak:** Jika trigger Remote tidak memvalidasi konsistensi Jamaah-termin, relasi yang masing-masing valid dapat tetap membentuk transaksi silang. Tidak ada bukti bahwa kondisi tersebut terjadi atau lolos di Remote.
- **Tindakan minimal:** Tinjau isi trigger/function Remote dan cocokkan aturan bisnis cicilan tanpa termin sebelum perubahan schema.

### RENDAH–SEDANG — Batas operasional admin dan notifikasi

- **Fakta lokal:** Platform Admin dapat membaca dokumen, termin, dan pembayaran; notifikasi hanya dapat dibaca pemilik `profile_id`, sedangkan Platform Admin memiliki policy DELETE ([RLS/Storage](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L398)). Trigger notifikasi dokumen menangkap exception dan hanya mengeluarkan `WARNING`, sehingga kegagalan notifikasi tidak membatalkan perubahan dokumen ([trigger terbaru](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L784)).
- **Fakta lokal lain:** Trigger pembayaran membuat notifikasi untuk pengajuan transfer pending, pembayaran verified/rejected, dan pembayaran tunai; pada rancangan terbaru notifikasi admin operasional dikirim ke pemilik Travel. Trigger dokumen mengirim status pengajuan ke pemilik Travel dan hasil verifikasi/penolakan ke Jamaah. Insert memakai dedup key, tetapi kegagalan trigger dokumen hanya dilog sebagai warning.
- **Dampak:** Ini bisa menjadi batas operasi/monitoring (Admin tidak membaca seluruh inbox dan notifikasi dapat gagal sementara perubahan dokumen sukses), bukan temuan akses lintas tenant yang terbukti.
- **Tindakan minimal:** Pastikan sesuai kebutuhan operasional dan sediakan pemantauan log; jangan melonggarkan RLS tanpa kebutuhan dan persetujuan.

## 5. Hal yang belum dapat dipastikan

- Apakah migration terbaru 20261205120000–20261205120300 sudah diterapkan ke Remote.
- Definisi Remote, owner, opsi `security_invoker`, dan ACL view tagihan; Query 2 hanya memastikan kolom NIK/telepon ada, bukan akses efektif atau definisi view.
- Definisi lengkap constraint CHECK dan aksi `ON DELETE`/`ON UPDATE`; Query 3/4 sudah tersedia, tetapi ringkasan hasil yang diberikan tidak mencakup detail itu.
- Index Remote dan status validitas/keunikan dari Query 5, jika hasilnya belum pernah diberikan.
- Isi/source dan perilaku function Remote. Query 10/11 metadata dan privilege telah dilaporkan, tetapi itu tidak membuktikan guard maupun hasil operasi; owner function juga tidak dicakup Query 10 M6-2.
- Isi function pemicu serta ketepatan trigger. Query 12 melaporkan trigger aktif, tetapi status aktif bukan validasi logika.
- RLS/FORCE RLS dan gabungan semua policy permissive pada setiap tabel serta `storage.objects`.
- Hak baca/ubah/hapus lintas Travel A/B, Jamaah A/B, dan Platform Admin. Tidak ada simulasi role atau uji runtime yang dilakukan.
- Daftar versi migration individual Remote, sehingga status setiap dari 15 file lokal tidak dapat dipetakan.
- Seluruh bucket Remote, policy objek, path, distribusi dan masa berlaku signed URL.
- Nilai role pada profil, apakah helper `public.is_admin()` ada, konfigurasi Google OAuth, dan account linking. Tidak ada akun/profil/Auth user yang dibaca.
- Tabel booking, reservasi kuota atomik, transaksi concurrent, dan integritas schedule di Remote.

## 6. Pemeriksaan terakhir yang masih diperlukan

### Hasil yang perlu diperoleh tanpa mengulang hasil yang sudah ada

Query 2, 3, 4, 10, 11, dan 12 sudah tersedia dalam percakapan proyek ChatGPT; Query 6, 7–9, dan 13–16 juga pernah diberikan/dijalankan menurut bukti audit sebelumnya. Jangan meminta atau menjalankan ulang query-query tersebut tanpa alasan khusus. Output Query 1 dan Query 5 masih perlu disertakan **hanya jika memang belum pernah diberikan**. Definisinya tersedia di [M6-2-supabase-remote-readonly.sql](./M6-2-supabase-remote-readonly.sql):

| Query | Data yang diperlukan untuk konsolidasi |
|---:|---|
| 1 | Inventaris objek di schema `public`, `storage`, dan `supabase_migrations`. Minta hasil hanya bila belum tersedia. |
| 5 | Index, keunikan, dan status validitas/ready. Minta hasil hanya bila belum tersedia. |

Query 2/3/4/10/11/12 masing-masing telah memberikan bukti kolom, constraint/FK, function/ACL/EXECUTE, dan trigger sebagaimana dirangkum pada Bagian 2. Ringkasan rinci aslinya berada di percakapan ChatGPT dan bukan di repository Antigravity; kekurangan arsip lokal bukan alasan untuk meminta pengguna mengulangnya. Query 7–9 dan 16 pernah dijalankan, sedangkan Query 6 dan 13–15 pernah diberikan. Untuk membandingkan migration satu per satu, gunakan daftar versi individual Query 13–14 yang telah ada; jangan menyimpulkan empat migration belum diterapkan hanya dari jumlah 11 Remote versus 15 lokal. Audit ini tidak menjalankan query Remote.

### Batas cakupan query metadata saat ini

- Query 3 telah memberikan daftar tipe constraint; ringkasan yang diberikan tidak memuat ekspresi CHECK. Jika aturan CHECK perlu dibandingkan, ambil definisi constraint tambahan tanpa mengulang Query 3.
- Query 4 telah memberikan relasi FK; ringkasan yang diberikan tidak mencakup aksi `ON DELETE`/`ON UPDATE`. Metadata tambahan hanya diperlukan bila keputusan retensi/penghapusan bergantung padanya.
- Query 10 M6-2 tidak memuat owner function; owner penting untuk menilai privilege efektif function `SECURITY DEFINER`. Itu adalah metadata pelengkap, bukan hasil Query 10 yang perlu diminta ulang.

Hal-hal ini adalah kebutuhan bukti tambahan untuk tahap berikutnya, bukan alasan menjalankan query Remote sekarang atau mengubah file M6-2 dalam tugas konsolidasi ini.

## 7. Rekomendasi tindakan dengan prioritas

1. **Prioritas tertinggi — Konfirmasi versi view tagihan Remote.** Pastikan view tidak lagi memakai definisi lama yang memberi `anon` akses ke kolom pribadi/finansial. Jangan menyimpulkan mitigasi terbaru sudah diterapkan hanya dari migration lokal.
2. **Prioritas tertinggi — Konfirmasi grant dan policy `travels`.** Periksa akses tabel langsung dan kolom sensitif; katalog publik sebaiknya hanya menyajikan proyeksi publik terkontrol.
3. **Sebelum perubahan role — Cocokkan `admin` legacy, `platform_admin`, dan `travel`.** Inventarisasi helper `is_admin()` yang menjadi dependensi migration lama, serta dampak role kepada akun lama tanpa membaca atau mengubah akun pada audit ini.
4. **Sebelum penggunaan function yang dapat dipanggil — Tinjau hak EXECUTE Remote yang telah dilaporkan.** Periksa isi/guard dan `search_path` `SECURITY DEFINER` yang dapat dipanggil `anon`, serta cocokkan EXECUTE untuk fungsi notifikasi/reminder dengan migration lokal. Bedakan RPC dari function trigger; daftar privilege bukan bukti eksploitasi.
5. **Konfirmasi isolasi tenant dan Storage.** Gunakan hasil policy/GRANT yang tersimpan; setelahnya uji di staging dengan role sintetis untuk Admin, Travel A/B, dan Jamaah A/B termasuk DELETE objek.
6. **Konsolidasikan constraint dan trigger pembayaran/dokumen.** Tinjau isi trigger Remote yang dilaporkan aktif; pastikan pembayaran pending tidak dihitung lunas, perubahan status dokumen tidak bisa dilakukan Jamaah, pembayaran tertaut ke Jamaah/termin yang tepat, dan aturan cicilan tanpa termin memang disengaja.
7. **Petakan seluruh migration history berdasarkan versi, bukan jumlah.** Jangan menjalankan migration atau memperbaiki database sebelum perbandingan ini, rencana transisi data, backup, dan persetujuan pemilik.
8. **Setelah bukti Remote lengkap**, lakukan uji RLS dan transaksi hanya di staging dengan data sintetis; jangan menggunakan operasi destruktif pada data produksi.

## 8. Kesimpulan

**Fakta Remote yang tersedia:** role enum `admin`/`jamaah`; 11 versi migration dilaporkan; bucket `documents` dan `payment-proofs` dilaporkan privat; Query 2 melaporkan kolom NIK dan nomor telepon pada `v_jamaah_billing_summary`; Query 3/4 melaporkan constraint dan relasi FK; Query 10/11 melaporkan metadata function serta hak EXECUTE; Query 12 melaporkan trigger dokumen, pembayaran, perlindungan status, dan validasi integritas aktif. Query 7–9 dan 16 pernah dijalankan, tetapi detailnya tidak tersedia utuh di repository.

**Fakta lokal:** 15 migration mendefinisikan model multi-role/tenant, RLS dan Storage, RPC katalog, view, trigger, pembayaran/cicilan, serta notifikasi. Terdapat definisi lama yang lebih terbuka dan mitigasi pada migration terbaru, grant SELECT tabel Travel yang tidak membatasi kolom, function legacy dengan role/search path berbeda, dan izin DELETE dokumen/objek pada tenant sendiri.

**Risiko yang masih bersyarat:** akses PII melalui view, pembacaan kolom internal Travel, dampak hak EXECUTE pada function `SECURITY DEFINER`, ketepatan trigger pembayaran/dokumen, serta kecocokan Jamaah dan termin pembayaran belum dapat disimpulkan dari metadata saja. Query 4 tidak membuktikan kepemilikan termin oleh Jamaah yang sama; Query 12 hanya menunjukkan trigger aktif, bukan logikanya. Tidak ada bukti yang cukup untuk menyatakan kondisi tersebut sedang dieksploitasi atau aman di produksi. Hasil Query 2/3/4/10/11/12 bersumber dari percakapan ChatGPT dan ringkasannya di laporan ini, bukan arsip rowset lokal. Tidak ada koneksi, query, atau perubahan Supabase Remote dalam audit ini.
