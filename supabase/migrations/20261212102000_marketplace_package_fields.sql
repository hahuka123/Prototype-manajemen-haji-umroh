-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 3: FIELD MARKETPLACE PADA PAKET
-- File: supabase/migrations/20261212102000_marketplace_package_fields.sql
-- ============================================================================
-- Tujuan:
-- 1. Menambahkan enum kategori paket dan status moderasi.
-- 2. Menambahkan field katalog publik: slug, gambar, kota, maskapai, hotel,
--    fasilitas, include/exclude, syarat, dan moderasi.
-- 3. Backfill slug dan kategori untuk data paket lama.
-- 4. Menjaga kompatibilitas: paket lama yang sudah published di-grandfather
--    sebagai approved, tetapi tetap wajib lolos cek izin pada RPC publik.
--
-- Catatan:
-- - Kolom is_published lama dipertahankan.
-- - Publikasi final ditentukan oleh RPC publik:
--   is_published AND moderation_status = 'approved' AND license valid.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. ENUM
-- ---------------------------------------------------------------------------
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'package_category') THEN
        CREATE TYPE public.package_category AS ENUM ('umrah', 'haji_khusus');
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'package_moderation_status') THEN
        CREATE TYPE public.package_moderation_status AS ENUM (
            'draft',
            'pending_review',
            'approved',
            'rejected',
            'archived'
        );
    END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 2. KOLOM BARU PACKAGES
-- ---------------------------------------------------------------------------
ALTER TABLE public.packages
    ADD COLUMN IF NOT EXISTS slug VARCHAR(180),
    ADD COLUMN IF NOT EXISTS category public.package_category,
    ADD COLUMN IF NOT EXISTS cover_image_path TEXT,
    ADD COLUMN IF NOT EXISTS gallery_paths TEXT[] NOT NULL DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS departure_city VARCHAR(100),
    ADD COLUMN IF NOT EXISTS airline VARCHAR(100),
    ADD COLUMN IF NOT EXISTS hotel_makkah VARCHAR(150),
    ADD COLUMN IF NOT EXISTS hotel_madinah VARCHAR(150),
    ADD COLUMN IF NOT EXISTS hotel_distance_makkah VARCHAR(100),
    ADD COLUMN IF NOT EXISTS hotel_distance_madinah VARCHAR(100),
    ADD COLUMN IF NOT EXISTS room_type VARCHAR(50),
    ADD COLUMN IF NOT EXISTS facilities TEXT[] NOT NULL DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS inclusions TEXT[] NOT NULL DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS exclusions TEXT[] NOT NULL DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS terms TEXT,
    ADD COLUMN IF NOT EXISTS moderation_status public.package_moderation_status NOT NULL DEFAULT 'draft',
    ADD COLUMN IF NOT EXISTS published_at TIMESTAMPTZ;

COMMENT ON COLUMN public.packages.category IS
    'umrah wajib PPIU valid; haji_khusus wajib PIHK valid.';
COMMENT ON COLUMN public.packages.moderation_status IS
    'Status moderasi platform admin. Publik hanya melihat approved.';
COMMENT ON COLUMN public.packages.cover_image_path IS
    'Path gambar utama pada bucket package-images.';

-- ---------------------------------------------------------------------------
-- 3. BACKFILL
-- ---------------------------------------------------------------------------
-- Kategori dari kolom lama `type`.
UPDATE public.packages
SET category = CASE
    WHEN LOWER(type) LIKE '%haji%' THEN 'haji_khusus'::public.package_category
    ELSE 'umrah'::public.package_category
END
WHERE category IS NULL;

-- Slug unik dan stabil: nama + potongan id.
UPDATE public.packages
SET slug = LOWER(REGEXP_REPLACE(name, '[^a-zA-Z0-9]+', '-', 'g'))
    || '-' || SUBSTR(id::TEXT, 1, 8)
WHERE slug IS NULL;

-- Paket lama yang sudah tampil dipertahankan agar tidak mendadak hilang.
UPDATE public.packages
SET moderation_status = 'approved',
    published_at = COALESCE(published_at, created_at)
WHERE is_published = TRUE
  AND moderation_status = 'draft';

-- ---------------------------------------------------------------------------
-- 4. CONSTRAINT & INDEX
-- ---------------------------------------------------------------------------
ALTER TABLE public.packages
    ALTER COLUMN category SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_packages_slug
    ON public.packages(slug);

CREATE INDEX IF NOT EXISTS idx_packages_public_catalog
    ON public.packages(category, departure_date, price)
    WHERE is_published = TRUE AND moderation_status = 'approved';

CREATE INDEX IF NOT EXISTS idx_packages_moderation
    ON public.packages(moderation_status, created_at DESC);

-- Constraint tanggal bersifat NOT VALID agar data lama yang tidak konsisten
-- tidak memblokir migration, tetapi tetap berlaku untuk baris baru.
DO $$ BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'packages_return_after_departure'
          AND conrelid = 'public.packages'::regclass
    ) THEN
        ALTER TABLE public.packages
            ADD CONSTRAINT packages_return_after_departure
            CHECK (return_date > departure_date) NOT VALID;
    END IF;
END $$;
