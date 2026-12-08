# Analisis Read-only: Rencana Perbaikan Auth State SAFAR

**Tanggal analisis:** 8 Desember 2026
**Metode:** Pemeriksaan source lokal; tidak ada akses Supabase Remote
**Status:** Analisis dan rekomendasi saja. Belum ada perubahan kode atau konfigurasi.

## 1. Alur Auth aktual berdasarkan kode

### Pemulihan sesi saat aplikasi dibuka

`AuthProvider` memulai dengan `loading=true`, lalu memanggil `supabase.auth.getSession()`. Jika sesi berisi user, hook memasang user ke state dan memanggil `fetchUserProfile(user.id)`. Setelah proses selesai, `loading` menjadi `false`. Listener `onAuthStateChange` dipasang pada effect yang sama. Untuk event `INITIAL_SESSION`, listener sengaja tidak memuat profil karena diasumsikan sudah ditangani oleh `getSession()`. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L121), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L139), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L166), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L189).

### Pengambilan profil dan validasi role

`fetchUserProfile(userId)` mencari satu row `profiles` dengan `id = userId`. Jika query berhasil, data baru diterima hanya bila `role` termasuk `platform_admin`, `travel`, atau `jamaah`. Untuk role `travel`, hook juga mencoba mengambil row `travels` dengan `owner_profile_id = userId`. Profil utama yang hilang, role yang tidak dikenal, atau error query menghasilkan `profile=null`, `travelProfile=null`, serta `profileError`. Error saat membaca data Travel hanya dicatat sebagai warning; profil role `travel` tetap dianggap valid dengan `travelProfile=null`. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L20), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L39), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L43), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L51), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L60), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L69), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L85).

### Login email/password

`login()` memvalidasi input, memanggil `signInWithPassword`, lalu mengambil dan memvalidasi profil berdasarkan UID yang dikembalikan. Bila profil tidak valid atau pengambilannya gagal, login mencoba `signOut`, membersihkan user dan data profil lokal, lalu melempar error. Bila valid, fungsi mengisi state dan mengembalikan user, profil, travel profile, dan role. Secara paralel, event Auth yang dipicu sign-in juga dapat membuat listener mengambil profil lagi. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L217), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L231), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L250), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L273).

Form login hanya menavigasi setelah `login()` mengembalikan role valid. Route tujuan dibatasi pada prefix role yang sesuai; login yang berhasil tidak otomatis memberi akses ke dashboard role lain. Bukti: [`Login.jsx`](../src/pages/Login.jsx#L18), [`Login.jsx`](../src/pages/Login.jsx#L32), [`Login.jsx`](../src/pages/Login.jsx#L60).

### Perubahan status Auth

Listener mengosongkan seluruh profil pada `SIGNED_OUT`. Untuk event dengan sesi user, listener mengganti `user`, mematikan mode demo, dan memanggil `fetchUserProfile`, kecuali pada `INITIAL_SESSION`. Jika event tidak memiliki user, listener mengosongkan `user` dan `profile`, tetapi cabang ini tidak mengosongkan `travelProfile`. Listener juga tidak memeriksa hasil terstruktur dari `fetchUserProfile`; fungsi itu sendiri yang mengubah state error/profil. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L166), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L175), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L186), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L193).

### Guard, redirect, dan onboarding

