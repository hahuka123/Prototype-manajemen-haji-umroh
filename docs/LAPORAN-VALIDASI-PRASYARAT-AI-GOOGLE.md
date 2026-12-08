# Laporan Validasi Prasyarat AI Assistant & Google Login SAFAR

**Tanggal validasi:** 8 Desember 2026  
**Metode:** Pemeriksaan read-only terhadap repository lokal  
**Keputusan:** **Belum siap untuk mengaktifkan Google OAuth atau AI di production.** Kode memiliki fondasi yang dapat dipakai, tetapi callback/provisioning perlu dipastikan konsisten, scaffolding Edge Function belum ada, dan state Remote tidak diverifikasi.

> Semua bukti Auth, trigger, dan RLS di laporan ini berasal dari source/migration lokal. Tidak ada akses Supabase Remote, nilai `.env`, atau konfigurasi Google Cloud. Migration lokal bukan bukti bahwa definisi yang sama aktif pada proyek Remote.

## Siap

| Temuan | Bukti lokal dan makna |
|---|---|
| **Role berasal dari profil database, bukan pilihan login client.** Web memakai daftar role `platform_admin`, `travel`, `jamaah` dan mengambil `profiles` berdasarkan Auth UID. Jalur password menolak profil hilang/role tak dikenal dan menjalankan `signOut` pada validasi gagal. | [`src/hooks/useAuth.jsx`](../src/hooks/useAuth.jsx#L9), [`src/hooks/useAuth.jsx`](../src/hooks/useAuth.jsx#L20), [`src/hooks/useAuth.jsx`](../src/hooks/useAuth.jsx#L250). |
| **Trigger lokal untuk user Auth baru menetapkan role aman.** `handle_new_user()` memberi role tetap `jamaah`, menggunakan fallback nama, membaca telepon dari metadata, dan mengabaikan metadata role. Konflik pada `id` yang sama memperbarui nama/telepon, bukan role. Ini mengurangi risiko role escalation dan duplikasi row profil berdasarkan UID. | [`20261205120100_safar_triggers_functions.sql`](../supabase/migrations/20261205120100_safar_triggers_functions.sql#L48), [`20261205120100_safar_triggers_functions.sql`](../supabase/migrations/20261205120100_safar_triggers_functions.sql#L55), [`20261205120100_safar_triggers_functions.sql`](../supabase/migrations/20261205120100_safar_triggers_functions.sql#L64). |
| **Relasi identitas sudah dirancang jelas.** `profiles.id` merupakan PK yang merujuk ke `auth.users.id` dengan `ON DELETE CASCADE`. Pertahankan UID saat akun lama ditautkan; jangan membuat profil berdasarkan email saja. | [`20261205120000_safar_core_schema.sql`](../supabase/migrations/20261205120000_safar_core_schema.sql#L112). |
| **Migration lokal memiliki pembatasan Jamaah dan tenant Travel.** Helper `is_travel_owner(uuid)` mencocokkan UID pemilik Travel dan memastikan role profil `travel`. Policy Jamaah menggunakan `profile_id = auth.uid()`; policy Travel menguji relasi Travel pada row terkait. | [`20261205120100_safar_triggers_functions.sql`](../supabase/migrations/20261205120100_safar_triggers_functions.sql#L96), [`20261205120100_safar_triggers_functions.sql`](../supabase/migrations/20261205120100_safar_triggers_functions.sql#L108), [`20261205120200_safar_rls_storage.sql`](../supabase/migrations/20261205120200_safar_rls_storage.sql#L214), [`20261205120200_safar_rls_storage.sql`](../supabase/migrations/20261205120200_safar_rls_storage.sql#L220), [`20261205120200_safar_rls_storage.sql`](../supabase/migrations/20261205120200_safar_rls_storage.sql#L252), [`20261205120200_safar_rls_storage.sql`](../supabase/migrations/20261205120200_safar_rls_storage.sql#L353). |
| **Edge Function dapat ditambahkan secara aditif.** Source web memisahkan service dari UI dan tidak menunjukkan server aplikasi sendiri; endpoint baru dapat dibuat pada `supabase/functions/<nama>/` tanpa mengubah alur password yang ada, lalu dipanggil client hanya pada tahap integrasi berikutnya. Belum ada function scaffold atau konfigurasi lokal. | [`package.json`](../package.json#L1), direktori `supabase/functions/` dan `supabase/config.toml` tidak ditemukan pada repository saat audit. |
| **Tersedia dasar test untuk regresi layanan dan provisioning.** Test service memeriksa pemetaan tiga role, helper otorisasi layanan, dan penggunaan RPC provisioning, tetapi bukan pengujian Google OAuth atau validasi RLS Remote. | [`safarServiceCompatibility.test.js`](../tests/safarServiceCompatibility.test.js#L16), [`platformService.test.js`](../tests/platformService.test.js#L145). |

## Belum siap

| Temuan | Bukti lokal dan pekerjaan yang diperlukan |
|---|---|
| **Google OAuth belum diimplementasikan.** Tidak ditemukan `signInWithOAuth`, handler callback khusus, atau route callback. Form login hanya memanggil fungsi login password. | [`Login.jsx`](../src/pages/Login.jsx#L60), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L214), route pada [`App.jsx`](../src/App.jsx#L230). |
| **Tidak ada callback/redirect khusus yang dapat divalidasi.** Login password memakai `location.state.from`; setelah redirect penuh OAuth, state React Router tersebut tidak otomatis bertahan. Root route mengarahkan pengguna berdasar role, sedangkan fallback wildcard kembali ke `/`. Tetapkan redirect akhir dan return path internal yang aman sebelum implementasi. | [`Login.jsx`](../src/pages/Login.jsx#L16), [`Login.jsx`](../src/pages/Login.jsx#L18), [`App.jsx`](../src/App.jsx#L234), [`App.jsx`](../src/App.jsx#L330), [`vercel.json`](../vercel.json#L1). |
| **Penanganan profil tidak konsisten antar jalur Auth.** Jalur password memanggil `signOut` jika profil tidak valid. Sebaliknya, auth listener web menetapkan user sesi lalu memanggil `fetchUserProfile()` tanpa memaksa sign-out jika profil tidak ditemukan. Guard tetap menolak route, tetapi sesi invalid dapat tertinggal. Flow callback OAuth web kemungkinan masuk melalui auth listener ini. | [`useAuth.jsx`](../src/hooks/useAuth.jsx#L166), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L185), dibandingkan dengan [`useAuth.jsx`](../src/hooks/useAuth.jsx#L250). |
| **Trigger lokal bukan bukti provisioning Remote.** Trigger hanya berjalan saat row baru ditambahkan ke `auth.users`; akun Auth lama tanpa `profiles` tidak otomatis diperbaiki oleh login biasa. `phone` diambil dari metadata dan dapat kosong pada Google signup. Verifikasi pemicu aktual dan tetapkan onboarding telepon/profil jika diperlukan. | [`20261205120100_safar_triggers_functions.sql`](../supabase/migrations/20261205120100_safar_triggers_functions.sql#L55), [`20261205120100_safar_triggers_functions.sql`](../supabase/migrations/20261205120100_safar_triggers_functions.sql#L71), [`Register.jsx`](../src/pages/Register.jsx#L28). |
| **Account linking belum ditetapkan.** Tidak ada kode atau konfigurasi lokal yang menunjukkan kebijakan ketika email Google cocok dengan akun password. Perlu diputuskan dan diuji apakah provider menautkan identity ke UID lama atau menolak; jangan merge berdasarkan string email atau membuat profil baru dari client. | Tidak ditemukan OAuth/linking dalam `src/`, `mobile/lib/`, atau konfigurasi lokal; Auth UI yang ada hanya password pada [`Login.jsx`](../src/pages/Login.jsx#L167) dan [`login_page.dart`](../mobile/lib/pages/login_page.dart#L26). |
| **Belum ada fondasi Edge Function.** Tidak ada direktori function atau `supabase/config.toml`; belum ada verifikasi JWT, pembentukan konteks per role, secret runtime, rate limit, maupun test endpoint. | `supabase/functions/` dan `supabase/config.toml` tidak ditemukan. `package.json` hanya mendefinisikan script Vite/test, bukan backend AI: [`package.json`](../package.json#L5). |
| **RLS test lokal tidak membuktikan perilaku PostgreSQL atau Remote.** `jamaahOnboardingRLS.test.js` memiliki evaluator JavaScript simulasi, membandingkan admin legacy, dan assertion statis terhadap migration onboarding lama. Belum terlihat uji database untuk matriks Platform Admin/Travel A/B/Jamaah A/B terhadap policy terbaru. | [`jamaahOnboardingRLS.test.js`](../tests/jamaahOnboardingRLS.test.js#L13), [`jamaahOnboardingRLS.test.js`](../tests/jamaahOnboardingRLS.test.js#L84), [`jamaahOnboardingRLS.test.js`](../tests/jamaahOnboardingRLS.test.js#L299). |
| **Belum ada test OAuth/AI.** Pencarian test lokal tidak menemukan Google OAuth, callback, identity linking, validasi konteks AI, redaksi PII, atau prompt-injection tests. Test yang ada belum dijalankan dalam audit ini. | Direktori [`tests/`](../tests/) dan [`mobile/test/`](../mobile/test/) diperiksa; tidak ditemukan kasus OAuth/AI. |
| **Belum dapat dinyatakan siap staging/production.** Tidak diketahui apakah migration trigger/RLS, Auth provider, redirect allowlist, Edge Function runtime, atau bucket yang dimaksud telah tersedia pada Supabase Remote. | Migration lokal, termasuk [`20261205120100_safar_triggers_functions.sql`](../supabase/migrations/20261205120100_safar_triggers_functions.sql) dan [`20261205120200_safar_rls_storage.sql`](../supabase/migrations/20261205120200_safar_rls_storage.sql), hanya menunjukkan rancangan lokal. |

## Memerlukan konfigurasi manual

Tidak ada konfigurasi manual yang dilakukan selama audit.

### Google Login web

1. Siapkan proyek Supabase staging terpisah dari production dan pastikan identitas proyek diverifikasi oleh operator berwenang.
2. Buat/konfigurasi OAuth client Google untuk domain staging. Atur consent screen dan scope minimum yang diperlukan.
3. Daftarkan callback Supabase yang ditampilkan Dashboard sebagai Authorized Redirect URI di Google Cloud.
4. Di Supabase Auth staging, aktifkan Google Provider dan simpan client credentials hanya pada pengaturan provider server-side; jangan memasukkannya ke source, `.env` frontend, atau laporan.
5. Atur Site URL dan Redirect URL allowlist Supabase untuk origin staging saja terlebih dahulu. Tambahkan localhost untuk pengembangan bila dibutuhkan; jangan mengizinkan wildcard yang tidak perlu.
6. Uji akun Google internal/sintetis. Pastikan pengguna lama mempertahankan UID dan role, akun baru mendapat Jamaah saja melalui mekanisme tepercaya, dan akun tanpa profil ditolak.
7. Baru setelah hasil staging disetujui, rencanakan konfigurasi production secara terpisah.

### AI Assistant web

1. Pilih provider hanya setelah evaluasi privasi, retensi, lokasi pemrosesan, kualitas, harga dan batas kuota.
2. Siapkan secret provider pada Supabase Edge Function/backend yang dipilih, bukan variabel `VITE_`.
3. Tentukan JWT verification, penggunaan token pengguna untuk query RLS, rate limit, batas token/ukuran request, timeout, logging minim data, budget alert, dan kebijakan retensi.
4. Pastikan function tersedia hanya pada staging saat uji coba dan tidak mengubah tabel/policy Auth/RLS untuk versi awal read-only.

### Flutter

Google Login mobile bukan target rilis validasi ini, tetapi harus diperlakukan sebagai konfigurasi terpisah bila akan dikerjakan: package ID, signing fingerprints, mekanisme browser/native OAuth, URI deep link, Android intent filter, dan redirect allowlist Supabase. Manifest yang diperiksa hanya menunjukkan launcher intent filter pada [`AndroidManifest.xml`](../mobile/android/app/src/main/AndroidManifest.xml#L24); konfigurasi OAuth mobile belum ada. Jangan memakai callback web sebagai asumsi callback Android.

## Risiko keamanan

1. **Sesi tanpa profil pada auth listener:** frontend menolak role/route, tetapi auth event web tidak menjalankan sign-out ketika profile lookup tidak valid. OAuth dapat melewati jalur password khusus. Sebelum menambah OAuth, tetapkan perilaku konsisten untuk no-profile, role invalid, dan error query.
2. **Provisioning dan account linking:** trigger lokal menetapkan semua profil baru menjadi `jamaah`, tetapi pengguna Auth lama yang tidak memiliki profil tetap memerlukan recovery/provisioning sah. Metadata Google tidak boleh menetapkan role; Travel/Admin Platform harus tetap melalui proses provisioning terotorisasi.
3. **RLS hanya definisi lokal:** policy Jamaah dan Travel tampak membatasi row berdasarkan UID/tenant pada migration baru, dan helper owner mengecek role. Ini bukan jaminan policy yang aktif atau gabungan policy Remote aman. Uji semua operasi dan tabel yang akan dijadikan konteks AI di staging.
4. **Edge Function dapat menjadi jalur bypass jika salah dibangun:** jangan memakai service-role untuk query bebas. Validasi JWT, derive UID/role/tenant di server, gunakan RLS dengan token pengguna, dan kirim hanya field minimum ke provider.
5. **Leak PII lewat prompt/log:** jangan masukkan NIK, nomor telepon, alamat, isi berkas, bukti transfer, kredensial, atau row lengkap ke model maupun application logs. Sediakan batas penggunaan, retention, dan persetujuan yang diperlukan.
6. **Callback/redirect salah konfigurasi:** URL yang tidak di-allowlist dapat membuat login gagal; allowlist yang terlalu lebar berisiko redirect tidak aman. Gunakan redirect staging yang spesifik dan validasi path internal.
7. **Staging bercampur production:** akun/data riil atau OAuth client production pada eksperimen dapat memengaruhi pengguna sebenarnya. Gunakan proyek, konfigurasi, dan akun test yang terisolasi; jangan uji dengan data PII produksi.
8. **False confidence dari test simulator:** test JavaScript yang mensimulasikan RLS hanya memeriksa asumsi simulator. RLS harus diuji terhadap PostgreSQL/Supabase staging dengan role/token nyata dan data sintetis.

## Rekomendasi urutan implementasi

1. **Prasyarat data dan akses:** operator berwenang memverifikasi staging Supabase, Auth trigger/provisioning, role enum, profil, RLS/grants dan redirect saat ini. Tidak ada perubahan Remote pada tahap audit.
2. **Tutup celah auth-state handling:** rancang penanganan terpusat untuk Auth event dengan profil hilang/role invalid/error; pertahankan sign-in/password dan onboarding Jamaah. Tambahkan unit test terlebih dahulu.
3. **Rancang account-linking:** tetapkan aturan pengguna lama, email sama, provider identities, email terverifikasi, UID/profile yang harus dipertahankan, serta prosedur recovery. Jangan mulai OAuth sebelum skenario ini disetujui.
4. **Uji Google OAuth web di staging:** konfigurasi manual staging saja, buat flow callback dan redirect role, uji akun baru/lama/tanpa profil/cancel, lalu regresi password login. Jangan mengaktifkan production.
5. **Uji RLS dan isolasi tenant:** gunakan data sintetis dan token terpisah untuk Platform Admin, Travel A/B, Jamaah A/B. Uji `SELECT/INSERT/UPDATE/DELETE`, profil, dokumen, pembayaran dan bucket; pastikan akses lintas tenant ditolak.
6. **Bangun Edge Function secara terisolasi:** tanpa UI atau perubahan login terlebih dahulu; verifikasi JWT, role, RLS, konteks minimum dan redaksi. Tanpa penyimpanan riwayat, hindari migration database.
7. **Uji keamanan dan biaya AI:** prompt injection, permintaan PII/tenant lain, role invalid, rate limiting, timeout/provider error, batas input/output, serta log/retention. Assistant read-only; tidak boleh memanggil aksi administratif.
8. **Integrasi UI web opt-in:** baru setelah function dan Auth lulus staging, tambahkan tombol Google dan assistant sebagai alur terpisah. Jalankan regresi email/password, onboarding, role guards, dokumen, pembayaran/cicilan, notifikasi dan build/test lokal.
9. **Review dan rilis terpisah:** minta sign-off keamanan/privasi, konfigurasi production secara manual dan terpisah, lalu lakukan deployment hanya dengan persetujuan khusus. Tidak termasuk lingkup audit ini.

## Kesimpulan

**Siap untuk melanjutkan desain dan persiapan staging; belum siap mengaktifkan fitur di production.** Fondasi role/profile dan desain RLS lokal dapat digunakan, dan Edge Function dapat ditambahkan secara terisolasi. Penghambat utama adalah konfigurasi Remote yang belum diverifikasi, tidak adanya OAuth/callback/Edge Function saat ini, cakupan test yang belum mencakup alur baru, serta perbedaan penanganan profil invalid antara login password dan auth listener.

Audit ini hanya membaca file lokal dan membuat laporan. Tidak ada migration, test, perubahan Auth, konfigurasi provider, deployment, atau operasi Supabase Remote yang dijalankan.
