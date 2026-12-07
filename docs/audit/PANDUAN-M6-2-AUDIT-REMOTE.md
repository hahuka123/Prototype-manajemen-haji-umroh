# Panduan M6-2 — Audit Metadata Remote SAFAR

## Tujuan dan batas

File [M6-2-supabase-remote-readonly.sql](./M6-2-supabase-remote-readonly.sql) menyiapkan query metadata yang belum memiliki hasil lengkap: Query 1–5 dan 10–12. Jalankan secara manual di Supabase Dashboard SQL Editor. Asisten tidak membuat koneksi atau menjalankan query ke database.

Semua statement dalam file adalah `SELECT` ke katalog PostgreSQL/`information_schema`. Query tidak memilih baris operasional jamaah, profil, pembayaran, dokumen, pengguna Auth, atau objek Storage. Metadata trigger pada schema `auth` dan `storage` hanya menunjukkan definisi trigger dan nama fungsi terkait, bukan isi tabel atau objek.

Query 6 dan 13–15 tidak disertakan karena hasilnya telah dilaporkan tersedia. Query 7–9 dan 16 juga tidak diulang: hasilnya pernah dijalankan, tetapi laporan sebelumnya menyebut detail yang tersimpan tidak lengkap. Tahap ini hanya melengkapi Query 1–5 dan 10–12.

## Daftar query dan urutan

Jalankan satu per satu sesuai nomor, lalu simpan setiap hasil bersama nomor query:

| Urutan | Query | Tujuan |
|---:|---:|---|
| 1 | 1 | Inventaris ordinary/partitioned table, view, materialized view, dan foreign table melalui `pg_class`/`pg_namespace`. |
| 2 | 2 | Nama kolom dan tipe datanya; tidak memilih nilai default atau isi kolom. |
| 3 | 3 | Jenis dan sifat constraint yang dideklarasikan. |
| 4 | 4 | Foreign key serta tabel dan kolom yang dirujuk. |
| 5 | 5 | Index, status primary/unique/valid/ready, dan definisinya. |
| 6 | 10 | Signature dan return type function/procedure, `SECURITY DEFINER`, ACL, serta entri `search_path` eksplisit saja. |
| 7 | 11 | Hak `EXECUTE` yang terlihat dalam `information_schema`. |
| 8 | 12 | Trigger non-internal, kode mode aktif, fungsi pemicu, dan definisi trigger. |

Query 10 mengembalikan `NULL` pada `search_path_setting` bila function tidak memiliki nilai eksplisit pada konfigurasinya. Itu bukan bukti bahwa `search_path` efektif aman; hasil perlu dinilai bersama konteks role dan konfigurasi database. Query 10–11 hanya melaporkan metadata yang dapat dilihat oleh role SQL Editor.

## Memastikan proyek Supabase yang benar

1. Buka Supabase Dashboard dan pilih proyek SAFAR yang sudah digunakan aplikasi—jangan membuat proyek baru.
2. Cocokkan nama proyek **dan project reference/ID** dengan catatan proyek atau konfigurasi publik aplikasi yang sudah diketahui. Jangan menyalin atau membagikan anon key, password, token, maupun service-role key sebagai cara verifikasi.
3. Pastikan indikator proyek di Dashboard tetap menunjukkan proyek dan lingkungan yang dimaksud sebelum membuka SQL Editor.
4. Jika identitas proyek tidak dapat dipastikan, berhenti dan jangan jalankan query.

## Menjalankan dan menyalin hasil

1. Buka **SQL Editor** pada proyek yang telah dipastikan.
2. Buka file SQL lokal, salin hanya satu blok query bernomor, termasuk tidak perlu menyalin komentar jika tidak diinginkan.
3. Jalankan query tersebut, lalu simpan hasil tabel beserta nomor query. Ulangi untuk urutan berikutnya.
4. Jangan menggabungkan atau mengubah query menjadi pembacaan tabel aplikasi. Jika query gagal karena privilege atau objek tidak tersedia, catat nomor query dan pesan error yang tidak mengandung rahasia; jangan menggantinya dengan query yang lebih luas.
5. Simpan hasil sebagai berkas lokal yang diberi nama netral, misalnya `M6-2-query-01.csv` hingga `M6-2-query-12.csv` (hanya untuk nomor yang dijalankan), atau satu dokumen teks dengan judul per nomor. Jangan unggah hasil ke repositori publik.
6. Sertakan nama kolom dan semua baris metadata yang dikembalikan agar hasil dapat dibandingkan. Jika jumlah hasil besar, simpan ekspor lokal tanpa menyunting struktur; pastikan hanya hasil metadata dari query ini yang dimasukkan.

Query-query ini hanya memilih metadata skema dan privilege. Jika hasil yang terlihat justru memuat nilai pribadi, kredensial, isi objek, atau informasi yang tidak diperkirakan, hentikan penyalinan dan jangan bagikan hasil tersebut; catat nomor query dan minta peninjauan sebelum melanjutkan.

## Batas interpretasi

- Hasil metadata Remote menunjukkan objek yang dapat dilihat pada saat query dijalankan; hasil itu tidak membuktikan perilaku runtime atau semua hak dari role lain.
- Bila daftar objek kosong atau sebagian, catat persis hasil/error; jangan simpulkan objek tidak ada sebelum mempertimbangkan hak metadata SQL Editor.
- Query ini tidak memeriksa konfigurasi provider Google Auth, akun, isi file, maupun validitas kebijakan melalui simulasi role.
- Jangan melakukan perubahan schema, policy, GRANT, role, akun, bucket, data, atau migration sebagai bagian dari tahap audit ini.
