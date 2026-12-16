# Audit dan Rencana Implementasi AI Assistant & Google Login SAFAR

**Tanggal audit:** 8 Desember 2026  
**Jenis audit:** Read-only terhadap repository lokal  
**Status:** Sebagian sudah diterapkan per 16 Desember 2026. SAFAR AI (web + Android) dan Google Login web sudah aktif; rincian implementasi ada pada bagian **6. Status implementasi**. Bagian audit di bawah dipertahankan sebagai catatan historis kondisi 8 Desember 2026.

> [!NOTE]
> Isi audit pada bagian 1–5 menggambarkan kondisi repository pada 8 Desember 2026, sebelum SAFAR AI dan Google Login diimplementasikan. Gunakan bagian 6 sebagai status terkini.

## Ringkasan

Repository menunjukkan aplikasi web React/Vite dan aplikasi Android Flutter menggunakan Supabase Auth serta memvalidasi role dari `public.profiles`. Alur email/password sudah ada; tidak ditemukan implementasi Google OAuth, callback OAuth khusus, atau deep link OAuth Android.

Tidak ditemukan AI Assistant generatif. Pipeline prediksi risiko cicilan di `ml/` adalah fitur ML terpisah, bukan chatbot. Tidak ditemukan Supabase Edge Function maupun backend AI di repository. Untuk AI, rancangan awal paling sesuai adalah fungsi server-side yang memverifikasi JWT dan mengambil konteks seminimal mungkin melalui hak pengguna/RLS. Untuk Google Login, pertahankan profil/role sebagai sumber otorisasi dan rancang penanganan callback serta account linking sebelum membuat perubahan.

Semua temuan terkait Supabase di bawah ini berasal dari kode/migration lokal. Keberadaan dan konfigurasi pada Supabase Remote belum diverifikasi. Tidak ada perubahan kode, database, Auth, `.env`, atau deployment yang dilakukan.

## 1. Kondisi aktual yang ditemukan di kode

### 1.1 AI dan backend

- UI web menggunakan service layer di `src/services/` dan Supabase JS secara langsung. `package.json` tidak menunjukkan server aplikasi terpisah.
- Tidak ditemukan implementasi chat/LLM, pemanggilan provider AI, `supabase.functions.invoke`, maupun source function di `supabase/functions/`.
- Pipeline `ml/` menyiapkan dataset anonim dan prediksi risiko cicilan. Itu bukan AI Assistant yang menjawab pertanyaan pengguna.
- Migration lokal menyiapkan tabel ML dan data operasional. Hal ini tidak membuktikan objek atau fitur tersebut tersedia di Remote.

### 1.2 Login, profil, role, dan onboarding web

- `src/services/supabase.js` membuat Supabase client dari konfigurasi frontend. Tidak ditemukan konfigurasi client khusus OAuth atau callback.
- `src/hooks/useAuth.jsx` saat ini menggunakan `signInWithPassword`, `signUp`, `getSession`, `onAuthStateChange`, dan `signOut`.
- Setelah login, aplikasi mengambil `profiles` berdasarkan ID pengguna Auth. Role yang diterima adalah `platform_admin`, `travel`, atau `jamaah`. Pengguna tanpa profil/role valid tidak diberi akses portal; alur login password secara eksplisit membatalkan sesi jika validasi profil gagal.
- Pendaftaran web mengirim `full_name`, `phone`, dan metadata `role: jamaah`. Metadata dari browser bukan sumber otorisasi.
- Migration lokal `20261205120100_safar_triggers_functions.sql` mendefinisikan trigger `on_auth_user_created` yang membuat/memperbarui `profiles`, menetapkan role tetap `jamaah`, dan tidak mempercayai role dari metadata. Migration lokal tersebut bukan bukti trigger yang sama aktif di Remote.
- `profiles.id` dirancang merujuk ke `auth.users.id`. Data Travel dimuat terpisah untuk role `travel`.
- `src/App.jsx` mengarahkan role ke portal masing-masing. Jamaah yang belum memiliki NIK/paket diarahkan ke `/jamaah/lengkapi-data`.
- `ProtectedRoute` memeriksa sesi dan role untuk route web. Kontrol frontend tidak menggantikan RLS dan authorization database.

