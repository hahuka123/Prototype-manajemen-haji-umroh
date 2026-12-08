# 🕋 SAFAR — Platform Direktori, Marketplace Multi-Tenant, dan Manajemen Perjalanan Haji Khusus & Umrah Terverifikasi

**SAFAR** adalah platform digital berbasis web yang menghubungkan calon **Jamaah** dengan **Mitra Travel** terverifikasi, sekaligus menyediakan sistem manajemen operasional terpadu untuk pengelolaan paket perjalanan, kuota, jadwal, dokumen persyaratan, pembayaran (penuh/cicilan), dan pengawasan oleh **Admin Platform**.

- **Repository GitHub**: https://github.com/hahuka123/Prototype-manajemen-haji-umroh.git
- **Deployment Web**: https://prototype-projek.vercel.app
- **Teknologi Utama**: React `19.2`, Vite `8.3`, JavaScript (ESModules), Vanilla CSS, Supabase (PostgreSQL, Authentication, Storage, Row Level Security, RPC), Vercel, dan Python (`ml/` pipeline Machine Learning).
- **Aplikasi Android**: Flutter di direktori [`mobile/`](./mobile/), sebagai aplikasi pelengkap yang memakai proyek Supabase SAFAR yang sama.

> [!NOTE]
> Aplikasi Android Flutter tersedia pada [`mobile/`](./mobile/). Integrasi Supabase Remote tetap memerlukan verifikasi staging tersendiri; lihat [panduan mobile](./mobile/README.md).

---

## Daftar Isi

