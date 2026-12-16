-- ============================================================================
-- SAFAR DEMO SEED: AKUN VERIFIKATOR & ANTREAN IZIN PENDING
-- File: supabase/seed_demo_verifier.sql
-- ============================================================================
-- Tujuan:
-- 1. Mengangkat akun demo `verifikator@safar.id` menjadi `kemenhaj_verifier`.
-- 2. Mengisi antrean verifikator dengan pengajuan perpanjangan izin PPIU & PIHK
--    milik Safar Travel Nusantara (tidak mengganggu izin verified yang aktif).
--
-- Prasyarat:
-- - Akun Auth `verifikator@safar.id` sudah dibuat (lihat docs/PANDUAN-...md).
-- - `seed_demo_marketplace.sql` sudah dijalankan.
--
-- Catatan:
-- - Bukan migration. Jalankan lewat Supabase Dashboard -> SQL Editor.
-- - Seed ini idempoten: pengajuan demo yang masih pending/ditolak akan
--   dikembalikan ke status pending, tanpa mengubah izin yang sudah verified.
-- ============================================================================

DO $$
DECLARE
    v_verifier_id UUID;
    v_travel_id UUID := 'a1111111-1111-4111-8111-111111111111';
BEGIN
    SELECT p.id
    INTO v_verifier_id
    FROM public.profiles AS p
    JOIN auth.users AS u ON u.id = p.id
    WHERE lower(u.email) = lower('verifikator@safar.id');

    IF v_verifier_id IS NULL THEN
        RAISE EXCEPTION
            'Akun verifikator@safar.id belum ada. Buat akun Auth terlebih dahulu, lalu jalankan seed ini.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM public.travels WHERE id = v_travel_id) THEN
        RAISE EXCEPTION
            'Travel demo belum ada. Jalankan supabase/seed_demo_marketplace.sql terlebih dahulu.';
    END IF;

    UPDATE public.profiles
    SET role = 'kemenhaj_verifier'::public.user_role,
        institution_name = 'Kemenag RI (Demo)'
    WHERE id = v_verifier_id;

    -- Reset pengajuan demo yang belum verified agar muncul kembali di antrean.
    DELETE FROM public.travel_licenses
    WHERE id IN (
        'b3333333-3333-4333-8333-333333333333',
        'b4444444-4444-4444-8444-444444444444'
    )
      AND status IN ('pending', 'rejected');

    INSERT INTO public.travel_licenses (
        id, travel_id, license_type, license_number, issued_at, expires_at,
        document_path, status, submitted_at
    )
    VALUES
    (
        'b3333333-3333-4333-8333-333333333333',
        v_travel_id,
        'PPIU',
        'PPIU-2027-00124',
        CURRENT_DATE - INTERVAL '1 day',
        CURRENT_DATE + INTERVAL '3 years',
        v_travel_id::TEXT || '/licenses/ppiu-renewal-2027.pdf',
        'pending',
        NOW() - INTERVAL '2 days'
    ),
    (
        'b4444444-4444-4444-8444-444444444444',
        v_travel_id,
        'PIHK',
        'PIHK-2027-00457',
        CURRENT_DATE - INTERVAL '1 day',
        CURRENT_DATE + INTERVAL '3 years',
        v_travel_id::TEXT || '/licenses/pihk-renewal-2027.pdf',
        'pending',
        NOW() - INTERVAL '1 day'
    )
    ON CONFLICT (id) DO NOTHING;
END;
$$;

SELECT u.email, p.full_name, p.role, p.institution_name
FROM public.profiles AS p
JOIN auth.users AS u ON u.id = p.id
WHERE p.role = 'kemenhaj_verifier'::public.user_role;

SELECT id, license_type, license_number, status, expires_at, submitted_at
FROM public.travel_licenses
WHERE travel_id = 'a1111111-1111-4111-8111-111111111111'
ORDER BY status, license_type;
