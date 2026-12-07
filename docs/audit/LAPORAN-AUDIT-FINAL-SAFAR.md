# Laporan Audit Final Database Supabase SAFAR

**Tanggal:** 7 Desember 2026
**Mode:** Read-only
**Batas audit:** Bukti Remote yang diberikan pemilik proyek dan peninjauan migration lokal. Tidak ada koneksi atau query ke Supabase Remote pada audit ini.

> **Cara membaca laporan:** Fakta Remote dibatasi pada hasil yang secara eksplisit disebutkan. Migration lokal menunjukkan rancangan/perubahan yang ada di repository, bukan bukti bahwa perubahan itu sudah diterapkan ke produksi. Hasil Query 7–9 dan 16 disebut tersedia, tetapi tabel hasilnya tidak lengkap dalam bukti yang dapat ditinjau di sini; isi yang tidak terlihat tidak diasumsikan.

## 1. Ringkasan eksekutif

Database produksi telah memiliki setidaknya **11 versi migration** menurut Query 13–14. Enum `user_role` yang dilaporkan Remote berisi `admin` dan `jamaah`, sedangkan rancangan migration lokal terbaru menggunakan `platform_admin`, `travel`, dan `jamaah`. Ini adalah ketidaksesuaian penting yang dapat memengaruhi otorisasi dan akses akun lama saat transisi.

Hasil Query 15 yang diberikan mengonfirmasi bucket `documents` dan `payment-proofs` sebagai privat. Namun, status policy Storage, akses signed URL, dan status bucket lain tidak dapat dipastikan dari ringkasan yang tersedia. Query 7–9 dan Query 16 pernah dijalankan, tetapi detail barisnya tidak cukup lengkap untuk menyimpulkan kebijakan/grant atau status RLS per tabel.

Repository lokal memiliki 15 file migration. Di dalamnya ada fondasi role tiga jenis, tenant Travel, verifikasi, katalog publik, dokumen, pembayaran dan cicilan. Namun, **tidak ditemukan tabel booking** dalam migration lokal yang diperiksa, dan kuota paket belum terlihat sebagai reservasi kursi yang atomik. Kesiapan produksi belum dapat dinyatakan sampai perbedaan role, migration, RLS/grant, function, trigger, dan policy Storage Remote dicocokkan secara lengkap.

## 2. Kondisi aktual database produksi

| Area | Fakta dari bukti Remote yang diberikan | Batas kesimpulan |
|---|---|---|
| Migration history | Query 13–14 menemukan **11 versi migration**. | Nomor/versi individual tidak tersedia dalam ringkasan ini, jadi tidak dapat dipetakan ke file lokal. |
| Role enum | `user_role`: `admin`, `jamaah`. | Tidak membuktikan role yang tersimpan pada profil atau jumlah akun per role. |
| Enum operasional | `document_status`: `Belum Ada`, `Menunggu Verifikasi`, `Lengkap`, `Ditolak`; `document_type`: `ktp`, `kk`, `passport`, `foto`, `buku-nikah`, `kesehatan`; `jamaah_status`: `Pendaftaran`, `Dokumen Diproses`, `Belum Lunas`, `Siap Berangkat`, `Sudah Berangkat`, `Selesai`, `Dokumen Terverifikasi`, `Perlu Perbaikan`. Enum pembayaran dan ML dilaporkan tersedia. | Label lengkap enum pembayaran dan ML tidak disertakan. Enum verifikasi Travel tidak disebutkan; keberadaan atau ketiadaannya tidak disimpulkan. |
| RLS dan GRANT | Hasil Query 7, 8, 9, dan 16 tersedia, tetapi bagian tabel yang dapat ditinjau di sini tidak lengkap. | Tidak dapat menyatakan policy/grant mana yang ada atau RLS aktif pada tabel tertentu di produksi. |
| Storage | Query 15 menunjukkan `documents` dan `payment-proofs` privat. | Tidak menyimpulkan bucket itu satu-satunya bucket, dan tidak menyimpulkan policy object atau signed URL aman. |
| Struktur tabel, constraint, index, function, trigger | Query 1–5 dan 10–12 belum tersedia secara lengkap. | Struktur dan perilaku Remote pada area tersebut belum terverifikasi. |