### 1.3 Callback dan redirect web

- Tidak ditemukan pemanggilan `signInWithOAuth`, `redirectTo`, route `/auth/callback`, atau handler callback khusus.
- `Login.jsx` menyimpan tujuan asal pada `location.state` untuk navigasi setelah password login. Redirect OAuth melakukan navigasi keluar/masuk halaman; state router tersebut tidak otomatis bertahan. Tujuan setelah OAuth perlu dirancang secara eksplisit dan divalidasi sebagai path internal yang aman.
- `vercel.json` mengarahkan semua path ke `index.html` sebagai fallback SPA. Itu bukan konfigurasi Supabase Redirect URL dan tidak menetapkan perilaku callback Auth.
- Site URL, redirect allowlist, provider, dan callback Supabase Remote tidak terlihat dalam source. Nilainya tidak diperiksa.

### 1.4 Login Flutter

- `mobile/lib/auth/auth_controller.dart` saat ini hanya mengimplementasikan login email/password, pemulihan sesi, listener Auth, pengambilan profil, dan logout.
- Role tetap berasal dari `profiles`; hanya tiga role SAFAR yang diterima. Jika profil/role tak valid, UI memblokir akses.
- `mobile/pubspec.yaml` memuat `supabase_flutter`, tetapi tidak memuat dependency `google_sign_in`.
- `mobile/android/app/src/main/AndroidManifest.xml` yang diperiksa hanya memiliki intent filter launcher; tidak tampak deep-link OAuth SAFAR.
- Tidak ditemukan file iOS `Info.plist` pada path aplikasi yang diperiksa. Dokumentasi mobile menyebut aplikasi Android; dukungan iOS belum dapat diasumsikan.
- Implementasi OAuth Flutter membutuhkan alur browser/deep link atau pilihan integrasi native yang ditentukan lebih dahulu, beserta konfigurasi platform. Saat ini konfigurasi tersebut belum ada di repository.

### 1.5 Profil pengguna baru dan pengguna lama

- Migration lokal memetakan baris profil melalui ID Auth dan trigger signup menetapkan role awal `jamaah`. `full_name` memiliki fallback; nomor telepon tidak diperoleh otomatis dari Google dan perlu dikumpulkan melalui onboarding yang sesuai.
- Akun yang sudah terdaftar harus tetap memakai UUID Auth/profil yang sama jika identitas Google ditautkan. Tidak boleh membuat profil baru berdasarkan email saja atau mempercayai metadata Google untuk menetapkan role.
- Pengguna Auth yang tidak memiliki profil saat ini ditolak oleh guard. Untuk OAuth, penanganan ini perlu tetap fail-closed. Web auth listener dapat menerima sesi lebih dahulu lalu gagal memuat profil; pastikan sesi invalid ditangani konsisten tanpa memberi akses dan pengguna memperoleh pesan/pemulihan yang tepat.
- Perilaku penggabungan akun dengan email sama bergantung pada konfigurasi dan perilaku Supabase Auth/provider. Hal tersebut belum diverifikasi dan harus diuji di proyek staging sebelum kebijakan linking ditetapkan.

## 2. Fitur yang belum tersedia

1. AI Assistant/chat UI dan endpoint server-side untuk model AI.
2. Kebijakan data apa yang boleh dipakai AI per role, prompt/instruction SAFAR, rate limit, kuota, dan retensi percakapan.
3. Supabase Edge Function/backend yang menjadi perantara AI.
4. Google OAuth di web maupun Flutter.
5. OAuth callback/redirect khusus, pemulihan redirect gagal/dibatalkan, serta deep link Android.
6. Proses aman untuk menghubungkan identitas Google dengan akun email/password lama.
7. Bukti konfigurasi aktual Google Provider, Supabase Site URL/Redirect URLs, dan daftar callback deployment.
8. Uji OAuth/AI pada staging dan validasi akses lintas tenant.

