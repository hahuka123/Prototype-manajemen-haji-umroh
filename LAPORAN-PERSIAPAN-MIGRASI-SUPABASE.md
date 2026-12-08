# Laporan Persiapan Migrasi Supabase SAFAR

**Tanggal audit:** 8 Desember 2026  
**Jenis audit:** Read-only terhadap berkas repository  
**Tujuan:** Persiapan migrasi dari Supabase lama ke Supabase baru dengan mempertahankan data, akun, relasi, berkas, dan fungsi aplikasi.

## 1. Ringkasan eksekutif

Repository berisi 15 migration SQL lokal, termasuk empat migration fondasi multi-tenant SAFAR bertanggal `20261205`. Migration tersebut mendeskripsikan 12 tabel aplikasi, 10 enum, dua view, fungsi/RPC, trigger, RLS/grants, dan empat bucket Storage yang direncanakan.

Isi migration lokal adalah rancangan/perubahan yang tercatat di Git—bukan bukti bahwa skema, policy, bucket, atau fungsi tersebut sedang aktif pada Supabase Remote. Repository dan laporan audit terdahulu juga mencatat bukti Remote yang tidak lengkap dan tidak dapat dipetakan satu per satu ke 15 file lokal. Karena itu, laporan ini **tidak menyatakan kondisi Remote saat ini maupun kesiapan cutover**.

Data yang paling kritis untuk dipertahankan adalah UUID `auth.users` dan `profiles`, pemetaan role, seluruh UUID dan foreign key lintas tabel, pembayaran/termin, path serta byte objek Storage, dan konfigurasi Auth yang membuat akun tetap dapat masuk. Perbedaan role lama `admin` dengan rancangan baru `platform_admin`/`travel`/`jamaah`, kebutuhan backfill `travel_id`, kemungkinan perubahan FK pembayaran ke termin, serta kebijakan akses aktual harus diselesaikan sebelum migrasi.

## 2. Batas audit dan cara membaca temuan

### Fakta yang diperiksa secara lokal

- Hanya berkas repository yang dibaca; query pada [M6-2-supabase-remote-readonly.sql](./docs/audit/M6-2-supabase-remote-readonly.sql) **tidak dijalankan**.
- Tidak ada koneksi ke Supabase Remote, pembacaan data tabel/Auth/Storage Remote, atau tindakan pada database.
- Nama variabel `.env` diperiksa tanpa membaca atau menampilkan nilainya. `.env` tidak tercatat sebagai file Git dan diabaikan oleh `.gitignore`.
- Migration lokal yang terinventarisasi berjumlah 15. Ada pula satu `staging_foundation.sql` dan empat SQL pengujian di luar folder migrations; berkas-berkas tersebut bukan tambahan migration bernomor.
- Tidak ditemukan `supabase/config.toml` pada inventaris lokal. Konfigurasi Auth provider, URL redirect, email, MFA, dan pengaturan proyek karenanya tidak bisa dibaca dari repository.
- Aplikasi web dan Flutter memakai Supabase yang sama menurut dokumentasi lokal; integrasi Remote tetap harus diverifikasi pada lingkungan yang dituju.

### Bukti Remote terdahulu—dilaporkan, bukan diverifikasi ulang

Laporan audit lokal terdahulu merangkum hasil yang pernah diberikan/diperoleh: 11 versi migration Remote, enum `user_role` dengan `admin` dan `jamaah`, serta bucket `documents` dan `payment-proofs` yang privat. Ringkasan itu juga menyebut beberapa hasil metadata lain, tetapi hasil baris lengkapnya tidak tersedia di repository. Angka dan kondisi tersebut adalah **catatan historis dari laporan**, bukan pembacaan Remote pada audit ini dan bukan jaminan kondisi Remote masih sama.

Panduan M6-2 menyatakan query metadata tertentu belum memiliki hasil lengkap yang tersimpan. Perbedaan jumlah 11 versi Remote dan 15 file lokal tidak cukup untuk menyimpulkan file mana yang sudah/belum diterapkan tanpa daftar versi individual yang dapat dibandingkan.

### Asumsi dan hal yang belum dapat diverifikasi

- Semua skema, enum, kebijakan, grants, fungsi, trigger, dan bucket pada bagian berikut adalah **definisi lokal**.
- Tidak diketahui jumlah baris, kelengkapan data, isi Auth, jumlah/path objek Storage, status migration Remote, hak efektif role, maupun hasil uji runtime Remote.
- Tidak diketahui apakah scheduler/cron eksternal memanggil pengingat cicilan atau menjalankan tugas lain.
- Tidak diketahui apakah Vercel dan build APK telah diatur dengan konfigurasi Supabase yang sama dengan target migrasi.

## 3. Inventarisasi migration SQL lokal

### 3.1 Migration pada `supabase/migrations/` (15 file)