Query 6, 7–9, dan 13–16 dirangkum dalam bukti yang diberikan pemilik proyek. File [M6-1-supabase-remote-readonly.sql](./M6-1-supabase-remote-readonly.sql) memuat definisi query audit tersebut; file ini tidak dijalankan selama audit final.

## 3. Hasil audit keamanan RLS dan GRANT

### Remote

Keberadaan hasil Query 7–9 dan inventaris status RLS Query 16 diakui, tetapi rincian policy, grantee, privilege, dan status per tabel tidak tersedia secara utuh untuk evaluasi. Karena itu:

- Tidak ada klaim bahwa RLS produksi aktif atau nonaktif pada tabel tertentu.
- Tidak ada klaim bahwa GRANT Remote aman atau berlebihan.
- Tidak ada kesimpulan bahwa Travel A dan Travel B sudah berhasil diuji silang.

### Migration lokal

Migration RLS lokal mengaktifkan RLS pada tabel operasional dan memberikan hak tabel kepada `authenticated`. Salah satu kombinasi yang perlu perhatian adalah grant `SELECT` pada `travels` bersama policy SELECT bagi semua pengguna terautentikasi untuk baris Travel berstatus `verified`. Policy baris membatasi **baris**, bukan **kolom**; jika pola ini diterapkan, pengguna terautentikasi dapat meminta kolom internal dari baris terverifikasi, bukan hanya atribut katalog. Kolom seperti `legal_doc_path`, `rejection_reason`, `email`, dan `verified_by` ada pada skema lokal. RPC katalog publik lokal mengembalikan proyeksi kolom yang lebih terbatas, tetapi tidak meniadakan akses langsung tabel yang diberikan policy/grant tadi.