`ProtectedRoute` menunggu `loading`, mengarahkan user tanpa sesi ke login, dan menolak akses ke route ber-role bila `role` tidak valid. Untuk user yang sudah terautentikasi namun tanpa role, guard menampilkan pesan `profileError` serta tombol coba lagi dan keluar. Role yang valid tetapi tidak cocok dengan route diarahkan ke dashboard role miliknya. Bukti: [`ProtectedRoute.jsx`](../src/components/ProtectedRoute.jsx#L11), [`ProtectedRoute.jsx`](../src/components/ProtectedRoute.jsx#L41), [`ProtectedRoute.jsx`](../src/components/ProtectedRoute.jsx#L47), [`ProtectedRoute.jsx`](../src/components/ProtectedRoute.jsx#L93), [`ProtectedRoute.jsx`](../src/components/ProtectedRoute.jsx#L115).

`RootRedirect` mengarahkan role Platform Admin dan Travel ke dashboard masing-masing. Role Jamaah diperiksa lagi terhadap data onboarding; data jamaah yang belum memiliki NIK atau paket akan diarahkan ke `/jamaah/lengkapi-data`. Jika user ada tetapi role kosong/tidak dikenal, root route kembali ke `/login`. Bukti: [`App.jsx`](../src/App.jsx#L61), [`App.jsx`](../src/App.jsx#L78), [`App.jsx`](../src/App.jsx#L95), [`App.jsx`](../src/App.jsx#L109), [`App.jsx`](../src/App.jsx#L127), [`App.jsx`](../src/App.jsx#L138).

Pendaftaran publik mengirim metadata `role: 'jamaah'`, tetapi sesi login berikutnya tetap memvalidasi role dari row `profiles`; metadata client bukan hasil validasi role. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L296), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L297), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L302).

## 2. Temuan dan bukti

1. **Kebijakan kegagalan profil berbeda antar jalur.** Login password membatalkan sesi untuk kegagalan query, profil tidak ditemukan, dan role tak dikenal. Pemulihan sesi/listener tidak membatalkan sesi; keduanya membiarkan user Auth aktif dengan `role=null` dan mengandalkan guard untuk menolak akses. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L250), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L254), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L264), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L186), [`ProtectedRoute.jsx`](../src/components/ProtectedRoute.jsx#L47).

2. **Identitas user dan profil tidak dipublikasikan sebagai satu transisi atomik.** Listener mengubah `user` sebelum request profil selesai, tidak mengosongkan profil lama, dan tidak mengaktifkan kembali `loading` selama pemuatan profil. Ada jendela ketika `user` baru dapat berpasangan dengan `profile`, `role`, atau `travelProfile` lama. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L186), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L190), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L85).

3. **Request profil tidak dilindungi dari hasil terlambat.** `fetchUserProfile` langsung menulis state setelah operasi async; tidak ada pemeriksaan bahwa UID masih aktif atau request tersebut masih yang terbaru. Cleanup effect hanya membatasi callback melalui flag `mounted`, bukan membedakan user/request yang berganti selama component tetap terpasang. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L20), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L76), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L85), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L104), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L166).

4. **Bootstrap dan event Auth dapat berlomba.** `initAuth()` dimulai sebelum listener dipasang dan melakukan `await getSession()` lalu `await fetchUserProfile()`. Listener mengabaikan `INITIAL_SESSION` dengan asumsi bootstrap yang akan memuat profil. Flag `mounted` tidak membatalkan hasil bootstrap yang sudah berjalan saat ada event Auth lain; sign-out/pergantian user sebelum request lama selesai berpotensi diikuti penulisan state dari request tersebut. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L104), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L139), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L147), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L166), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L189).

5. **Login memuat profil dua kali pada sebagian alur.** `signInWithPassword()` memicu perubahan Auth yang diproses listener, sementara `login()` sendiri langsung memanggil `fetchUserProfile()`. Request duplikat meningkatkan kemungkinan hasil tidak berurutan dan membuat keputusan error/cleanup tersebar di dua jalur. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L231), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L190), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L250).

6. **Pembersihan state pada jalur tanpa sesi tidak lengkap.** `SIGNED_OUT` membersihkan user, profil, travel profile, error, dan mode demo. Cabang `else` untuk event tanpa `session.user` tidak mengosongkan `travelProfile`; bootstrap tanpa sesi juga tidak mengosongkan `travelProfile` atau `profileError`. State awal biasanya kosong, tetapi jalur transisi/race dapat meninggalkan data lama. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L175), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L193), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L149).

7. **Error getSession hanya dicatat.** Jika `getSession()` mengembalikan `sessionError`, kode mencatatnya tetapi tetap meneruskan kontrol berdasarkan nilai `session`. Bila operasi melempar exception, catch hanya mencatat; tidak ada state error Auth khusus. `loading` tetap diturunkan oleh `finally`. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L139), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L140), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L153).