| Urutan | File | Area perubahan berdasarkan isi/nama lokal |
|---:|---|---|
| 1 | `20261019100000_add_quota_to_packages.sql` | Menambah kolom kuota pada paket. |
| 2 | `20261019120000_add_package_quota_stats_function.sql` | RPC hitung pendaftar/kuota paket. |
| 3 | `20261021100000_update_jamaah_document_verification_status.sql` | Nilai status verifikasi Jamaah dan view ringkasan billing. |
| 4 | `20261024100000_create_installment_terms_schema.sql` | Tabel termin cicilan, relasi pembayaran, view ringkasan, RLS. |
| 5 | `20261024110000_create_notifications_schema.sql` | Tabel, policy, RPC, dan trigger notifikasi. |
| 6 | `20261025100000_create_installment_reminder_function.sql` | Fungsi pengingat termin cicilan dan hak eksekusinya. |
| 7 | `20261028180000_create_admin_and_document_notification_triggers.sql` | Trigger notifikasi dokumen/pembayaran dan notifikasi admin. |
| 8 | `20261030100000_update_notifications_constraint_and_secure_notify_admins.sql` | Perubahan constraint notifikasi dan pengamanan fungsi `notify_admins`. |
| 9 | `20261101120000_create_payment_term_integrity_trigger.sql` | Trigger validasi integritas pembayaran/termin. |
| 10 | `20261115120000_create_ml_risk_prediction_schema.sql` | Tabel, enum, indeks, trigger, dan RLS data prediksi ML. |
| 11 | `20261116143000_add_jamaah_onboarding_rls_policies.sql` | Policy onboarding Jamaah dan perlindungan perubahan status. |
| 12 | `20261205120000_safar_core_schema.sql` | Enum, skema inti multi-tenant, indeks, dan view billing/termin. |
| 13 | `20261205120100_safar_triggers_functions.sql` | Fungsi helper, proteksi tenant/status, Auth signup, notifikasi, dan pengingat. |
| 14 | `20261205120200_safar_rls_storage.sql` | RLS, grants, bucket, dan Storage policies. |
| 15 | `20261205120300_safar_public_catalog.sql` | RPC katalog Travel/paket publik dan fungsi hitung pendaftar. |

File `20261205*` mengulang/mengkonsolidasikan banyak objek yang telah muncul pada migration sebelumnya. `IF NOT EXISTS`, `CREATE OR REPLACE`, atau `DROP POLICY/TRIGGER IF EXISTS` tidak dengan sendirinya menjamin perbedaan skema lama telah direkonsiliasi—misalnya FK yang sudah ada atau nilai enum lama.

### 3.2 SQL pendukung di luar folder migration

- `supabase/staging_foundation.sql`: skrip foundation skema staging/legacy. Bukan file di `supabase/migrations/`.
- `supabase/test_staging_concurrency.sql`, `test_staging_concurrency_alternative.sql`, `test_staging_concurrency_final.sql`, dan `test_staging_trigger.sql`: skrip uji; bukan migration produksi.
- `docs/audit/M6-1-supabase-remote-readonly.sql`, `M6-1-supabase-remote-readonly-pending.sql`, `M6-2-supabase-remote-readonly.sql`: query metadata yang ditujukan untuk dijalankan manual. Tidak ada yang dijalankan dalam audit ini.

Skrip foundation, uji, dan audit tidak boleh dianggap sebagai state database Remote atau digabung/dijalankan sebagai bagian migrasi tanpa peninjauan dan persetujuan terpisah.

## 4. Inventarisasi struktur database lokal

### 4.1 Enum

| Enum | Nilai yang didefinisikan migration fondasi `20261205` |
|---|---|
| `user_role` | `platform_admin`, `travel`, `jamaah` |
| `travel_verification_status` | `draft`, `pending`, `verified`, `rejected`, `suspended` |
| `jamaah_status` | `Pendaftaran`, `Dokumen Diproses`, `Perlu Perbaikan`, `Dokumen Terverifikasi`, `Belum Lunas`, `Siap Berangkat`, `Sudah Berangkat`, `Selesai` |
| `document_type` | `ktp`, `kk`, `passport`, `foto`, `buku-nikah`, `kesehatan` |
| `document_status` | `Belum Ada`, `Menunggu Verifikasi`, `Lengkap`, `Ditolak` |
| `payment_type` | `full`, `installment` |
| `payment_method` | `transfer`, `cash` |
| `payment_status` | `pending`, `verified`, `rejected` |
| `ml_model_status` | `ready`, `active`, `archived`, `not_ready` |
| `ml_risk_level` | `LOW`, `MEDIUM`, `HIGH` |

Skrip awal/legacy menggunakan atau mengasumsikan role `admin` di beberapa tempat; migration fondasi baru menambahkan `platform_admin` dan `travel` jika enum sudah ada. Label lama tidak otomatis dipetakan ke role baru.

### 4.2 Tabel, kolom, primary key, foreign key, unique dan check

Di bawah ini kolom adalah definisi pada migration fondasi lokal `20261205120000_safar_core_schema.sql`. FK mencantumkan aksi delete sebagaimana tertulis pada definisi tersebut. Catatan perbedaan dengan migration historis dijelaskan setelah tabel.

