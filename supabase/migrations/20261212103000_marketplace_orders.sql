-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 4: ORDER & JAMAAH DALAM ORDER
-- File: supabase/migrations/20261212103000_marketplace_orders.sql
-- ============================================================================
-- Tujuan:
-- 1. Menambahkan enum status order marketplace.
-- 2. Membuat tabel orders sebagai pusat transaksi.
-- 3. Membuat tabel order_travelers untuk 1..n jamaah per order.
-- 4. Nomor order otomatis dan sinkronisasi traveler_count / total_amount.
-- 5. RLS deny-by-default sampai policy dibuat pada fase RLS.
--
-- Catatan:
-- - orders.travel_id didenormalisasi untuk mempermudah RLS dan query travel.
-- - unit_price dan total_amount adalah snapshot saat order dibuat.
-- - Trigger kuota dan state machine transisi dibuat pada Fase 10.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. ENUM
-- ---------------------------------------------------------------------------
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'order_status') THEN
        CREATE TYPE public.order_status AS ENUM (
            'requested',
            'awaiting_payment',
            'payment_submitted',
            'confirmed',
            'completed',
            'rejected',
            'cancelled',
            'expired'
        );
    END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 2. NOMOR ORDER OTOMATIS
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.generate_order_number()
RETURNS TEXT
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    RETURN 'ORD-'
        || pg_catalog.to_char(pg_catalog.now(), 'YYMMDD')
        || '-'
        || pg_catalog.upper(
               pg_catalog.substr(
                   pg_catalog.replace(pg_catalog.gen_random_uuid()::TEXT, '-', ''),
                   1,
                   8
               )
           );
END;
$$;

COMMENT ON FUNCTION public.generate_order_number() IS
    'Membuat nomor order unik berformat ORD-YYMMDD-XXXXXXXX.';

-- ---------------------------------------------------------------------------
-- 3. ORDERS
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.orders (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_number VARCHAR(30) NOT NULL DEFAULT public.generate_order_number(),
    customer_profile_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    travel_id UUID NOT NULL REFERENCES public.travels(id) ON DELETE RESTRICT,
    package_id UUID NOT NULL REFERENCES public.packages(id) ON DELETE RESTRICT,
    status public.order_status NOT NULL DEFAULT 'requested',
    traveler_count INT NOT NULL DEFAULT 1,
    unit_price NUMERIC(15, 2) NOT NULL,
    total_amount NUMERIC(15, 2) NOT NULL,
    amount_due_now NUMERIC(15, 2),
    paid_amount NUMERIC(15, 2) NOT NULL DEFAULT 0,
    payment_due_at TIMESTAMPTZ,
    quota_reserved_until TIMESTAMPTZ,
    customer_notes TEXT,
    travel_notes TEXT,
    rejection_reason TEXT,
    cancellation_reason TEXT,
    accepted_at TIMESTAMPTZ,
    confirmed_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    cancelled_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT orders_number_unique UNIQUE (order_number),
    CONSTRAINT orders_traveler_count_positive CHECK (traveler_count >= 1),
    CONSTRAINT orders_unit_price_non_negative CHECK (unit_price >= 0),
    CONSTRAINT orders_total_non_negative CHECK (total_amount >= 0),
    CONSTRAINT orders_total_matches_travelers
        CHECK (total_amount = unit_price * traveler_count),
    CONSTRAINT orders_paid_non_negative CHECK (paid_amount >= 0),
    CONSTRAINT orders_amount_due_within_total
        CHECK (amount_due_now IS NULL OR (amount_due_now >= 0 AND amount_due_now <= total_amount))
);

COMMENT ON TABLE public.orders IS
    'Pusat transaksi marketplace. Satu order dapat berisi 1..n jamaah.';
COMMENT ON COLUMN public.orders.unit_price IS
    'Snapshot harga satuan paket saat order dibuat.';
COMMENT ON COLUMN public.orders.traveler_count IS
    'Disinkronkan otomatis dari jumlah baris order_travelers.';
COMMENT ON COLUMN public.orders.quota_reserved_until IS
    'Batas waktu kuota dikunci untuk order yang sudah diterima travel.';

CREATE INDEX IF NOT EXISTS idx_orders_customer
    ON public.orders(customer_profile_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_orders_travel
    ON public.orders(travel_id, status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_orders_package_status
    ON public.orders(package_id, status);

CREATE INDEX IF NOT EXISTS idx_orders_status
    ON public.orders(status, created_at DESC);

-- ---------------------------------------------------------------------------
-- 4. ORDER TRAVELERS
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.order_travelers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
    full_name VARCHAR(150) NOT NULL,
    nik VARCHAR(20) NOT NULL,
    passport_number VARCHAR(25),
    birth_date DATE NOT NULL,
    gender VARCHAR(10) NOT NULL,
    phone VARCHAR(20),
    address TEXT,
    relationship VARCHAR(50),
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT order_travelers_gender_valid
        CHECK (gender IN ('Laki-laki', 'Perempuan')),
    CONSTRAINT order_travelers_nik_unique UNIQUE (order_id, nik)
);

COMMENT ON TABLE public.order_travelers IS
    'Snapshot data jamaah dalam satu order. Satu order minimal 1 baris.';

CREATE INDEX IF NOT EXISTS idx_order_travelers_order
    ON public.order_travelers(order_id);

CREATE INDEX IF NOT EXISTS idx_order_travelers_nik
    ON public.order_travelers(nik);

-- Maksimal satu jamaah utama per order.
CREATE UNIQUE INDEX IF NOT EXISTS uq_order_travelers_primary
    ON public.order_travelers(order_id)
    WHERE is_primary = TRUE;

-- ---------------------------------------------------------------------------
-- 5. TRIGGER UPDATED_AT
-- ---------------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_orders_updated_at ON public.orders;
CREATE TRIGGER trg_orders_updated_at
    BEFORE UPDATE ON public.orders
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS trg_order_travelers_updated_at ON public.order_travelers;
CREATE TRIGGER trg_order_travelers_updated_at
    BEFORE UPDATE ON public.order_travelers
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ---------------------------------------------------------------------------
-- 6. SINKRONISASI JUMLAH JAMAHA & TOTAL HARGA
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.sync_order_traveler_totals()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order_id UUID;
    v_count INT;
BEGIN
    v_order_id := COALESCE(NEW.order_id, OLD.order_id);

    SELECT COUNT(*)
    INTO v_count
    FROM public.order_travelers
    WHERE order_id = v_order_id;

    -- Saat order dihapus (cascade), tidak perlu update apa pun.
    IF v_count > 0 THEN
        UPDATE public.orders
        SET traveler_count = v_count,
            total_amount = unit_price * v_count
        WHERE id = v_order_id;
    END IF;

    RETURN COALESCE(NEW, OLD);
END;
$$;

COMMENT ON FUNCTION public.sync_order_traveler_totals() IS
    'Menjaga traveler_count dan total_amount tetap sinkron dengan order_travelers.';

DROP TRIGGER IF EXISTS trg_sync_order_traveler_totals ON public.order_travelers;
CREATE TRIGGER trg_sync_order_traveler_totals
    AFTER INSERT OR UPDATE OR DELETE ON public.order_travelers
    FOR EACH ROW EXECUTE FUNCTION public.sync_order_traveler_totals();

REVOKE ALL ON FUNCTION public.sync_order_traveler_totals()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 7. RLS DENY-BY-DEFAULT
-- ---------------------------------------------------------------------------
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_travelers ENABLE ROW LEVEL SECURITY;
