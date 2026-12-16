# Seed Demo Marketplace SAFAR

Dokumen ini menjelaskan cara mengisi data demo agar **Marketplace Jamaah** dan
halaman status jamaah langsung terisi saat presentasi.

Ada dua file seed, keduanya idempoten (aman dijalankan ulang):

| File | Isi | Wajib? |
| :--- | :--- | :--- |
| `supabase/seed_demo_marketplace.sql` | 1 travel terverifikasi, izin PPIU + PIHK, rekening transfer, 4 paket approved + published, dan agenda per paket | Ya |
| `supabase/seed_demo_booking.sql` | 1 akun jamaah dengan dokumen dan pembayaran berbagai status | Opsional, untuk demo status |
| `supabase/seed_demo_verifier.sql` | Akun `verifikator@safar.id` sebagai `kemenhaj_verifier` + 2 izin perpanjangan PPIU/PIHK berstatus `pending` untuk antrean verifikator | Opsional, untuk demo verifikasi |

> Ketiganya bukan migration. Jalankan lewat **Supabase Dashboard → SQL Editor**,
> bukan `supabase db push`, supaya data demo tidak ikut terpasang di semua
> environment.

---

## 1. Jalankan seed marketplace

Prasyarat: sudah ada minimal satu akun yang login (agar tabel `profiles` terisi).

1. Buka **Supabase Dashboard → SQL Editor → New query**.
2. Tempel seluruh isi `supabase/seed_demo_marketplace.sql`.
3. Klik **Run**.

Yang dibuat:

- Travel **Safar Travel Nusantara** dengan status `verified`.
- Izin **PPIU-2026-00123** dan **PIHK-2026-00456**, keduanya `verified` dan
  berlaku sampai 2 tahun ke depan.
- Rekening transfer manual: **BSI 7123456789** a.n. PT Safar Travel Nusantara.
- Empat paket `approved` + `published`:
  - Umrah Reguler 9 Hari — Rp 28.500.000 — 15 Januari 2027
  - Umrah Plus Turki 10 Hari — Rp 34.500.000 — 10 Februari 2027
  - Umrah Ramadhan 12 Hari — Rp 38.900.000 — 5 Maret 2027
  - Haji Khusus 25 Hari — Rp 165.000.000 — 10 Mei 2027
- Agenda publik untuk setiap paket (6–9 kegiatan).

Di aplikasi, Marketplace Jamaah menampilkan **daftar Travel terverifikasi lebih
dulu**. Jamaah membuka satu Travel untuk melihat paketnya, lalu memilih paket
dan melanjutkan pemesanan. Jadi paket tidak lagi tampil sebagai daftar campuran
di halaman awal marketplace.

Travel demo dimiliki oleh profil pertama yang belum memiliki travel. Role profil
tersebut tidak diubah.

---

## 2. Jalankan seed status jamaah (opsional)

Seed ini membuat satu akun memiliki:

- **Dokumen**: 3 `Lengkap`, 1 `Menunggu Verifikasi`, 1 `Ditolak`, 1 `Belum Ada`
  → progres 50%, status jamaah **Perlu Perbaikan**.
- **Pembayaran**: 1 `verified` (DP Rp 8.550.000), 1 `pending`
  (Rp 5.000.000), 1 `rejected` (Rp 2.500.000)
  → status pembayaran **Cicilan**, sisa tagihan Rp 19.950.000.
- **Termin**: DP 30% dan Pelunasan 70%.

Langkah:

1. Jalankan `supabase/seed_demo_marketplace.sql` lebih dulu.
2. Login ke aplikasi dengan **akun jamaah** yang ingin diisi datanya (minimal sekali).
3. Buka `supabase/seed_demo_booking.sql`, lalu isi email akun tujuan:

   ```sql
   v_target_email TEXT := 'email-akun-jamaah@gmail.com';
   ```

   Seed **tidak lagi** memakai pemilik Travel sebagai default. Akun harus
   ber-role `jamaah`; akun `platform_admin`/`travel` akan ditolak. Seed juga
   menolak akun yang sudah memiliki dokumen atau pembayaran nyata agar data
   tidak tertimpa.
4. Tempel ke SQL Editor, lalu **Run**.

Halaman yang langsung terisi untuk akun tersebut:

- `/jamaah/dashboard` — kartu tagihan, persentase berkas, dan info paket.
- `/jamaah/profil` — status keberangkatan dan status pembayaran.
- `/jamaah/dokumen` — daftar 6 dokumen dengan status berbeda.
- `/jamaah/pembayaran` — riwayat transfer verified/pending/rejected.
- `/jamaah/jadwal` — agenda paket yang dipilih.

Akun yang belum diisi seed tetap menampilkan empty state **Paket Belum Dipilih**
dan bisa dipakai untuk mendemokan alur booking dari awal.

---

## 2.5 Menyiapkan akun & antrean Verifikator Kemenhaj/Kemenag

Akun demo verifikator sudah tersedia di Supabase Auth:

| Email | Password | Role | Institusi |
| :--- | :--- | :--- | :--- |
| `verifikator@safar.id` | `SafarVerifikator2026!` | `kemenhaj_verifier` | Kemenag RI (Demo) |

