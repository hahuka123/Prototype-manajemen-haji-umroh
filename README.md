# 🕋 SAFAR — Platform Direktori, Marketplace Multi-Tenant, dan Manajemen Perjalanan Haji Khusus & Umrah Terverifikasi

**SAFAR** adalah platform digital berbasis web yang menghubungkan calon **Jamaah** dengan **Mitra Travel** terverifikasi, sekaligus menyediakan sistem manajemen operasional terpadu untuk pengelolaan paket perjalanan, kuota, jadwal, dokumen persyaratan, pembayaran (penuh/cicilan), dan pengawasan oleh **Admin Platform**.

- **Repository GitHub**: https://github.com/hahuka123/Prototype-manajemen-haji-umroh.git
- **Deployment Web**: https://safar-hajj.vercel.app
- **Teknologi Utama**: React `19.2`, Vite `8.3`, JavaScript (ESModules), Vanilla CSS, Supabase (PostgreSQL, Authentication, Storage, Row Level Security, RPC, Edge Functions), Vercel, dan Python (`ml/` pipeline Machine Learning).
- **Aplikasi Android**: Flutter di direktori [`mobile/`](./mobile/), sebagai aplikasi pelengkap yang memakai proyek Supabase SAFAR yang sama.
- **Unduh APK Android**: [safar-android.apk](/downloads/safar-android.apk) (release build, memakai proyek Supabase SAFAR).

> [!NOTE]
> Aplikasi Android Flutter tersedia pada [`mobile/`](./mobile/) dan dapat diunduh sebagai APK release pada tautan di atas. APK dibangun dengan `--dart-define` proyek Supabase SAFAR aktif, ditandatangani dengan debug key untuk kebutuhan prototipe, dan mencakup role `jamaah`, `travel`, `platform_admin`, serta SAFAR AI. Role verifikator tetap khusus web. Jamaah dapat mendaftar akun baru dari aplikasi, mengajukan booking paket, mengedit profil, mengajukan transfer cicilan bertermin (memilih jadwal termin, kuota efektif, dan bank), mengunggah/mengganti serta membuka dokumen pada semua status (maks. 5 MB), dan menjelajahi marketplace Travel terverifikasi (daftar Travel terverifikasi, lalu masuk ke katalog paket Travel tersebut) dengan pencarian langsung dari aplikasi Android; Travel dapat mengelola paket, jadwal, data jamaah, **termin cicilan** (tambah/edit/hapus dengan batas alokasi dan perlindungan transaksi aktif), mencatat pembayaran tunai (cash), melihat riwayat transaksi keuangan, serta mengelola Profil & Verifikasi Travel (logo, dokumen legalitas, izin PPIU/PIHK); Platform Admin dapat memoderasi publikasi paket, melihat direktori Akun Travel beserta daftar jamaah hanya-baca, membuka **detail Travel lengkap** (logo, izin PPIU/PIHK, deskripsi, pemilik, dokumen legalitas via signed URL), dan menangguhkan Travel terverifikasi dengan alasan wajib.

---

## Daftar Isi

