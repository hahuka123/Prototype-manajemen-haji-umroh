-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 5: DOKUMEN PER JAMAHA DALAM ORDER
-- File: supabase/migrations/20261212104000_marketplace_order_documents.sql
-- ============================================================================
-- Tujuan:
-- 1. Membuat tabel traveler_documents: dokumen per jamaah per order.
-- 2. Menyiapkan 6 dokumen wajib secara otomatis saat jamaah ditambahkan.
-- 3. Menjaga keunikan dokumen per jamaah dan jenis dokumen.
-- 4. RLS deny-by-default sampai policy fase RLS.
--
-- Catatan:
-- - Dokumen lama (public.documents) terikat ke jamaah; tabel baru terikat ke
--   order_traveler agar riwayat order tidak berubah.
-- - Verifikator izin tidak boleh mengakses tabel ini (policy fase 8).
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. TABEL TRAVELER_DOCUMENTS
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.traveler_documents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_traveler_id UUID NOT NULL
        REFERENCES public.order_travelers(id) ON DELETE CASCADE,
    document_type public.document_type NOT NULL,
    file_path TEXT,
    status public.document_status NOT NULL DEFAULT 'Belum Ada',
    notes TEXT,
    verified_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    verified_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT traveler_documents_type_unique
        UNIQUE (order_traveler_id, document_type)
);

COMMENT ON TABLE public.traveler_documents IS
    'Dokumen persyaratan per jamaah dalam order. Satu jamaah memiliki 6 jenis dokumen.';
COMMENT ON COLUMN public.traveler_documents.file_path IS
    'Path pada bucket privat order-documents.';

CREATE INDEX IF NOT EXISTS idx_traveler_documents_traveler
    ON public.traveler_documents(order_traveler_id);

CREATE INDEX IF NOT EXISTS idx_traveler_documents_status
    ON public.traveler_documents(status);

-- ---------------------------------------------------------------------------
-- 2. TRIGGER UPDATED_AT
-- ---------------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_traveler_documents_updated_at ON public.traveler_documents;
CREATE TRIGGER trg_traveler_documents_updated_at
    BEFORE UPDATE ON public.traveler_documents
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ---------------------------------------------------------------------------
-- 3. PEMBUATAN 6 DOKUMEN OTOMATIS
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.seed_traveler_documents()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    INSERT INTO public.traveler_documents (order_traveler_id, document_type)
    SELECT NEW.id, required.document_type
    FROM pg_catalog.unnest(
        ARRAY[
            'ktp',
            'kk',
            'passport',
            'foto',
            'buku-nikah',
            'kesehatan'
        ]::public.document_type[]
    ) AS required(document_type)
    ON CONFLICT (order_traveler_id, document_type) DO NOTHING;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.seed_traveler_documents() IS
    'Membuat 6 dokumen wajib saat order_traveler baru ditambahkan.';

DROP TRIGGER IF EXISTS trg_seed_traveler_documents ON public.order_travelers;
CREATE TRIGGER trg_seed_traveler_documents
    AFTER INSERT ON public.order_travelers
    FOR EACH ROW EXECUTE FUNCTION public.seed_traveler_documents();

REVOKE ALL ON FUNCTION public.seed_traveler_documents()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. RLS DENY-BY-DEFAULT
-- ---------------------------------------------------------------------------
ALTER TABLE public.traveler_documents ENABLE ROW LEVEL SECURITY;