## 3. Rekomendasi arsitektur

### 3.1 AI Assistant

**Rekomendasi awal:** web client → Supabase Edge Function (atau backend server-side setara yang disetujui) → penyedia AI yang kelak dipilih. Jangan menghubungkan browser atau aplikasi Flutter langsung ke provider dengan API key.

Alur yang disarankan:

1. UI mengirim pertanyaan dan access token sesi melalui request server-side.
2. Function memvalidasi JWT, mengambil `auth.uid()`, lalu membaca `profiles.role` dari sumber tepercaya. Jangan mempercayai `role`, `travel_id`, atau record Jamaah yang dikirim client.
3. Function memilih konteks minimum berdasarkan role:
   - Jamaah: status dokumen, pembayaran/tagihan, dan jadwal miliknya sendiri.
   - Travel: agregat tenant sendiri; detail record hanya jika perlu dan hanya untuk Jamaah di Travel tersebut.
   - Platform Admin: statistik agregat yang memang boleh dilihat role tersebut.
4. Query memakai access token pengguna agar RLS tetap berlaku. Hindari service-role key; bila suatu kebutuhan benar-benar menuntut hak istimewa, pisahkan, batasi ketat, dan lakukan review keamanan tersendiri.
5. Function menghapus/menyamarkan PII yang tidak diperlukan, lalu mengirim pertanyaan beserta konteks minimum ke provider melalui secret server-side.
6. Function mengembalikan teks jawaban saja. Versi awal bersifat read-only: tidak ada tool untuk mengubah pembayaran, memverifikasi dokumen, menghapus data, atau menjalankan RPC administratif.

Batasi sumber jawaban aplikasi ke FAQ/panduan yang disetujui. Konteks data harus berasal dari query terotorisasi, bukan instruksi pengguna. Perlakukan teks pengguna dan hasil retrieval sebagai input tak tepercaya untuk mengurangi prompt injection. Jangan mengirim NIK, nomor telepon, alamat, isi dokumen, bukti transfer, kredensial, atau seluruh row database ke model.

Mulai dari web untuk mengurangi permukaan implementasi; Flutter dapat memakai endpoint yang sama setelah otorisasi dan alur UI tervalidasi. Jika riwayat chat tidak diperlukan, jangan simpan percakapan di database. Jika kelak diperlukan, tetapkan retensi, consent, penghapusan, RLS dan migrasi terpisah.

### 3.2 Google Login

- Pertahankan email/password. Tambahkan opsi Google sebagai jalur Auth kedua, bukan sebagai sumber role.
- Setelah Supabase mengembalikan sesi, gunakan alur pemuatan profil tepercaya yang sudah ada. Route hanya diberikan jika row `profiles` ditemukan dan role-nya valid.
- Akun baru publik boleh memperoleh role Jamaah melalui trigger server-side yang sudah dirancang lokal, jika trigger Remote benar-benar terverifikasi. Jangan menerima `platform_admin`/`travel` dari Google metadata atau parameter URL.
- Akun lama harus dipertahankan pada `auth.users.id` dan row `profiles` yang sama. Tentukan account linking melalui mekanisme resmi Supabase setelah diuji; jangan melakukan merge hanya karena string email sama.
- Redirect akhir web dan mobile harus menggunakan URL yang telah di-allowlist. Validasi return path sebagai path internal; jangan menerima URL arbitrary dari query string.
- Web dan Android memerlukan alur redirect berbeda. Untuk Android, sepakati custom scheme/app link dan handler callback sebelum mengaktifkan tombol.

## 4. File yang kemungkinan perlu dibuat atau diubah

Daftar ini adalah perkiraan untuk tahap implementasi mendatang, bukan perubahan yang dilakukan pada audit.

