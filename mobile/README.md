# SAFAR Mobile (Android)

Aplikasi Flutter terpisah dari aplikasi Web SAFAR. Aplikasi menggunakan proyek
Supabase yang sama dan hanya menerima Supabase URL serta anon/publishable key.
Jangan gunakan `service_role` key, jangan commit kredensial, dan jangan jalankan
migration Remote dari aplikasi.

## Konfigurasi lokal

Berikan nilai dari konfigurasi Web SAFAR melalui environment saat menjalankan
atau membangun aplikasi. Jangan menaruh nilainya di Dart atau Git:

```powershell
flutter run `
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=<anon-or-publishable-key>
```

Bangun APK release dengan cara yang sama:

```powershell
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=<anon-or-publishable-key>
```

APK membutuhkan konfigurasi public Supabase saat build. Nilai anon/publishable
key bukan secret, tetapi otorisasi tetap bergantung pada Auth dan RLS server.

## SAFAR AI di Android

Tab **SAFAR AI** tersedia untuk role `jamaah`, `travel`, dan `platform_admin`.
Aplikasi hanya mengirim pertanyaan ke Edge Function `safar-assistant` memakai
sesi Supabase pengguna. API key provider AI tidak disimpan di aplikasi.

Role `kemenhaj_verifier` belum didukung di Android dan akan menerima pesan bahwa
portal verifikator hanya tersedia melalui aplikasi web SAFAR.

Tab **Paket** untuk role `jamaah` memanggil RPC `get_public_packages` (sama
seperti web) sehingga menampilkan katalog Travel terverifikasi, izin valid, dan
paket approved + published. Tidak perlu proyek Supabase baru; aplikasi memakai
proyek SAFAR yang sama. Bila katalog tampil kosong, periksa RPC
`get_public_packages` di Supabase Remote dan filter Travel/izin/paket pada data.

## Booking paket & edit profil (Jamaah)

- **Booking paket**: tombol **Ajukan pendaftaran** pada kartu paket membuka form
  jamaah utama (terisi otomatis dari profil/data jamaah) dan mendukung hingga 50
  jamaah tambahan. Aplikasi memvalidasi field lokal lalu memanggil RPC
  `public.create_booking_request(target_package_id, travelers, customer_notes)`
  dengan hanya field yang diizinkan (`full_name`, `nik`, `passport_number`,
  `birth_date`, `gender`, `phone`, `address`, `relationship`, `is_primary`).
  Tombol dinonaktifkan bila `seats_left` habis. Daftar **Pesanan saya** dibaca
  dari `orders` milik akun sesuai RLS. Booking request belum mengunci kursi
  sampai diterima Travel.
- **Edit profil**: tombol **Edit Profil** pada tab Profil hanya tampil untuk
  role `jamaah`. Aplikasi memperbarui `profiles.full_name` dan
  `profiles.phone`, lalu data administratif `jamaah` (`phone`, `address`,
  `passport_number`, `gender`, `birth_date`) bila baris jamaah sudah ada.
  NIK bersifat permanen/read-only; `role`, `status`, `package_id`,
  `profile_id`, dan `id` tidak pernah dikirim. Akun yang belum memiliki baris
  jamaah hanya memperbarui profil akun, dan data kependudukan dilengkapi saat
  booking pertama. Role `travel` dan `platform_admin` tidak melihat aksi khusus
  jamaah ini.

Untuk mengaktifkan model AI eksternal, atur secret server `AI_API_KEY`,
`AI_MODEL`, dan opsional `AI_BASE_URL` pada proyek Supabase (lihat bagian
SAFAR AI di README utama). API key tidak boleh dimasukkan ke aplikasi/APK.

## Penyelarasan UI dengan web (Tahap 1)

- **Heading & istilah**: judul halaman mobile mengikuti web SAFAR (Dashboard
  Travel, Ringkasan SAFAR, Profil Saya, Manajemen Data Jamaah, Manajemen Paket
  Perjalanan, Pengawasan Paket, Verifikasi Dokumen Jamaah, Dokumen Persyaratan
  Ibadah, Rincian Pembayaran & Tagihan, Verifikasi Pembayaran Transfer Bank,
  Jadwal & Agenda Perjalanan, Manajemen Travel) dengan label bottom navigation
  tetap ringkas.
- **Notifikasi**: lonceng AppBar menampilkan badge merah jumlah notifikasi belum
  dibaca (`99+` bila lebih dari 99) yang diperbarui saat berpindah halaman atau
  setelah aksi baca. Halaman Notifikasi memakai filter peran yang sama dengan
  web (`jamaah` tidak melihat `admin_new_payment`/`admin_new_document`), pill
  jumlah belum dibaca, waktu relatif (`Baru saja`, `X mnt lalu`, `X jam lalu`,
  `X hari lalu`, lalu tanggal `d MMM`), item unread berlatar emerald tipis
  dengan titik dan judul tebal, tombol **Semua dibaca**, serta empty state.
- **Status badge**: kode status teknis dipetakan ke label Indonesia web
  (`pending` → Menunggu Verifikasi, `verified` → Terverifikasi, `rejected` →
  Ditolak, `suspended` → Ditangguhkan, `approved` → Disetujui, `draft` → Draft,
  `published` → Dipublikasikan) dengan palet hijau/kuning/merah/abu yang sama.
- **Tombol & state**: tombol utama memakai `FilledButton`, sekunder
  `OutlinedButton`, aksi ringan `TextButton` dengan target sentuh 48/44 px;
  error state menampilkan pesan ramah dan tombol **Coba lagi**, empty state
  memakai kartu berikon dan judul yang konsisten.

## Pengelolaan paket, jadwal, dan jamaah (Travel)

Role `travel` dapat mengelola data milik tenantnya langsung dari Android dengan
allowlist dan validasi yang sama seperti web:

- **Paket**: tambah, edit, dan hapus paket. `travel_id` tidak pernah dikirim dari
  client (selalu mengikuti profil Travel pemilik akun); paket baru masuk status
  moderasi `draft` dengan `is_published=false`; kategori dipetakan dari tipe
  (`haji` → `haji_khusus`, selain itu `umrah`). Penghapusan ditolak server bila
  paket masih memiliki jamaah atau jadwal.
- **Jadwal**: tambah, edit, dan hapus jadwal untuk paket milik tenant. Waktu
  dinormalisasi ke `HH:MM:00` dan `package_id` wajib milik Travel sendiri.
- **Jamaah**: perbarui data administratif (`nik`, `passport_number`, `gender`,
  `phone`, `address`, `birth_date`, `package_id`, `status`) dan hapus data
  jamaah sesuai RLS pemilik tenant. `profile_id`, `travel_id`, `id`, dan `role`
  tidak pernah dikirim. Penambahan akun jamaah baru tetap dilakukan melalui web.

## Moderasi Platform Admin

Role `platform_admin` memiliki tab **Paket** untuk meninjau dan mengubah status
publikasi paket (`is_published`) dengan konfirmasi. Platform Admin juga dapat
menangguhkan Travel berstatus `verified` dengan alasan wajib; penangguhan tidak
memberi label `verified`/`rejected`. Verifikasi dan penolakan izin Travel tetap
wewenang akun Kemenhaj/Kemenag di web. Semua aksi mengikuti RLS dan trigger
server SAFAR.

## Unduhan APK

APK release tersedia di web SAFAR pada `/downloads/safar-android.apk` (tautan
"Unduh aplikasi Android" di halaman login). APK ini dibangun dengan
`--dart-define` proyek Supabase aktif dan menggunakan signing debug untuk
kebutuhan prototipe; bukan untuk publikasi Google Play.

- Build terakhir: 20 Desember 2026, `1.0.0+1`
- Ukuran: 56.191.312 byte (± 53,6 MB)
- SHA-256: `a7adfa677016179fd50f22fbc20ecc80fc9092dd15d52548ef43f42f42894ae2`
- Isi: tampilan baru (navbar atas + drawer ala sidebar web + bottom navigation beraksen role), katalog Paket publik dari RPC `get_public_packages`, booking paket jamaah via RPC `create_booking_request` + daftar pesanan, edit profil jamaah dengan allowlist web (NIK read-only), CRUD paket/jadwal/jamaah untuk Travel, moderasi publikasi paket + penangguhan Travel terverifikasi untuk Platform Admin, penyelarasan UI Tahap 1 (heading/label web, badge unread & Semua dibaca, filter notifikasi peran, waktu relatif, status badge, empty/error state), SAFAR AI interaktif (saran pertanyaan, salin jawaban, mulai ulang, indikator mengetik), login Google + email/kata sandi, serta tombol lihat/sembunyikan kata sandi

Setelah `flutter build apk --release` selesai, salin
`build/app/outputs/flutter-apk/app-release.apk` ke
`../public/downloads/safar-android.apk` agar tautan web menyajikan build terbaru.

## Struktur

- `lib/core/config`: konfigurasi runtime Supabase
- `lib/auth`: login, pemulihan sesi, dan validasi profil/role dari `profiles`
- `lib/data/repositories`: query Supabase, RPC booking, pembaruan profil, dan operasi dokumen/pembayaran
- `lib/core/validation`: validasi form, sanitasi payload booking/profil, dan aturan dokumen terverifikasi
- `lib/pages`: login, shell role, dashboard, halaman data, sheet booking paket/edit profil, serta sheet pengelolaan paket/jadwal/jamaah
- `lib/navigation`: bootstrap aplikasi dan navigasi role
- `test`: unit dan widget test lokal

## Perhatian integrasi

Kontrak data yang dipakai mengikuti service serta migration SAFAR yang ada di
repository. Migration tersebut tidak otomatis dijalankan dan keberadaannya
tidak membuktikan skema/policy Remote sudah terpasang. Login, pembacaan profil,
Storage, RPC, dan akses tiap role wajib diuji dengan akun staging sebelum
aplikasi dipakai. Bila Remote belum memiliki tabel/view/RPC/bucket atau RLS
yang diperlukan, fitur akan menampilkan error dari Supabase; aplikasi tidak
menonaktifkan RLS atau mengubah database.

## Login Google di Android

Halaman login menampilkan tombol **Masuk dengan Google** (Supabase OAuth) di
samping formulir email/kata sandi. Tombol mata pada kolom kata sandi dapat
menampilkan atau menyembunyikan sandi yang diketik.

OAuth memakai custom scheme `safar://login-callback` yang terdaftar pada
`android/app/src/main/AndroidManifest.xml` (intent-filter VIEW/BROWSABLE).
Pastikan URL berikut ada di Supabase Dashboard → Authentication → URL
Configuration untuk proyek yang dipakai:

- Site URL: `https://safar-hajj.vercel.app`
- Redirect URLs: `safar://login-callback`, `https://safar-hajj.vercel.app/**`

Akun yang dibuat lewat Google tidak memiliki kata sandi; gunakan tombol Google
yang sama di web dan Android.

## Pengujian

```powershell
flutter analyze
flutter test
flutter build apk --debug
```