| Tabel | Kolom | PK, FK, unique, check utama |
|---|---|---|
| `profiles` | `id`, `full_name`, `role`, `phone`, `created_at`, `updated_at` | PK `id`; FK `id → auth.users.id` (`CASCADE`). |
| `travels` | `id`, `owner_profile_id`, `name`, `slug`, `ppiu_number`, `pihk_number`, `description`, `address`, `phone`, `email`, `logo_path`, `legal_doc_path`, `verification_status`, `rejection_reason`, `verified_by`, `verified_at`, `created_at`, `updated_at` | PK `id`; FK `owner_profile_id → profiles.id` (`RESTRICT`), `verified_by → profiles.id` (`SET NULL`); `owner_profile_id` dan `slug` unique. |
| `packages` | `id`, `travel_id`, `name`, `type`, `price`, `departure_date`, `return_date`, `duration`, `quota`, `description`, `is_published`, `created_at`, `updated_at` | PK `id`; FK `travel_id → travels.id` (`RESTRICT`); `price >= 0`, `duration > 0`, `quota IS NULL OR quota > 0`. |
| `schedules` | `id`, `package_id`, `date`, `time`, `activity`, `location`, `description`, `created_at`, `updated_at` | PK `id`; FK `package_id → packages.id` (`CASCADE`). |
| `jamaah` | `id`, `profile_id`, `travel_id`, `nik`, `passport_number`, `birth_date`, `gender`, `address`, `phone`, `package_id`, `status`, `created_at`, `updated_at` | PK `id`; FK `profile_id → profiles.id` (`SET NULL`), `travel_id → travels.id` (`RESTRICT`), `package_id → packages.id` (`SET NULL`); `profile_id` dan `nik` unique; `gender` dibatasi ke `Laki-laki`/`Perempuan`. |
| `documents` | `id`, `jamaah_id`, `document_type`, `file_path`, `status`, `notes`, `verified_at`, `created_at`, `updated_at` | PK `id`; FK `jamaah_id → jamaah.id` (`CASCADE`); unique `(jamaah_id, document_type)`. |
| `installment_terms` | `id`, `jamaah_id`, `term_number`, `title`, `amount`, `due_date`, `notes`, `created_by`, `created_at`, `updated_at` | PK `id`; FK `jamaah_id → jamaah.id` (`CASCADE`), `created_by → profiles.id` (`SET NULL`); unique `(jamaah_id, term_number)`; `term_number > 0`, `amount > 0`. |
| `payments` | `id`, `jamaah_id`, `installment_term_id`, `amount`, `payment_type`, `payment_method`, `payment_date`, `bank_name`, `reference_number`, `proof_file_path`, `status`, `rejection_reason`, `admin_notes`, `verified_by`, `verified_at`, `created_at`, `updated_at` | PK `id`; FK `jamaah_id → jamaah.id` (`CASCADE`), `installment_term_id → installment_terms.id` (`RESTRICT` pada core schema baru), `verified_by → profiles.id` (`SET NULL`); `amount > 0`. `installment_term_id` nullable untuk transaksi lama/tanpa alokasi termin. |
| `notifications` | `id`, `profile_id`, `jamaah_id`, `type`, `title`, `message`, `related_payment_id`, `related_term_id`, `is_read`, `read_at`, `dedup_key`, `created_at` | PK `id`; FK `profile_id → profiles.id` (`CASCADE`), `jamaah_id → jamaah.id` (`CASCADE`), payment/term terkait (`SET NULL`); `dedup_key` unique; `type` dibatasi ke jenis notifikasi pada migration. |
| `ml_models` | `id`, `version`, `algorithm`, `status`, `feature_names`, `weights`, `hyperparameters`, `metrics`, `notes`, `created_by`, `created_at`, `updated_at` | PK `id`; FK `created_by → profiles.id` (`SET NULL`); `version` unique. |
| `ml_model_evaluations` | `id`, `model_id`, `evaluation_date`, `sample_count`, `class_0_count`, `class_1_count`, `precision_score`, `recall_score`, `f1_score`, `pr_auc`, `confusion_matrix`, `notes`, `created_at` | PK `id`; FK `model_id → ml_models.id` (`CASCADE`); `sample_count`, `class_0_count`, `class_1_count >= 0`. |
| `ml_predictions` | `id`, `model_id`, `term_id`, `jamaah_id`, `risk_score`, `risk_level`, `model_version`, `feature_snapshot`, `predicted_at`, `created_at` | PK `id`; FK `model_id → ml_models.id` (`SET NULL`), `term_id → installment_terms.id` (`CASCADE`), `jamaah_id → jamaah.id` (`CASCADE`); unique `(term_id, model_version)`; `risk_score` 0–1. |

PK pada tabel bisnis umumnya UUID dengan `gen_random_uuid()`; `profiles.id` mengikuti UUID Auth. Indeks tambahan didefinisikan untuk relasi/filter Travel, paket, Jamaah, dokumen, pembayaran, termin, notifikasi, dan ML. Inventaris index Remote belum diverifikasi.

### 4.3 Catatan perubahan skema yang perlu dipetakan

- Migration `20261024100000_create_installment_terms_schema.sql` menambahkan FK `payments.installment_term_id` dengan `ON DELETE SET NULL`. Core schema baru menyebut `ON DELETE RESTRICT`. Pada tabel yang sudah ada, `CREATE TABLE IF NOT EXISTS` tidak mengganti FK yang sudah terpasang. Hasil akhirnya bergantung pada state/migration Remote dan harus diverifikasi sebelum memindahkan data atau menghapus termin.
- `packages.travel_id` menjadi wajib pada skema baru. Migration `20261205120000` menolak melanjutkan jika masih ada paket tanpa `travel_id`; lakukan pemetaan/backfill eksplisit terlebih dahulu.
- `jamaah.travel_id` ditambahkan untuk tenant; keterkaitan Jamaah, paket, dan Travel harus konsisten. Jangan menetapkan tenant hanya berdasarkan asumsi nama/role.
- Definisi/aksi `ON DELETE` bisa berbeda antara versi awal dan core baru. Dump skema aktual Remote diperlukan untuk mengetahui constraint yang benar-benar berlaku.
- DDL `IF NOT EXISTS` tidak memperbaiki kolom atau constraint yang sudah ada tetapi berbeda. Dibutuhkan schema diff, bukan sekadar menjalankan ulang file.

