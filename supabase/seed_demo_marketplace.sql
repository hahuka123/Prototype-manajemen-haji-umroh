-- ============================================================================
-- SAFAR DEMO SEED: MARKETPLACE PAKET HAJI & UMROH
-- File: supabase/seed_demo_marketplace.sql
-- ============================================================================
-- Tujuan:
--   Mengisi data demo agar Marketplace Jamaah dan status pesanan dapat diuji
--   end-to-end untuk presentasi:
--   - 1 travel terverifikasi (PPIU + PIHK valid)
--   - rekening transfer manual
--   - 4 paket approved + published (3 umrah, 1 haji khusus)
--   - agenda/itinerary publik untuk tiap paket
--
-- Cara menjalankan:
--   1. Login minimal sekali ke aplikasi agar ada baris di public.profiles.
--   2. Buka Supabase Dashboard -> SQL Editor -> New query.
--   3. Tempel seluruh isi file ini, lalu Run.
--
-- Sifat:
--   Idempoten. Aman dijalankan ulang; baris demo memakai UUID tetap sehingga
--   akan diperbarui, bukan diduplikasi.
--
-- Catatan:
--   Travel demo akan dimiliki oleh profil pertama yang belum memiliki travel.
--   Role profil tersebut tidak diubah. Data ini hanya untuk presentasi.
-- ============================================================================

DO $$
DECLARE
    v_travel_id UUID := 'a1111111-1111-4111-8111-111111111111';
    v_owner UUID;
    v_pkg_umrah UUID := 'c1111111-1111-4111-8111-111111111111';
    v_pkg_ramadhan UUID := 'c2222222-2222-4222-8222-222222222222';
    v_pkg_turki UUID := 'c3333333-3333-4333-8333-333333333333';
    v_pkg_haji UUID := 'c4444444-4444-4444-8444-444444444444';