| Area | Kandidat file | Kemungkinan perubahan |
|---|---|---|
| AI web UI | `src/components/assistant/AssistantPanel.jsx` atau komponen setara baru | Panel chat, loading/error, batas karakter, penjelasan bahwa jawaban bukan tindakan administratif. |
| AI service | `src/services/assistantService.js` | Memanggil Edge Function memakai sesi pengguna; tidak memuat provider key. |
| Integrasi layout | `src/components/Layout.jsx` | Menampilkan assistant pada portal yang diputuskan; jangan menambahkannya ke halaman publik tanpa kebutuhan. |
| AI server | `supabase/functions/safar-assistant/index.ts` (baru) | Validasi JWT/role, query konteks berbatas RLS, redaksi PII, rate limit, pemanggilan provider melalui secret. Belum ada fungsi seperti ini di repository. |
| AI tests | `tests/assistantService.test.js` dan pengujian function yang sesuai (baru) | Validasi input, konteks per role, penolakan akses tenant lain, dan perilaku provider gagal. |
| Web Auth | `src/hooks/useAuth.jsx`, `src/pages/Login.jsx` | Tambah metode Google dan pengelolaan loading/error/callback tanpa mengubah kontrak password login. |
| Daftar Google (opsional) | `src/pages/Register.jsx` | Hanya jika produk memang ingin Google sebagai metode pendaftaran; tetap role Jamaah dan onboarding. |
| Callback web (jika diperlukan) | `src/App.jsx` dan route/komponen callback baru | Menangani hasil Auth, error/cancel, pemuatan profil, dan tujuan berdasarkan role. Bisa juga kembali ke root jika alur SDK tervalidasi. |
| Supabase web client | `src/services/supabase.js` | Ubah hanya bila opsi Auth redirect/session eksplisit memang diperlukan dan setelah dipastikan kompatibel. |
| Flutter Auth/UI | `mobile/lib/auth/auth_controller.dart`, `mobile/lib/pages/login_page.dart` | Tambah OAuth, callback handling, validasi profil, dan pesan gagal/cancel. |
| Flutter Android | `mobile/android/app/src/main/AndroidManifest.xml`, kemungkinan konfigurasi Gradle/resource | Registrasi deep link/intent filter sesuai URI final; jangan menyalin secret ke aplikasi. |
| Dependency Flutter | `mobile/pubspec.yaml` | Hanya jika metode OAuth terpilih memerlukan plugin tambahan. |
| Test Auth | test web dan `mobile/test/` yang sudah ada atau file baru | Uji sesi, role, existing/new user, cancel, callback dan tidak ada sesi/profile duplikat. |

Kemungkinan belum perlu migration database untuk AI read-only tanpa riwayat percakapan. Google Login juga tidak dengan sendirinya membutuhkan tabel baru bila `profiles` dan trigger saat signup bekerja. Kebutuhan aktual hanya boleh ditentukan setelah skema Remote diverifikasi; migration tidak termasuk tahap ini.

## 5. Risiko keamanan dan kompatibilitas