### 4.4 View

- `public.v_jamaah_billing_summary`: gabungan profil, Jamaah, paket, pembayaran (terverifikasi/pending), dan status ringkas dokumen/tagihan. Kolom hasil mencakup identitas seperti NIK/telepon dan ringkasan finansial; migration fondasi mengatur `security_invoker = true`, mencabut `PUBLIC`/`anon`, dan memberi `SELECT` ke `authenticated`.
- `public.v_installment_terms_summary`: menghitung pembayaran terverifikasi/pending, sisa, dan status termin (`paid`, `pending`, `overdue`, `unpaid`) dengan tanggal WIB; `security_invoker = true`, hanya `authenticated` pada migration fondasi.

View adalah hasil kalkulasi, bukan data mandiri. Kontrak kolom, definisi, privilege, dan RLS tabel dasarnya harus ikut dipertahankan.

## 5. Functions, RPC, triggers, policies, dan grants lokal

### 5.1 Fungsi/RPC yang tampak pada migration

- **Akun dan otorisasi:** `handle_new_user()`, `is_platform_admin()`, `is_travel_owner(uuid)`, `admin_grant_travel_role(target_user_id uuid) RETURNS void`.
- **Proteksi/data integrity:** `update_updated_at_column()`, `prevent_profile_role_escalation()`, `protect_travels_verification_update()`, `protect_package_travel_ownership()`, `protect_package_delete()`, `protect_installment_term_delete()`, `sync_jamaah_and_protect_tenant()`, `protect_document_verification_update()`, `validate_payment_term_integrity()`.
- **Notifikasi dan pengingat:** `mark_notification_as_read(uuid)`, `mark_all_notifications_as_read()`, `trg_handle_payment_notification()`, `trg_handle_document_notification()`, `process_installment_reminders(uuid DEFAULT NULL)`.
- **Katalog dan hitung kuota:** `get_public_travels()`, `get_public_packages()`, `get_public_package_schedules(uuid)`, `get_public_packages_registered_counts()`, `get_packages_registered_counts()`, `get_package_registered_count(uuid)`.
- Migration terdahulu juga mendefinisikan `notify_admins(...)` dan versi lama beberapa fungsi/trigger. Perbedaan versi dan privilege perlu dipetakan, bukan diasumsikan identik.

Migration historis `20261205120100` semula mendefinisikan `provision_travel_role(uuid)` dan `protect_profile_role_update()`. Migration maju `20261208210000` menyelaraskan kontrak lokal ke `admin_grant_travel_role(target_user_id uuid) RETURNS void` dan `prevent_profile_role_escalation()`. Migration tersebut menstandarkan body RPC dan trigger proteksi, memeriksa owner/security settings, serta menolak trigger UPDATE profil yang tidak dikenal. Definisi, owner, ACL, dan konfigurasi efektif Remote tetap harus dicocokkan sebelum penerapan.

### 5.2 Trigger utama

- `on_auth_user_created` pada `auth.users`: membuat/memperbarui `profiles` saat user baru dibuat.
- `trg_profiles_prevent_role_escalation` pada `public.profiles`: mencegah eskalasi role; migration maju memvalidasi lalu menghapus trigger legacy yang dikenal, menstandarkan fungsi proteksi kanonis, dan berhenti jika menemukan trigger UPDATE profil yang tidak dikenal.
- Trigger `updated_at` pada `profiles`, `travels`, `packages`, `schedules`, `jamaah`, `documents`, `installment_terms`, `payments`, dan `ml_models`.
- Proteksi perubahan role profil; status/verifikasi dan kepemilikan Travel; tenant paket; penghapusan paket/termin; sinkronisasi tenant/status Jamaah; verifikasi dokumen; dan integritas pembayaran terhadap termin.
- Notifikasi otomatis untuk perubahan pembayaran dan dokumen.
- Trigger legacy juga tercantum pada migration sebelumnya; daftar trigger aktif Remote dan versi definisinya belum tersedia lengkap.

### 5.3 RLS dan grants

Migration fondasi mengaktifkan RLS pada seluruh 12 tabel aplikasi (`profiles`, `travels`, `packages`, `schedules`, `jamaah`, `documents`, `installment_terms`, `payments`, `notifications`, dan tiga tabel ML), mencabut seluruh privilege tabel dari `PUBLIC`/`anon`, lalu memberi grants eksplisit ke `authenticated`.

| Tabel | Grant `authenticated` pada rangkaian migration lokal |
|---|---|
| `profiles` | Fondasi: `SELECT`, `UPDATE` tabel; setelah hardening maju: `SELECT`, `UPDATE(full_name, phone)` |
| `travels` | `SELECT`, `INSERT`, `UPDATE` |
| `packages`, `schedules` | `SELECT`, `INSERT`, `UPDATE`, `DELETE` |
| `jamaah` | `SELECT`, `INSERT`, `UPDATE` |
| `documents`, `installment_terms` | `SELECT`, `INSERT`, `UPDATE`, `DELETE` |
| `payments` | `SELECT`, `INSERT`, `UPDATE` |
| `notifications` | `SELECT`, `DELETE` |
| `ml_models`, `ml_model_evaluations`, `ml_predictions` | `SELECT`, `INSERT`, `UPDATE`, `DELETE` |

Ringkasan cakupan policy fondasi:

