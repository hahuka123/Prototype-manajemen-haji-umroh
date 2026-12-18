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

Untuk mengaktifkan model AI eksternal, atur secret server `AI_API_KEY`,
`AI_MODEL`, dan opsional `AI_BASE_URL` pada proyek Supabase (lihat bagian
SAFAR AI di README utama). API key tidak boleh dimasukkan ke aplikasi/APK.

## Unduhan APK

APK release tersedia di web SAFAR pada `/downloads/safar-android.apk` (tautan
"Unduh aplikasi Android" di halaman login). APK ini dibangun dengan
`--dart-define` proyek Supabase aktif dan menggunakan signing debug untuk
kebutuhan prototipe; bukan untuk publikasi Google Play.

- Build terakhir: 18 Desember 2026, `1.0.0+1`
- Ukuran: 54.027.616 byte (± 51,5 MB)
- SHA-256: `aa8dfb7cae79f74cd5ce8a44c55ee27d0882d806683432ddcc76b7404187900c`
- Isi: tampilan baru (navbar atas + drawer ala sidebar web + bottom navigation beraksen role), katalog Paket publik dari RPC `get_public_packages`, SAFAR AI interaktif (saran pertanyaan, salin jawaban, mulai ulang, indikator mengetik), login Google + email/kata sandi, serta tombol lihat/sembunyikan kata sandi

Setelah `flutter build apk --release` selesai, salin
`build/app/outputs/flutter-apk/app-release.apk` ke
`../public/downloads/safar-android.apk` agar tautan web menyajikan build terbaru.

## Struktur

- `lib/core/config`: konfigurasi runtime Supabase
- `lib/auth`: login, pemulihan sesi, dan validasi profil/role dari `profiles`
- `lib/data/repositories`: query Supabase dan operasi dokumen/pembayaran
- `lib/core/validation`: validasi form dan aturan dokumen terverifikasi
- `lib/pages`: login, shell role, dashboard, dan halaman data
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