Bukti lokal: grant dan policy `travels` pada [20261205120200_safar_rls_storage.sql](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L34) dan skema `travels` pada [20261205120000_safar_core_schema.sql](../../supabase/migrations/20261205120000_safar_core_schema.sql#L122). Ini adalah **indikasi risiko lokal bersyarat**, bukan bukti bahwa grant/policy yang sama sedang aktif di Remote.

## 4. Hasil audit role dan multi-tenant

### Role

- **Remote:** `user_role` dilaporkan hanya memiliki `admin` dan `jamaah`.
- **Migration lokal terbaru:** `user_role` menggunakan `platform_admin`, `travel`, dan `jamaah` ([core schema](../../supabase/migrations/20261205120000_safar_core_schema.sql#L21)).
- Helper otorisasi lokal `is_platform_admin()` memeriksa nilai `platform_admin`; helper pemilik Travel mensyaratkan role `travel` ([triggers/functions](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L79), [helper Travel](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L96)).
- Migration lokal menambahkan nilai role baru, tetapi tidak memetakan baris profil lama dari `admin` ke `platform_admin`. Tidak ada data profil yang diperiksa, sehingga keberadaan profil ber-role `admin` tidak diklaim; dampak berikut bersifat kondisional.

Jika profil produksi lama memakai `admin`, helper baru yang hanya mencari `platform_admin` tidak akan mengenalinya sebagai Platform Admin. Sebaliknya, bila enum Remote belum memiliki nilai `travel`, fungsi/provisioning Travel versi lokal belum kompatibel dengan skema tersebut. Kedua kemungkinan perlu direncanakan agar tidak mengunci akses administrator atau memberikan role secara tidak semestinya.

### Isolasi tenant

Rancangan lokal menghubungkan jamaah ke `travel_id`, menerapkan policy Travel berdasarkan `is_travel_owner(...)`, dan menyinkronkan tenant jamaah dari paket melalui trigger. Jamaah membaca data dirinya berdasarkan `profile_id = auth.uid()`. Trigger lokal juga mencegah pemindahan jamaah ke paket Travel lain ([RLS lokal](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L214), [sinkronisasi tenant](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L360)).

Ini menunjukkan pola isolasi yang dimaksud, bukan bukti isolasi Remote. Hasil Query 7 dan 16 yang lengkap diperlukan untuk memastikan policy tersebut benar-benar ada dan RLS menyala pada tabel yang relevan.

## 5. Hasil audit dokumen dan Storage

### Remote

Query 15 mengonfirmasi bucket `documents` dan `payment-proofs` berstatus privat pada hasil yang diberikan. Status privat mengurangi akses publik langsung, tetapi **tidak dengan sendirinya membuktikan** policy `storage.objects` membatasi akses per jamaah/Travel atau bahwa signed URL mempunyai masa berlaku dan distribusi yang aman. Detail policy Storage dari Query 7 tidak cukup terlihat untuk verifikasi tersebut.

### Migration lokal

Migration lokal mendefinisikan empat bucket: `documents`, `payment-proofs`, `travel-assets` privat, dan `travel-logos` publik. Policy lokal mengaitkan path dokumen/bukti pembayaran dengan ID jamaah dan aset Travel dengan ID Travel ([bucket dan policy Storage](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L455)). Hasil Remote yang tersedia hanya menyebut dua bucket; karena hasil dapat terpotong, keberadaan atau ketiadaan dua bucket lainnya **belum dapat dipastikan**.

Policy lokal memberi Travel `FOR ALL` pada dokumen milik jamaah tenant tersebut, sementara grant tabel `documents` mencakup `DELETE`. Trigger proteksi dokumen lokal dipasang untuk INSERT/UPDATE, bukan DELETE. Jika migration itu aktif, Travel dapat menghapus record dokumen tenant-nya; policy objek Storage `FOR ALL` juga mencakup operasi hapus pada path yang lolos pemeriksaan. Ini bukan kebocoran lintas tenant yang terbukti, tetapi berisiko menghilangkan jejak audit dokumen. Bukti: grant pada [RLS/Storage lokal](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L38), policy dokumen pada [RLS/Storage lokal](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L252), trigger pada [proteksi dokumen](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L453).

## 6. Hasil audit pembayaran dan cicilan

Migration lokal menyediakan `payments` dan `installment_terms`, dengan relasi ke jamaah dan status pembayaran. Trigger validasi lokal mencocokkan `jamaah_id` dengan pemilik termin, menolak nominal tidak valid, serta membatasi akumulasi pembayaran `pending` dan `verified` agar tidak melebihi target termin maupun harga paket ([skema](../../supabase/migrations/20261205120000_safar_core_schema.sql#L237), [integritas pembayaran](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L503)).

Catatan integritas lokal:

- `payments.installment_term_id` nullable. Trigger menerima pembayaran bertipe `installment` tanpa termin dengan kembali setelah validasi batas harga paket. Jika bisnis mewajibkan setiap cicilan terikat ke jadwal jatuh tempo, kondisi ini dapat membuat cicilan tidak masuk ke ringkasan termin/pengingat yang sesuai.
- Ringkasan tagihan lokal menghitung pembayaran terverifikasi sebagai jumlah yang dibayar; status `pending` dipisahkan dan tidak dihitung sebagai lunas ([view ringkasan](../../supabase/migrations/20261205120000_safar_core_schema.sql#L371)).
- Hak dan trigger tersebut adalah definisi lokal. Function, trigger, policy, dan data pembayaran Remote tidak dapat diverifikasi dari bukti Query 10–12 yang belum tersedia.
- Tidak ada pengujian transaksi konkuren terhadap produksi. Keberadaan trigger di repository bukan hasil uji pada Remote.

## 7. Hasil audit booking, kuota, dan jadwal

Pada migration lokal yang diperiksa, relasi pendaftaran memakai `jamaah.package_id`; tidak ditemukan tabel `bookings`. Paket menyimpan `quota`, tanggal keberangkatan/kepulangan, dan jadwal tersimpan per paket. `quota` nullable dan hanya dibatasi positif bila nilainya terisi ([paket dan jadwal](../../supabase/migrations/20261205120000_safar_core_schema.sql#L147), [jamaah](../../supabase/migrations/20261205120000_safar_core_schema.sql#L197)).

Katalog lokal menghitung jumlah jamaah terdaftar untuk paket, tetapi model tersebut bukan lifecycle booking/reservasi. Dalam file migration yang diperiksa tidak terlihat mekanisme yang mengunci atau mereservasi kursi secara atomik saat pendaftaran bersamaan. Ini berpotensi menyebabkan jumlah pendaftar melebihi kuota. Data kota/kabupaten dan koordinat terstruktur juga tidak tampak pada skema inti; alamat yang tersedia berupa teks bebas.

Ini adalah temuan tentang **skema lokal**. Query 1–5 belum tersedia secara lengkap, sehingga keadaan tabel/constraint/index Remote—termasuk kemungkinan tabel booking tambahan—belum terverifikasi.

## 8. Hasil audit function dan trigger

### Bukti lokal yang mendukung

- Trigger signup membuat profil ber-role `jamaah` dan mengabaikan metadata role dari client.
- Perubahan role dan status verifikasi Travel dilindungi trigger; provisioning role Travel dibatasi untuk aktor tepercaya/Platform Admin.
- Helper dan trigger sensitif pada migration terbaru memakai `SECURITY DEFINER` dengan `search_path = ''` dan beberapa function internal mencabut EXECUTE dari role publik/anon/authenticated.
- RPC katalog publik membatasi hasil pada Travel terverifikasi/paket terpublikasi dan memilih kolom tertentu, serta memakai `search_path = ''` ([katalog publik](../../supabase/migrations/20261205120300_safar_public_catalog.sql#L12)).

Rujukan: [signup dan role](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L48), [proteksi role](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L149), [verifikasi Travel](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L176).

### Catatan function pengingat cicilan

Migration lama mendefinisikan `process_installment_reminders()` tanpa argumen, ber-`SECURITY DEFINER`, dengan `search_path = public, pg_temp`, dan memberikan EXECUTE kepada `authenticated` dengan pemeriksaan `is_admin()` di dalam fungsi ([migration lama](../../supabase/migrations/20261025100000_create_installment_reminder_function.sql#L22)). Migration terbaru mendefinisikan overload `process_installment_reminders(target_travel_id UUID DEFAULT NULL)` dengan pembatasan scope Travel/Platform Admin/service role, tetapi tidak menghapus signature tanpa argumen ([migration terbaru](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L865)).

Jika kedua migration diterapkan berurutan, kedua signature dapat tetap ada. Ini menyisakan jalur legacy dengan helper/otorisasi dan konfigurasi `search_path` berbeda; perlu diperiksa apakah masih diperlukan dan apakah pemanggilan RPC tanpa argumen menjadi ambigu. Tidak ada bukti bahwa kedua signature tersebut ada di Remote.

### Remote

Query 10–12 belum tersedia secara lengkap. Karena itu daftar function, hak EXECUTE aktual, status `SECURITY DEFINER`, konfigurasi, dan trigger Remote **belum terverifikasi**.

## 9. Kesesuaian migration lokal dan Remote

Repository memuat 15 file migration berikut:

1. [20261019100000_add_quota_to_packages.sql](../../supabase/migrations/20261019100000_add_quota_to_packages.sql)
2. [20261019120000_add_package_quota_stats_function.sql](../../supabase/migrations/20261019120000_add_package_quota_stats_function.sql)
3. [20261021100000_update_jamaah_document_verification_status.sql](../../supabase/migrations/20261021100000_update_jamaah_document_verification_status.sql)
4. [20261024100000_create_installment_terms_schema.sql](../../supabase/migrations/20261024100000_create_installment_terms_schema.sql)
5. [20261024110000_create_notifications_schema.sql](../../supabase/migrations/20261024110000_create_notifications_schema.sql)
6. [20261025100000_create_installment_reminder_function.sql](../../supabase/migrations/20261025100000_create_installment_reminder_function.sql)
7. [20261028180000_create_admin_and_document_notification_triggers.sql](../../supabase/migrations/20261028180000_create_admin_and_document_notification_triggers.sql)
8. [20261030100000_update_notifications_constraint_and_secure_notify_admins.sql](../../supabase/migrations/20261030100000_update_notifications_constraint_and_secure_notify_admins.sql)
9. [20261101120000_create_payment_term_integrity_trigger.sql](../../supabase/migrations/20261101120000_create_payment_term_integrity_trigger.sql)
10. [20261115120000_create_ml_risk_prediction_schema.sql](../../supabase/migrations/20261115120000_create_ml_risk_prediction_schema.sql)
11. [20261116143000_add_jamaah_onboarding_rls_policies.sql](../../supabase/migrations/20261116143000_add_jamaah_onboarding_rls_policies.sql)
12. [20261205120000_safar_core_schema.sql](../../supabase/migrations/20261205120000_safar_core_schema.sql)
13. [20261205120100_safar_triggers_functions.sql](../../supabase/migrations/20261205120100_safar_triggers_functions.sql)
14. [20261205120200_safar_rls_storage.sql](../../supabase/migrations/20261205120200_safar_rls_storage.sql)
15. [20261205120300_safar_public_catalog.sql](../../supabase/migrations/20261205120300_safar_public_catalog.sql)

Remote memiliki 11 versi menurut hasil yang diberikan. Karena daftar versi individual tidak tersedia, jumlah 11 **tidak cukup** untuk menyatakan file lokal mana yang sudah atau belum diterapkan. Perbedaan role enum merupakan ketidaksesuaian yang terbukti antara enum Remote yang dilaporkan dan definisi migration lokal; selain itu, perbedaan kolom, constraint, function, dan policy belum dapat dihitung.

## 10. Temuan berdasarkan tingkat risiko

### TINGGI — Ketidakcocokan enum role berisiko memutus otorisasi lama

- **Bukti aktual:** Enum Remote dilaporkan `admin`, `jamaah`; migration lokal mengandalkan `platform_admin`, `travel`, `jamaah`. Helper lokal mengecek `platform_admin`; provisioning Travel mengubah role ke `travel`.
- **Risiko:** Profil lama ber-role `admin` tidak otomatis menjadi `platform_admin`; role `travel` mungkin belum tersedia pada Remote yang dilaporkan.
- **Dampak SAFAR:** Administrator lama dapat kehilangan akses pada implementasi baru; provisioning dan policy Travel dapat gagal atau tidak berfungsi.
- **Rekomendasi minimal:** Sebelum perubahan schema, siapkan pemetaan kompatibilitas role dan proses bootstrap administrator yang terkontrol; validasi semua jalur otorisasi di staging. Jangan mengubah enum/role produksi tanpa rencana dan persetujuan terpisah.
- **Bukti pendukung:** Enum Remote yang diberikan; [role lokal](../../supabase/migrations/20261205120000_safar_core_schema.sql#L21), [helper/provisioning](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L79).

### TINGGI — Pembacaan kolom internal Travel terbuka pada rancangan lokal

- **Bukti aktual lokal:** Grant SELECT tabel `travels` untuk `authenticated` dan policy SELECT seluruh baris `verified`; kolom internal ada pada skema tabel.
- **Risiko:** Jika definisi lokal tersebut aktif di Remote, pengguna authenticated bisa membaca kolom selain yang semestinya ditampilkan katalog, termasuk path dokumen legalitas dan metadata internal.
- **Dampak SAFAR:** Kerahasiaan dokumen/legalitas dan informasi internal Travel dapat berkurang; bucket privat tidak menghilangkan paparan nama/path kolom.
- **Rekomendasi minimal:** Jadikan view/RPC proyeksi publik sebagai satu-satunya antarmuka katalog dan cabut akses langsung kolom internal dengan privilege kolom/policy yang sesuai. Pertahankan jalur admin untuk verifikasi.
- **Status Remote:** Belum dapat dipastikan dari rincian Query 7–9 yang dapat ditinjau.
- **Bukti pendukung:** [grant dan policy `travels`](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L34), [skema `travels`](../../supabase/migrations/20261205120000_safar_core_schema.sql#L122), [RPC katalog](../../supabase/migrations/20261205120300_safar_public_catalog.sql#L12).

### SEDANG — Dokumen dapat dihapus oleh Travel pada rancangan lokal

- **Bukti aktual lokal:** Grant `DELETE` pada `documents`, policy Travel `FOR ALL` untuk jamaah tenant-nya, serta tidak ada proteksi DELETE pada trigger verifikasi dokumen.
- **Risiko:** Record dokumen dan objek Storage terkait dapat dihapus oleh tenant pemilik tanpa jejak audit yang dibuktikan oleh migration ini.
- **Dampak SAFAR:** Riwayat pemeriksaan legalitas jamaah dapat hilang; ini mempersulit penanganan sengketa dan audit kepatuhan.
- **Rekomendasi minimal:** Tinjau kebutuhan DELETE; utamakan soft-delete/retensi dan audit log. Pisahkan hak upload/update dari hak menghapus, dan uji konsistensi penghapusan record dengan objek Storage.
- **Status Remote:** Belum dipastikan.
- **Bukti pendukung:** [grant dokumen](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L38), [policy Travel dokumen](../../supabase/migrations/20261205120200_safar_rls_storage.sql#L252), [trigger dokumen](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L453).

### SEDANG — Kuota paket belum menjadi reservasi kursi yang atomik

- **Bukti aktual lokal:** `quota` nullable; tidak ditemukan tabel `bookings` pada migration lokal; katalog menghitung jumlah jamaah, tetapi tidak ditemukan mekanisme penguncian/reservasi kursi saat pendaftaran serentak.
- **Risiko:** Pendaftaran bersamaan dapat melampaui kuota atau tidak memiliki status reservasi/kedaluwarsa yang dapat dipulihkan.
- **Dampak SAFAR:** Travel dapat menerima lebih banyak jamaah daripada kapasitas paket; pembatalan dan status booking tidak terdokumentasi sebagai lifecycle tersendiri.
- **Rekomendasi minimal:** Tentukan lifecycle booking/reservasi dan buat kontrol kuota transaksional yang atomik sebelum membuka pemesanan marketplace.
- **Status Remote:** Struktur Remote belum lengkap; tabel booking Remote tidak dapat dikonfirmasi.
- **Bukti pendukung:** [kolom paket](../../supabase/migrations/20261205120000_safar_core_schema.sql#L147), [relasi jamaah-paket](../../supabase/migrations/20261205120000_safar_core_schema.sql#L197), [RPC katalog/count](../../supabase/migrations/20261205120300_safar_public_catalog.sql#L55).

### SEDANG — Cicilan tanpa termin dapat melemahkan rekonsiliasi jadwal

- **Bukti aktual lokal:** `installment_term_id` nullable dan trigger menerima tipe `installment` tanpa termin setelah validasi harga paket.
- **Risiko:** Pembayaran dapat tidak terhubung ke jatuh tempo tertentu sehingga ringkasan saldo termin dan pengingat tidak mewakili pembayaran itu.
- **Dampak SAFAR:** Status cicilan/jatuh tempo dapat berbeda dari pencatatan pembayaran, walau jumlah yang dibayar tercatat.
- **Rekomendasi minimal:** Tetapkan aturan bisnis apakah `installment` harus selalu mempunyai termin; bila ya, tegakkan di database dan uji migrasi data lama sebelum aktivasi. Bila tidak, definisikan rekonsiliasi yang eksplisit.
- **Status Remote:** Constraint dan trigger produksi belum terverifikasi.
- **Bukti pendukung:** [skema payments](../../supabase/migrations/20261205120000_safar_core_schema.sql#L255), [validasi pembayaran](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L503).

### RENDAH–SEDANG — Overload function pengingat legacy memiliki konfigurasi berbeda

- **Bukti aktual lokal:** Signature tanpa argumen dan signature dengan `target_travel_id` dibuat pada migration berbeda; signature lama memakai `search_path = public, pg_temp` dan pemeriksaan `is_admin()`.
- **Risiko:** Semantik otorisasi lama dapat tertinggal, sementara pemanggilan RPC tanpa argumen perlu diuji terhadap overload/default argument.
- **Dampak SAFAR:** Perilaku job pengingat dapat berbeda antarversi atau menimbulkan ambiguitas integrasi; belum ada bukti exploit atau bahwa kedua signature aktif di Remote.
- **Rekomendasi minimal:** Inventarisasi kedua signature Remote, tetapkan satu API terotorisasi, dan gunakan search path aman sebelum perubahan apa pun.
- **Bukti pendukung:** [function legacy](../../supabase/migrations/20261025100000_create_installment_reminder_function.sql#L22), [function terbaru](../../supabase/migrations/20261205120100_safar_triggers_functions.sql#L865).

## 11. Rekomendasi perbaikan berdasarkan urutan prioritas

1. **Kunci kompatibilitas role terlebih dahulu.** Cocokkan enum dan nilai role lama dengan model `platform_admin`, `travel`, `jamaah`; desain transisi tanpa mengasumsikan profil lama atau mengubah role otomatis.
2. **Cocokkan Query 7–9 per tabel dan per kolom.** Prioritaskan `travels`, `profiles`, `jamaah`, `documents`, `payments`, serta `storage.objects`; pastikan grant kolom sensitif dan policy sesuai.
3. **Pastikan seluruh objek database dan versi migration.** Cocokkan daftar versi Remote dengan 15 file lokal, lalu bandingkan kolom, constraint, index, view, function, dan trigger sebelum menyusun rencana migrasi.
4. **Validasi role-isolation dengan matriks akses.** Uji admin, Travel A, Travel B, Jamaah A, dan Jamaah B pada SELECT/INSERT/UPDATE/DELETE di tabel serta Storage—di staging dengan data sintetis.
5. **Batasi pembacaan katalog Travel.** Pastikan RPC/view publik tidak dapat dilewati oleh grant langsung pada kolom internal; pertahankan dokumen legalitas dalam bucket privat.
6. **Tetapkan retensi dokumen dan pembayaran.** Tentukan apakah Travel boleh menghapus dokumen/bukti dan bagaimana audit log, soft-delete, serta objek Storage disinkronkan.
7. **Rancang booking dan kuota atomik.** Definisikan status booking, masa reservasi, pembayaran, pembatalan, jadwal, dan mekanisme pencegah overselling.
8. **Tentukan aturan termin cicilan dan function pengingat.** Pastikan relasi pembayaran-ke-termin konsisten, hapus jalur function legacy hanya melalui prosedur perubahan yang disetujui, dan uji job di staging.
9. **Verifikasi provider Google melalui pengaturan Auth Dashboard.** Enum/trigger SQL tidak membuktikan OAuth Google aktif; jangan menganggapnya tersedia berdasarkan migration.

Urutan ini adalah rekomendasi audit; tidak ada perubahan dijalankan atau disiapkan ke Remote.

## 12. Hal yang belum dapat diverifikasi

- Detail lengkap hasil Query 1–5: tabel/kolom, constraint/FK, dan index produksi.
- Detail baris policy, privilege tabel/kolom, dan daftar relasi/status RLS dari Query 7–9 dan 16 yang tidak terlihat utuh.
- Label lengkap enum pembayaran dan ML; hanya keberadaannya yang dilaporkan.
- Nomor/versi individual dari 11 migration Remote dan pemetaan ke 15 file lokal.
- Daftar function, ACL/EXECUTE, `SECURITY DEFINER`, konfigurasi function, trigger, serta trigger Auth dari Query 10–12.
- Seluruh bucket Remote, policy Storage per operasi, path nyata, kebijakan signed URL, waktu kedaluwarsa, dan proses pembuatan URL.
- Keberadaan profil dengan role tertentu, hubungan profil-Travel-jamaah, akun Google, OAuth Google aktif, dan konfigurasi account linking. Tidak ada akun atau data pribadi diperiksa.
- Keberadaan booking, status reservasi, kuota aktual, foreign key/index Remote, dan uji konkurensi.
- Kesesuaian kode aplikasi yang terhubung dengan schema produksi pada saat ini.

## 13. Kesimpulan kesiapan database SAFAR

**Belum cukup bukti untuk menyatakan database produksi siap bagi marketplace multi-Travel.** Bukti yang tersedia mengonfirmasi 11 migration Remote, enum role lama yang berbeda dari rancangan lokal, dan dua bucket privat yang disebutkan. Migration lokal menunjukkan beberapa kontrol yang dirancang dengan baik—role signup jamaah, scope tenant, verifikasi dokumen/pembayaran, RPC katalog terbatas, serta Storage privat—namun itu bukan bukti penerapan atau efektivitasnya di Remote.

Sebelum menyatakan siap, prioritasnya adalah menyelesaikan kompatibilitas role tanpa mengunci administrator, memeriksa policy/grant aktual secara lengkap, memetakan 11 versi Remote ke migration lokal, dan menguji isolasi lintas tenant serta alur dokumen/pembayaran/kuota di staging. Audit ini tidak mengubah file SQL/migration, aplikasi, database, akun, role, Storage, maupun konfigurasi Supabase.