- Platform Admin mengelola profil/Travel/paket/jadwal; untuk Jamaah, dokumen, termin, dan pembayaran policy yang didefinisikan terutama memberi akses baca. Travel dikelola berdasarkan relasi pemilik/tenant.
- Travel mengelola paket/jadwal dan data Jamaah/dokumen/termin/pembayaran yang terhubung ke Travel miliknya.
- Jamaah melihat/mengubah data miliknya sesuai policy; insert pembayaran dibatasi ke transfer berstatus `pending` tanpa metadata verifikasi.
- Notifikasi dibaca pemilik profil; Platform Admin dapat menghapus.
- ML model aktif/prediksi dibatasi pada Travel terkait; pengelolaan model/evaluasi/prediksi oleh Platform Admin.
- Katalog publik memakai RPC untuk data terpilih; akses langsung tabel internal untuk `anon` dicabut pada migration fondasi.

RPC katalog publik memberi `EXECUTE` ke `anon` dan `authenticated`. Helper kuota internal pada migration fondasi mencabut akses `anon`, memberi akses `authenticated`. Fungsi lainnya memiliki grant terpisah yang tercantum pada migration; grant legacy dapat berbeda (misalnya view/RPC tertentu pernah memberi akses `anon`). Gabungan semua policy/grant efektif harus dibandingkan pada Remote karena policy permisif dapat digabung dan migration terdahulu dapat meninggalkan objek/ACL.

## 6. Inventarisasi Auth dan Storage

### 6.1 Supabase Auth

**Fakta lokal:**

- Web memakai `supabase.auth.signInWithPassword`, `signUp`, `getSession`, `getUser`, `onAuthStateChange`, dan `signOut`.
- Registrasi mengirim metadata `full_name`, `phone`, dan `role: jamaah`; fungsi trigger lokal menetapkan role `jamaah` dari sisi server.
- Role aplikasi dibaca dari `public.profiles`, bukan dianggap sah dari metadata frontend. Role yang dikenali aplikasi: `platform_admin`, `travel`, `jamaah`.
- Dokumentasi menyebut email/kata sandi; Google/OAuth belum dikonfigurasi.
- Mobile memakai Auth Supabase dan membaca profil/role dari `profiles`.

**Belum dapat diverifikasi:** jumlah user, email/identitas, UUID, status konfirmasi, provider yang aktif, hash/kemampuan mempertahankan password, MFA, sesi aktif, redirect URL, SMTP/template email, aturan password, rate limit, dan konfigurasi Auth Remote. Jangan menganggap pemindahan tabel `public.profiles` saja memindahkan akun Auth.

### 6.2 Supabase Storage

Migration lokal mendaftarkan empat bucket berikut:

| Bucket | Akses yang dirancang | Batas & MIME pada migration | Pemakaian/path lokal |
|---|---|---|---|
| `documents` | Privat; jamaah dan Travel sesuai relasi, Platform Admin baca | 10 MiB; JPEG, PNG, PDF | `documents.file_path`; pola `<jamaah_id>/<jamaah_id>_<jenis>_<waktu>.<ekstensi>`; signed URL 300 detik. |
| `payment-proofs` | Privat; jamaah dan Travel sesuai relasi, Platform Admin baca | 5 MiB; JPEG, PNG, PDF | `payments.proof_file_path`; pola `<jamaah_id>/<waktu>_<acak>.<ekstensi>`; signed URL 300 detik. |
| `travel-assets` | Privat; pemilik Travel dan Platform Admin baca | 5 MiB; JPEG, PNG, PDF | `travels.legal_doc_path`; pola `<travel_id>/legal_<waktu>.<ekstensi>`; signed URL 300 detik. |
| `travel-logos` | Publik untuk baca; Travel terkait dapat menulis | 2 MiB; JPEG, PNG, WebP | `travels.logo_path`; pola `<travel_id>/logo_<waktu>.<ekstensi>`; frontend memakai public URL. |

Path disimpan sebagai teks pada row database; URL signed hanya sementara dan bukan identitas file yang sebaiknya menjadi satu-satunya data migrasi. Sebagian alur aplikasi menghapus objek Storage bila insert/update database gagal. Salin byte, nama bucket, path, metadata yang diperlukan, content type, dan hubungan row secara konsisten.

Empat bucket adalah inventaris **yang diminta migration**, bukan daftar bucket Remote. Catatan audit terdahulu hanya menyebut dua bucket privat; status bucket lain, objek, kebijakan aktual, jumlah/ukuran byte, versi, dan orphan object belum diverifikasi.

## 7. Inventarisasi konfigurasi aplikasi dan ketergantungan data

### 7.1 Variabel dan konfigurasi

| Konfigurasi | Konsumen | Sumber yang diperiksa |
|---|---|---|
| `VITE_SUPABASE_URL` | Web Vite dan skrip export ML | `.env.example`, `src/services/supabase.js`, skrip Python. |
| `VITE_SUPABASE_ANON_KEY` | Web Vite dan skrip export ML | `.env.example`, `src/services/supabase.js`, skrip Python. |
| `VITE_ALLOW_DEMO_MODE` | Web; mengaktifkan mode demo eksplisit | `.env.example`, `src/hooks/useAuth.jsx`; dokumentasi menyarankan `false` di produksi. |
| `SUPABASE_URL` | Flutter saat build/run | `String.fromEnvironment` dan argumen `--dart-define`. |
| `SUPABASE_ANON_KEY` | Flutter saat build/run | `String.fromEnvironment` dan argumen `--dart-define`. |