Untuk mengisi antrean verifikasi dengan pengajuan perpanjangan izin:

1. Pastikan `seed_demo_marketplace.sql` sudah dijalankan.
2. Buka `supabase/seed_demo_verifier.sql`, tempel ke **SQL Editor**, lalu **Run**.
3. Login sebagai `verifikator@safar.id`, lalu buka `/verifier/antrean`.

Yang dibuat seed verifier:

- 2 izin `pending` untuk **Safar Travel Nusantara**:
  - PPIU (Umrah) — `PPIU-2027-00124`
  - PIHK (Haji Khusus) — `PIHK-2027-00457`
- Dokumen PDF demo tersimpan di bucket privat `travel-assets` pada folder
  `a1111111-1111-4111-8111-111111111111/licenses/`.

Menyetujui izin perpanjangan otomatis mengubah izin verified lama menjadi
`expired` dan mempertahankan Travel tetap `verified`; menolaknya tidak
menurunkan status Travel selama izin verified lama masih berlaku.

## 3. Menghubungkan akun Travel ke katalog demo

Katalog demo awalnya dimiliki profil pertama yang belum punya travel. Untuk
memakai akun Travel tertentu (misalnya `safarhajj20@gmail.com`):

1. Login minimal sekali dengan akun tersebut agar baris `profiles` tersedia.
2. Pastikan role-nya `travel` (lihat `docs/PANDUAN-GOOGLE-LOGIN-DAN-ROLE.md`).
3. Jalankan SQL berikut di **SQL Editor**:

   ```sql
   UPDATE public.travels t
   SET owner_profile_id = p.id,
       updated_at = NOW()
   FROM public.profiles p
   JOIN auth.users u ON u.id = p.id
   WHERE t.id = 'a1111111-1111-4111-8111-111111111111'
     AND lower(u.email) = lower('safarhajj20@gmail.com')
     AND p.role = 'travel';
   ```

4. Cek hasilnya:

   ```sql
   SELECT t.name, t.verification_status, p.full_name, u.email, p.role
   FROM public.travels t
   JOIN public.profiles p ON p.id = t.owner_profile_id
   JOIN auth.users u ON u.id = p.id
   WHERE t.id = 'a1111111-1111-4111-8111-111111111111';
   ```

Setelah itu akun Travel tersebut langsung melihat 4 paket demo, izin PPIU/PIHK,
rekening transfer, agenda, serta data jamaah demo di portal `/travel`.
Satu profil hanya boleh memiliki satu Travel (`travels.owner_profile_id` unik).

### Pembagian tugas Platform Admin dan Travel

| Kebutuhan | Dikerjakan oleh | Halaman |
| :--- | :--- | :--- |
| Mengelola akun & profil Travel | Platform Admin | `/platform/pengguna` (hanya akun Travel) |
| Melihat daftar jamaah per Travel | Platform Admin (hanya baca) | `/platform/travel/:id/jamaah` |
| Memantau **jumlah** jamaah per Travel | Platform Admin (hanya baca) | `/platform/travel` dan detail Travel |
| Mendaftarkan & mengelola data jamaah | Travel pemilik | `/travel/jamaah` |
| Verifikasi dokumen jamaah | Travel pemilik | `/travel/dokumen` |

Platform Admin **tidak** mengubah data pribadi jamaah. Halaman daftar jamaah
Platform Admin hanya menampilkan nama, paket, status, dan tanggal daftar; tanpa
NIK, paspor, kontak, dokumen, atau pembayaran. Angka agregat berasal dari RPC
`get_travel_jamaah_counts()`.

---

## 4. Membersihkan data demo

Hapus data booking demo (tidak menyentuh data asli):

```sql
-- Hanya baris demo yang ditandai 'demo/' dan 'DEMO-%'.
DELETE FROM public.payments
WHERE proof_file_path LIKE 'demo/%';

DELETE FROM public.installment_terms
WHERE notes LIKE 'DEMO-%';

DELETE FROM public.documents
WHERE file_path LIKE 'demo/%';

-- Hapus baris jamaah demo bila memakai UUID bawaan seed.
DELETE FROM public.jamaah
WHERE id = 'e1111111-1111-4111-8111-111111111111';
```

Hapus katalog demo:

```sql
DELETE FROM public.travels
WHERE id = 'a1111111-1111-4111-8111-111111111111';
```

Paket, izin, rekening, dan agenda ikut terhapus karena memakai
`ON DELETE CASCADE`/relasi ke travel tersebut.

---

## 5. Catatan penting

- Marketplace hanya menampilkan paket yang memenuhi **semua** syarat:
  `is_published = true`, `moderation_status = 'approved'`, travel
  `verification_status = 'verified'`, izin sesuai kategori masih berlaku, dan
  tanggal keberangkatan belum lewat.
- Sisa kuota di RPC publik dihitung dari tabel **`orders`** (model baru), bukan
  dari tabel lama `public.jamaah`. Seed booking saat ini mengisi tabel lama
  karena halaman jamaah yang ada masih membacanya. Karena itu `seats_left` di
  marketplace belum berkurang saat seed booking dijalankan.
- Jika tanggal seed sudah lewat, ubah `departure_date`/`return_date` di file
  seed, lalu jalankan ulang.