8. **Data Travel merupakan kondisi terpisah dari validitas profil/role.** Kegagalan query `travels` tidak menginvalidasi profil role `travel`; konteks dapat memiliki `role='travel'` tetapi `travelProfile=null` dan `travelId=null`. Perbaikan auth-state sebaiknya tidak otomatis mengubah kebijakan ini tanpa analisis tersendiri, karena bisa mengubah perilaku Travel. Bukti: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L69), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L79), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L85), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L376).

9. **Belum ada callback OAuth khusus yang dapat dinilai.** Jika Google OAuth ditambahkan, sesi hasil callback akan masuk melalui pemulihan sesi dan/atau event Auth. Karena itu callback harus menunggu profil otoritatif tervalidasi, bukan memakai role dari metadata provider atau mengasumsikan event tertentu selalu selesai lebih dahulu. Bukti alur saat ini: [`useAuth.jsx`](../src/hooks/useAuth.jsx#L139), [`useAuth.jsx`](../src/hooks/useAuth.jsx#L166), [`Login.jsx`](../src/pages/Login.jsx#L32).

## 3. Skenario state tidak konsisten

| Skenario | Dampak potensial |
|---|---|
| User A sedang memuat profil; sesi berubah ke user B; request A selesai belakangan. | Profil/role/travel profile A dapat menimpa state B. Komponen dapat menampilkan identitas lama; keputusan UI dapat menggunakan role yang tidak cocok dengan user aktif. |
| Request pemulihan sesi berjalan; user logout atau berganti akun sebelum request profil selesai. | Hasil request lama berpotensi mengisi kembali user/profil setelah event logout atau membuat state dari sesi sebelumnya. |
| Login password memicu listener dan sekaligus memanggil `fetchUserProfile` sendiri. | Dua request dapat selesai tidak berurutan; error dari satu jalur dan hasil valid dari jalur lain dapat saling menimpa. |
| Profil tidak ditemukan atau role tidak dikenal saat pemulihan sesi. | Sesi Auth tetap aktif tetapi route terlindungi tidak dapat dibuka; UI guard memberi retry/logout. Hal ini berbeda dari login password yang mencoba sign-out. |
| Query profil gagal karena gangguan jaringan saat login. | Login memperlakukan error operasional seperti kegagalan otorisasi dan mencoba sign-out, sedangkan pemulihan sesi mempertahankan sesi serta menampilkan opsi retry. |
| Event tanpa user terjadi setelah state user Travel terpasang. | `user/profile` dapat kosong sementara `travelProfile` lama masih berada di context. |
| Google callback berhasil tetapi profil belum tersedia/terbaca. | Auth user ada, role tidak ada; pengguna tidak boleh diarahkan ke dashboard/onboarding sebelum profil resmi tersedia. Penanganan berbeda antar jalur dapat menyebabkan redirect bolak-balik atau error yang sulit dipulihkan. |
| Profil Jamaah valid tetapi data onboarding belum lengkap. | Ini kondisi onboarding normal, bukan kegagalan Auth. Root route harus tetap mengarahkan ke `/jamaah/lengkapi-data`; jangan membuat profil/role baru dari UI untuk mengatasi state onboarding. |

RLS tetap harus membatasi operasi database di server. Namun guard frontend bukan pengganti RLS; race state tetap dapat menyebabkan tampilan UI salah atau komponen membaca identitas yang tertinggal.

## 4. Rekomendasi perubahan minimal

### A. Tetapkan satu kebijakan status profil

Gunakan pembedaan yang jelas antara:

- **Auth belum dipulihkan / profil sedang dimuat**.
- **Profil valid** dengan salah satu dari tiga role resmi.
- **Profil tidak ditemukan atau role tidak dikenal**.
- **Gagal mengambil profil** karena error query/jaringan.
- **Tidak ada sesi / sign-out**.

Untuk rekomendasi ini, kegagalan profil **tidak otomatis menghapus sesi Auth**. Bersihkan semua data profil/tenant, set role efektif menjadi `null`, tampilkan pesan/retry, dan pastikan `ProtectedRoute` tetap menolak akses. Ini mempertahankan jalur pemulihan yang sudah tersedia di guard, menghindari logout paksa hanya karena gangguan jaringan, dan membuat password, pemulihan sesi, listener, serta callback OAuth konsisten. Login password tetap mempertahankan validasi dan navigasi role; hanya penanganan kegagalan profil yang perlu diselaraskan. Jangan membuat role default atau memakai `user_metadata.role`.

Apabila kebijakan produk mewajibkan sign-out untuk profil yang hilang/role ilegal, terapkan hanya untuk kategori tersebut dan lakukan konsisten pada seluruh entry point. Jangan menyamakan error query sementara dengan profil hilang tanpa klasifikasi.

### B. Ikat setiap hasil profil ke sesi/request yang memulainya

Tambahkan guard ringan di `useAuth`—misalnya generation/request ID dan UID aktif—agar hanya request terbaru untuk sesi aktif yang boleh commit `profile`, `travelProfile`, dan `profileError`. Naikkan generation saat UID berubah atau user sign-out. Hasil request lama harus diabaikan. Jangan hanya memeriksa `mounted`, karena pergantian user dapat terjadi saat provider tetap mounted.

Saat UID berubah, kosongkan `profile` dan `travelProfile` terlebih dahulu, tandai proses pemuatan, lalu pasang profil baru hanya setelah validasi selesai. Hindari mengubah `loading` untuk event token refresh yang mempertahankan UID bila tidak sedang memuat profil; ini mengurangi flicker dan perubahan UX yang tidak perlu.

### C. Satukan transisi state tanpa merombak API login

Gunakan satu jalur internal untuk memvalidasi dan menerapkan hasil profil dari bootstrap, listener, login, dan `refreshProfile`. Pertahankan `login(email, password)`, validasi input, pemetaan pesan error, serta hasil `{ user, profile, travelProfile, role }` yang digunakan UI. Hindari perubahan ke password flow yang berhasil.

Hindari pengambilan profil ganda yang tidak perlu antara listener dan `login()`: pilih satu pemilik pemuatan untuk event sign-in, atau deduplikasi request aktif per UID. Jika login tetap menunggu hasil validasi untuk mengembalikan role ke `Login.jsx`, pastikan hasil itu memakai request/epoch yang sama dan tidak dapat menulis state setelah user berganti.

### D. Lengkapi pembersihan semua state Auth

Pada sign-out, event tanpa user, dan invalidasi karena UID berganti, reset secara konsisten: `user`, `profile`, `travelProfile`, `profileError`, mode demo, dan status loading yang terkait. Pada hasil query error/missing/invalid, bersihkan `profile` serta `travelProfile` lama dan pertahankan `profileError` bertipe/berkategori agar UI dapat membedakan retry dari profil yang belum ada.

### E. Pertahankan aturan role, tenant, dan onboarding

- Hanya `profile.role` yang cocok dengan `platform_admin`, `travel`, atau `jamaah` yang memberi role frontend.
- Jangan menurunkan role dari email, `user_metadata`, provider Google, atau keberadaan sesi Auth saja.
- Jangan mengubah query RLS, proses provisioning, atau kondisi onboarding sebagai bagian dari perbaikan hook.
- Jamaah dengan profil valid tetapi data pendaftaran belum lengkap tetap masuk alur `/jamaah/lengkapi-data`.
- Jangan menginvalidasi role Travel hanya karena query `travelProfile` gagal, kecuali aturan bisnis terpisah sudah ditetapkan.

### F. Perlakukan callback OAuth sebagai sumber event yang sama

Callback Google di masa mendatang harus melalui resolver profil yang sama dengan pemulihan sesi dan perubahan Auth. Route hanya boleh melanjutkan setelah status profil selesai dan role resmi valid. Jangan menganggap `INITIAL_SESSION` pasti menangani semua waktu callback; pastikan bootstrap dan listener saling tersinkronisasi. Pertimbangkan untuk tidak menjalankan query Supabase tambahan secara langsung di dalam callback async `onAuthStateChange`; tinjau perilaku lock SDK yang terpasang dan jadwalkan pemuatan di luar callback bila diperlukan.

## 5. File yang kemungkinan perlu diubah

1. **`src/hooks/useAuth.jsx` — perubahan utama.** Status pemuatan/hasil profil, guard request usang berdasarkan UID/generation, reset state lengkap, dan satu kebijakan error untuk bootstrap/listener/login/refresh.
2. **`src/components/ProtectedRoute.jsx` — kemungkinan kecil.** Hanya jika perlu membedakan status `loading`, profil tidak ada, role invalid, dan error sementara pada pesan/tombol coba lagi. Pertahankan larangan akses dan redirect berdasarkan role.
3. **`src/pages/Login.jsx` — opsional dan terbatas.** Hanya bila pesan error/retry login perlu menyesuaikan kebijakan baru. Jangan mengganti kontrol email/password atau aturan tujuan role.
4. **`src/App.jsx` — kemungkinan tidak perlu diubah.** Root redirect sudah menahan keputusan selama `loading` dan memisahkan role tidak valid dari onboarding Jamaah. Ubah hanya jika pengujian menunjukkan status resolving baru tidak tercermin dengan benar.
5. **Test Auth baru, misalnya `tests/useAuthState.test.js`, dan/atau helper kecil yang dapat diuji.** Repository memiliki test Node bawaan tetapi belum ditemukan test khusus hook Auth. Jika diperlukan, ekstrak hanya logika klasifikasi/penjagaan hasil ke helper kecil; jangan menambah abstraksi besar atau mengubah test RLS yang bukan pengujian hook.

## 6. Unit test yang perlu ditambahkan

Gunakan Supabase client mock/fake dan data sintetis saja; test tidak boleh membutuhkan `.env`, kredensial, jaringan, atau proyek Remote.

1. **Profil valid per role:** `platform_admin`, `travel`, dan `jamaah` menghasilkan role yang sesuai dari data profil; metadata user tidak dapat menaikkan role.
2. **Profil tidak ditemukan:** profil dan travel profile dibersihkan, role efektif null, pesan status sesuai, serta route protected ditolak.
3. **Role tidak dikenal/null:** perilaku sama-sama fail-closed; role legacy atau nilai metadata tidak menjadi fallback.
4. **Error query profil:** dibedakan dari hasil `maybeSingle()` tanpa row; sesi dipertahankan untuk retry sesuai kebijakan yang direkomendasikan dan tidak ada role/tenant lama yang tersisa.
5. **Pemulihan sesi:** sesi valid memuat profil; sesi kosong membersihkan seluruh Auth state; error getSession tidak membiarkan loading menggantung atau menghidupkan kembali state lama.
6. **Auth event:** `SIGNED_OUT` dan event tanpa user membersihkan user, profile, travel profile, error, dan state demo; event dengan UID baru memulai resolving dan memuat profil yang benar.
7. **Race user berganti:** request profil A ditunda, event user B/sign-out diproses, lalu A diselesaikan; hasil A tidak boleh mengganti state aktif.
8. **Race bootstrap dengan listener:** selesaikan request dalam urutan terbalik dan pastikan hanya UID/session terbaru yang dipertahankan; verifikasi tidak ada pengambilan profil ganda yang berperilaku berbeda.
9. **Login password regresi:** input/error Supabase yang sudah dikenal tetap berperilaku sama; login sukses untuk ketiga role memberi hasil dan route sesuai role; profil invalid/error tidak memberi akses.
10. **Refresh profil:** refresh memperbarui hanya profil UID aktif; request refresh lama tidak menimpa state setelah logout/pergantian user.
11. **Travel profile gagal:** role Travel tetap mengikuti perilaku saat ini (role valid, `travelProfile` null) hingga keputusan produk terpisah dibuat.
12. **Onboarding Jamaah:** profil Jamaah valid tanpa row/data lengkap tetap diarahkan ke `/jamaah/lengkapi-data`; query onboarding error tidak dianggap sebagai profil Auth yang hilang.
13. **Callback OAuth masa depan:** event callback dengan profil valid meneruskan role; profil hilang/invalid/error tidak melewati guard dan tidak membaca role dari metadata provider.

Saat ini script test repository adalah `node --env-file=.env --test`, dan test yang diperiksa tidak mencakup state hook Auth. Jangan menjalankannya sebagai bagian dari audit ini karena tahap ini read-only dan script memuat `.env`; test usulan sebaiknya menyediakan mock serta cara menjalankan tanpa mengakses konfigurasi rahasia. Bukti script: [`package.json`](../package.json#L5). Contoh test yang ada tetapi berfokus pada simulator RLS: [`jamaahOnboardingRLS.test.js`](../tests/jamaahOnboardingRLS.test.js#L1).

## 7. Risiko regresi dan cara mengujinya

| Risiko | Cara menguji |
|---|---|
| Perubahan kondisi loading menunda render atau menyebabkan spinner tidak berhenti. | Uji sesi kosong, sesi valid, profil lambat, error query, sign-out, dan setiap event auth; pastikan loading selesai di semua jalur. |
| Pembersihan profil saat berganti UID mengubah navigasi Login atau memicu redirect berulang. | Uji login langsung, refresh browser, logout, dan perpindahan user dalam tab yang sama; validasi route role yang sekarang. |
| Mengubah kebijakan error dapat mempertahankan sesi pada halaman login. | Uji profil hilang, role invalid, serta error jaringan; pastikan `role=null`, semua route terlindungi tetap tertutup, dan retry/proses logout masih tersedia. |
| Penjagaan request usang membuang hasil request valid atau menciptakan state yang tidak pernah selesai. | Uji urutan resolve/reject yang berbeda untuk dua UID, sign-out, dan refresh; pastikan status akhir selalu mengikuti identitas Auth terkini. |
| Login dan listener mengerjakan pemuatan secara berbeda. | Instrumentasi mock untuk menghitung request dan mengatur urutan respons; hasil login dan context harus sama untuk setiap skenario. |
| Jamaah baru tidak masuk onboarding atau Jamaah lama terganggu. | Uji profil Jamaah lengkap/tidak lengkap, row jamaah kosong, dan query onboarding error; jangan membuat row atau role otomatis dari frontend. |
| Role Travel/Admin berubah atau kehilangan data tenant. | Uji role valid untuk tiga kategori, pemetaan prefix route, dan redirect role lintas dashboard; uji Travel dengan row travel tersedia maupun query travel gagal. |
| Integrasi callback OAuth memakai state dari sesi sebelumnya. | Setelah OAuth kelak ditambahkan, uji callback baru/lama, cancel/error, reload, UID berganti, profil belum tersedia, dan role tidak valid di staging terisolasi. |

Semua test integrasi yang memeriksa RLS, provisioning, Auth provider, atau Storage harus dilakukan hanya pada staging terotorisasi dengan data sintetis. Laporan ini tidak membuktikan konfigurasi Remote aktif atau benar.

## 8. Urutan implementasi paling aman

1. Setujui kebijakan yang membedakan profil hilang/role invalid dari error query sementara; rekomendasi laporan ini adalah mempertahankan sesi Auth tetapi memberikan role kosong dan menolak semua route protected sampai profil valid.
2. Tambahkan test terisolasi untuk klasifikasi hasil profil, reset state, dan race request sebelum mengubah perilaku hook.
3. Implementasikan perubahan kecil di `useAuth.jsx`: reset state saat UID berubah, generation guard, pembaruan loading yang terukur, pembersihan state lengkap, dan jalur hasil profil bersama. Pertahankan API serta login password yang sukses.
4. Jalankan test terisolasi tanpa `.env` atau akses Remote; kemudian uji regresi login email/password dan role dengan mock.
5. Uji guard dan onboarding Jamaah: role invalid tidak lolos route, sementara Jamaah valid yang belum melengkapi data tetap diarahkan ke halaman onboarding.
6. Lakukan review perubahan untuk memastikan tidak ada perubahan pada RLS, provisioning, role Travel/Admin, session metadata, atau konfigurasi Supabase.
7. Baru setelah hasil lokal disetujui, rencanakan test Auth/OAuth staging sebagai pekerjaan terpisah. Tidak ada perubahan Remote atau konfigurasi provider yang termasuk rekomendasi implementasi lokal ini.

---

**Penutup:** Dokumen ini hanya analisis read-only dan rencana. Belum ada perubahan kode, database, migration, `.env`, konfigurasi Supabase Remote/Google, maupun deployment.