`.env.example` berisi placeholder, bukan konfigurasi proyek. Nilai `.env` lokal sengaja tidak dibaca/dicantumkan. URL/key produksi untuk Vercel dan parameter build APK dikelola di luar repository dan belum diverifikasi. Tidak ditemukan pemakaian service-role key pada client web/mobile; jangan pernah memasukkan service-role key ke frontend atau APK.

Skrip `ml/export_predictions_to_supabase.py` memakai `.env.staging`, memeriksa project reference staging yang di-hardcode, dan default dry-run; mode `--execute` mengirim tulis ke tabel ML. Skrip dapat berhenti menolak target yang reference-nya berbeda setelah perpindahan proyek. Jangan mengarahkan atau menjalankannya terhadap proyek baru tanpa peninjauan konfigurasi terpisah. File environment staging dan nilai isinya tidak diperiksa.

### 7.2 Objek yang dipakai aplikasi

Web/mobile bergantung pada tabel: `profiles`, `travels`, `packages`, `schedules`, `jamaah`, `documents`, `payments`, `installment_terms`, `notifications`, `ml_models`, `ml_predictions`; view: `v_jamaah_billing_summary`, `v_installment_terms_summary`; bucket yang disebut pada bagian Storage; Auth; dan RPC berikut yang tampak dipanggil client: `get_public_travels`, `get_public_packages`, `get_public_package_schedules`, `get_public_packages_registered_counts`, `get_packages_registered_counts`, `get_package_registered_count`, `mark_notification_as_read`, `mark_all_notifications_as_read`, `process_installment_reminders`, `admin_grant_travel_role`.

Pipeline ML juga mengirim metadata/prediksi ke `ml_models` dan `ml_predictions` (serta skema menyiapkan `ml_model_evaluations`). Periksa apakah pipeline dan artefak ML benar-benar dipakai pada lingkungan yang akan dipindahkan.

## 8. Data dan relasi yang wajib dipertahankan

1. **Auth dan identitas:** UUID `auth.users`, email/identitas login, metadata yang dipakai aplikasi, status akun, serta hubungan satu-ke-satu `profiles.id`. Pemetaan role lama ke role baru harus disetujui dan dicatat; jangan mengubah semua akun lama menjadi Jamaah atau menebak akun admin.
2. **Identitas primary key:** pertahankan UUID semua tabel. Jika ID dibuat ulang, sediakan pemetaan lengkap dan perbarui seluruh FK serta object path.
3. **Tenant:** owner Travel (`travels.owner_profile_id`), `packages.travel_id`, `jamaah.travel_id`, dan keterkaitan Jamaah ke package/profile. Paket memerlukan `travel_id` non-null pada rancangan baru.
4. **Operasional dan status:** paket, jadwal, kuota, status/verifikasi Travel dan Jamaah, dokumen beserta status/catatan/verifikator, termin cicilan, pembayaran beserta status/verifikator/referensi, dan notifikasi.
5. **Integritas finansial:** seluruh pembayaran, termasuk pending/rejected/cash, tanggal, nominal, termin nullable, bukti transfer, dan metadata verifikasi; semua termin, jumlah target, due date, serta pasangan Jamaah yang benar.
6. **Berkas:** byte objek Storage berikut bucket/path, tipe MIME/metadata relevan dan kaitan row `file_path`, `proof_file_path`, `legal_doc_path`, `logo_path`. Path UUID-first adalah bagian relasi operasional.
7. **ML:** model, versi, feature names/weights/hyperparameters/metrics, evaluasi, prediksi, snapshot, dan FK model/termin/Jamaah bila fitur digunakan.
8. **Database contract:** enum, constraint, indeks, view, fungsi/RPC, trigger, RLS, grants, extension yang diperlukan (`uuid-ossp` tercantum lokal), serta objek Auth/Storage yang dipakai aplikasi.

## 9. Risiko kehilangan data atau kerusakan relasi