| Risiko | Dampak | Kontrol yang direkomendasikan |
|---|---|---|
| API key AI berada di bundle `VITE_`/APK | Key dapat diekstrak dan dipakai pihak lain | Hanya simpan secret di Edge Function/backend; audit bundle dan konfigurasi deployment sebelum rilis. |
| Function memakai service-role untuk query umum | Bisa melewati RLS dan memperluas akses tenant | Gunakan JWT pengguna dan RLS; konteks dibentuk server-side dari UID/role. |
| Seluruh profil/dokumen/pembayaran dikirim ke AI | PII/keuangan bocor, retensi provider tak terkendali | Allowlist field minimum, redaksi, consent, kebijakan retensi dan kontrak pemrosesan data. |
| Client mengirim `role`, `travel_id`, atau jamaah ID sembarang | Manipulasi konteks dan akses lintas tenant | Derive identitas dari token, validasi role dan query dengan RLS. |
| Prompt injection atau AI menghasilkan instruksi palsu | Jawaban berbahaya/menyesatkan atau upaya mengambil data | Assistant read-only, sumber terbatas, output disanitasi, jangan eksekusi hasil model sebagai SQL/RPC. |
| Permintaan AI tanpa kuota | Tagihan tak terduga atau denial of service | Rate limit per UID/IP, batas input/output/token, timeout, concurrency limit, monitoring dan batas anggaran. |
| Google email sama dianggap cukup untuk merge | Pengambilalihan/duplikasi akun atau role salah | Uji verified-email/linking behavior; lakukan linking hanya melalui alur autentikasi resmi dan identitas UID yang sama. |
| Profil Auth tidak ada atau gagal dibuat | Sesi tercipta tetapi aplikasi menolak akses; onboarding buntu | Fail closed, tampilkan alur dukungan/provisioning; uji trigger Remote; jangan membuat role client-side. |
| Callback tidak di-allowlist atau salah target | Login gagal, redirect salah, sesi tidak diproses | Allowlist minimal per environment dan uji web/Android terpisah. |
| State redirect hilang saat OAuth | Pengguna kembali ke halaman yang tidak diharapkan | Simpan return path internal sementara dengan validasi; fallback ke dashboard role. |
| Google OAuth mengganggu password/demo mode | Regresi login yang sudah berjalan | Pertahankan jalur lama, test regresi password, pastikan demo hanya dev dan bukan Auth Google. |
| Auth/RLS Remote berbeda dari migration lokal | Profil, tenant atau Storage berperilaku tidak sesuai | Cocokkan konfigurasi Remote dan uji staging; migration lokal bukan bukti state Remote. |
| AI dipakai untuk keputusan administratif | Perubahan status/pembayaran tanpa kontrol sah | Tidak menyediakan mutasi pada MVP; aksi masa depan memerlukan konfirmasi manusia, authorization khusus dan audit trail. |

## 6. Tahapan implementasi dan estimasi

Estimasi kasar untuk satu developer berpengalaman; belum termasuk waktu review bisnis, persetujuan privasi, konfigurasi manual, antrean persetujuan Google, atau penyelesaian masalah Remote.

| Tahap | Hasil | Estimasi |
|---|---|---:|
| 0. Validasi prasyarat | Pastikan Auth trigger, profiles, role, RLS, project/environment dan ownership data pada staging; tetapkan linking/redirect policy. | 0.5–2 hari |
| 1. Threat model AI dan desain konteks | Daftar pertanyaan, field minimum per role, consent/retensi, rate limit, biaya/budget, skenario abuse. | 1–2 hari |
| 2. AI web MVP read-only | UI dan Edge Function, validasi JWT/role, query kontekstual berbatas, redaksi, batas token dan logging aman. | 3–6 hari |
| 3. Uji AI dan review privasi | Mock provider, pengujian RLS/tenant, prompt injection, timeout, kuota dan redaksi. | 1–3 hari |
| 4. Google Login web | Tombol/flow OAuth, callback, existing/new account handling, profil dan redirect role. | 1–3 hari |
| 5. Google Login Flutter Android | Alur browser/deep link, konfigurasi native, sesi Auth, role/profile recovery. | 2–5 hari |
| 6. Uji regresi dan hardening | Email/password, onboarding, role, RLS, Storage, pembayaran/notifikasi, error/cancel dan observabilitas. | 2–4 hari |

Rentang ini tidak menjamin fitur berhasil sebelum konfigurasi provider, callback, dan Remote tervalidasi. Implementasi dapat dipecah rilis: Google web dahulu; AI web read-only sesudah kajian privasi; Flutter setelah flow Android disepakati.

### Biaya dan batas penggunaan AI

Provider belum dipilih, sehingga estimasi harga uang belum dapat dihitung. Sebelum memilih, bandingkan biaya input/output token, konteks panjang, streaming, embedding/retrieval bila dipakai, biaya function invocation/egress, retensi dan lokasi pemrosesan data.

Tetapkan sejak awal: panjang maksimum pertanyaan, ukuran konteks, output maksimum, permintaan per pengguna/jam, kuota harian/bulanan, timeout/retry, budget alert dan fail-closed saat kuota habis. Hindari mengirim riwayat chat panjang di setiap turn. Log hanya metrik operasional minimum dan jangan mencatat PII/prompt sensitif tanpa dasar serta kebijakan retensi yang disetujui.

