-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 1: ROLE VERIFIKATOR KEMENHAJ/KEMENAG
-- File: supabase/migrations/20261212100000_marketplace_enum_and_role.sql
-- ============================================================================
-- Tujuan:
-- 1. Menambahkan role resmi `kemenhaj_verifier` ke enum public.user_role.
-- 2. Menjadi migration terpisah karena nilai enum baru tidak boleh dipakai
--    dalam transaksi yang sama saat nilai tersebut ditambahkan.
--
-- Catatan:
-- - Role ini hanya untuk akun verifikator izin travel (PPIU/PIHK).
-- - Verifikator tidak memiliki akses ke data jamaah, order, atau pembayaran.
-- - Platform admin tetap tidak boleh memberi status verifikasi izin.
-- ============================================================================

ALTER TYPE public.user_role
    ADD VALUE IF NOT EXISTS 'kemenhaj_verifier';

-- Verifikasi bahwa role sudah terdaftar pada enum.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_catalog.pg_enum AS e
        JOIN pg_catalog.pg_type AS t ON t.oid = e.enumtypid
        JOIN pg_catalog.pg_namespace AS n ON n.oid = t.typnamespace
        WHERE n.nspname = 'public'
          AND t.typname = 'user_role'
          AND e.enumlabel = 'kemenhaj_verifier'
    ) THEN
        RAISE EXCEPTION 'Role kemenhaj_verifier gagal ditambahkan ke public.user_role.';
    END IF;
END $$;
