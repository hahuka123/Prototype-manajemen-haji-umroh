# Seed Demo Marketplace SAFAR

Dokumen ini menjelaskan cara mengisi data demo agar **Marketplace Jamaah** dan
halaman status jamaah langsung terisi saat presentasi.

Ada dua file seed, keduanya idempoten (aman dijalankan ulang):

| File | Isi | Wajib? |
| :--- | :--- | :--- |
| `supabase/seed_demo_marketplace.sql` | 1 travel terverifikasi, izin PPIU + PIHK, rekening transfer, 4 paket approved + published, dan agenda per paket | Ya |
| `supabase/seed_demo_booking.sql` | 1 akun jamaah dengan dokumen dan pembayaran berbagai status | Opsional, untuk demo status |

> Keduanya bukan migration. Jalankan lewat **Supabase Dashboard → SQL Editor**,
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
2. Login ke aplikasi dengan akun yang ingin diisi datanya (minimal sekali).
3. Buka `supabase/seed_demo_booking.sql`.
4. Secara default seed memilih **pemilik travel demo**. Untuk akun lain, isi:

   ```sql
   v_target_email TEXT := 'email-akun-anda@gmail.com';
   ```

5. Tempel ke SQL Editor, lalu **Run**.

Halaman yang langsung terisi untuk akun tersebut:

- `/jamaah/dashboard` — kartu tagihan, persentase berkas, dan info paket.
- `/jamaah/profil` — status keberangkatan dan status pembayaran.
- `/jamaah/dokumen` — daftar 6 dokumen dengan status berbeda.
- `/jamaah/pembayaran` — riwayat transfer verified/pending/rejected.
- `/jamaah/jadwal` — agenda paket yang dipilih.

Akun yang belum diisi seed tetap menampilkan empty state **Paket Belum Dipilih**
dan bisa dipakai untuk mendemokan alur booking dari awal.

---

## 3. Membersihkan data demo

Hapus data booking demo (tidak menyentuh data asli):

```sql
-- Ganti UUID dengan ID jamaah demo bila perlu.
DELETE FROM public.payments
WHERE jamaah_id = 'e1111111-1111-4111-8111-111111111111'
  AND proof_file_path LIKE 'demo/%';

DELETE FROM public.installment_terms
WHERE jamaah_id = 'e1111111-1111-4111-8111-111111111111'
  AND notes LIKE 'DEMO-%';

DELETE FROM public.documents
WHERE jamaah_id = 'e1111111-1111-4111-8111-111111111111'
  AND file_path LIKE 'demo/%';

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

## 4. Catatan penting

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
