-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 2: FONDASI IZIN TRAVEL & REKENING
-- File: supabase/migrations/20261212101000_marketplace_travel_licenses.sql
-- ============================================================================
-- Tujuan:
-- 1. Menambahkan enum jenis izin (PPIU/PIHK) dan status izin.
-- 2. Membuat tabel travel_licenses sebagai sumber kebenaran izin travel.
-- 3. Membuat tabel travel_verification_reviews sebagai audit keputusan
--    verifikator Kemenhaj/Kemenag.
-- 4. Membuat tabel travel_bank_accounts untuk tujuan transfer manual.
-- 5. Menambahkan kolom profiles.institution_name untuk identitas verifikator.
-- 6. Mengaktifkan RLS dalam mode deny-by-default pada tabel baru.
--    Policy akses ditambahkan pada fase RLS (migration 8).
--
-- Catatan penting:
-- - Tidak ada backfill otomatis yang memberi status `verified` palsu dari
--   travels.ppiu_number / travels.pihk_number. Data izin demo dibuat lewat seed.
-- - Enum `verification_decision` dibuat di sini karena tabel review
--   membutuhkannya; migration fase 7 hanya menambah nilai jika belum ada.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. ENUM
-- ---------------------------------------------------------------------------
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'license_type') THEN
        CREATE TYPE public.license_type AS ENUM ('PPIU', 'PIHK');
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'license_status') THEN
        CREATE TYPE public.license_status AS ENUM (
            'pending',
            'verified',
            'rejected',
            'expired',
            'suspended'
        );
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'verification_decision') THEN
        CREATE TYPE public.verification_decision AS ENUM (
            'approved',
            'rejected',
            'suspended'
        );
    END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 2. PROFILES: IDENTITAS INSTITUSI VERIFIKATOR
-- ---------------------------------------------------------------------------
ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS institution_name VARCHAR(150);

COMMENT ON COLUMN public.profiles.institution_name IS
    'Nama institusi verifikator, misalnya Kemenhaj atau Kemenag. Wajib untuk role kemenhaj_verifier.';

-- ---------------------------------------------------------------------------
-- 3. TRAVEL LICENSES
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.travel_licenses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    travel_id UUID NOT NULL REFERENCES public.travels(id) ON DELETE CASCADE,
    license_type public.license_type NOT NULL,
    license_number VARCHAR(100) NOT NULL,
    issued_at DATE,
    expires_at DATE NOT NULL,
    document_path TEXT NOT NULL,
    status public.license_status NOT NULL DEFAULT 'pending',
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    verified_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    verified_at TIMESTAMPTZ,
    rejection_reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT travel_licenses_number_unique UNIQUE (license_number),
    CONSTRAINT travel_licenses_expiry_after_issue
        CHECK (issued_at IS NULL OR expires_at > issued_at)
);

COMMENT ON TABLE public.travel_licenses IS
    'Izin PPIU/PIHK milik travel. Hanya verifikator Kemenhaj/Kemenag yang boleh mengubah status menjadi verified/rejected.';
COMMENT ON COLUMN public.travel_licenses.license_type IS
    'PPIU untuk paket umrah, PIHK untuk paket haji khusus.';
COMMENT ON COLUMN public.travel_licenses.document_path IS
    'Path dokumen legal pada bucket privat travel-assets.';

CREATE INDEX IF NOT EXISTS idx_travel_licenses_travel_type_status
    ON public.travel_licenses(travel_id, license_type, status);

CREATE INDEX IF NOT EXISTS idx_travel_licenses_expiry
    ON public.travel_licenses(expires_at)
    WHERE status = 'verified';

CREATE INDEX IF NOT EXISTS idx_travel_licenses_pending
    ON public.travel_licenses(submitted_at)
    WHERE status = 'pending';

-- ---------------------------------------------------------------------------
-- 4. TRAVEL VERIFICATION REVIEWS (AUDIT KEPUTUSAN VERIFIKATOR)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.travel_verification_reviews (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    travel_id UUID NOT NULL REFERENCES public.travels(id) ON DELETE CASCADE,
    license_id UUID NOT NULL REFERENCES public.travel_licenses(id) ON DELETE CASCADE,
    verifier_profile_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    decision public.verification_decision NOT NULL,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE public.travel_verification_reviews IS
    'Riwayat keputusan verifikator. Bersifat append-only: tidak boleh di-update atau dihapus.';

CREATE INDEX IF NOT EXISTS idx_travel_verification_reviews_license
    ON public.travel_verification_reviews(license_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_travel_verification_reviews_travel
    ON public.travel_verification_reviews(travel_id, created_at DESC);

-- ---------------------------------------------------------------------------
-- 5. TRAVEL BANK ACCOUNTS (TUJUAN TRANSFER MANUAL)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.travel_bank_accounts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    travel_id UUID NOT NULL REFERENCES public.travels(id) ON DELETE CASCADE,
    bank_name VARCHAR(50) NOT NULL,
    account_number VARCHAR(50) NOT NULL,
    account_holder VARCHAR(150) NOT NULL,
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE public.travel_bank_accounts IS
    'Rekening travel untuk transfer manual. Jamaah hanya melihat rekening lewat RPC detail order.';

CREATE INDEX IF NOT EXISTS idx_travel_bank_accounts_travel
    ON public.travel_bank_accounts(travel_id);

-- Hanya boleh ada satu rekening utama per travel.
CREATE UNIQUE INDEX IF NOT EXISTS uq_travel_bank_accounts_primary
    ON public.travel_bank_accounts(travel_id)
    WHERE is_primary = TRUE;

-- ---------------------------------------------------------------------------
-- 6. TRIGGER UPDATED_AT
-- ---------------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_travel_licenses_updated_at ON public.travel_licenses;
CREATE TRIGGER trg_travel_licenses_updated_at
    BEFORE UPDATE ON public.travel_licenses
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS trg_travel_bank_accounts_updated_at ON public.travel_bank_accounts;
CREATE TRIGGER trg_travel_bank_accounts_updated_at
    BEFORE UPDATE ON public.travel_bank_accounts
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ---------------------------------------------------------------------------
-- 7. BACKFILL SLUG TRAVEL (AMAN & IDEMPOTEN)
-- ---------------------------------------------------------------------------
UPDATE public.travels
SET slug = LOWER(REGEXP_REPLACE(name, '[^a-zA-Z0-9]+', '-', 'g'))
    || '-' || SUBSTR(id::TEXT, 1, 8)
WHERE slug IS NULL;

-- ---------------------------------------------------------------------------
-- 8. RLS DENY-BY-DEFAULT
-- ---------------------------------------------------------------------------
-- Policy akses ditambahkan pada fase RLS. Mengaktifkan RLS sekarang mencegah
-- akses anon/authenticated ke tabel baru di antara fase migration.
ALTER TABLE public.travel_licenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.travel_verification_reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.travel_bank_accounts ENABLE ROW LEVEL SECURITY;