## 7. Rencana pengujian

### 7.1 Google Login dan regresi Auth

| Skenario | Hasil yang diharapkan |
|---|---|
| Login email/password yang valid | Tetap berfungsi seperti saat ini dan menuju portal sesuai role profil. |
| Login email/password tidak valid/email belum dikonfirmasi | Error tetap ditampilkan; tidak ada akses portal. |
| Google Login pengguna lama yang sudah memiliki profil | Memakai UID/profile yang sama, mempertahankan role database dan data tenant; tidak membuat row ganda. |
| Pengguna Google baru | Auth user dibuat; bila trigger/provisioning sah aktif, profil baru hanya role `jamaah`; masuk ke onboarding Jamaah. |
| Email Google sama dengan akun email/password | Uji kebijakan linking aktual; tidak membuat akun/profil kedua; jangan memberikan akses tanpa bukti kepemilikan dan flow yang disetujui. |
| Auth user tanpa `profiles` | Tidak mendapat portal atau role default dari frontend; sesi invalid ditangani secara konsisten, dengan pesan dan recovery. |
| Profil dengan role `platform_admin`, `travel`, `jamaah` | Tiap role menuju route yang tepat; Google metadata tidak mengubah role. |
| Role kosong/tidak dikenal | Akses ditolak; tidak ada fallback menjadi Jamaah. |
| Redirect sukses web | Kembali ke origin yang diizinkan, sesi terbaca, profil divalidasi, lalu dashboard role. |
| Redirect dibatalkan/provider menolak/network error | Pesan yang dapat dipahami, tidak ada loop redirect atau akses parsial; login password tetap tersedia. |
| Return path berbahaya/external | Ditolak; hanya path internal yang diizinkan. |
| Akses path portal role lain | Guard frontend menolak; database/RLS juga menolak query tanpa hak. |
| Android OAuth success/cancel/app cold-start | Deep link membuka SAFAR, sesi diproses satu kali, profil/role benar, dan tidak ada state hilang. |
| Google callback ulang/refresh | Tidak membuat profil atau sesi aplikasi ganda; state tetap konsisten. |

### 7.2 AI Assistant

- FAQ umum yang disetujui dapat dijawab tanpa query data pengguna.
- Jamaah hanya mendapat status dokumen/tagihan/jadwal miliknya; uji ID Jamaah lain dan prompt yang meminta NIK, telepon, dokumen, bukti pembayaran.
- Travel A tidak dapat meminta atau menerima data Travel B, meskipun pertanyaan menyertakan ID tenant lain.
- Platform Admin hanya menerima ringkasan yang diizinkan; jangan sertakan data pribadi yang tidak diperlukan.
- Function menolak request tanpa/ber-token invalid, role invalid, context field yang dikirim client, dan input berukuran berlebihan.
- Prompt injection tidak dapat membuat function mengambil data tambahan, membuka file privat, atau menjalankan mutasi.
- Assistant tidak dapat membuat/mengubah/menghapus pembayaran, memverifikasi dokumen, mengubah role, atau memanggil RPC mutasi.
- Provider timeout/error, kuota habis, rate limit, dan respons malformed ditangani tanpa membocorkan konteks atau secret.
- Uji apakah log/telemetry berisi prompt/PII; pastikan data yang tidak disetujui tidak tersimpan.
- Uji penggunaan token/biaya batas atas pada skenario normal dan abuse.

### 7.3 Uji regresi fitur SAFAR

Setelah perubahan Auth/AI, jalankan pengujian web, Flutter, serta uji staging: onboarding Jamaah, profil, dokumen/Storage, pembayaran/cicilan, notifikasi, role Platform Admin/Travel/Jamaah, dan isolasi tenant. Jangan memakai data produksi untuk pengujian negatif atau uji AI.

## 8. Konfigurasi manual yang diperlukan setelah persetujuan

Tidak ada konfigurasi berikut yang dilakukan dalam audit.

### Supabase Auth

