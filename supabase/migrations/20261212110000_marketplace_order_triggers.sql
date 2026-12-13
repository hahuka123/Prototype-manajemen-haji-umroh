-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 11: TRIGGER ORDER & KUOTA
-- File: supabase/migrations/20261212110000_marketplace_order_triggers.sql
-- ============================================================================
-- Tujuan:
-- 1. Menegakkan state machine order.
-- 2. Mengunci snapshot harga dan data order yang tidak boleh berubah.
-- 3. Mencegah overbooking dengan lock baris paket saat order diterima.
-- 4. Menyinkronkan status order saat bukti transfer diunggah/ditolak.
-- 5. Menyediakan fungsi kedaluwarsa order.
--
-- Prinsip:
-- - Kuota baru dikunci saat travel menerima order (requested -> awaiting_payment).
-- - Status yang dihitung memakai kuota: awaiting_payment, payment_submitted,
--   confirmed, completed.
-- - Jamaah tidak dapat mengubah harga, total, atau paid_amount.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. HELPER KUOTA
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.assert_package_quota(
    target_package_id UUID,
    additional_travelers INT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_quota INT;
    v_used INT;
BEGIN
    IF additional_travelers IS NULL OR additional_travelers < 1 THEN
        RAISE EXCEPTION 'Jumlah jamaah minimal 1.';
    END IF;

    -- Lock baris paket agar dua penerimaan order tidak membaca kuota bersamaan.
    SELECT p.quota
    INTO v_quota
    FROM public.packages AS p
    WHERE p.id = target_package_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Paket tidak ditemukan.';
    END IF;

    IF v_quota IS NULL THEN
        RETURN;
    END IF;

    SELECT COALESCE(SUM(o.traveler_count), 0)
    INTO v_used
    FROM public.orders AS o
    WHERE o.package_id = target_package_id
      AND o.status IN (
          'awaiting_payment'::public.order_status,
          'payment_submitted'::public.order_status,
          'confirmed'::public.order_status,
          'completed'::public.order_status
      );

    IF v_used + additional_travelers > v_quota THEN
        RAISE EXCEPTION
            'Kuota paket tidak mencukupi. Terpakai %, diminta %, kuota %.',
            v_used, additional_travelers, v_quota;
    END IF;
END;
$$;

COMMENT ON FUNCTION public.assert_package_quota(UUID, INT) IS
    'Mengunci paket dan menolak order jika jumlah jamaah melebihi kuota.';

REVOKE ALL ON FUNCTION public.assert_package_quota(UUID, INT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.assert_package_quota(UUID, INT)
    TO service_role;

-- ---------------------------------------------------------------------------
-- 2. SNAPSHOT & INTEGRITAS HARGA ORDER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.validate_order_pricing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_package public.packages%ROWTYPE;
    v_is_system BOOLEAN;
BEGIN
    v_is_system := (
        auth.role() = 'service_role'
        OR session_user = 'postgres'
    );

    SELECT *
    INTO v_package
    FROM public.packages
    WHERE id = NEW.package_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Paket order tidak ditemukan.';
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NEW.travel_id IS NOT NULL
           AND NEW.travel_id IS DISTINCT FROM v_package.travel_id THEN
            RAISE EXCEPTION 'travel_id order tidak sesuai dengan paket.';
        END IF;

        NEW.travel_id := v_package.travel_id;

        IF NOT v_is_system THEN
            IF NEW.customer_profile_id <> auth.uid() THEN
                RAISE EXCEPTION 'Order hanya boleh dibuat untuk akun sendiri.';
            END IF;

            IF NEW.status <> 'requested'::public.order_status THEN
                RAISE EXCEPTION 'Order baru wajib berstatus requested.';
            END IF;

            IF v_package.is_published IS NOT TRUE
               OR v_package.moderation_status <> 'approved'::public.package_moderation_status THEN
                RAISE EXCEPTION 'Paket belum tersedia untuk booking.';
            END IF;

            IF v_package.departure_date IS NULL
               OR v_package.departure_date < CURRENT_DATE THEN
                RAISE EXCEPTION 'Paket sudah tidak dapat dipesan.';
            END IF;

            IF NOT EXISTS (
                SELECT 1
                FROM public.travels AS t
                WHERE t.id = v_package.travel_id
                  AND t.verification_status = 'verified'::public.travel_verification_status
            ) THEN
                RAISE EXCEPTION 'Travel paket belum terverifikasi.';
            END IF;

            IF NOT public.travel_has_valid_license(v_package.travel_id, v_package.category) THEN
                RAISE EXCEPTION 'Izin travel untuk kategori paket tidak valid.';
            END IF;
        END IF;

        IF v_is_system AND NEW.unit_price IS NOT NULL THEN
            NEW.unit_price := NEW.unit_price;
        ELSE
            NEW.unit_price := v_package.price;
        END IF;

        NEW.traveler_count := GREATEST(COALESCE(NEW.traveler_count, 1), 1);
        NEW.total_amount := NEW.unit_price * NEW.traveler_count;
        NEW.paid_amount := 0;
        NEW.amount_due_now := NULL;
        NEW.payment_due_at := NULL;
        NEW.quota_reserved_until := NULL;
        NEW.accepted_at := NULL;
        NEW.confirmed_at := NULL;
        NEW.completed_at := NULL;
        NEW.cancelled_at := NULL;
        NEW.rejection_reason := NULL;
        NEW.cancellation_reason := NULL;
        NEW.status := 'requested'::public.order_status;

        RETURN NEW;
    END IF;

    -- UPDATE: data inti order tidak boleh berubah.
    IF NEW.customer_profile_id IS DISTINCT FROM OLD.customer_profile_id
       OR NEW.travel_id IS DISTINCT FROM OLD.travel_id
       OR NEW.package_id IS DISTINCT FROM OLD.package_id THEN
        RAISE EXCEPTION 'Pemilik, travel, dan paket order tidak dapat diubah.';
    END IF;

    IF NEW.unit_price IS DISTINCT FROM OLD.unit_price THEN
        RAISE EXCEPTION 'Harga satuan order bersifat snapshot dan tidak dapat diubah.';
    END IF;

    IF NEW.traveler_count IS NULL OR NEW.traveler_count < 1 THEN
        RAISE EXCEPTION 'Jumlah jamaah order minimal 1.';
    END IF;

    NEW.total_amount := NEW.unit_price * NEW.traveler_count;

    -- Hanya periksa nominal tagihan jika nilainya benar-benar berubah. Trigger
    -- lain (misalnya unggah bukti transfer oleh jamaah) boleh memperbarui status
    -- order tanpa dianggap menetapkan ulang tagihan.
    IF NEW.amount_due_now IS DISTINCT FROM OLD.amount_due_now THEN
        IF NEW.amount_due_now IS NOT NULL THEN
            IF NEW.amount_due_now < 0 OR NEW.amount_due_now > NEW.total_amount THEN
                RAISE EXCEPTION 'Nominal tagihan harus berada di antara 0 dan total order.';
            END IF;

            IF NEW.amount_due_now < NEW.paid_amount THEN
                RAISE EXCEPTION 'Nominal tagihan tidak boleh lebih kecil dari yang sudah dibayar.';
            END IF;

            IF NOT v_is_system
               AND NOT public.is_travel_owner(NEW.travel_id) THEN
                RAISE EXCEPTION 'Hanya travel yang dapat menetapkan nominal tagihan.';
            END IF;
        END IF;
    END IF;

    IF OLD.status IN (
        'confirmed'::public.order_status,
        'completed'::public.order_status
    ) AND (
        NEW.amount_due_now IS DISTINCT FROM OLD.amount_due_now
        OR NEW.payment_due_at IS DISTINCT FROM OLD.payment_due_at
    ) THEN
        RAISE EXCEPTION 'Tagihan order yang sudah dikonfirmasi tidak dapat diubah.';
    END IF;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.validate_order_pricing() IS
    'Snapshot harga paket dan menjaga data finansial order tetap konsisten.';

DROP TRIGGER IF EXISTS trg_validate_order_pricing ON public.orders;
CREATE TRIGGER trg_validate_order_pricing
    BEFORE INSERT OR UPDATE ON public.orders
    FOR EACH ROW EXECUTE FUNCTION public.validate_order_pricing();

REVOKE ALL ON FUNCTION public.validate_order_pricing()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. STATE MACHINE ORDER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.validate_order_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_is_system BOOLEAN;
    v_is_customer BOOLEAN;
    v_is_travel BOOLEAN;
    v_has_pending_payment BOOLEAN;
    v_reason TEXT;
BEGIN
    IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
        RETURN NEW;
    END IF;

    v_is_system := (
        auth.role() = 'service_role'
        OR session_user = 'postgres'
    );

    IF v_is_system THEN
        IF NEW.status = 'awaiting_payment'::public.order_status THEN
            NEW.accepted_at := COALESCE(OLD.accepted_at, pg_catalog.now());
            NEW.amount_due_now := COALESCE(NEW.amount_due_now, OLD.amount_due_now, OLD.total_amount);
            NEW.payment_due_at := COALESCE(NEW.payment_due_at, pg_catalog.now() + INTERVAL '3 days');
            NEW.quota_reserved_until := COALESCE(NEW.quota_reserved_until, NEW.payment_due_at);
        ELSIF NEW.status = 'confirmed'::public.order_status THEN
            NEW.confirmed_at := COALESCE(OLD.confirmed_at, pg_catalog.now());
        ELSIF NEW.status = 'completed'::public.order_status THEN
            NEW.completed_at := COALESCE(OLD.completed_at, pg_catalog.now());
        ELSIF NEW.status = 'cancelled'::public.order_status THEN
            NEW.cancelled_at := COALESCE(OLD.cancelled_at, pg_catalog.now());
        END IF;

        IF NEW.status IN (
            'rejected'::public.order_status,
            'cancelled'::public.order_status,
            'expired'::public.order_status
        ) THEN
            NEW.quota_reserved_until := NULL;
        END IF;

        RETURN NEW;
    END IF;

    v_is_customer := (OLD.customer_profile_id = auth.uid());
    v_is_travel := public.is_travel_owner(OLD.travel_id);
    v_has_pending_payment := EXISTS (
        SELECT 1
        FROM public.order_payments AS p
        WHERE p.order_id = OLD.id
          AND p.status = 'pending'::public.payment_status
    );

    IF OLD.status = 'requested'::public.order_status
       AND NEW.status = 'awaiting_payment'::public.order_status THEN
        IF NOT v_is_travel THEN
            RAISE EXCEPTION 'Hanya travel yang dapat menerima booking request.';
        END IF;

        PERFORM public.assert_package_quota(OLD.package_id, OLD.traveler_count);

        NEW.accepted_at := COALESCE(OLD.accepted_at, pg_catalog.now());
        NEW.amount_due_now := COALESCE(NEW.amount_due_now, OLD.amount_due_now, OLD.total_amount);
        NEW.payment_due_at := COALESCE(NEW.payment_due_at, pg_catalog.now() + INTERVAL '3 days');
        NEW.quota_reserved_until := COALESCE(NEW.quota_reserved_until, NEW.payment_due_at);

        IF NEW.quota_reserved_until <= pg_catalog.now() THEN
            RAISE EXCEPTION 'Batas pembayaran harus setelah waktu sekarang.';
        END IF;

    ELSIF OLD.status = 'requested'::public.order_status
          AND NEW.status = 'rejected'::public.order_status THEN
        IF NOT v_is_travel THEN
            RAISE EXCEPTION 'Hanya travel yang dapat menolak booking request.';
        END IF;

        v_reason := NULLIF(btrim(COALESCE(NEW.rejection_reason, '')), '');
        IF v_reason IS NULL THEN
            RAISE EXCEPTION 'Alasan penolakan wajib diisi.';
        END IF;

    ELSIF OLD.status = 'requested'::public.order_status
          AND NEW.status = 'cancelled'::public.order_status THEN
        IF NOT v_is_customer THEN
            RAISE EXCEPTION 'Hanya jamaah yang dapat membatalkan booking request.';
        END IF;

        NEW.cancelled_at := COALESCE(OLD.cancelled_at, pg_catalog.now());
        NEW.cancellation_reason := COALESCE(
            NULLIF(btrim(COALESCE(NEW.cancellation_reason, '')), ''),
            'Dibatalkan oleh jamaah.'
        );

    ELSIF OLD.status = 'awaiting_payment'::public.order_status
          AND NEW.status = 'payment_submitted'::public.order_status THEN
        IF NOT (v_is_customer AND v_has_pending_payment) THEN
            RAISE EXCEPTION 'Status pembayaran hanya berubah setelah bukti transfer diunggah.';
        END IF;

    ELSIF OLD.status = 'awaiting_payment'::public.order_status
          AND NEW.status = 'confirmed'::public.order_status THEN
        IF NOT v_is_travel THEN
            RAISE EXCEPTION 'Hanya travel yang dapat mengonfirmasi pembayaran.';
        END IF;

        IF NEW.paid_amount < COALESCE(NEW.amount_due_now, NEW.total_amount) THEN
            RAISE EXCEPTION 'Pembayaran belum memenuhi tagihan yang harus dibayar.';
        END IF;

        NEW.confirmed_at := COALESCE(OLD.confirmed_at, pg_catalog.now());

    ELSIF OLD.status = 'awaiting_payment'::public.order_status
          AND NEW.status = 'cancelled'::public.order_status THEN
        IF NOT (v_is_customer OR v_is_travel) THEN
            RAISE EXCEPTION 'Hanya jamaah atau travel yang dapat membatalkan order.';
        END IF;

        NEW.cancelled_at := COALESCE(OLD.cancelled_at, pg_catalog.now());
        NEW.cancellation_reason := COALESCE(
            NULLIF(btrim(COALESCE(NEW.cancellation_reason, '')), ''),
            'Order dibatalkan.'
        );

    ELSIF OLD.status = 'payment_submitted'::public.order_status
          AND NEW.status = 'awaiting_payment'::public.order_status THEN
        IF NOT (
            v_is_travel
            OR (v_is_customer AND NOT v_has_pending_payment)
        ) THEN
            RAISE EXCEPTION 'Order kembali menunggu pembayaran hanya setelah bukti ditolak atau dihapus.';
        END IF;

    ELSIF OLD.status = 'payment_submitted'::public.order_status
          AND NEW.status = 'confirmed'::public.order_status THEN
        IF NOT v_is_travel THEN
            RAISE EXCEPTION 'Hanya travel yang dapat mengonfirmasi pembayaran.';
        END IF;

        IF NEW.paid_amount < COALESCE(NEW.amount_due_now, NEW.total_amount) THEN
            RAISE EXCEPTION 'Pembayaran belum memenuhi tagihan yang harus dibayar.';
        END IF;

        NEW.confirmed_at := COALESCE(OLD.confirmed_at, pg_catalog.now());

    ELSIF OLD.status = 'confirmed'::public.order_status
          AND NEW.status = 'completed'::public.order_status THEN
        IF NOT v_is_travel THEN
            RAISE EXCEPTION 'Hanya travel yang dapat menyelesaikan order.';
        END IF;

        NEW.completed_at := COALESCE(OLD.completed_at, pg_catalog.now());

    ELSIF OLD.status = 'confirmed'::public.order_status
          AND NEW.status = 'cancelled'::public.order_status THEN
        IF NOT (v_is_customer OR v_is_travel) THEN
            RAISE EXCEPTION 'Hanya jamaah atau travel yang dapat membatalkan order.';
        END IF;

        NEW.cancelled_at := COALESCE(OLD.cancelled_at, pg_catalog.now());
        NEW.cancellation_reason := COALESCE(
            NULLIF(btrim(COALESCE(NEW.cancellation_reason, '')), ''),
            'Order dibatalkan.'
        );

    ELSE
        RAISE EXCEPTION
            'Transisi status order dari % ke % tidak diizinkan.',
            OLD.status, NEW.status;
    END IF;

    IF NEW.status IN (
        'rejected'::public.order_status,
        'cancelled'::public.order_status,
        'expired'::public.order_status
    ) THEN
        NEW.quota_reserved_until := NULL;
    END IF;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.validate_order_transition() IS
    'Menegakkan state machine order dan aktor yang berwenang pada setiap transisi.';

DROP TRIGGER IF EXISTS trg_validate_order_transition ON public.orders;
CREATE TRIGGER trg_validate_order_transition
    BEFORE UPDATE ON public.orders
    FOR EACH ROW EXECUTE FUNCTION public.validate_order_transition();

REVOKE ALL ON FUNCTION public.validate_order_transition()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. VALIDASI PEMBAYARAN ORDER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.validate_order_payment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order public.orders%ROWTYPE;
    v_is_system BOOLEAN;
    v_remaining NUMERIC(15, 2);
BEGIN
    v_is_system := (
        auth.role() = 'service_role'
        OR session_user = 'postgres'
    );

    SELECT *
    INTO v_order
    FROM public.orders
    WHERE id = NEW.order_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order pembayaran tidak ditemukan.';
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NOT v_is_system THEN
            IF NEW.status <> 'pending'::public.payment_status THEN
                RAISE EXCEPTION 'Pembayaran baru wajib berstatus pending.';
            END IF;

            IF NEW.verified_by IS NOT NULL OR NEW.verified_at IS NOT NULL THEN
                RAISE EXCEPTION 'Metadata verifikasi pembayaran tidak boleh diisi jamaah.';
            END IF;

            IF NEW.payment_method <> 'transfer'::public.payment_method THEN
                RAISE EXCEPTION 'Pembayaran marketplace hanya melalui transfer manual.';
            END IF;

            IF NOT public.is_order_customer(NEW.order_id) THEN
                RAISE EXCEPTION 'Hanya pemilik order yang dapat mengunggah pembayaran.';
            END IF;

            IF v_order.status NOT IN (
                'awaiting_payment'::public.order_status,
                'payment_submitted'::public.order_status
            ) THEN
                RAISE EXCEPTION 'Order belum berada pada tahap pembayaran.';
            END IF;
        END IF;

        IF NEW.amount IS NULL OR NEW.amount <= 0 THEN
            RAISE EXCEPTION 'Nominal pembayaran wajib lebih dari 0.';
        END IF;

        v_remaining := v_order.total_amount - v_order.paid_amount;
        IF NEW.amount > v_remaining THEN
            RAISE EXCEPTION
                'Nominal pembayaran melebihi sisa tagihan. Sisa tagihan %.',
                v_remaining;
        END IF;

        NEW.status := 'pending'::public.payment_status;
        NEW.verified_by := NULL;
        NEW.verified_at := NULL;
        NEW.rejection_reason := NULL;

        RETURN NEW;
    END IF;

    -- UPDATE pembayaran
    IF NEW.order_id IS DISTINCT FROM OLD.order_id
       OR NEW.amount IS DISTINCT FROM OLD.amount
       OR NEW.payment_kind IS DISTINCT FROM OLD.payment_kind
       OR NEW.payment_method IS DISTINCT FROM OLD.payment_method
       OR NEW.bank_name IS DISTINCT FROM OLD.bank_name
       OR NEW.reference_number IS DISTINCT FROM OLD.reference_number
       OR NEW.proof_file_path IS DISTINCT FROM OLD.proof_file_path THEN
        RAISE EXCEPTION 'Data pembayaran tidak dapat diubah setelah diunggah.';
    END IF;

    IF NEW.status IS DISTINCT FROM OLD.status THEN
        IF NOT (v_is_system OR public.is_order_travel_owner(NEW.order_id)) THEN
            RAISE EXCEPTION 'Hanya travel yang dapat memverifikasi pembayaran.';
        END IF;

        IF OLD.status <> 'pending'::public.payment_status THEN
            RAISE EXCEPTION 'Pembayaran yang sudah diproses tidak dapat diubah.';
        END IF;

        IF NEW.status NOT IN (
            'verified'::public.payment_status,
            'rejected'::public.payment_status
        ) THEN
            RAISE EXCEPTION 'Status pembayaran hanya dapat menjadi verified atau rejected.';
        END IF;

        IF NEW.status = 'rejected'::public.payment_status
           AND NULLIF(btrim(COALESCE(NEW.rejection_reason, '')), '') IS NULL THEN
            RAISE EXCEPTION 'Alasan penolakan pembayaran wajib diisi.';
        END IF;

        IF NOT v_is_system THEN
            NEW.verified_by := auth.uid();
            NEW.verified_at := pg_catalog.now();
        END IF;

        IF NEW.status = 'verified'::public.payment_status THEN
            NEW.rejection_reason := NULL;
        END IF;
    ELSE
        IF NOT (v_is_system OR public.is_order_travel_owner(NEW.order_id)) THEN
            RAISE EXCEPTION 'Data pembayaran tidak dapat diubah.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.validate_order_payment() IS
    'Jamaah hanya dapat mengunggah bukti; travel yang memverifikasi pembayaran.';

DROP TRIGGER IF EXISTS trg_validate_order_payment ON public.order_payments;
CREATE TRIGGER trg_validate_order_payment
    BEFORE INSERT OR UPDATE ON public.order_payments
    FOR EACH ROW EXECUTE FUNCTION public.validate_order_payment();

REVOKE ALL ON FUNCTION public.validate_order_payment()
    FROM PUBLIC, anon, authenticated;

-- Hanya satu bukti transfer pending per order.
CREATE UNIQUE INDEX IF NOT EXISTS uq_order_payments_pending
    ON public.order_payments(order_id)
    WHERE status = 'pending'::public.payment_status;

-- ---------------------------------------------------------------------------
-- 5. SINKRONISASI STATUS ORDER SAAT BUKTI DIUNGGAH / DITOLAK
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.mark_order_payment_status()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order_id UUID;
    v_has_pending BOOLEAN;
BEGIN
    v_order_id := COALESCE(NEW.order_id, OLD.order_id);

    IF TG_OP = 'INSERT' AND NEW.status = 'pending'::public.payment_status THEN
        UPDATE public.orders
        SET status = 'payment_submitted'::public.order_status
        WHERE id = v_order_id
          AND status = 'awaiting_payment'::public.order_status;

        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE'
       AND NEW.status = 'rejected'::public.payment_status
       AND OLD.status = 'pending'::public.payment_status THEN
        v_has_pending := EXISTS (
            SELECT 1
            FROM public.order_payments AS p
            WHERE p.order_id = v_order_id
              AND p.status = 'pending'::public.payment_status
              AND p.id <> NEW.id
        );

        IF NOT v_has_pending THEN
            UPDATE public.orders
            SET status = 'awaiting_payment'::public.order_status
            WHERE id = v_order_id
              AND status = 'payment_submitted'::public.order_status;
        END IF;

        RETURN NEW;
    END IF;

    IF TG_OP = 'DELETE' AND OLD.status = 'pending'::public.payment_status THEN
        v_has_pending := EXISTS (
            SELECT 1
            FROM public.order_payments AS p
            WHERE p.order_id = v_order_id
              AND p.status = 'pending'::public.payment_status
        );

        IF NOT v_has_pending THEN
            UPDATE public.orders
            SET status = 'awaiting_payment'::public.order_status
            WHERE id = v_order_id
              AND status = 'payment_submitted'::public.order_status;
        END IF;

        RETURN OLD;
    END IF;

    RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS trg_mark_order_payment_status ON public.order_payments;
CREATE TRIGGER trg_mark_order_payment_status
    AFTER INSERT OR UPDATE OR DELETE ON public.order_payments
    FOR EACH ROW EXECUTE FUNCTION public.mark_order_payment_status();

REVOKE ALL ON FUNCTION public.mark_order_payment_status()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 6. KEDALUWARSA ORDER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.expire_stale_orders()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_count INTEGER;
BEGIN
    IF NOT (
        auth.role() = 'service_role'
        OR session_user = 'postgres'
    ) THEN
        RAISE EXCEPTION 'Akses ditolak: fungsi kedaluwarsa hanya untuk sistem.';
    END IF;

    WITH expired AS (
        UPDATE public.orders
        SET status = 'expired'::public.order_status,
            quota_reserved_until = NULL,
            cancellation_reason = COALESCE(
                cancellation_reason,
                'Kedaluwarsa otomatis.'
            )
        WHERE status IN (
            'requested'::public.order_status,
            'awaiting_payment'::public.order_status
        )
          AND (
              (
                  status = 'requested'::public.order_status
                  AND created_at < pg_catalog.now() - INTERVAL '3 days'
              )
              OR (
                  status = 'awaiting_payment'::public.order_status
                  AND COALESCE(
                      payment_due_at,
                      quota_reserved_until,
                      created_at + INTERVAL '3 days'
                  ) < pg_catalog.now()
              )
          )
        RETURNING 1
    )
    SELECT COUNT(*) INTO v_count FROM expired;

    RETURN v_count;
END;
$$;

COMMENT ON FUNCTION public.expire_stale_orders() IS
    'Mengubah order request/pembayaran yang melewati batas waktu menjadi expired.';

REVOKE ALL ON FUNCTION public.expire_stale_orders()
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.expire_stale_orders()
    TO service_role;

-- ---------------------------------------------------------------------------
-- 7. HAK KOLOM: LINDUNGI DATA FINANSIAL DARI UPDATE CLIENT
-- ---------------------------------------------------------------------------
REVOKE UPDATE ON TABLE public.orders FROM PUBLIC, anon, authenticated;
GRANT UPDATE (
    status,
    amount_due_now,
    payment_due_at,
    travel_notes,
    rejection_reason,
    cancellation_reason
) ON TABLE public.orders TO authenticated;

REVOKE UPDATE ON TABLE public.order_payments FROM PUBLIC, anon, authenticated;
GRANT UPDATE (
    status,
    rejection_reason,
    verified_by,
    verified_at
) ON TABLE public.order_payments TO authenticated;

-- paid_amount, traveler_count, total_amount, dan timestamp hanya diubah oleh
-- trigger SECURITY DEFINER atau service role.