- [Tentang SAFAR](#tentang-safar)
- [Fitur Utama](#fitur-utama)
- [Jenis Pengguna dan Hak Akses](#jenis-pengguna-dan-hak-akses)
- [Cara Instalasi Aplikasi Web](#cara-instalasi-aplikasi-web)
- [Tata Cara Login SAFAR](#tata-cara-login-safar)
- [Preview Mode Admin Platform (Development Only)](#preview-mode-admin-platform-development-only)
- [Struktur Proyek](#struktur-proyek)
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
| **Machine Learning Prediksi Cicilan** | Pipeline & Viewer Siap | Pipeline Python (`ml/`) untuk prediksi risiko keterlambatan cicilan (Logistic Regression) dan tampilan hasil di Dashboard Travel (`mlService.js`), menunggu dataset riil untuk pelatihan aktif. |

---

## Jenis Pengguna dan Hak Akses

SAFAR menggunakan tiga nilai role resmi pada tabel `public.profiles` (`user_role` enum):

| Role (`profiles.role`) | Peran | Prefix Rute | Batas Akses & Isolasi Data |
| :--- | :--- | :--- | :--- |
| **`platform_admin`** | Admin Platform | `/platform/*` | Mengelola verifikasi Travel (`travels`), membaca dokumen legalitas di bucket privat `travel-assets`, memoderasi status publikasi paket, memantau pengguna, dan melihat statistik platform. |
| **`travel`** | Mitra Travel | `/travel/*` | Mengelola profil Travel miliknya sendiri (`owner_profile_id = auth.uid()`), membuat paket & jadwal miliknya, mengelola data jamaah, dokumen, pembayaran, dan termin cicilan **khusus pada tenant miliknya** (tidak dapat mengakses data Travel lain). |
| **`jamaah`** | Jamaah | `/jamaah/*` | Melihat paket terpublikasi dari Travel `verified`, melengkapi data diri, mengunggah dokumen pribadi, mengajukan pembayaran transfer, serta melihat tagihan dan jadwal paket yang diikutinya. |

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

Aplikasi SAFAR menggunakan autentikasi email dan kata sandi melalui **Supabase Auth** (`/login`). Login pihak ketiga (seperti Google Login) **belum diaktifkan** pada implementasi saat ini.

> [!IMPORTANT]
> Pendaftaran akun baru melalui halaman publik `/register` **selalu** menghasilkan role `jamaah`. Akun `platform_admin` dan `travel` tidak dapat dibuat melalui registrasi publik dan harus disediakan oleh administrator sistem melalui provisioning yang sah.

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

### 3. Login Jamaah (`jamaah`)
1. Daftar akun baru di `/register` (otomatis ber-role `jamaah`) atau masuk dengan akun `jamaah` yang sudah terdaftar di `/login`.
2. Sistem memverifikasi `profiles.role === 'jamaah'`. Jika data diri atau paket belum dilengkapi, sistem mengarahkan ke `/jamaah/lengkapi-data`; jika sudah lengkap, diarahkan ke `/jamaah/dashboard`.
3. Fitur yang tersedia: Pemilihan paket terpublikasi, Profil Pribadi, Dokumen Persyaratan, Rincian Tagihan & Ajukan Transfer Bank (penuh/cicilan), serta Jadwal Agenda Ibadah.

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
├── public/                         # Aset statis publik
├── mobile/                         # Aplikasi Android Flutter
├── src/
│   ├── components/                 # Layout, Navbar, Sidebar, ProtectedRoute, Modal, NotificationBell, Badges
│   ├── hooks/                      # useAuth.jsx (autentikasi 3 role & konteks Travel)
│   ├── pages/
│   │   ├── admin/                  # Halaman operasional Portal Travel (/travel/*)
│   │   ├── jamaah/                 # Halaman Portal Jamaah (/jamaah/*)
│   │   ├── platform/               # Dashboard, TravelList, TravelDetail, PlatformPreviewShell
│   │   ├── Login.jsx
│   │   └── Register.jsx
│   ├── preview/                    # platformPreviewMock.js (dev-only)
│   ├── services/                   # travelService, platformService, packageService, jamaahService,
│   │                               # documentService, paymentService, installmentService,
│   │                               # scheduleService, notificationService, mlService, supabase
│   ├── App.jsx
│   └── main.jsx
├── supabase/
│   ├── migrations/                 # Skrip migrasi SQL (termasuk 4 file fondasi SAFAR 20261205*)
│   └── staging_foundation.sql
├── tests/                          # Suite unit & integration test JavaScript (node --test)
├── .env.example
├── index.html
├── package.json
├── vercel.json
└── vite.config.js
```

---

## Machine Learning dan AI

Proyek ini memiliki modul **Machine Learning** (berbeda dengan AI API generatif eksternal; **tidak ada integrasi AI API generatif eksternal** di repository ini) pada direktori `ml/`:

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
| **Autentikasi & Guard 3 Role (`platform_admin`, `travel`, `jamaah`)** | ✅ | Build & static test | ⏳ Belum diuji login live 3 role | — |
| **Portal Mitra Travel (`/travel/*` + `/travel/profil-verifikasi`)** | ✅ | ✅ Unit test & build | ⏳ Belum diuji E2E live & Storage | — |
| **Portal Admin Platform (Dashboard, Daftar & Verifikasi Travel)** | ✅ | ✅ Unit test & build | ⏳ Belum diuji E2E live | UI `/platform/paket` & `/platform/pengguna` (masih placeholder) |
| **Preview Mode Admin Platform (`/platform-preview`)** | ✅ (Dev only) | ✅ Unit test & verifikasi stripping build | — | — |
| **Halaman Publik Direktori Travel & Katalog Paket (`anon`)** | Backend RPC & service siap | ✅ Export service | ⏳ Belum diuji live | Halaman UI publik SAFAR |
| **Unit Test & Build Frontend (`npm test` & `npm run build`)** | ✅ | ✅ `185/185` test lulus (`49` suite) | — | — |

---

## Kontributor dan Identitas Proyek

- **Nama**: Hanif Huwaidi Kadzim
- **NIM**: 25523173
- **Proyek**: SAFAR — Platform Direktori, Marketplace Multi-Tenant, dan Manajemen Perjalanan Haji Khusus & Umrah Terverifikasi
