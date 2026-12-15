-- ============================================================================
-- SAFAR DEMO SEED: PESANAN & STATUS JAMAAH (OPSIONAL)
-- File: supabase/seed_demo_booking.sql
-- ============================================================================
-- Tujuan:
--   Mengisi satu akun jamaah dengan data demo agar Dashboard, Profil, Dokumen,
--   Pembayaran, dan Jadwal langsung menampilkan berbagai status:
--   - Dokumen: Lengkap, Menunggu Verifikasi, Ditolak, dan Belum Ada
--   - Pembayaran: terverifikasi, menunggu verifikasi, dan ditolak
--   - Status jamaah: Perlu Perbaikan
--   - Status pembayaran: Cicilan
--
-- Prasyarat:
--   1. Jalankan supabase/seed_demo_marketplace.sql lebih dulu.
--   2. Login minimal sekali agar profil akun ada.
--
-- Cara menjalankan:
--   Buka Supabase Dashboard -> SQL Editor -> New query, tempel file ini, Run.
--
-- Akun tujuan:
--   Isi v_target_email dengan email akun ber-role jamaah. Seed tidak lagi
--   memakai pemilik travel agar akun admin/travel tidak tercampur dengan data
--   jamaah. Gunakan akun jamaah yang belum memiliki dokumen/pembayaran nyata;
--   seed akan menolak akun yang sudah berisi data non-demo.
--
-- Sifat:
--   Idempoten dan tidak menghapus data asli. Hanya baris demo yang ditandai
--   file_path / proof_file_path berawalan 'demo/' dan notes 'DEMO-%' yang
--   dibersihkan sebelum diisi ulang. NIK akun yang sudah ada tidak ditimpa.
-- ============================================================================

DO $$
DECLARE
    -- WAJIB diisi: email akun jamaah tujuan, contoh: 'nama@gmail.com'.
    v_target_email TEXT := NULL;

    v_travel_id UUID := 'a1111111-1111-4111-8111-111111111111';
    v_package_id UUID := 'c1111111-1111-4111-8111-111111111111';
    v_jamaah_id UUID := 'e1111111-1111-4111-8111-111111111111';
    v_term_dp UUID := 'f1111111-1111-4111-8111-111111111111';
    v_term_lunas UUID := 'f2222222-2222-4222-8222-222222222222';

    v_profile_id UUID;
    v_jamaah_uuid UUID;
    v_existing_jamaah UUID;
    v_real_docs INT := 0;
    v_real_payments INT := 0;
    v_target_role public.user_role;
    v_package_price NUMERIC(15, 2);
    v_dp NUMERIC(15, 2);
    v_lunas NUMERIC(15, 2);
    v_owner_name TEXT;
