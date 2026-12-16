# Panduan Google Login & Provisioning Role SAFAR

Dokumen ini menjelaskan cara mengaktifkan login Google dan cara memberikan role
akun pada prototype SAFAR. Database aktif: project Supabase **safar hajj**
(`damfaijgeewuztuaalzc`).

> **Status 16 Desember 2026:** login Google sudah aktif dan diuji di
> `https://prototype-projek.vercel.app`. Site URL Supabase sudah diarahkan ke
> domain Vercel dan redirect URL lokal + produksi sudah masuk allowlist.
>
> Portal **Verifikator Kemenhaj/Kemenag** sudah tersedia di `/verifier`
> (dashboard, antrean izin pending, detail & riwayat verifikasi Travel,
> persetujuan/penolakan izin, dan penangguhan Travel). Verifikator hanya
> melihat legalitas Travel dan dokumen izin; tidak ada akses ke data jamaah,
> order, dokumen jamaah, pembayaran, atau rekening Travel.

---

## 1. Prinsip keamanan role

Role **tidak pernah** diambil dari metadata Google atau input browser. Setelah
login berhasil, aplikasi membaca `public.profiles.role`. Semua akun baru
(termasuk lewat Google) otomatis menjadi `jamaah`.

| Role | Cara mendapatkannya |
|---|---|
| `jamaah` | Otomatis saat daftar email atau pertama kali login Google |
| `travel` | Platform Admin memanggil RPC `admin_grant_travel_role(user_id)` |
| `kemenhaj_verifier` | Platform Admin memanggil RPC `admin_grant_verifier_role(user_id, 'Nama Instansi')` |
| `platform_admin` | Bootstrap manual sekali lewat SQL Editor |

Verifikator hanya dapat melihat izin travel, keputusan verifikasi, dan dokumen
legal travel. Verifikator **tidak** dapat melihat profil jamaah, order, dokumen
jamaah, pembayaran, atau rekening travel.

Platform Admin dapat membaca data untuk pengawasan, tetapi **tidak** memiliki
policy untuk mengubah status izin menjadi `verified`. Status itu hanya diberikan
oleh verifikator.

---

## 2. Mengaktifkan Google Provider di Supabase