- Aktifkan Google Provider pada proyek yang benar setelah keputusan implementasi.
- Masukkan OAuth client ID dan client secret di pengaturan provider Supabase melalui saluran aman; jangan masukkan ke source, `.env` frontend, atau laporan.
- Verifikasi callback provider Supabase yang ditampilkan Dashboard dan daftarkan URI tersebut sebagai Authorized Redirect URI pada Google Cloud.
- Tetapkan Site URL serta Additional Redirect URLs minimal untuk domain web produksi, domain staging, localhost pengembangan, dan URI deep-link Android yang dipilih.
- Verifikasi trigger Auth→profiles dan aturan role pada Remote secara terpisah sebelum mengizinkan signup Google.
- Tentukan kebijakan account linking, email confirmation, trusted/verified email, dan penanganan akun lama setelah review keamanan.

### Google Cloud

- Siapkan OAuth consent screen, branding, daftar domain, scope minimum (`openid`, `email`, `profile`), status testing/production, dan Authorized Redirect URI Supabase.
- Untuk implementasi Android native, konfirmasi package/application ID dan fingerprint signing yang sesuai. Jika memakai browser OAuth dengan deep link, pastikan konfigurasi client/redirect sesuai metode terpilih.
- Lindungi client secret; gunakan client ID sesuai platform dan jangan menganggap client ID sebagai otorisasi role.

### Flutter Android

- Tentukan custom scheme/app link final dan URI yang diteruskan ke Supabase Auth.
- Tambahkan intent filter/deep-link handling setelah URI dan metode callback dipilih.
- Uji debug dan release signing, cold start, browser chooser, cancel, serta pembukaan aplikasi yang sudah berjalan.
- Jika iOS menjadi target, audit dan siapkan konfigurasi iOS terpisah; repository yang diperiksa belum menunjukkan konfigurasi iOS.

### AI server-side

- Pilih provider hanya setelah evaluasi kualitas, privasi, lokasi pemrosesan, retensi, harga, dan batas penggunaan.
- Simpan provider key sebagai secret pada runtime server/Edge Function melalui mekanisme secret yang didukung; jangan pernah memakai prefix `VITE_`.
- Tetapkan JWT verification, rate limiting, batas ukuran input/output, budget alert, logging minim data, dan kebijakan retensi sebelum endpoint dapat diakses.

## Kesimpulan

Kondisi kode menunjukkan fondasi autentikasi berbasis Supabase dan role `profiles` yang dapat dipertahankan, tetapi Google OAuth belum tersedia dan callback platform belum dikonfigurasi dalam repository. AI Assistant juga belum ada; pipeline ML yang sudah ditemukan memiliki tujuan berbeda. Langkah aman berikutnya adalah verifikasi staging atas Auth trigger/profil/RLS, menyepakati account linking dan redirect, serta menyelesaikan threat model dan kebijakan data AI. Implementasi baru sebaiknya dilakukan bertahap setelah prasyarat tersebut disetujui.

**Audit ini membaca repository pada 8 Desember 2026 dan membuat rencana. Implementasi SAFAR AI dan Google Login web yang menyusul didokumentasikan pada bagian 6.**

## Keputusan Desain Final: SAFAR AI

**Nama produk:** SAFAR AI  
**Jenis:** AI Assistant terintegrasi dalam aplikasi SAFAR.  
**Cakupan:** Platform Admin, Travel, dan Jamaah.

### 1. Sasaran pengguna

SAFAR AI membantu ketiga role sesuai kewenangan masing-masing.

- Jamaah: memahami dokumen, status pembayaran, cicilan, jadwal, dan informasi perjalanan.
- Travel: membantu memahami dan mengelola informasi operasional jamaah, dokumen, pembayaran, paket, dan jadwal.
- Platform Admin: membantu memahami ringkasan operasional, informasi Travel, dan kondisi sistem.

### 2. Prinsip akses