BEGIN
    -- ------------------------------------------------------------------
    -- 0. Tentukan akun tujuan (harus akun jamaah)
    -- ------------------------------------------------------------------
    IF v_target_email IS NULL OR btrim(v_target_email) = '' THEN
        RAISE EXCEPTION 'Isi v_target_email dengan email akun jamaah tujuan sebelum menjalankan seed.';
    END IF;

    SELECT p.id, p.full_name, p.role
    INTO v_profile_id, v_owner_name, v_target_role
    FROM public.profiles AS p
    JOIN auth.users AS u ON u.id = p.id
    WHERE lower(u.email) = lower(btrim(v_target_email))
    LIMIT 1;

    IF v_profile_id IS NULL THEN
        RAISE EXCEPTION 'Akun dengan email % tidak ditemukan. Login dulu ke aplikasi, lalu jalankan seed ini lagi.', v_target_email;
    END IF;

    IF v_target_role <> 'jamaah' THEN
        RAISE EXCEPTION 'Akun % ber-role %, bukan jamaah. Pilih akun jamaah agar data demo tidak menempel ke admin/travel.', v_target_email, v_target_role;
    END IF;

    -- Tolak akun yang sudah punya data nyata agar tidak tertimpa.
    SELECT id INTO v_existing_jamaah
    FROM public.jamaah
    WHERE profile_id = v_profile_id;

    IF v_existing_jamaah IS NOT NULL THEN
        SELECT count(*) INTO v_real_docs
        FROM public.documents
        WHERE jamaah_id = v_existing_jamaah
          AND file_path IS NOT NULL
          AND file_path NOT LIKE 'demo/%';

        SELECT count(*) INTO v_real_payments
        FROM public.payments
        WHERE jamaah_id = v_existing_jamaah
          AND COALESCE(proof_file_path, '') NOT LIKE 'demo/%';

        IF v_real_docs > 0 OR v_real_payments > 0 THEN
            RAISE EXCEPTION 'Akun % sudah memiliki dokumen/pembayaran nyata. Pilih akun jamaah yang masih kosong.', v_target_email;
        END IF;
    END IF;

    SELECT price INTO v_package_price
    FROM public.packages
    WHERE id = v_package_id;

    IF v_package_price IS NULL THEN
        RAISE EXCEPTION 'Paket demo belum ada. Jalankan supabase/seed_demo_marketplace.sql lebih dulu.';
    END IF;

    v_dp := ROUND(v_package_price * 0.30, 0);
    v_lunas := v_package_price - v_dp;

    -- ------------------------------------------------------------------
    -- 1. Baris jamaah (data kependudukan demo)
    -- ------------------------------------------------------------------
    INSERT INTO public.jamaah (
        id, profile_id, travel_id, nik, passport_number, birth_date,
        gender, address, phone, package_id, status
    ) VALUES (
        v_jamaah_id,
        v_profile_id,
        v_travel_id,
        '3171010101010001',
        'B1234567',
        DATE '1990-05-15',
        'Laki-laki',
        'Jl. Merdeka No. 45, Jakarta Selatan',
        '081234567890',
        v_package_id,
        'Perlu Perbaikan'
    )
    ON CONFLICT (profile_id) DO UPDATE SET
        travel_id = EXCLUDED.travel_id,
        package_id = EXCLUDED.package_id,
        status = EXCLUDED.status,
        passport_number = COALESCE(public.jamaah.passport_number, EXCLUDED.passport_number),
        address = COALESCE(public.jamaah.address, EXCLUDED.address),
        phone = COALESCE(public.jamaah.phone, EXCLUDED.phone),
        updated_at = NOW()
    RETURNING id INTO v_jamaah_uuid;

    -- ------------------------------------------------------------------
    -- 2. Bersihkan hanya data demo sebelumnya
    -- ------------------------------------------------------------------
    DELETE FROM public.payments
    WHERE jamaah_id = v_jamaah_uuid
      AND proof_file_path LIKE 'demo/%';

    DELETE FROM public.installment_terms
    WHERE jamaah_id = v_jamaah_uuid
      AND notes LIKE 'DEMO-%';

    DELETE FROM public.documents
    WHERE jamaah_id = v_jamaah_uuid
      AND file_path LIKE 'demo/%';

    -- ------------------------------------------------------------------
    -- 3. Dokumen dengan berbagai status
    -- ------------------------------------------------------------------
    INSERT INTO public.documents (
        jamaah_id, document_type, file_path, status, notes, verified_at
    ) VALUES
    (v_jamaah_uuid, 'ktp', 'demo/documents/ktp.pdf', 'Lengkap',
        'KTP jelas dan sesuai data.', NOW() - INTERVAL '10 days'),
    (v_jamaah_uuid, 'kk', 'demo/documents/kk.pdf', 'Lengkap',
        'Kartu Keluarga terverifikasi.', NOW() - INTERVAL '10 days'),
    (v_jamaah_uuid, 'passport', 'demo/documents/paspor.pdf', 'Menunggu Verifikasi',
        'Paspor masa berlaku lebih dari 12 bulan.', NULL),
    (v_jamaah_uuid, 'foto', 'demo/documents/foto.jpg', 'Lengkap',
        'Pas foto latar putih 4x6.', NOW() - INTERVAL '10 days'),
    (v_jamaah_uuid, 'buku-nikah', 'demo/documents/buku-nikah.pdf', 'Ditolak',
        'Halaman data pasangan tidak terbaca. Mohon unggah ulang.', NULL),
    (v_jamaah_uuid, 'kesehatan', NULL, 'Belum Ada',
        'Menunggu hasil pemeriksaan kesehatan.', NULL);

    -- ------------------------------------------------------------------
    -- 4. Termin pembayaran demo
    -- ------------------------------------------------------------------
    INSERT INTO public.installment_terms (
        id, jamaah_id, term_number, title, amount, due_date, notes
    ) VALUES
    (v_term_dp, v_jamaah_uuid, 1, 'Uang Muka (DP 30%)', v_dp,
        CURRENT_DATE + 7, 'DEMO-1: termin uang muka'),
    (v_term_lunas, v_jamaah_uuid, 2, 'Pelunasan (70%)', v_lunas,
        CURRENT_DATE + 30, 'DEMO-2: termin pelunasan');

    -- ------------------------------------------------------------------
    -- 5. Pembayaran dengan berbagai status
    -- ------------------------------------------------------------------
    INSERT INTO public.payments (
        jamaah_id, installment_term_id, amount, payment_type, payment_method,
        payment_date, bank_name, reference_number, proof_file_path, status,
        rejection_reason, admin_notes, verified_at
    ) VALUES
    (v_jamaah_uuid, v_term_dp, v_dp, 'installment', 'transfer',
        CURRENT_DATE - 20, 'Bank Syariah Indonesia (BSI)',
        'DEMO-DP-001', 'demo/payments/dp-001.jpg', 'verified',
        NULL, 'Dana masuk dan sesuai nominal DP.', NOW() - INTERVAL '18 days'),
    (v_jamaah_uuid, v_term_lunas, 5000000, 'installment', 'transfer',
        CURRENT_DATE - 3, 'Bank Syariah Indonesia (BSI)',
        'DEMO-CICIL-002', 'demo/payments/cicilan-002.jpg', 'pending',
        NULL, NULL, NULL),
    (v_jamaah_uuid, v_term_lunas, 2500000, 'installment', 'transfer',
        CURRENT_DATE - 10, 'Bank Mandiri',
        'DEMO-REJECT-003', 'demo/payments/reject-003.jpg', 'rejected',
        'Bukti transfer tidak terbaca dan nominal tidak sesuai tagihan.',
        'Silakan unggah ulang bukti transfer.', NULL);

    RAISE NOTICE 'Seed demo booking berhasil untuk % (%).', v_owner_name, v_profile_id;
END $$;