- [Tentang SAFAR](#tentang-safar)
- [Fitur Utama](#fitur-utama)
- [Jenis Pengguna dan Hak Akses](#jenis-pengguna-dan-hak-akses)
- [Cara Instalasi Aplikasi Web](#cara-instalasi-aplikasi-web)
- [Tata Cara Login SAFAR](#tata-cara-login-safar)
- [Preview Mode Admin Platform (Development Only)](#preview-mode-admin-platform-development-only)
- [Struktur Proyek](#struktur-proyek)
- [Aplikasi Android (APK)](#aplikasi-android-apk)
- [Machine Learning dan AI](#machine-learning-dan-ai)
- [Keamanan](#keamanan)
- [Status Pengembangan](#status-pengembangan)
- [Kontributor dan Identitas Proyek](#kontributor-dan-identitas-proyek)

---

## Tentang SAFAR

SAFAR dirancang untuk menjawab kebutuhan transparansi dan tata kelola biro perjalanan Haji Khusus dan Umrah secara terpusat dalam arsitektur **multi-tenant**:

1. **Menghubungkan Jamaah & Biro Terverifikasi**: Calon jamaah memilih paket dari biro perjalanan yang telah melalui verifikasi legalitas (PPIU/PIHK) oleh Admin Platform.
2. **Operasional Biro Terisolasi**: Setiap Mitra Travel mengelola paket, kuota, jadwal, data jamaah, verifikasi dokumen, dan pembayaran milik biro masing-masing tanpa dapat mengakses data Travel lain.
3. **Pengawasan Platform**: Admin Platform mengawasi pendaftaran Travel, meninjau dokumen legalitas privat, serta memoderasi publikasi paket di platform.

---

## Fitur Utama

| Modul | Status | Ringkasan Implementasi |
| :--- | :--- | :--- |
| **Verifikasi Legalitas Travel (PPIU/PIHK)** | Aktif (UI + Service + SQL) | Pengajuan profil & dokumen legalitas oleh Travel (`/travel/profil-verifikasi`) serta tinjauan Approve / Reject / Suspend oleh Admin Platform (`/platform/travel/:id`). |
| **Manajemen Profil Mitra Travel** | Aktif (UI + Service + SQL) | Pengisian profil biro, upload logo (`travel-logos`), upload dokumen legalitas privat (`travel-assets`), dan pantau status (`draft`, `pending`, `verified`, `rejected`, `suspended`). |
| **Manajemen Paket, Kuota, & Jadwal** | Aktif (UI + Service + SQL) | CRUD paket perjalanan dengan kontrol publikasi (`is_published`), kalkulasi sisa kuota real-time, dan agenda jadwal per paket (`/travel/paket`, `/travel/jadwal`). |
| **Manajemen Jamaah & Onboarding** | Aktif (UI + Service + SQL) | Registrasi akun jamaah, pelengkapan data & pemilihan paket terpublikasi (`/jamaah/lengkapi-data`), serta pengelolaan data jamaah oleh Travel (`/travel/jamaah`). |
| **Manajemen & Verifikasi Dokumen** | Aktif (UI + Service + SQL) | Upload 6 berkas wajib (`ktp`, `kk`, `passport`, `foto`, `buku-nikah`, `kesehatan`) ke bucket privat `documents` dan verifikasi status (`Menunggu Verifikasi`, `Lengkap`, `Ditolak`). |
| **Pembayaran Penuh & Cicilan** | Aktif (UI + Service + SQL) | Pengajuan transfer bank oleh Jamaah (`payment-proofs`), verifikasi/penolakan transfer oleh Travel, pencatatan pembayaran tunai, dan jadwal termin cicilan (`installment_terms`). |
| **Notifikasi In-App** | Aktif (UI + Service + SQL) | Notifikasi persisten otomatis melalui trigger PostgreSQL (scoped per Travel & Jamaah) dengan penandaan dibaca aman via RPC. |
| **Dashboard Admin Platform** | Aktif (Dashboard & Travel) | Statistik platform (`getPlatformStats`), daftar & filter Travel, serta verifikasi detail Travel. Modul UI `/platform/paket` & `/platform/pengguna` masih placeholder (service sudah tersedia). |
| **Direktori Travel & Katalog Publik** | Backend & Service Siap | 4 RPC publik aman tanpa PII (`get_public_travels`, `get_public_packages`, `get_public_package_schedules`, `get_public_packages_registered_counts`) dan method di `packageService.js` sudah tersedia; halaman UI publik terpisah belum dibuat. |
| **SAFAR AI (read-only)** | Aktif (Web + Android) | Panel asisten pada portal Jamaah, Travel, dan Platform Admin. Klien hanya mengirim pertanyaan; Edge Function `safar-assistant` memvalidasi JWT, mengambil konteks minimum via RPC `get_assistant_context()` (role/tenant-scoped, tanpa PII), lalu memakai provider AI server-side atau panduan lokal deterministik bila secret provider belum diatur. Tidak ada aksi mutasi dan tidak ada riwayat percakapan. |
| **Machine Learning Prediksi Cicilan** | Pipeline & Viewer Siap | Pipeline Python (`ml/`) untuk prediksi risiko keterlambatan cicilan (Logistic Regression) dan tampilan hasil di Dashboard Travel (`mlService.js`), menunggu dataset riil untuk pelatihan aktif. |

---

## Jenis Pengguna dan Hak Akses

SAFAR menggunakan empat nilai role resmi pada tabel `public.profiles` (`user_role` enum):

| Role (`profiles.role`) | Peran | Prefix Rute | Batas Akses & Isolasi Data |
| :--- | :--- | :--- | :--- |
| **`platform_admin`** | Admin Platform | `/platform/*` | Mengelola akun Travel, memantau jumlah jamaah agregat, memoderasi status publikasi paket, dan menangguhkan Travel terverifikasi dengan alasan wajib. Platform Admin **tidak** memberikan status `verified` atau memutuskan izin. |
| **`travel`** | Mitra Travel | `/travel/*` | Mengelola profil Travel miliknya sendiri (`owner_profile_id = auth.uid()`), mengajukan izin PPIU/PIHK, membuat paket & jadwal miliknya, mengelola data jamaah, dokumen, pembayaran, dan termin cicilan **khusus pada tenant miliknya** (tidak dapat mengakses data Travel lain). |
| **`kemenhaj_verifier`** | Verifikator Kemenhaj/Kemenag | `/verifier/*` | Meninjau antrean izin PPIU/PIHK, melihat riwayat legalitas Travel, menyetujui/menolak izin, dan menangguhkan Travel. Tidak dapat mengakses PII jamaah, order, dokumen jamaah, atau pembayaran. |
| **`jamaah`** | Jamaah | `/jamaah/*` | Melihat Travel terverifikasi dan paket terpublikasi, membuat booking request, melengkapi data diri dan dokumen, mengunggah bukti transfer manual, serta melihat tagihan dan jadwal paketnya. |

---

## Cara Instalasi Aplikasi Web

Prasyarat: **Node.js** versi `18.x` atau lebih baru dan proyek **Supabase** aktif.

1. **Clone repository**:
   ```bash
   git clone https://github.com/hahuka123/Prototype-manajemen-haji-umroh.git
   ```
2. **Masuk ke folder proyek**:
   ```bash
   cd Prototype-manajemen-haji-umroh
   ```
3. **Instal dependensi**:
   ```bash
   npm install
   ```
4. **Siapkan file environment** berdasarkan `.env.example`:
   ```bash
   cp .env.example .env
   ```
   Sesuaikan variabel berikut pada file `.env` (jangan pernah memasukkan kredensial ke Git):
   - `VITE_SUPABASE_URL`: URL proyek Supabase Anda.
   - `VITE_SUPABASE_ANON_KEY`: Anon public key proyek Supabase Anda.
   - `VITE_ALLOW_DEMO_MODE`: Isi `true` hanya untuk simulasi UI lokal, atau `false` di lingkungan produksi.
5. **Jalankan server development**:
   ```bash
   npm run dev
   ```
6. **Buka aplikasi di browser**:
   Akses `http://localhost:5173` melalui browser.

---

## Tata Cara Login SAFAR

Aplikasi SAFAR web dan Android menggunakan autentikasi **Google OAuth** serta email/kata sandi melalui **Supabase Auth** (`/login`). Login Google tidak diwajibkan dan tidak meminta NIK. Role tetap dibaca dari `public.profiles`, bukan dari metadata Google.

> [!NOTE]
> Akun yang dibuat melalui **Masuk dengan Google** tidak memiliki kata sandi. Gunakan kembali tombol **Masuk dengan Google** pada web maupun Android; login email/kata sandi hanya untuk akun yang mendaftar lewat `/register`.

> [!IMPORTANT]
> Pendaftaran akun baru melalui halaman publik `/register` **selalu** menghasilkan role `jamaah`. Akun `platform_admin`, `travel`, dan `kemenhaj_verifier` tidak dapat dibuat melalui registrasi publik dan harus disediakan melalui provisioning yang sah.

### 1. Login Admin Platform (`platform_admin`)
1. Buka halaman `/login`.
2. Masukkan email dan kata sandi akun `platform_admin` yang telah ditetapkan pada Supabase Auth dan tabel `public.profiles`.
3. Sistem memverifikasi kredensial ke Supabase Auth, lalu memeriksa kolom `role` pada tabel `public.profiles` (bukan dari metadata client).
4. Jika `role === 'platform_admin'`, pengguna diarahkan otomatis ke `/platform/dashboard`.
5. Fitur yang tersedia: Dashboard statistik platform, Daftar & Filter Travel (`/platform/travel`), serta Detail & Verifikasi Travel (`/platform/travel/:id`).

### 2. Login Mitra Travel (`travel`)
1. Buka halaman `/login`.
2. Masukkan email dan kata sandi akun `travel` yang telah diprovision.
3. Setelah `profiles.role === 'travel'` tervalidasi, sistem memuat data biro dari tabel `public.travels` (`owner_profile_id`) dan mengarahkan pengguna ke `/travel/dashboard`.
4. Fitur yang tersedia: Profil & Verifikasi Travel (`/travel/profil-verifikasi`), Paket Perjalanan, Jadwal Keberangkatan, Data Jamaah, Verifikasi Dokumen, Semua Transaksi, Verifikasi Transfer, dan Catat Bayar Cash.

### 3. Login Verifikator Kemenhaj/Kemenag (`kemenhaj_verifier`)
1. Buka halaman `/login` dan masuk dengan akun verifikator yang diprovision.
2. Setelah `profiles.role === 'kemenhaj_verifier'` tervalidasi, pengguna diarahkan ke `/verifier/dashboard`.
3. Fitur: antrean izin PPIU/PIHK, detail dan riwayat legalitas Travel, keputusan approve/reject izin, serta penangguhan Travel. Verifikator tidak menerima data jamaah, order, dokumen jamaah, atau pembayaran.

### 4. Login Jamaah (`jamaah`)
1. Daftar akun baru di `/register` (otomatis ber-role `jamaah`) atau masuk dengan akun `jamaah` yang sudah terdaftar di `/login`.
2. Sistem memverifikasi `profiles.role === 'jamaah'` lalu mengarahkan ke `/jamaah/marketplace`. NIK, paspor, dan alamat baru diminta saat membuat booking request.
3. Fitur yang tersedia: pencarian Travel terverifikasi dan paket, booking request, Profil Pribadi, Dokumen Persyaratan, Rincian Tagihan & Ajukan Transfer Bank, serta Jadwal Agenda Ibadah.

---

## Preview Mode Admin Platform (Development Only)

Untuk meninjau antarmuka Admin Platform secara lokal tanpa membuat akun `platform_admin` di Supabase, tersedia **Preview Mode** khusus lingkungan development.

1. Jalankan dev server lokal:
   ```bash
   npm run dev
   ```
2. Buka salah satu URL berikut di browser:
   - `http://localhost:5173/platform-preview`
   - `http://localhost:5173/platform-preview/dashboard`
   - `http://localhost:5173/platform-preview/travel`
3. Untuk kembali ke halaman login normal, klik tombol **"Kembali ke Aplikasi Normal"** di pojok kanan atas.

**Ketentuan Preview Mode**:
- Menggunakan data simulasi lokal (`src/preview/platformPreviewMock.js`) dengan 5 status Travel (`draft`, `pending`, `verified`, `rejected`, `suspended`).
- Mendukung uji coba dashboard statistik, daftar & filter Travel, detail Travel, serta aksi **Approve**, **Reject** (dengan alasan), dan **Suspend**.
- Seluruh perubahan **hanya tersimpan di memori lokal browser** dan tidak terhubung ke database Supabase.
- **Bukan akun login produksi**, hanya aktif ketika `import.meta.env.DEV === true`, dan otomatis dihapus oleh Vite saat `npm run build` untuk produksi/Vercel.

> [!WARNING]
> Data pada Preview Mode adalah data simulasi lokal. Jangan menganggap status atau perubahan di Preview Mode sebagai data produksi yang tersimpan di Supabase.

---

## Struktur Proyek

```text
Prototype-manajemen-haji-umroh/
├── docs/                           # Dokumentasi PRD, skema DB, dan aturan bisnis awal
├── ml/                             # Pipeline Python Machine Learning (prediksi risiko cicilan)
│   ├── data/raw/                   # Folder input CSV ekspor non-PII
│   ├── tests/                      # Unit test Python (unittest)
│   ├── batch_predict.py
│   ├── dataset_pipeline.py
│   ├── export_predictions_to_supabase.py
│   ├── labeling_rules.py
│   ├── model.py
│   ├── predictor.py
│   ├── run_pipeline.py
│   └── train.py
├── public/                         # Aset statis publik (termasuk downloads/safar-android.apk)
├── mobile/                         # Aplikasi Android Flutter (role jamaah, travel, platform_admin)
├── src/
│   ├── components/                 # Layout, Navbar, Sidebar, ProtectedRoute, Modal, NotificationBell, Badges, assistant/
│   ├── hooks/                      # useAuth.jsx (autentikasi 4 role & konteks Travel)
│   ├── pages/
│   │   ├── admin/                  # Halaman operasional Portal Travel (/travel/*)
│   │   ├── jamaah/                 # Halaman Portal Jamaah (/jamaah/*)
│   │   ├── platform/               # Dashboard, TravelList, TravelDetail, PlatformPreviewShell
│   │   ├── verifier/               # Portal Verifikator Kemenhaj/Kemenag (/verifier/*)
│   │   ├── Login.jsx
│   │   └── Register.jsx
│   ├── preview/                    # platformPreviewMock.js (dev-only)
│   ├── services/                   # travelService, platformService, packageService, jamaahService,
│   │                               # documentService, paymentService, installmentService,
│   │                               # scheduleService, notificationService, mlService, assistantService
│   ├── App.jsx
│   └── main.jsx
├── supabase/
│   ├── functions/safar-assistant/  # Edge Function SAFAR AI (read-only, JWT + RPC context)
│   ├── migrations/                 # Skrip migrasi SQL (fondasi 20261205* s.d. assistant_context)
│   └── staging_foundation.sql
├── tests/                          # Suite unit & integration test JavaScript (node --test)
├── .env.example
├── index.html
├── package.json
├── vercel.json
└── vite.config.js
```

---

## Aplikasi Android (APK)

APK release SAFAR Mobile dapat diunduh langsung dari web:

- **Unduhan**: [`/downloads/safar-android.apk`](/downloads/safar-android.apk) (tautan yang sama tampil di halaman `/login`).
- **Ukuran**: 57.109.672 byte (± 54,5 MB).
- **Versi**: `1.0.0+1` (lihat `mobile/pubspec.yaml`).
- **SHA-256**: `03b0ad63f800ba4bf3741ae2f56190652b7ff319bb93b86b993a97177dd60df1`.
- **Konfigurasi**: dibangun dengan `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...` dari proyek Supabase SAFAR aktif (hanya memuat anon/publishable key, bukan service role atau API key provider AI).
- **Signing**: memakai debug keystore Flutter untuk kebutuhan prototipe, sehingga **belum** layak dipublikasikan di Google Play.

### Cara memasang
1. Unduh APK dari tautan di atas (atau dari tautan "Unduh aplikasi Android" pada halaman login).
2. Buka file `safar-android.apk`; izinkan "Instal dari sumber tidak dikenal" bila diminta.
3. Login memakai akun SAFAR yang sama seperti versi web melalui **Masuk dengan Google** atau email/kata sandi. Tombol mata pada kolom kata sandi dapat digunakan untuk memeriksa sandi yang diketik.

### Cakupan role mobile
- `jamaah`: **registrasi akun baru** dari halaman login (role selalu `jamaah`), marketplace travel-first dengan direktori Travel terverifikasi (RPC `get_public_travels`) sebagai konten utama dan pencarian/filter, lalu masuk ke katalog paket Travel lewat **Lihat Paket Travel** (RPC `get_public_packages` yang sama dengan web, difilter `travel_id` Travel terpilih, dengan tombol kembali ke daftar Travel), **booking request paket langsung dari aplikasi** (RPC `create_booking_request`, 1..50 jamaah, data jamaah utama terisi otomatis), **edit profil mandiri** (nama, telepon, dan data administratif jamaah dengan allowlist yang sama dengan web; NIK read-only), **pengajuan transfer cicilan bertermin** (pilihan termin belum lunas, validasi nominal terhadap sisa kewajiban termin & kuota efektif, bank BSI/Mandiri/BCA, `installment_term_id` hanya untuk pembayaran bertermin), **dokumen semua status** (unggah/ganti maks. 5 MB dengan pesan web, buka via signed URL), daftar pesanan, tagihan/pembayaran, jadwal, **notifikasi dengan badge unread, filter peran, dan Semua dibaca**, serta **SAFAR AI**.
- `travel`: **kelola paket** (tambah, edit, hapus dengan validasi dan allowlist yang sama dengan web; `travel_id` selalu dari pemilik akun, paket baru berstatus moderasi `draft` dan belum tampil publik), **kelola jadwal** (tambah, edit, hapus dengan normalisasi waktu `HH:MM:00` dan verifikasi paket milik tenant), **kelola data jamaah** (edit data administratif/paket/status dan hapus; tambah akun jamaah baru tetap melalui web), **kelola termin cicilan jamaah** (daftar/tambah/edit/hapus dengan nomor default maks+1, jatuh tempo +30 hari WIB, batas alokasi `maxSchedulableAmount`, dan penolakan hapus bila masih ada transaksi aktif), **Profil & Verifikasi Travel** (formulir biro dengan allowlist web, unggah logo ke bucket `travel-logos` dan dokumen legalitas ke `travel-assets`, ajukan verifikasi untuk status `draft`/`rejected`, kelola izin PPIU/PIHK di `travel_licenses`), **Catat Pembayaran Cash** langsung terverifikasi ke `payments`, **Riwayat Transaksi Keuangan** seluruh pembayaran tenant (transfer & tunai) dengan pencarian, filter status, cicilan/jatuh tempo, bukti transfer privat, serta verifikasi/tolak transfer `pending`, dokumen, notifikasi, dan **SAFAR AI**.
- `platform_admin`: monitoring Travel, **moderasi publikasi paket** melalui tab **Paket** (toggle `is_published`), direktori **Akun Travel** (pencarian, filter status, jumlah jamaah/paket dari RPC `get_travel_jamaah_counts`, **detail Travel lengkap** dengan logo, Nomor PPIU/PIHK, deskripsi, data pemilik, dan tombol buka dokumen legalitas privat via signed URL `travel-assets` dengan validasi UUID/prefix, serta daftar jamaah hanya-baca via RPC `get_platform_travel_jamaah` tanpa NIK/paspor/kontak/dokumen), **penangguhan Travel terverifikasi** dengan alasan wajib, agregat, notifikasi, dan **SAFAR AI**. Platform Admin tidak dapat menetapkan `verified`/`rejected`; verifikasi dan penolakan izin tetap wewenang akun Kemenhaj/Kemenag.
- `kemenhaj_verifier`: **tidak didukung** di mobile — portal verifikator hanya tersedia di web.

Aksi booking paket dan edit profil jamaah hanya tampil untuk role `jamaah`. Booking request dikirim ke tabel/RPC yang sama dengan web, belum mengunci kursi sampai diterima Travel, dan tetap tunduk pada RLS (`orders` milik sendiri) serta validasi server. Seluruh aksi pengelolaan mobile mengikuti RLS dan trigger server: Travel hanya dapat mengakses paket, jadwal, jamaah, izin, dan transaksi milik tenantnya; `travel_id`, `moderation_status`, `slug`, `profile_id`, `role`, `owner_profile_id`, `verification_status`, `verified_by`, path storage, dan field kepemilikan lain tidak pernah dikirim dari client. Penghapusan paket ditolak selama masih ada jamaah atau jadwal terkait, penangguhan Travel dibatasi untuk status `verified` dengan alasan tidak kosong, dan unggah logo/dokumen legalitas mengikuti batas ukuran serta format bucket masing-masing.

Tampilan mobile memakai palet dan aksen per role yang sama dengan web, navbar atas bergaya navbar web (sapaan pengguna, notifikasi dengan badge jumlah belum dibaca, menu akun), drawer navigasi bergaya sidebar web, serta bottom navigation dengan indikator gradien sesuai role. Tahap 1 penyelarasan UI mobile dengan web mencakup: heading dan istilah halaman mengikuti judul web (mis. Profil Saya, Manajemen Data Jamaah, Rincian Pembayaran & Tagihan, Dokumen Persyaratan Ibadah), status badge dengan label dan palet web (Terverifikasi, Menunggu Verifikasi, Ditolak, Ditangguhkan, Dipublikasikan), panel notifikasi dengan filter role jamaah, waktu relatif, badge unread, dan tombol Semua dibaca, tombol aksi dengan label konsisten dan target sentuh nyaman, serta empty/error state yang seragam dengan tombol Coba lagi. Tahap 2 menyelaraskan fitur mobile dengan web: **Akun Travel** untuk Platform Admin, pencarian/filter marketplace Travel-first, **Catat Pembayaran Cash**, **Riwayat Transaksi Keuangan Travel**, dan **Profil & Verifikasi Travel** (informasi biro, logo, dokumen legalitas, izin PPIU/PIHK). Tahap 3 melengkapi: **registrasi akun Jamaah** dari mobile, **transfer cicilan bertermin** dengan validasi kuota efektif, **unggah/ganti & buka dokumen untuk semua status** (maks. 5 MB), **detail Travel lengkap** untuk Platform Admin (logo, PPIU/PIHK, deskripsi, pemilik, dokumen legalitas privat via signed URL), dan **pengelolaan termin cicilan Travel**. Tab **Paket** Jamaah menampilkan daftar Travel terverifikasi saja sebagai halaman utama, lalu jamaah masuk ke katalog paket Travel tersebut (header Travel + paket miliknya + tombol kembali), sementara **Paket saya** dan **Pesanan saya** tetap di halaman utama. Tidak diperlukan proyek Supabase baru untuk mobile; aplikasi memakai proyek, Auth, RLS, RPC, dan Storage bucket yang sama dengan web.

### Membangun ulang APK
```powershell
cd mobile
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=<anon-or-publishable-key>
```
Salin hasil `mobile/build/app/outputs/flutter-apk/app-release.apk` ke `public/downloads/safar-android.apk` agar tautan web ikut memperbarui APK. Panduan lengkap ada di [`mobile/README.md`](./mobile/README.md).

---

## Machine Learning dan AI

### SAFAR AI (asisten read-only)

SAFAR AI sudah terintegrasi pada web dan aplikasi Android untuk role **Jamaah**, **Travel**, dan **Platform Admin**:

- Web: panel mengambang **SAFAR AI** pada Layout portal (`src/components/assistant/AssistantPanel.jsx`).
- Android: tab **SAFAR AI** pada navigasi role (`mobile/lib/pages/assistant_page.dart`).
- Klien hanya mengirim teks pertanyaan ke Edge Function `supabase/functions/safar-assistant`.
- Function memvalidasi JWT, membaca role dari `public.profiles`, lalu memanggil RPC `public.get_assistant_context()` yang mengembalikan ringkasan minimum sesuai role/tenant tanpa PII.
- API key provider **tidak pernah** berada di bundle web atau APK. Bila secret provider belum diatur, function memakai panduan lokal deterministik agar fitur tetap aman dan dapat dipakai.
- Assistant tidak dapat mengubah data, memverifikasi pembayaran/dokumen, menyetujui izin, atau mengubah role. Riwayat percakapan tidak disimpan.

Dokumentasi arsitektur, batas privasi, dan konfigurasi secret ada di [`docs/LAPORAN-RENCANA-AI-ASSISTANT-GOOGLE-LOGIN.md`](./docs/LAPORAN-RENCANA-AI-ASSISTANT-GOOGLE-LOGIN.md).

#### Mengaktifkan model AI eksternal

Edge Function `safar-assistant` sudah mendukung provider **OpenAI-compatible Chat Completions**. Selama secret belum diatur (atau provider gagal dihubungi), SAFAR AI otomatis memakai panduan lokal deterministik (`mode: "rules"`). Setelah secret diatur, balasan model memakai `mode: "provider"` dan aplikasi menandainya sebagai **Model AI**.

Atur secret **hanya di server Supabase** (Dashboard → Project Settings → Edge Functions → Secrets, atau Supabase CLI). Jangan pernah menaruh API key di `.env` Vercel, `VITE_*`, source code, atau APK:

```powershell
supabase secrets set --project-ref damfaijgeewuztuaalzc `
  AI_API_KEY="<api-key-provider>" `
  AI_MODEL="gpt-4o-mini"
```

Variabel yang dibaca function: `AI_API_KEY` (atau `OPENAI_API_KEY`), `AI_MODEL`, dan `AI_BASE_URL` (default `https://api.openai.com/v1`). Contoh konfigurasi provider OpenAI-compatible:

| Provider | `AI_BASE_URL` | Contoh `AI_MODEL` |
| :--- | :--- | :--- |
| OpenAI | `https://api.openai.com/v1` | `gpt-4o-mini` |
| Google Gemini (endpoint OpenAI-compatible) | `https://generativelanguage.googleapis.com/v1beta/openai` | `gemini-3.5-flash-lite` |
| OpenRouter | `https://openrouter.ai/api/v1` | `<vendor>/<model>` sesuai katalog OpenRouter |

Setelah secret disimpan, panggilan berikutnya langsung memakai provider tanpa perlu rebuild web/APK. Deploy ulang function hanya diperlukan bila kode `supabase/functions/safar-assistant/index.ts` berubah:

```powershell
supabase functions deploy safar-assistant --project-ref damfaijgeewuztuaalzc
```

Batas keamanan tetap berlaku untuk mode provider: JWT pengguna divalidasi, konteks diambil dari RPC `get_assistant_context()` sesuai role/RLS dan tanpa PII, function hanya mengirim ringkasan konteks (maks. 8.000 karakter) + pertanyaan, tidak ada aksi mutasi, dan riwayat percakapan tetap tidak disimpan di server. Jika provider mengembalikan error/timeout, function kembali ke jawaban lokal agar fitur tidak mati.

### Pipeline Machine Learning

Proyek ini juga memiliki modul **Machine Learning** pada direktori `ml/` untuk prediksi risiko keterlambatan cicilan (bukan chatbot):

- **Fungsi**: Pipeline Python *decision-support* berbasis **Logistic Regression** untuk memprediksi risiko keterlambatan pembayaran termin cicilan (`LOW`, `MEDIUM`, `HIGH`). Hasil prediksi hanya menjadi alat bantu pengawasan dan tidak pernah mengubah status pembayaran secara otomatis.
- **Privasi**: Seluruh PII (`nik`, nama, paspor, telepon, alamat) dibuang oleh `ml/dataset_pipeline.py`.
- **Cara Menjalankan Pipeline Dataset & Unit Test ML**:
  ```bash
  # Jalankan pipeline persiapan dataset (membutuhkan CSV ekspor di ml/data/raw/)
  python ml/run_pipeline.py

  # Jalankan unit test Python ML
  python -m unittest discover -s ml/tests -p "test_*.py"
  ```

> [!NOTE]
> Model ML belum dilatih pada data produksi live; tampilan di Dashboard Travel akan menampilkan status `NOT_READY` atau kosong hingga ada model berstatus `active` di tabel `public.ml_models`.

---

## Keamanan

1. **Supabase Authentication**: Sesi pengguna dikelola oleh Supabase Auth; validasi role dilakukan terhadap tabel `public.profiles` dan dilindungi trigger `prevent_profile_role_escalation()`.
2. **Role-Based Access Control (RBAC)**: Proteksi rute di frontend (`ProtectedRoute.jsx`) dilengkapi dengan penegakan utama di database PostgreSQL melalui fungsi `is_platform_admin()` dan `is_travel_owner(UUID)`.
3. **Row Level Security (RLS) & Isolasi Tenant**: Seluruh tabel internal mengaktifkan RLS; data `packages`, `schedules`, `jamaah`, `documents`, `payments`, `installment_terms`, dan `ml_predictions` dipisahkan per `travel_id`.
4. **Private Storage & Signed URL**: Bucket `documents`, `payment-proofs`, dan `travel-assets` bersifat privat (`public = false`) dan hanya diakses menggunakan Signed URL berbatas waktu (300 detik) sesuai kepemilikan relasional.
5. **Keamanan Katalog Publik**: Akses `anon` ke tabel internal ditutup; data publik hanya melalui 4 RPC `SECURITY DEFINER` (`SET search_path = ''`) tanpa PII.
6. **Larangan Rahasia di Repository**: File `.env` dan `.env.staging` dikecualikan dari repository publik; gunakan `.env.example` sebagai templat konfigurasi lokal.

---

## Status Pengembangan

| Komponen / Tahap | Sudah Diimplementasikan | Sudah Diuji (Lokal) | Belum Diuji Secara Live | Masih dalam Pengembangan |
| :--- | :---: | :---: | :---: | :--- |
| **4 Migration SQL SAFAR Multi-Tenant (`20261205*`)** | ✅ | Statis (via test) | ⏳ Belum diterapkan & diuji di Supabase live | Eksekusi pada database staging/produksi |
| **Autentikasi & Guard 4 Role (`platform_admin`, `travel`, `jamaah`, `kemenhaj_verifier`)** | ✅ | Build & static/unit test | ✅ Login live web (termasuk verifikator) | - |
| **Portal Mitra Travel (`/travel/*` + `/travel/profil-verifikasi`)** | ✅ | ✅ Unit test & build | ⏳ Belum diuji E2E live & Storage | — |
| **Portal Admin Platform (Dashboard, Daftar & Verifikasi Travel)** | ✅ | ✅ Unit test & build | ⏳ Belum diuji E2E live | UI `/platform/paket` & `/platform/pengguna` (masih placeholder) |
| **Preview Mode Admin Platform (`/platform-preview`)** | ✅ (Dev only) | ✅ Unit test & verifikasi stripping build | — | — |
| **Halaman Publik Direktori Travel & Katalog Paket (`anon`)** | Backend RPC & service siap | ✅ Export service | ⏳ Belum diuji live | Halaman UI publik SAFAR |
| **Unit Test & Build Frontend (`npm test` & `npm run build`)** | ✅ | ✅ `380/380` test lulus | - | - |
| **Portal Verifikator Kemenhaj/Kemenag (`/verifier/*`)** | ✅ | ✅ Unit test & build | ✅ Antrean, approve/reject izin, signed URL dokumen (web live) | - |
| **SAFAR AI read-only (Web + Android)** | ✅ | ✅ Unit test web & Flutter, `flutter analyze` | ✅ Edge Function `safar-assistant` terdeploy di proyek Supabase SAFAR | Provider AI eksternal Gemini `gemini-3.5-flash-lite` aktif via secret server |
| **Aplikasi Android (APK release)** | ✅ | ✅ `flutter analyze` & `flutter test` (`88/88` lulus) | ✅ APK release terbaru tersedia di `/downloads/safar-android.apk` (Google OAuth + email/kata sandi + registrasi akun Jamaah + booking paket & edit profil Jamaah + pencarian/filter marketplace Travel-first + CRUD paket/jadwal/jamaah Travel + pengelolaan termin cicilan Travel + Catat Pembayaran Cash + Riwayat Transaksi Keuangan Travel + Profil & Verifikasi Travel dengan logo/legalitas/izin PPIU-PIHK + moderasi publikasi paket + direktori Akun Travel & daftar jamaah hanya-baca + detail Travel lengkap & penangguhan Travel terverifikasi Platform Admin + Tahap 1, 2 & 3 penyelarasan UI/fitur web) | ⏳ Uji E2E live role Travel/Platform Admin dengan akun asli; signing produksi untuk Google Play |

---

## Kontributor dan Identitas Proyek

- **Nama**: Hanif Huwaidi Kadzim
- **NIM**: 25523173
- **Proyek**: SAFAR — Platform Direktori, Marketplace Multi-Tenant, dan Manajemen Perjalanan Haji Khusus & Umrah Terverifikasi