BEGIN
    -- ------------------------------------------------------------------
    -- 0. Pilih profil pemilik travel
    -- ------------------------------------------------------------------
    SELECT p.id
    INTO v_owner
    FROM public.profiles AS p
    WHERE NOT EXISTS (
        SELECT 1 FROM public.travels AS t WHERE t.owner_profile_id = p.id
    )
    ORDER BY p.created_at ASC
    LIMIT 1;

    -- Jika seed pernah dijalankan, pakai pemilik travel demo yang sudah ada.
    IF v_owner IS NULL THEN
        SELECT owner_profile_id INTO v_owner
        FROM public.travels
        WHERE id = v_travel_id;
    END IF;

    IF v_owner IS NULL THEN
        RAISE EXCEPTION 'Seed dibatalkan: belum ada profil pengguna. Login sekali ke aplikasi, lalu jalankan seed ini lagi.';
    END IF;

    -- ------------------------------------------------------------------
    -- 1. Travel terverifikasi
    -- ------------------------------------------------------------------
    INSERT INTO public.travels (
        id, owner_profile_id, name, slug, ppiu_number, pihk_number,
        description, address, phone, email,
        verification_status, verified_at
    ) VALUES (
        v_travel_id,
        v_owner,
        'Safar Travel Nusantara',
        'safar-travel-nusantara',
        'PPIU-2026-00123',
        'PIHK-2026-00456',
        'Travel demo SAFAR untuk paket umrah dan haji khusus. Melayani keberangkatan dari Jakarta dengan pembimbing ibadah bersertifikat.',
        'Jl. Gatot Subroto No. 88, Jakarta Selatan',
        '081234567001',
        'halo@safartravel.id',
        'verified',
        NOW()
    )
    ON CONFLICT (id) DO UPDATE SET
        name = EXCLUDED.name,
        slug = EXCLUDED.slug,
        ppiu_number = EXCLUDED.ppiu_number,
        pihk_number = EXCLUDED.pihk_number,
        description = EXCLUDED.description,
        address = EXCLUDED.address,
        phone = EXCLUDED.phone,
        email = EXCLUDED.email,
        verification_status = 'verified',
        verified_at = COALESCE(public.travels.verified_at, NOW()),
        updated_at = NOW();

    -- ------------------------------------------------------------------
    -- 2. Izin PPIU & PIHK yang valid
    -- ------------------------------------------------------------------
    INSERT INTO public.travel_licenses (
        id, travel_id, license_type, license_number, issued_at, expires_at,
        document_path, status, submitted_at, verified_at
    ) VALUES
    (
        'b1111111-1111-4111-8111-111111111111', v_travel_id,
        'PPIU', 'PPIU-2026-00123',
        CURRENT_DATE - INTERVAL '1 year', CURRENT_DATE + INTERVAL '2 years',
        v_travel_id::TEXT || '/licenses/ppiu-safar.pdf', 'verified', NOW(), NOW()
    ),
    (
        'b2222222-2222-4222-8222-222222222222', v_travel_id,
        'PIHK', 'PIHK-2026-00456',
        CURRENT_DATE - INTERVAL '1 year', CURRENT_DATE + INTERVAL '2 years',
        v_travel_id::TEXT || '/licenses/pihk-safar.pdf', 'verified', NOW(), NOW()
    )
    ON CONFLICT (id) DO UPDATE SET
        travel_id = EXCLUDED.travel_id,
        license_type = EXCLUDED.license_type,
        license_number = EXCLUDED.license_number,
        issued_at = EXCLUDED.issued_at,
        expires_at = EXCLUDED.expires_at,
        document_path = EXCLUDED.document_path,
        status = 'verified',
        verified_at = COALESCE(public.travel_licenses.verified_at, NOW()),
        updated_at = NOW();

    -- ------------------------------------------------------------------
    -- 3. Rekening transfer manual
    -- ------------------------------------------------------------------
    INSERT INTO public.travel_bank_accounts (
        id, travel_id, bank_name, account_number, account_holder, is_primary
    ) VALUES (
        'd1111111-1111-4111-8111-111111111111',
        v_travel_id,
        'Bank Syariah Indonesia (BSI)',
        '7123456789',
        'PT Safar Travel Nusantara',
        TRUE
    )
    ON CONFLICT (id) DO UPDATE SET
        travel_id = EXCLUDED.travel_id,
        bank_name = EXCLUDED.bank_name,
        account_number = EXCLUDED.account_number,
        account_holder = EXCLUDED.account_holder,
        is_primary = TRUE,
        updated_at = NOW();

    -- ------------------------------------------------------------------
    -- 4. Paket approved + published
    -- ------------------------------------------------------------------
    INSERT INTO public.packages (
        id, travel_id, name, slug, type, category, price,
        departure_date, return_date, duration, quota,
        description, is_published, moderation_status, published_at,
        departure_city, airline, hotel_makkah, hotel_madinah,
        hotel_distance_makkah, hotel_distance_madinah, room_type,
        facilities, inclusions, exclusions, terms, gallery_paths
    ) VALUES
    (
        v_pkg_umrah, v_travel_id,
        'Umrah Reguler 9 Hari', 'umrah-reguler-9-hari-safar',
        'Umrah Reguler', 'umrah', 28500000,
        DATE '2027-01-15', DATE '2027-01-23', 9, 45,
        'Paket umrah reguler 9 hari dengan hotel dekat Masjidil Haram, pembimbing ibadah bersertifikat, dan makan 3 kali sehari.',
        TRUE, 'approved', NOW(),
        'Jakarta', 'Saudia',
        'Swissôtel Al Maqam', 'Pullman Zamzam Madina',
        '100 m dari Masjidil Haram', '150 m dari Masjid Nabawi', 'Quad',
        ARRAY['Tiket pesawat PP', 'Visa umrah', 'Hotel Makkah & Madinah', 'Bus AC', 'Makan 3x sehari', 'Muthawif', 'Perlengkapan ibadah', 'Asuransi perjalanan'],
        ARRAY['Tiket pesawat ekonomi PP', 'Visa umrah', 'Hotel 4 bintang', 'Transportasi bus AC', 'Makan 3x sehari', 'Muthawif berpengalaman'],
        ARRAY['Pembuatan paspor', 'Pengeluaran pribadi', 'Kelebihan bagasi', 'Vaksin meningitis'],
        'Harga berlaku per jamaah quad sharing. itinerary dapat menyesuaikan kondisi lapangan.',
        ARRAY[]::TEXT[]
    ),
    (
        v_pkg_ramadhan, v_travel_id,
        'Umrah Ramadhan 12 Hari', 'umrah-ramadhan-12-hari-safar',
        'Umrah Ramadhan', 'umrah', 38900000,
        DATE '2027-03-05', DATE '2027-03-16', 12, 30,
        'Umrah spesial Ramadhan 12 hari dengan iftar, sahur, tarawih, dan itikaf 10 malam terakhir di Masjidil Haram.',
        TRUE, 'approved', NOW(),
        'Jakarta', 'Emirates',
        'Fairmont Makkah Clock Royal Tower', 'Anwar Al Madinah Mövenpick',
        '50 m dari Masjidil Haram', '100 m dari Masjid Nabawi', 'Triple',
        ARRAY['Tiket pesawat PP', 'Visa umrah', 'Hotel bintang 5', 'Iftar & sahur', 'Tarawih & itikaf', 'Muthawif', 'Perlengkapan ibadah'],
        ARRAY['Tiket pesawat ekonomi PP', 'Visa umrah', 'Hotel bintang 5', 'Iftar dan sahur harian', 'Program itikaf 10 malam terakhir'],
        ARRAY['Pembuatan paspor', 'Pengeluaran pribadi', 'Kelebihan bagasi'],
        'Kuota terbatas. Harga dapat berubah menjelang Ramadhan.',
        ARRAY[]::TEXT[]
    ),
    (
        v_pkg_turki, v_travel_id,
        'Umrah Plus Turki 10 Hari', 'umrah-plus-turki-10-hari-safar',
        'Umrah Plus', 'umrah', 34500000,
        DATE '2027-02-10', DATE '2027-02-19', 10, 35,
        'Umrah plus city tour Istanbul 2 hari 1 malam, cocok untuk jamaah yang ingin merasakan perjalanan ibadah sekaligus wisata sejarah Islam.',
        TRUE, 'approved', NOW(),
        'Jakarta', 'Turkish Airlines',
        'Mövenpick Hajar Tower', 'Frontel Al Harithia',
        '200 m dari Masjidil Haram', '250 m dari Masjid Nabawi', 'Quad',
        ARRAY['Tiket pesawat PP', 'Visa umrah & Turki', 'Hotel Makkah, Madinah, Istanbul', 'City tour Istanbul', 'Bosphorus cruise', 'Muthawif', 'Makan 3x sehari'],
        ARRAY['Tiket pesawat PP', 'Visa umrah dan Turki', 'Hotel 4 bintang', 'City tour Istanbul', 'Transportasi bus AC'],
        ARRAY['Pembuatan paspor', 'Pengeluaran pribadi', 'Kelebihan bagasi', 'Tur opsional'],
        'Jadwal city tour menyesuaikan waktu penerbangan.',
        ARRAY[]::TEXT[]
    ),
    (
        v_pkg_haji, v_travel_id,
        'Haji Khusus 25 Hari', 'haji-khusus-25-hari-safar',
        'Haji Khusus', 'haji_khusus', 165000000,
        DATE '2027-05-10', DATE '2027-06-03', 25, 20,
        'Paket haji khusus 25 hari dengan tenda Mina dan Arafah, maktab resmi, hotel dekat Masjidil Haram, serta pembimbing haji berpengalaman.',
        TRUE, 'approved', NOW(),
        'Jakarta', 'Saudia',
        'Fairmont Makkah Clock Royal Tower', 'Dar Al Taqwa',
        '50 m dari Masjidil Haram', '100 m dari Masjid Nabawi', 'Double',
        ARRAY['Tiket pesawat PP', 'Visa haji', 'Tenda Mina & Arafah', 'Maktab resmi', 'Hotel bintang 5', 'Muthawif & pembimbing haji', 'Makan 3x sehari', 'Asuransi perjalanan'],
        ARRAY['Tiket pesawat ekonomi PP', 'Visa haji', 'Akomodasi Makkah & Madinah', 'Layanan maktab', 'Tenda Mina dan Arafah', 'Pembimbing ibadah'],
        ARRAY['Pembuatan paspor', 'Pengeluaran pribadi', 'Kelebihan bagasi', 'Biaya vaksin'],
        'Harga dapat menyesuaikan kurs dan ketentuan PIHK. Kuota sangat terbatas.',
        ARRAY[]::TEXT[]
    )
    ON CONFLICT (id) DO UPDATE SET
        travel_id = EXCLUDED.travel_id,
        name = EXCLUDED.name,
        slug = EXCLUDED.slug,
        type = EXCLUDED.type,
        category = EXCLUDED.category,
        price = EXCLUDED.price,
        departure_date = EXCLUDED.departure_date,
        return_date = EXCLUDED.return_date,
        duration = EXCLUDED.duration,
        quota = EXCLUDED.quota,
        description = EXCLUDED.description,
        is_published = TRUE,
        moderation_status = 'approved',
        published_at = COALESCE(public.packages.published_at, NOW()),
        departure_city = EXCLUDED.departure_city,
        airline = EXCLUDED.airline,
        hotel_makkah = EXCLUDED.hotel_makkah,
        hotel_madinah = EXCLUDED.hotel_madinah,
        hotel_distance_makkah = EXCLUDED.hotel_distance_makkah,
        hotel_distance_madinah = EXCLUDED.hotel_distance_madinah,
        room_type = EXCLUDED.room_type,
        facilities = EXCLUDED.facilities,
        inclusions = EXCLUDED.inclusions,
        exclusions = EXCLUDED.exclusions,
        terms = EXCLUDED.terms,
        updated_at = NOW();

    -- ------------------------------------------------------------------
    -- 5. Agenda / itinerary publik
    -- ------------------------------------------------------------------
    DELETE FROM public.schedules
    WHERE package_id IN (v_pkg_umrah, v_pkg_ramadhan, v_pkg_turki, v_pkg_haji);

    INSERT INTO public.schedules (package_id, date, time, activity, location, description) VALUES
    -- Umrah Reguler 9 Hari
    (v_pkg_umrah, DATE '2027-01-15', TIME '08:00', 'Berkumpul di Bandara Soekarno-Hatta', 'Terminal 3 Ultimate, Jakarta', 'Pemeriksaan dokumen dan pelepasan jamaah.'),
    (v_pkg_umrah, DATE '2027-01-15', TIME '13:00', 'Penerbangan menuju Jeddah', 'Bandara Soekarno-Hatta', 'Penerbangan langsung bersama Saudia.'),
    (v_pkg_umrah, DATE '2027-01-16', TIME '06:00', 'Tiba di Jeddah dan menuju Makkah', 'Bandara King Abdulaziz', 'Perjalanan darat menggunakan bus AC.'),
    (v_pkg_umrah, DATE '2027-01-16', TIME '10:00', 'Pelaksanaan umrah pertama', 'Masjidil Haram, Makkah', 'Didampingi muthawif.'),
    (v_pkg_umrah, DATE '2027-01-17', TIME '08:00', 'Ziarah kota Makkah', 'Jabal Rahmah, Mina, Arafah', 'Ziarah singkat ke lokasi bersejarah.'),
    (v_pkg_umrah, DATE '2027-01-21', TIME '09:00', 'Perjalanan menuju Madinah', 'Makkah - Madinah', 'Perjalanan sekitar 6 jam.'),
    (v_pkg_umrah, DATE '2027-01-22', TIME '05:00', 'Ziarah Madinah dan Raudhah', 'Masjid Nabawi, Madinah', 'Menyesuaikan jadwal Raudhah.'),
    (v_pkg_umrah, DATE '2027-01-23', TIME '14:00', 'Kepulangan ke Jakarta', 'Bandara Prince Mohammad bin Abdulaziz', 'Penerbangan kembali ke Indonesia.'),

    -- Umrah Ramadhan 12 Hari
    (v_pkg_ramadhan, DATE '2027-03-05', TIME '09:00', 'Berkumpul dan keberangkatan', 'Terminal 3 Ultimate, Jakarta', 'Pelepasan jamaah umrah Ramadhan.'),
    (v_pkg_ramadhan, DATE '2027-03-06', TIME '07:00', 'Tiba di Makkah dan umrah pertama', 'Masjidil Haram, Makkah', 'Umrah pertama di bulan Ramadhan.'),
    (v_pkg_ramadhan, DATE '2027-03-07', TIME '16:00', 'Iftar bersama dan tarawih', 'Hotel Makkah', 'Program harian Ramadhan.'),
    (v_pkg_ramadhan, DATE '2027-03-11', TIME '20:00', 'Qiyamul lail dan itikaf', 'Masjidil Haram, Makkah', 'Itikaf 10 malam terakhir.'),
    (v_pkg_ramadhan, DATE '2027-03-15', TIME '09:00', 'Ziarah Madinah', 'Masjid Nabawi, Madinah', 'Ziarah dan ibadah di Madinah.'),
    (v_pkg_ramadhan, DATE '2027-03-16', TIME '13:00', 'Kepulangan ke Jakarta', 'Bandara Prince Mohammad bin Abdulaziz', 'Penerbangan kembali ke Indonesia.'),

    -- Umrah Plus Turki 10 Hari
    (v_pkg_turki, DATE '2027-02-10', TIME '20:00', 'Berkumpul di Jakarta', 'Terminal 3 Ultimate, Jakarta', 'Pemeriksaan dokumen dan pelepasan.'),
    (v_pkg_turki, DATE '2027-02-11', TIME '01:00', 'Penerbangan Jakarta - Istanbul', 'Bandara Soekarno-Hatta', 'Transit sesuai jadwal Turkish Airlines.'),
    (v_pkg_turki, DATE '2027-02-11', TIME '09:00', 'City tour Istanbul', 'Hagia Sophia, Blue Mosque', 'Wisata sejarah Islam di Istanbul.'),
    (v_pkg_turki, DATE '2027-02-12', TIME '10:00', 'Penerbangan Istanbul - Jeddah', 'Bandara Istanbul', 'Menuju Arab Saudi.'),
    (v_pkg_turki, DATE '2027-02-13', TIME '08:00', 'Pelaksanaan umrah pertama', 'Masjidil Haram, Makkah', 'Didampingi muthawif.'),
    (v_pkg_turki, DATE '2027-02-17', TIME '09:00', 'Ziarah Madinah', 'Masjid Nabawi, Madinah', 'Ziarah dan ibadah.'),
    (v_pkg_turki, DATE '2027-02-19', TIME '15:00', 'Kepulangan ke Jakarta', 'Bandara Prince Mohammad bin Abdulaziz', 'Penerbangan kembali ke Indonesia.'),

    -- Haji Khusus 25 Hari
    (v_pkg_haji, DATE '2027-05-10', TIME '08:00', 'Berkumpul dan pelepasan jamaah haji', 'Asrama Haji Pondok Gede, Jakarta', 'Manasik akhir sebelum keberangkatan.'),
    (v_pkg_haji, DATE '2027-05-10', TIME '15:00', 'Penerbangan menuju Jeddah', 'Bandara Soekarno-Hatta', 'Penerbangan bersama Saudia.'),
    (v_pkg_haji, DATE '2027-05-11', TIME '07:00', 'Tiba di Jeddah dan menuju Makkah', 'Bandara King Abdulaziz', 'Perjalanan menuju Makkah.'),
    (v_pkg_haji, DATE '2027-05-13', TIME '08:00', 'Umrah sunnah dan ziarah Makkah', 'Masjidil Haram, Makkah', 'Didampingi pembimbing haji.'),
    (v_pkg_haji, DATE '2027-05-20', TIME '06:00', 'Wukuf di Arafah', 'Arafah, Makkah', 'Rangkaian puncak ibadah haji.'),
    (v_pkg_haji, DATE '2027-05-21', TIME '00:00', 'Mabit di Muzdalifah', 'Muzdalifah', 'Mabit dan pengambilan batu.'),
    (v_pkg_haji, DATE '2027-05-21', TIME '12:00', 'Lempar jumrah dan tahallul', 'Mina', 'Didampingi pembimbing haji.'),
    (v_pkg_haji, DATE '2027-06-01', TIME '09:00', 'Ziarah Madinah', 'Masjid Nabawi, Madinah', 'Ziarah dan ibadah di Madinah.'),
    (v_pkg_haji, DATE '2027-06-03', TIME '14:00', 'Kepulangan ke Jakarta', 'Bandara Prince Mohammad bin Abdulaziz', 'Penerbangan kembali ke Indonesia.');

    RAISE NOTICE 'Seed demo marketplace berhasil: travel %, 4 paket, 2 izin, 1 rekening, agenda publik.', v_travel_id;
END $$;