| Risiko | Dampak potensial | Mitigasi sebelum cutover |
|---|---|---|
| Remote tidak sama dengan 15 migration lokal; daftar versi Remote yang dilaporkan tidak terpetakan | Objek hilang, definisi lama tertinggal, atau migrasi mengganti perilaku tanpa disadari | Ambil inventaris Remote lengkap yang disetujui pemilik, cocokkan setiap versi/objek dan lakukan schema diff. |
| Role `admin` lama tidak kompatibel langsung dengan `platform_admin`/`travel` | Pengguna admin tertolak/kehilangan akses, atau role salah diberikan | Buat mapping akun per akun, uji login dan privilege; jaga jalur pemulihan admin. |
| `travel_id` kosong/tidak tepat saat diwajibkan | Migration berhenti atau data tenant salah terisolasi | Rekonsiliasi paket/Jamaah dengan Travel yang sah; laporan row null/orphan sebelum perubahan. |
| FK pembayaran→termin berbeda `SET NULL` vs `RESTRICT` | Transaksi lama kehilangan alokasi termin atau penghapusan termin gagal/berubah | Verifikasi FK aktual, tentukan aturan bisnis, uji penghapusan dan validasi integritas dengan backup. |
| UUID dibuat ulang atau export/import tidak urut | FK putus, pembayaran/dokumen terhubung ke orang/paket salah | Pertahankan UUID; urutkan import parent sebelum child atau gunakan restore yang menjaga FK. |
| Hanya metadata Storage dipindah atau bucket/path berubah | File hilang, signed URL gagal, dokumen/bukti terputus dari row | Salin objek fisik dan path konsisten; lakukan rekonsiliasi row↔object dan uji signed/public access. |
| Pemindahan Auth hanya menyalin `profiles` | User tidak bisa login atau profil menjadi orphan | Gunakan proses migrasi Auth yang didukung; pertahankan UUID dan uji kredensial, konfirmasi email, MFA, serta reset password. |
| View/RLS/grants/functions Remote lebih lama dari definisi lokal | Kebocoran PII, akses tenant salah, atau fitur error | Cocokkan definisi aktual; uji least privilege dan policy gabungan untuk tiap role pada staging. |
| Legacy migration memberi `anon` akses view/RPC tertentu | PII/metadata dapat terpapar jika policy lama masih aktif | Verifikasi ACL dan definisi view/RPC aktual; cabut hanya dengan change terencana dan uji ulang. |
| `CREATE IF NOT EXISTS` disamakan dengan schema reconciliation | Definisi existing tidak berubah meski migration lokal tampak lengkap | Jalankan diff terkontrol dan migration khusus yang eksplisit; jangan menganggap rerun memperbaiki FK/kolom/policy. |
| Trigger signup tidak ada/berbeda saat pemindahan | Akun Auth baru tanpa `profiles`, login gagal | Uji signup dan trigger `auth.users` di staging dengan role terkontrol. |
| Environment Vercel/Flutter/ML menunjuk proyek berbeda | Aplikasi menulis ke Supabase lama/baru secara tidak konsisten | Inventarisasi konfigurasi deployment/build per platform dan buat rencana cutover serentak. |
| Tugas pengingat/notifikasi eksternal tidak diketahui | Reminder berhenti atau terduplikasi | Temukan scheduler/job yang memanggil RPC, konfirmasi konfigurasi dan idempotensi sebelum/sesudah cutover. |
| Data pribadi/dokumen finansial tidak tercakup dalam backup | Kerugian data sensitif dan kewajiban pemulihan | Backup terenkripsi, akses terbatas, retensi dan uji restore sebelum cutover. |

## 10. Pekerjaan sebelum migrasi

1. **Lengkapi inventaris sumber dan target**: project/environment yang digunakan web, mobile, deployment, scheduler, dan pipeline; catat pemilik akses tanpa menyimpan kredensial di laporan.
2. **Dapatkan snapshot metadata Remote yang berwenang**: versi migration, tabel/kolom/default/constraint/FK/index, enum, view, fungsi beserta owner/ACL/search path, trigger, RLS/policy, grants, extension, bucket, MIME/limit, dan Storage policies. Query yang telah disiapkan boleh dijalankan manual oleh operator yang berwenang setelah memastikan proyek benar; jangan menganggap SQL audit sebagai hasil.
3. **Rekonsiliasi schema diff** antara Remote dan semua migration lokal, termasuk berkas legacy/foundation. Tentukan baseline resmi dan file mana yang hanya eksperimen.
4. **Inventaris data aktual di sumber**: jumlah row per tabel, orphan/FK, UUID duplikat, status enum di luar domain, row tanpa tenant, pembayaran/termin tidak cocok, dan row yang refer ke file hilang. Gunakan prosedur read-only terlebih dahulu dan simpan hasil secara aman.
5. **Rancang mapping role dan tenant** untuk setiap akun, Travel, paket, dan Jamaah; tentukan pemilik/admin recovery dan proses backfill `travel_id`.
6. **Tentukan aturan FK termin** (termasuk transaksi lama tanpa termin), penghapusan termin, status pembayaran, dan urutan import berdasarkan aturan bisnis.
7. **Inventaris Auth dan Storage** menggunakan prosedur resmi: jumlah akun, provider, status konfirmasi/MFA, metode pertahankan password/UUID, volume dan ukuran file per bucket, orphan object, public/private behavior, serta ketersediaan backup.
8. **Siapkan backup/restore dan dry-run**: backup database dan objek Storage; buktikan restore ke proyek staging terisolasi; ukur downtime dan perubahan data selama freeze/copy.
9. **Siapkan konfigurasi aplikasi target**: Vercel env, build Flutter `--dart-define`, serta `.env.staging`/guard project pada pipeline ML. Validasi target sebelum menulis; jangan menaruh key service-role di client.
10. **Susun cutover dan rollback**: freeze writes atau strategi delta sync, DNS/config switch, urutan update, pemilik keputusan, kriteria batal, periode dual-run bila aman, dan rencana kembali ke sumber tanpa split-brain.
11. **Tinjau perubahan akses** terhadap migration lokal terbaru dan legacy. Uji operasi SELECT/INSERT/UPDATE/DELETE pada Platform Admin, Travel A/B, Jamaah A/B, dan anon tanpa data produksi.
12. **Pastikan job eksternal** (reminder, backup, batch ML, email) ditemukan, dipetakan dan memiliki pengaturan target/credential terpisah.

## 11. Rekomendasi urutan migrasi

Urutan berikut adalah rencana konseptual; bukan instruksi menjalankan migration sekarang.

