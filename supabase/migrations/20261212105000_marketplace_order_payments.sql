-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 6: PEMBAYARAN ORDER
-- File: supabase/migrations/20261212105000_marketplace_order_payments.sql
-- ============================================================================
-- Tujuan:
-- 1. Membuat tabel order_payments untuk transfer manual ke rekening travel.
-- 2. Menghitung ulang orders.paid_amount dari pembayaran berstatus verified.
-- 3. Mengubah order menjadi confirmed saat amount_due_now terpenuhi.
-- 4. RLS deny-by-default sampai policy fase RLS.
--
-- Catatan:
-- - Platform tidak memegang dana. Bukti transfer diverifikasi travel.
-- - Hanya pembayaran `verified` yang dihitung ke paid_amount.
-- - Pembayaran `rejected` tidak mengurangi tagihan.
-- - Validasi transisi status penuh dan aturan role dibuat pada Fase 10.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. ENUM JENIS PEMBAYARAN
-- ---------------------------------------------------------------------------
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'payment_kind') THEN
        CREATE TYPE public.payment_kind AS ENUM (
            'dp',
            'installment',
            'full'
        );
    END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 2. TABEL ORDER_PAYMENTS
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.order_payments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
    amount NUMERIC(15, 2) NOT NULL,
    payment_kind public.payment_kind NOT NULL,
    payment_method public.payment_method NOT NULL DEFAULT 'transfer',
    bank_name VARCHAR(50),
    reference_number VARCHAR(100),
    proof_file_path TEXT,
    status public.payment_status NOT NULL DEFAULT 'pending',
    rejection_reason TEXT,
    verified_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    verified_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT order_payments_amount_positive CHECK (amount > 0)
);

COMMENT ON TABLE public.order_payments IS
    'Pembayaran manual per order. Hanya status verified yang dihitung ke paid_amount.';
COMMENT ON COLUMN public.order_payments.proof_file_path IS
    'Path bukti transfer pada bucket privat payment-proofs.';
COMMENT ON COLUMN public.order_payments.payment_kind IS
    'dp untuk uang muka, installment untuk cicilan, full untuk pelunasan penuh.';

CREATE INDEX IF NOT EXISTS idx_order_payments_order_status
    ON public.order_payments(order_id, status);

CREATE INDEX IF NOT EXISTS idx_order_payments_status_created
    ON public.order_payments(status, created_at DESC);

-- ---------------------------------------------------------------------------
-- 3. TRIGGER UPDATED_AT
-- ---------------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_order_payments_updated_at ON public.order_payments;
CREATE TRIGGER trg_order_payments_updated_at
    BEFORE UPDATE ON public.order_payments
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ---------------------------------------------------------------------------
-- 4. SINKRONISASI PAID_AMOUNT & KONFIRMASI ORDER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.sync_order_paid_amount()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order_id UUID;
    v_paid NUMERIC(15, 2);
    v_due NUMERIC(15, 2);
    v_status public.order_status;
BEGIN
    v_order_id := COALESCE(NEW.order_id, OLD.order_id);

    SELECT COALESCE(SUM(amount), 0)
    INTO v_paid
    FROM public.order_payments
    WHERE order_id = v_order_id
      AND status = 'verified';

    UPDATE public.orders
    SET paid_amount = v_paid
    WHERE id = v_order_id
    RETURNING amount_due_now, status INTO v_due, v_status;

    -- Jika order sudah dihapus (cascade), tidak ada yang perlu dikonfirmasi.
    IF v_due IS NOT NULL
       AND v_paid >= v_due
       AND v_status IN ('awaiting_payment', 'payment_submitted') THEN
        UPDATE public.orders
        SET status = 'confirmed',
            confirmed_at = COALESCE(confirmed_at, NOW())
        WHERE id = v_order_id;
    END IF;

    RETURN COALESCE(NEW, OLD);
END;
$$;

COMMENT ON FUNCTION public.sync_order_paid_amount() IS
    'Menghitung paid_amount dari pembayaran verified dan mengonfirmasi order saat ambang terpenuhi.';

DROP TRIGGER IF EXISTS trg_sync_order_paid_amount ON public.order_payments;
CREATE TRIGGER trg_sync_order_paid_amount
    AFTER INSERT OR UPDATE OR DELETE ON public.order_payments
    FOR EACH ROW EXECUTE FUNCTION public.sync_order_paid_amount();

REVOKE ALL ON FUNCTION public.sync_order_paid_amount()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. RLS DENY-BY-DEFAULT
-- ---------------------------------------------------------------------------
ALTER TABLE public.order_payments ENABLE ROW LEVEL SECURITY;