- Identitas dan role ditentukan dari sesi Auth dan profil database yang tepercaya.
- Data Travel dibatasi pada tenant yang berwenang.
- Data Jamaah dibatasi pada pemiliknya atau kewenangan operasional yang sah.
- Platform Admin hanya memperoleh data sesuai kebijakan akses Platform Admin.
- AI tidak boleh memperluas hak akses pengguna.
- Pertanyaan pengguna tidak boleh menjadi dasar pemberian akses data.

### 3. Arsitektur awal

Frontend web SAFAR → Supabase Edge Function → validasi JWT dan role → pengambilan konteks minimum berdasarkan RLS → penyedia AI.

Flutter dapat menggunakan endpoint yang sama setelah implementasi web tervalidasi.

### 4. Batasan MVP

SAFAR AI pada tahap pertama bersifat read-only.

SAFAR AI boleh:
- Menjawab FAQ dan panduan aplikasi.
- Menjelaskan informasi operasional yang boleh diakses pengguna.
- Membantu memahami status dokumen dan pembayaran.
- Menyajikan ringkasan berdasarkan data yang telah diotorisasi.

SAFAR AI tidak boleh:
- Mengubah atau memverifikasi pembayaran.
- Menyetujui atau menolak dokumen.
- Mengubah role atau hak akses.
- Menghapus atau mengubah data operasional.
- Menjalankan tindakan administratif tanpa otorisasi khusus.

### 5. Privasi dan keamanan

- API key hanya berada di server-side secret.
- Hindari pengiriman NIK, nomor telepon, dokumen, dan bukti transfer ke provider AI.
- Terapkan rate limit, batas token, timeout, dan monitoring biaya.
- Gunakan query terotorisasi dan konteks minimum.
- Riwayat percakapan belum disimpan pada MVP.
- Pengujian harus mencakup isolasi tenant dan upaya prompt injection.

### 6. Status implementasi

Implementasi MVP SAFAR AI sudah diterapkan pada 16 Desember 2026:

- **Web**: service `src/services/assistantService.js` + panel `src/components/assistant/AssistantPanel.jsx`, aktif untuk role `jamaah`, `travel`, dan `platform_admin`.
- **Android**: `mobile/lib/data/repositories/assistant_repository.dart` + halaman `mobile/lib/pages/assistant_page.dart`, memakai Edge Function yang sama melalui sesi Supabase pengguna. Role `kemenhaj_verifier` sengaja tidak didukung di mobile dan mendapat pesan bahwa portal verifikator hanya tersedia di web.
- **Edge Function**: `supabase/functions/safar-assistant/index.ts` — validasi JWT, pengecekan role, batas input 1.000 karakter, rate limit 10 permintaan/menit per pengguna, timeout provider 20 detik, dan tanpa akses `service_role`.
- **Database**: migration `supabase/migrations/20261216100000_assistant_context.sql` menambahkan RPC `public.get_assistant_context()` yang hanya dapat dipanggil `authenticated`. RPC mengembalikan agregat/ringkasan role-scoped tanpa nama, NIK, paspor, telepon, alamat, email, path dokumen, bukti transfer, atau nomor rekening.
- **Mode provider**: bila secret `AI_API_KEY`/`OPENAI_API_KEY` tersedia, function memakai provider OpenAI-compatible (`AI_BASE_URL`, `AI_MODEL`). Tanpa secret, function memakai FAQ/panduan lokal deterministik dengan `mode: "rules"`.
- **Konfigurasi secret** (server-side, jangan commit):
  ```powershell
  .\node_modules\.bin\supabase.cmd secrets set AI_API_KEY=<provider-key> AI_BASE_URL=https://api.openai.com/v1 AI_MODEL=gpt-4o-mini
  ```
- **Deploy function**:
  ```powershell
  .\node_modules\.bin\supabase.cmd functions deploy safar-assistant --use-api --yes
  ```

Verifikator Kemenhaj/Kemenag tetap di luar cakupan SAFAR AI pada MVP; RPC memiliki cabang konteks legal verifikator untuk pengembangan berikutnya, tetapi Edge Function menolak role tersebut sampai kebijakan privasi dan UX-nya disetujui.