1. Buka [Google Cloud Console](https://console.cloud.google.com/apis/credentials).
2. Buat **OAuth client ID** tipe **Web application**.
3. Tambahkan **Authorized redirect URI**:
   ```
   https://damfaijgeewuztuaalzc.supabase.co/auth/v1/callback
   ```
4. Buka dashboard Supabase -> **Authentication** -> **Providers** -> **Google**.
5. Isi **Client ID** dan **Client Secret** dari Google Cloud, lalu aktifkan provider.
6. Buka **Authentication** -> **URL Configuration**:
   - **Site URL**: `https://prototype-projek.vercel.app`
   - **Redirect URLs**:
     ```
     http://localhost:5173/**
     https://prototype-projek.vercel.app/**
     https://prototype-projek-*.vercel.app/**
     ```
     (baris terakhir opsional, untuk preview deployment Vercel)

   > **Penting:** `redirectTo` yang dikirim aplikasi adalah
   > `${window.location.origin}/login`. Jika origin tersebut tidak ada di
   > daftar **Redirect URLs**, Supabase akan mengabaikannya dan memakai
   > **Site URL**. Itulah sebabnya login dari Vercel bisa mendarat di
   > `http://localhost:5173` (dan gagal dengan `ERR_CONNECTION_REFUSED`
   > jika server lokal sedang mati).
   >
   > Jangan ubah **Authorized redirect URI** di Google Cloud. Nilainya tetap
   > `https://damfaijgeewuztuaalzc.supabase.co/auth/v1/callback`, karena
   > Google hanya mengarahkan balik ke Supabase, bukan ke domain aplikasi.

Tanpa allowlist redirect, Supabase akan menolak `redirectTo` dari aplikasi.

---

## 3. Alur login Google di aplikasi

Tombol **Masuk dengan Google** sudah tersedia di halaman login. Alurnya:

1. `supabase.auth.signInWithOAuth({ provider: 'google' })`.
2. Pengguna memilih akun Google.
3. Supabase mengembalikan sesi ke halaman aplikasi.
4. `onAuthStateChange` memuat profil dari `public.profiles`.
5. Aplikasi mengarahkan pengguna sesuai role:
   - `platform_admin` -> `/platform`
   - `travel` -> `/travel`
   - `jamaah` -> `/jamaah`
   - `kemenhaj_verifier` -> `/verifier/dashboard`

Kalau profil belum ada, akses ditolak dan pengguna diminta menghubungi admin.
Ini disengaja agar OAuth tidak pernah memberi akses tanpa profil tepercaya.

---

## 4. Membuat akun dan memberikan role

### 4.1 Akun Jamaah

Pengguna cukup klik **Masuk dengan Google** atau daftar email. Trigger database
membuat baris `profiles` dengan role `jamaah`.

### 4.2 Akun Travel

1. Pemilik travel login sekali (Google/email) agar akun dan profilnya dibuat.
2. Platform Admin membuka aplikasi dan memanggil RPC:
   ```sql
   select public.admin_grant_travel_role('UUID_AKUN_TRAVEL');
   ```
   Bila Platform Admin belum ada, jalankan sekali di **SQL Editor** Supabase:
   ```sql
   update public.profiles
   set role = 'travel'
   where id = 'UUID_AKUN_TRAVEL';
   ```
3. Travel login ulang, lalu buka **Profil & Verifikasi**. Simpan profil travel
   (nama, alamat, kontak, logo, dokumen legal). Baris `travels` dibuat otomatis
   oleh halaman itu dengan status `draft`.
4. Ajukan verifikasi. Setelah diajukan, status travel menjadi `pending` dan
   menunggu keputusan verifikator Kemenhaj/Kemenag.

> **Akun demo saat ini**
>
> | Email | Role | Peran |
> | :--- | :--- | :--- |
> | `hanifhk0412@gmail.com` | `platform_admin` | Mengelola Travel & memantau jamaah (tanpa data pribadi) |
> | `safarhajj20@gmail.com` | `travel` | Pemilik `Safar Travel Nusantara` (4 paket demo, 3 jamaah) |
> | `verifikator@safar.id` | `kemenhaj_verifier` | Verifikator Kemenag RI (Demo) — antrean izin PPIU/PIHK |
> | `ujggg772@gmail.com` | `jamaah` | Akun demo booking: 6 dokumen & 3 pembayaran berbagai status |
> | `fitrohnurhafidz@gmail.com` | `jamaah` | Akun marketplace dengan 3 dokumen menunggu verifikasi |
>
> Katalog demo dan cara memindahkan kepemilikan travel dijelaskan di
> `docs/SEED-DEMO-MARKETPLACE.md`. Platform Admin tidak mengelola data pribadi
> jamaah; angka jamaah per travel hanya untuk pemantauan.

### 4.3 Akun Verifikator Kemenhaj/Kemenag

1. Verifikator login sekali agar profilnya dibuat.
2. Platform Admin memanggil:
   ```sql
   select public.admin_grant_verifier_role(
     'UUID_AKUN_VERIFIKATOR',
     'Kemenag Kota Malang'
   );
   ```
3. Untuk mencabut:
   ```sql
   select public.admin_revoke_verifier_role('UUID_AKUN_VERIFIKATOR');
   ```

> **Akun demo verifikator:** `verifikator@safar.id` / password
> `SafarVerifikator2026!` (role `kemenhaj_verifier`, institusi
> `Kemenag RI (Demo)`). Setelah login, pengguna diarahkan ke
> `/verifier/dashboard`.
>
> Halaman portal verifikator:
> - `/verifier/dashboard` — ringkasan antrean izin pending.
> - `/verifier/antrean` — daftar izin PPIU/PIHK pending, filter jenis izin,
>   pencarian Travel, buka dokumen izin (signed URL privat), setujui/tolak izin.
> - `/verifier/travel/:id` — detail Travel, daftar izin, riwayat keputusan
>   (append-only), dan aksi **Tangguhkan Travel** dengan alasan wajib.
>
> Untuk mengisi ulang antrean demo (izin perpanjangan PPIU/PIHK milik Safar
> Travel Nusantara berstatus `pending`), jalankan
> `supabase/seed_demo_verifier.sql` di SQL Editor. Seed ini tidak mengubah izin
> verified yang sedang aktif.

### 4.4 Bootstrap Platform Admin pertama

Role `platform_admin` tidak dapat diberikan dari aplikasi. Lakukan sekali lewat
**SQL Editor** Supabase setelah akun admin login pertama kali:

```sql
-- Cari akun
select id, email from auth.users where email = 'admin@safar.id';

-- Angkat menjadi platform admin
update public.profiles
set role = 'platform_admin'
where id = 'UUID_AKUN_ADMIN';
```

Trigger database mengizinkan perubahan ini hanya untuk sesi `postgres`
(SQL Editor). Setelah itu, seluruh provisioning role lain dapat dilakukan dari
aplikasi oleh Platform Admin.

---

## 5. Menguji login Google

Checklist:

- [ ] Google provider aktif di Supabase.
- [ ] Redirect URI Google Cloud sama persis dengan callback Supabase.
- [ ] Site URL dan Redirect URLs Supabase sudah diisi.
- [ ] Login Google menghasilkan baris baru di `public.profiles` dengan role `jamaah`.
- [ ] Login akun travel/verifier diarahkan ke portal yang benar.
- [ ] Akun verifikator tidak dapat membuka halaman order/dokumen/pembayaran.
- [ ] Platform Admin tidak dapat menekan aksi "verifikasi izin"; halaman detail Travel hanya menyediakan aksi **tangguhkan** (dengan alasan) untuk Travel `verified`.
- [ ] Platform Admin dapat membuka daftar jamaah per Travel dalam mode hanya-baca (tanpa NIK, paspor, kontak, dokumen, pembayaran).
