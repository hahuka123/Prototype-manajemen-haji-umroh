-- ============================================================================
-- SAFAR MIGRATION 22: MONITORING JUMLAH JAMAAH PER TRAVEL
-- File: supabase/migrations/20261215110000_platform_travel_monitoring.sql
-- ============================================================================
-- Tujuan:
-- 1. Menyediakan ringkasan read-only jumlah jamaah dan paket per travel untuk
--    Platform Admin.
-- 2. Menjaga pemisahan peran: Platform Admin hanya memantau angka, sedangkan
--    pengelolaan data jamaah tetap dilakukan oleh Travel pemilik.
--
-- Prinsip:
-- - SECURITY DEFINER dengan search_path kosong.
-- - Hanya Platform Admin yang mendapat baris (fungsi mengembalikan 0 baris
--   untuk role lain, bukan error agar halaman tidak rusak).
-- - Tidak mengembalikan PII jamaah; hanya agregat hitungan.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_travel_jamaah_counts()
RETURNS TABLE (
    travel_id UUID,
    jamaah_count BIGINT,
    package_count BIGINT
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        t.id AS travel_id,
        (
            SELECT COUNT(*)
            FROM public.jamaah AS j
            WHERE j.travel_id = t.id
        ) AS jamaah_count,
        (
            SELECT COUNT(*)
            FROM public.packages AS p
            WHERE p.travel_id = t.id
        ) AS package_count
    FROM public.travels AS t
    WHERE public.is_platform_admin();
$$;

COMMENT ON FUNCTION public.get_travel_jamaah_counts() IS
    'Agregat jumlah jamaah dan paket per travel untuk monitoring Platform Admin. Tanpa PII.';

REVOKE ALL ON FUNCTION public.get_travel_jamaah_counts() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_travel_jamaah_counts() TO authenticated;
