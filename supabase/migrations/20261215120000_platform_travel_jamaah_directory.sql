-- ============================================================================
-- SAFAR MIGRATION 23: DIREKTORI JAMAAH TRAVEL UNTUK PLATFORM ADMIN
-- File: supabase/migrations/20261215120000_platform_travel_jamaah_directory.sql
-- ============================================================================
-- Tujuan:
-- 1. Platform Admin dapat melihat daftar jamaah per Travel dalam mode baca saja.
-- 2. Data pribadi sensitif (NIK, paspor, alamat, telepon, dokumen, pembayaran)
--    tidak ikut dikembalikan.
-- 3. Pengelolaan data jamaah tetap menjadi wewenang Travel pemilik.
--
-- Prinsip:
-- - SECURITY DEFINER dengan search_path kosong.
-- - Hanya Platform Admin yang mendapat baris.
-- - Nama jamaah ditampilkan untuk identifikasi; tidak ada kolom PII lainnya.
-- ============================================================================

DROP FUNCTION IF EXISTS public.get_platform_travel_jamaah(UUID);

CREATE OR REPLACE FUNCTION public.get_platform_travel_jamaah(p_travel_id UUID)
RETURNS TABLE (
    jamaah_id UUID,
    full_name TEXT,
    package_name TEXT,
    jamaah_status TEXT,
    registered_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        j.id AS jamaah_id,
        COALESCE(NULLIF(pg_catalog.btrim(pr.full_name), ''), 'Jamaah')::TEXT AS full_name,
        pkg.name::TEXT AS package_name,
        j.status::TEXT AS jamaah_status,
        j.created_at AS registered_at
    FROM public.jamaah AS j
    JOIN public.profiles AS pr
      ON pr.id = j.profile_id
    LEFT JOIN public.packages AS pkg
      ON pkg.id = j.package_id
    WHERE j.travel_id = p_travel_id
      AND public.is_platform_admin()
    ORDER BY j.created_at DESC, j.id;
$$;

COMMENT ON FUNCTION public.get_platform_travel_jamaah(UUID) IS
    'Daftar jamaah per travel untuk Platform Admin (hanya baca, tanpa NIK/paspor/kontak/dokumen).';

REVOKE ALL ON FUNCTION public.get_platform_travel_jamaah(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_platform_travel_jamaah(UUID) TO authenticated;