1. **Bekukan definisi dan target**: tetapkan sumber/tujuan, snapshot metadata, backup terenkripsi, strategi rollback dan baseline skema final.
2. **Siapkan database target**: aktifkan extension yang dibutuhkan, terapkan skema dengan migration yang telah direkonsiliasi, lalu validasi FK/unique/check/index dan fungsi sebelum data.
3. **Siapkan Auth serta identity map**: migrasikan akun memakai prosedur yang didukung, pertahankan UUID, atur provider/konfirmasi/MFA/redirect, mapping role, lalu verifikasi `profiles` dan trigger signup.
4. **Impor data relasional**: parent terlebih dahulu (`profiles`, `travels`, `packages`), kemudian `schedules`/`jamaah`, selanjutnya dokumen/termin/pembayaran/notifikasi/ML sesuai FK. Pertahankan UUID, status, timestamps dan nilai nullable; validasi setiap batch.
5. **Transfer Storage**: buat bucket dan policy target; salin objek berdasarkan bucket dan path yang sama bila memungkinkan. Jika path harus berubah, update kolom referensi melalui mapping tervalidasi. Uji row↔object dan akses.
6. **Pasang/validasi behavior database**: view, RPC, trigger, RLS dan grants setelah objek dasarnya siap; cocokkan fungsi, `SECURITY DEFINER`, owner, search path, ACL dan kebijakan efektif.
7. **Jalankan rekonsiliasi**: bandingkan jumlah row, UUID, agregat pembayaran, tenant, FK/orphan, dokumen/bukti dan jumlah objek/checksum. Selesaikan selisih sebelum aplikasi diarahkan.
8. **Uji aplikasi pada staging target**: web, mobile, Auth, seluruh role, katalog, dokumen, pembayaran, notifikasi, cicilan, dan ML. Gunakan akun/data sintetis.
9. **Cutover terkontrol**: hentikan atau sinkronkan write terakhir, alihkan konfigurasi deployment/Flutter/worker serentak, smoke test, pantau error dan akses, pertahankan sumber read-only sampai sign-off.
10. **Tutup migrasi setelah sign-off**: validasi backup baru/restore, observabilitas, job terjadwal, serta pencabutan akses sumber hanya setelah masa rollback disetujui.

## 12. Pengujian setelah migrasi

### Integritas dan kelengkapan

- Cocokkan count per tabel dan checksum/rekonsiliasi data untuk sumber vs target; verifikasi seluruh UUID/PK serta FK valid.
- Pastikan tidak ada `packages.travel_id` null, Jamaah salah tenant, profile/Auth orphan, dokumen/pembayaran orphan, atau pembayaran tertaut ke termin Jamaah lain.
- Cocokkan agregat pembayaran per status, nominal, rentang tanggal, sisa tagihan dan status termin; pastikan payment pending tidak dihitung sebagai terbayar.
- Cocokkan jumlah objek dan byte per bucket, path, MIME, row reference, dan file yang benar-benar dapat dibuka.
- Verifikasi unique/check constraint, enum lama/baru, indeks, view dan hasil kalkulasi.

### Auth, RLS, grants, Storage

- Login/logout/refresh, registrasi jamaah, konfirmasi email/reset password, validasi role dan pemulihan admin; verifikasi UUID Auth sama dengan `profiles.id`.
- Uji RLS dan operasi per role: Platform Admin, Travel A, Travel B, Jamaah A, Jamaah B, serta `anon`; pastikan akses lintas tenant ditolak.
- Uji insert/update/delete dokumen dan pembayaran, verifikasi status, alur approval, pembacaan profil dan notifikasi.
- Uji bucket privat menggunakan signed URL dan masa berlaku 300 detik; uji public read khusus `travel-logos`; tolak akses objek antar Jamaah/Travel.
- Uji semua fungsi/RPC yang dipanggil aplikasi dengan role yang tepat; pastikan fungsi internal tak dapat dipanggil `anon` dan fungsi `SECURITY DEFINER` memiliki owner/search path/ACL yang sesuai.
- Pastikan trigger membuat `profiles`, melindungi role/status/tenant, validasi integritas termin dan menghasilkan notifikasi satu kali sesuai kebutuhan.

### Fitur aplikasi dan operasi

- Web Vercel dan Flutter mengarah ke proyek baru yang sama, build memakai URL/key public target yang benar, demo mode nonaktif di produksi.
- Jalankan journey jamaah: pilih paket, lengkapi data, upload dokumen, lihat jadwal/tagihan, ajukan transfer dan buka bukti.
- Jalankan journey Travel: kelola profil/paket/jadwal, verifikasi dokumen/pembayaran, termin cicilan, dan akses hanya tenant sendiri.
- Jalankan journey Platform Admin: verifikasi Travel dan fungsi administrasi yang tersedia.
- Uji katalog publik, kuota, RPC notifikasi dan pengingat; verifikasi scheduler tidak hilang/berjalan ganda.
- Uji alur ML hanya jika dipakai: konfigurasi target, dry-run, akses tulis terbatas, data non-PII, dan referensi Jamaah/termin.
- Pantau log/error/latensi dan konfirmasi backup/restore target; dokumentasikan sign-off serta keputusan rollback.

## 13. Kesimpulan

Repository menyediakan rancangan lokal yang cukup rinci untuk memetakan tabel, relasi, akses, fungsi, Auth, dan Storage SAFAR. Bukti yang tersedia belum cukup untuk menyimpulkan skema Remote sama dengan migration lokal, memastikan akun/file tersedia untuk dipindahkan, atau menyatakan migrasi aman dilakukan. Prioritas pertama adalah memperoleh metadata Remote yang lengkap dan pemetaan role/tenant, menginventarisasi serta mencadangkan Auth dan objek Storage, lalu melakukan rekonsiliasi dan dry-run restore pada staging sebelum menyetujui cutover.

**Tidak ada file aplikasi, migration, `.env`, atau database Remote yang diubah dalam audit ini.**
