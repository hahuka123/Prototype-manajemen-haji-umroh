-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 13: RPC ALUR ORDER
-- File: supabase/migrations/20261212112000_marketplace_order_rpcs.sql
-- ============================================================================
-- Tujuan:
-- 1. Menyediakan satu pintu transaksi order untuk Jamaah dan Travel:
--    - Jamaah membuat booking request dan mengunggah bukti transfer.
--    - Travel menerima/menolak request, memverifikasi pembayaran, dan
--      menyelesaikan order.
--    - Jamaah, travel, atau platform admin dapat membatalkan order.
-- 2. Mengembalikan detail order lengkap (jamaah, dokumen, pembayaran,
--    rekening tujuan) hanya kepada pihak yang berwenang.
-- 3. Menjaga agar verifikator izin tetap tidak dapat melihat order.
--
-- Prinsip:
-- - Semua RPC SECURITY DEFINER dengan search_path kosong.
-- - Hanya authenticated yang mendapat EXECUTE; anon ditolak.
-- - Otorisasi tetap memakai auth.uid(), bukan current_user, sehingga trigger
--   Fase 10 tetap menilai aktor sebenarnya.
-- - Kuota tidak dikunci saat booking request; kuota dikunci saat travel
--   menerima order. Pembatalan/kedaluwarsa otomatis melepas kuota karena
--   status order tidak lagi dihitung.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. PEMBUATAN BOOKING REQUEST
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_booking_request(
    target_package_id UUID,
    travelers JSONB,
    customer_notes TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_customer UUID := auth.uid();
    v_package public.packages%ROWTYPE;
    v_order public.orders%ROWTYPE;
    v_count INT;
    v_index INT;
    v_item JSONB;
    v_full_name TEXT;
    v_nik TEXT;
    v_passport TEXT;
    v_birth_date DATE;
    v_birth_text TEXT;
    v_gender TEXT;
    v_phone TEXT;
    v_address TEXT;
    v_relationship TEXT;
    v_is_primary BOOLEAN;
    v_has_primary BOOLEAN := FALSE;
BEGIN
    IF v_customer IS NULL THEN
        RAISE EXCEPTION 'Harus login untuk membuat booking request.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.profiles AS pr
        WHERE pr.id = v_customer
          AND pr.role = 'jamaah'::public.user_role
    ) THEN
        RAISE EXCEPTION 'Hanya akun jamaah yang dapat membuat booking request.';
    END IF;

    IF target_package_id IS NULL THEN
        RAISE EXCEPTION 'Paket wajib dipilih.';
    END IF;

    IF travelers IS NULL
       OR pg_catalog.jsonb_typeof(travelers) <> 'array' THEN
        RAISE EXCEPTION 'Daftar jamaah wajib berupa array JSON.';
    END IF;

    v_count := pg_catalog.jsonb_array_length(travelers);

    IF v_count < 1 THEN
        RAISE EXCEPTION 'Booking request minimal berisi 1 jamaah.';
    END IF;

    IF v_count > 50 THEN
        RAISE EXCEPTION 'Booking request maksimal berisi 50 jamaah.';
    END IF;

    SELECT *
    INTO v_package
    FROM public.packages AS p
    WHERE p.id = target_package_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Paket tidak ditemukan.';
    END IF;

    -- Memakai katalog publik yang sama agar aturan tampil dan aturan booking
    -- tidak pernah berbeda.
    IF NOT EXISTS (
        SELECT 1
        FROM public.get_public_package_catalog_internal() AS c
        WHERE c.id = target_package_id
    ) THEN
        RAISE EXCEPTION 'Paket tidak tersedia untuk booking.';
    END IF;

    IF v_package.quota IS NOT NULL AND v_count > v_package.quota THEN
        RAISE EXCEPTION
            'Jumlah jamaah (%) melebihi kuota paket (%).',
            v_count, v_package.quota;
    END IF;

    IF EXISTS (
        SELECT 1
        FROM pg_catalog.jsonb_array_elements(travelers) AS item(value)
        WHERE pg_catalog.btrim(COALESCE(item.value ->> 'nik', '')) <> ''
        GROUP BY pg_catalog.btrim(COALESCE(item.value ->> 'nik', ''))
        HAVING COUNT(*) > 1
    ) THEN
        RAISE EXCEPTION 'NIK jamaah tidak boleh duplikat dalam satu order.';
    END IF;

    INSERT INTO public.orders (
        customer_profile_id,
        travel_id,
        package_id,
        status,
        traveler_count,
        unit_price,
        total_amount,
        customer_notes
    )
    VALUES (
        v_customer,
        v_package.travel_id,
        v_package.id,
        'requested'::public.order_status,
        v_count,
        v_package.price,
        v_package.price * v_count,
        NULLIF(pg_catalog.btrim(COALESCE(customer_notes, '')), '')
    )
    RETURNING * INTO v_order;

    FOR v_index IN 0 .. v_count - 1 LOOP
        v_item := travelers -> v_index;

        IF pg_catalog.jsonb_typeof(v_item) <> 'object' THEN
            RAISE EXCEPTION 'Data jamaah ke-% tidak valid.', v_index + 1;
        END IF;

        v_full_name := pg_catalog.btrim(COALESCE(v_item ->> 'full_name', ''));
        v_nik := pg_catalog.btrim(COALESCE(v_item ->> 'nik', ''));
        v_passport := NULLIF(
            pg_catalog.btrim(COALESCE(v_item ->> 'passport_number', '')),
            ''
        );
        v_gender := pg_catalog.btrim(COALESCE(v_item ->> 'gender', ''));
        v_phone := NULLIF(
            pg_catalog.btrim(COALESCE(v_item ->> 'phone', '')),
            ''
        );
        v_address := NULLIF(
            pg_catalog.btrim(COALESCE(v_item ->> 'address', '')),
            ''
        );
        v_relationship := NULLIF(
            pg_catalog.btrim(COALESCE(v_item ->> 'relationship', '')),
            ''
        );
        v_birth_text := pg_catalog.btrim(COALESCE(v_item ->> 'birth_date', ''));
        v_is_primary := pg_catalog.lower(
            COALESCE(v_item ->> 'is_primary', 'false')
        ) IN ('true', 't', '1');

        IF v_full_name = '' THEN
            RAISE EXCEPTION 'Nama jamaah ke-% wajib diisi.', v_index + 1;
        END IF;

        IF v_nik !~ '^[0-9]{16}$' THEN
            RAISE EXCEPTION
                'NIK jamaah ke-% harus 16 digit angka.', v_index + 1;
        END IF;

        IF v_birth_text = '' THEN
            RAISE EXCEPTION 'Tanggal lahir jamaah ke-% wajib diisi.', v_index + 1;
        END IF;

        BEGIN
            v_birth_date := v_birth_text::DATE;
        EXCEPTION
            WHEN others THEN
                RAISE EXCEPTION
                    'Tanggal lahir jamaah ke-% tidak valid (format YYYY-MM-DD).',
                    v_index + 1;
        END;

        IF v_birth_date >= CURRENT_DATE THEN
            RAISE EXCEPTION
                'Tanggal lahir jamaah ke-% harus sebelum hari ini.', v_index + 1;
        END IF;

        IF v_gender NOT IN ('Laki-laki', 'Perempuan') THEN
            RAISE EXCEPTION
                'Jenis kelamin jamaah ke-% harus Laki-laki atau Perempuan.',
                v_index + 1;
        END IF;

        IF v_is_primary AND v_has_primary THEN
            RAISE EXCEPTION 'Hanya satu jamaah utama yang boleh ditandai.';
        END IF;

        IF v_is_primary THEN
            v_has_primary := TRUE;
        END IF;

        INSERT INTO public.order_travelers (
            order_id,
            full_name,
            nik,
            passport_number,
            birth_date,
            gender,
            phone,
            address,
            relationship,
            is_primary
        )
        VALUES (
            v_order.id,
            v_full_name,
            v_nik,
            v_passport,
            v_birth_date,
            v_gender,
            v_phone,
            v_address,
            v_relationship,
            v_is_primary
        );
    END LOOP;

    -- Jika tidak ada yang ditandai, jamaah pertama menjadi jamaah utama.
    IF NOT v_has_primary THEN
        UPDATE public.order_travelers AS ot
        SET is_primary = TRUE
        WHERE ot.id = (
            SELECT first_traveler.id
            FROM public.order_travelers AS first_traveler
            WHERE first_traveler.order_id = v_order.id
            ORDER BY first_traveler.created_at ASC, first_traveler.id ASC
            LIMIT 1
        );
    END IF;

    RETURN pg_catalog.jsonb_build_object(
        'order_id', v_order.id,
        'order_number', v_order.order_number,
        'status', v_order.status::TEXT,
        'traveler_count', v_count,
        'unit_price', v_order.unit_price,
        'total_amount', v_order.total_amount,
        'travel_id', v_order.travel_id,
        'package_id', v_order.package_id
    );
END;
$$;

COMMENT ON FUNCTION public.create_booking_request(UUID, JSONB, TEXT) IS
    'Membuat booking request jamaah minimal 1 jamaah dengan snapshot harga paket.';

REVOKE ALL ON FUNCTION public.create_booking_request(UUID, JSONB, TEXT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_booking_request(UUID, JSONB, TEXT)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 2. STATE MACHINE: IZINKAN PLATFORM ADMIN MEMBATALKAN ORDER
-- ---------------------------------------------------------------------------
-- Fase 10 hanya mengizinkan jamaah dan travel. Platform admin perlu dapat
-- menghentikan order bermasalah, tetapi tetap tidak boleh memverifikasi izin
-- travel atau pembayaran. Perubahan ini aditif: seluruh aturan lain tetap.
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
    v_is_admin BOOLEAN;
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
    v_is_admin := public.is_platform_admin();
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
        IF NOT (v_is_customer OR v_is_admin) THEN
            RAISE EXCEPTION 'Hanya jamaah atau platform admin yang dapat membatalkan booking request.';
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
        IF NOT (v_is_customer OR v_is_travel OR v_is_admin) THEN
            RAISE EXCEPTION 'Hanya jamaah, travel, atau platform admin yang dapat membatalkan order.';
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
        IF NOT (v_is_customer OR v_is_travel OR v_is_admin) THEN
            RAISE EXCEPTION 'Hanya jamaah, travel, atau platform admin yang dapat membatalkan order.';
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
    'Menegakkan state machine order dan aktor berwenang; platform admin boleh membatalkan.';

REVOKE ALL ON FUNCTION public.validate_order_transition()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2b. SINKRONISASI PEMBAYARAN PARSIAL
-- ---------------------------------------------------------------------------
-- Fase 10 hanya mengembalikan order ke awaiting_payment saat bukti ditolak.
-- Untuk DP/cicilan, pembayaran yang diverifikasi tetapi belum memenuhi ambang
-- tagihan juga harus membuka kesempatan unggah pembayaran berikutnya.
CREATE OR REPLACE FUNCTION public.mark_order_payment_status()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order_id UUID;
    v_has_pending BOOLEAN;
    v_paid NUMERIC(15, 2);
    v_due NUMERIC(15, 2);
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
       AND NEW.status = 'verified'::public.payment_status
       AND OLD.status = 'pending'::public.payment_status THEN
        SELECT COALESCE(SUM(p.amount), 0)
        INTO v_paid
        FROM public.order_payments AS p
        WHERE p.order_id = v_order_id
          AND p.status = 'verified'::public.payment_status;

        SELECT o.amount_due_now
        INTO v_due
        FROM public.orders AS o
        WHERE o.id = v_order_id;

        IF v_due IS NOT NULL AND v_paid < v_due THEN
            UPDATE public.orders
            SET status = 'awaiting_payment'::public.order_status
            WHERE id = v_order_id
              AND status = 'payment_submitted'::public.order_status;
        END IF;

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

COMMENT ON FUNCTION public.mark_order_payment_status() IS
    'Sinkronisasi status order saat bukti diunggah, ditolak, atau diverifikasi sebagian.';

DROP TRIGGER IF EXISTS trg_mark_order_payment_status ON public.order_payments;
CREATE TRIGGER trg_mark_order_payment_status
    AFTER INSERT OR UPDATE OR DELETE ON public.order_payments
    FOR EACH ROW EXECUTE FUNCTION public.mark_order_payment_status();

REVOKE ALL ON FUNCTION public.mark_order_payment_status()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. RESPONS TRAVEL ATAS BOOKING REQUEST
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.respond_booking_request(
    target_order_id UUID,
    accept_request BOOLEAN,
    decision_note TEXT DEFAULT NULL,
    new_amount_due NUMERIC DEFAULT NULL,
    new_payment_due_at TIMESTAMPTZ DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order public.orders%ROWTYPE;
    v_category public.package_category;
    v_departure_date DATE;
    v_reason TEXT;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Harus login untuk merespons booking request.';
    END IF;

    IF accept_request IS NULL THEN
        RAISE EXCEPTION 'Keputusan atas booking request wajib ditentukan.';
    END IF;

    SELECT *
    INTO v_order
    FROM public.orders AS o
    WHERE o.id = target_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order tidak ditemukan.';
    END IF;

    IF NOT public.is_travel_owner(v_order.travel_id) THEN
        RAISE EXCEPTION 'Hanya travel pemilik paket yang dapat merespons order ini.';
    END IF;

    IF v_order.status <> 'requested'::public.order_status THEN
        RAISE EXCEPTION
            'Order berstatus % tidak dapat direspons sebagai booking request.',
            v_order.status;
    END IF;

    SELECT p.category, p.departure_date
    INTO v_category, v_departure_date
    FROM public.packages AS p
    WHERE p.id = v_order.package_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Paket order tidak ditemukan.';
    END IF;

    IF v_departure_date IS NULL OR v_departure_date < CURRENT_DATE THEN
        RAISE EXCEPTION 'Tanggal keberangkatan paket sudah lewat.';
    END IF;

    IF NOT public.travel_has_valid_license(v_order.travel_id, v_category) THEN
        RAISE EXCEPTION 'Izin travel untuk kategori paket tidak valid.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id = v_order.travel_id
          AND t.verification_status = 'verified'::public.travel_verification_status
    ) THEN
        RAISE EXCEPTION 'Travel belum terverifikasi.';
    END IF;

    IF accept_request THEN
        IF new_amount_due IS NOT NULL AND new_amount_due < 0 THEN
            RAISE EXCEPTION 'Nominal tagihan tidak boleh negatif.';
        END IF;

        IF new_amount_due IS NOT NULL
           AND new_amount_due > v_order.total_amount THEN
            RAISE EXCEPTION 'Nominal tagihan tidak boleh melebihi total order.';
        END IF;

        IF new_payment_due_at IS NOT NULL
           AND new_payment_due_at <= pg_catalog.now() THEN
            RAISE EXCEPTION 'Batas pembayaran harus setelah waktu sekarang.';
        END IF;

        UPDATE public.orders AS o
        SET status = 'awaiting_payment'::public.order_status,
            amount_due_now = COALESCE(new_amount_due, o.total_amount),
            payment_due_at = COALESCE(
                new_payment_due_at,
                pg_catalog.now() + INTERVAL '3 days'
            ),
            travel_notes = NULLIF(
                pg_catalog.btrim(COALESCE(decision_note, '')),
                ''
            )
        WHERE o.id = v_order.id
        RETURNING * INTO v_order;
    ELSE
        v_reason := NULLIF(pg_catalog.btrim(COALESCE(decision_note, '')), '');

        IF v_reason IS NULL THEN
            RAISE EXCEPTION 'Alasan penolakan wajib diisi.';
        END IF;

        UPDATE public.orders AS o
        SET status = 'rejected'::public.order_status,
            rejection_reason = v_reason,
            travel_notes = v_reason
        WHERE o.id = v_order.id
        RETURNING * INTO v_order;
    END IF;

    RETURN pg_catalog.jsonb_build_object(
        'order_id', v_order.id,
        'order_number', v_order.order_number,
        'status', v_order.status::TEXT,
        'amount_due_now', v_order.amount_due_now,
        'total_amount', v_order.total_amount,
        'payment_due_at', v_order.payment_due_at,
        'rejection_reason', v_order.rejection_reason
    );
END;
$$;

COMMENT ON FUNCTION public.respond_booking_request(UUID, BOOLEAN, TEXT, NUMERIC, TIMESTAMPTZ) IS
    'Travel menerima atau menolak booking request; penerimaan mengunci kuota dan menetapkan tagihan.';

REVOKE ALL ON FUNCTION public.respond_booking_request(UUID, BOOLEAN, TEXT, NUMERIC, TIMESTAMPTZ)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.respond_booking_request(UUID, BOOLEAN, TEXT, NUMERIC, TIMESTAMPTZ)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 4. JAMAAH MENGUNGGAH BUKTI TRANSFER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.submit_order_payment(
    target_order_id UUID,
    payment_amount NUMERIC,
    payment_kind_value TEXT,
    transfer_bank_name TEXT DEFAULT NULL,
    transfer_reference_number TEXT DEFAULT NULL,
    proof_path TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order public.orders%ROWTYPE;
    v_payment public.order_payments%ROWTYPE;
    v_remaining NUMERIC(15, 2);
    v_proof TEXT;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Harus login untuk mengunggah pembayaran.';
    END IF;

    SELECT *
    INTO v_order
    FROM public.orders AS o
    WHERE o.id = target_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order tidak ditemukan.';
    END IF;

    IF v_order.customer_profile_id <> auth.uid() THEN
        RAISE EXCEPTION 'Hanya pemilik order yang dapat mengunggah pembayaran.';
    END IF;

    IF v_order.status <> 'awaiting_payment'::public.order_status THEN
        RAISE EXCEPTION
            'Order berstatus % tidak sedang menunggu pembayaran.',
            v_order.status;
    END IF;

    IF v_order.payment_due_at IS NOT NULL
       AND v_order.payment_due_at < pg_catalog.now() THEN
        RAISE EXCEPTION 'Batas waktu pembayaran sudah lewat. Silakan hubungi travel.';
    END IF;

    IF payment_amount IS NULL OR payment_amount <= 0 THEN
        RAISE EXCEPTION 'Nominal pembayaran wajib lebih dari 0.';
    END IF;

    v_remaining := v_order.total_amount - v_order.paid_amount;

    IF payment_amount > v_remaining THEN
        RAISE EXCEPTION
            'Nominal pembayaran melebihi sisa tagihan (%).',
            v_remaining;
    END IF;

    IF payment_kind_value IS NULL
       OR payment_kind_value NOT IN ('dp', 'installment', 'full') THEN
        RAISE EXCEPTION 'Jenis pembayaran harus dp, installment, atau full.';
    END IF;

    v_proof := NULLIF(pg_catalog.btrim(COALESCE(proof_path, '')), '');

    IF v_proof IS NULL THEN
        RAISE EXCEPTION 'Bukti transfer wajib diunggah.';
    END IF;

    -- Selaras dengan policy storage: berkas harus berada di folder order.
    IF v_proof !~ ('^' || v_order.id::TEXT || '/') THEN
        RAISE EXCEPTION 'Path bukti transfer harus berada di folder order.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.order_payments AS p
        WHERE p.order_id = v_order.id
          AND p.status = 'pending'::public.payment_status
    ) THEN
        RAISE EXCEPTION 'Masih ada bukti transfer yang menunggu verifikasi travel.';
    END IF;

    INSERT INTO public.order_payments (
        order_id,
        amount,
        payment_kind,
        payment_method,
        bank_name,
        reference_number,
        proof_file_path
    )
    VALUES (
        v_order.id,
        payment_amount,
        payment_kind_value::public.payment_kind,
        'transfer'::public.payment_method,
        NULLIF(pg_catalog.btrim(COALESCE(transfer_bank_name, '')), ''),
        NULLIF(pg_catalog.btrim(COALESCE(transfer_reference_number, '')), ''),
        v_proof
    )
    RETURNING * INTO v_payment;

    SELECT *
    INTO v_order
    FROM public.orders AS o
    WHERE o.id = target_order_id;

    RETURN pg_catalog.jsonb_build_object(
        'payment_id', v_payment.id,
        'order_id', v_order.id,
        'payment_status', v_payment.status::TEXT,
        'order_status', v_order.status::TEXT,
        'amount', v_payment.amount,
        'payment_kind', v_payment.payment_kind::TEXT,
        'proof_file_path', v_payment.proof_file_path
    );
END;
$$;

COMMENT ON FUNCTION public.submit_order_payment(UUID, NUMERIC, TEXT, TEXT, TEXT, TEXT) IS
    'Jamaah pemilik order mengunggah bukti transfer manual; order menjadi payment_submitted.';

REVOKE ALL ON FUNCTION public.submit_order_payment(UUID, NUMERIC, TEXT, TEXT, TEXT, TEXT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.submit_order_payment(UUID, NUMERIC, TEXT, TEXT, TEXT, TEXT)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 5. TRAVEL MEMVERIFIKASI BUKTI TRANSFER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.verify_order_payment(
    target_payment_id UUID,
    approve_payment BOOLEAN,
    decision_note TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_payment public.order_payments%ROWTYPE;
    v_order public.orders%ROWTYPE;
    v_reason TEXT;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Harus login untuk memverifikasi pembayaran.';
    END IF;

    IF approve_payment IS NULL THEN
        RAISE EXCEPTION 'Keputusan verifikasi pembayaran wajib ditentukan.';
    END IF;

    SELECT *
    INTO v_payment
    FROM public.order_payments AS p
    WHERE p.id = target_payment_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Pembayaran tidak ditemukan.';
    END IF;

    IF NOT public.is_order_travel_owner(v_payment.order_id) THEN
        RAISE EXCEPTION 'Hanya travel pemilik order yang dapat memverifikasi pembayaran.';
    END IF;

    IF v_payment.status <> 'pending'::public.payment_status THEN
        RAISE EXCEPTION
            'Pembayaran berstatus % sudah diproses.',
            v_payment.status;
    END IF;

    IF approve_payment THEN
        UPDATE public.order_payments AS p
        SET status = 'verified'::public.payment_status,
            rejection_reason = NULL
        WHERE p.id = v_payment.id
        RETURNING * INTO v_payment;
    ELSE
        v_reason := NULLIF(pg_catalog.btrim(COALESCE(decision_note, '')), '');

        IF v_reason IS NULL THEN
            RAISE EXCEPTION 'Alasan penolakan pembayaran wajib diisi.';
        END IF;

        UPDATE public.order_payments AS p
        SET status = 'rejected'::public.payment_status,
            rejection_reason = v_reason
        WHERE p.id = v_payment.id
        RETURNING * INTO v_payment;
    END IF;

    SELECT *
    INTO v_order
    FROM public.orders AS o
    WHERE o.id = v_payment.order_id;

    RETURN pg_catalog.jsonb_build_object(
        'payment_id', v_payment.id,
        'order_id', v_order.id,
        'payment_status', v_payment.status::TEXT,
        'order_status', v_order.status::TEXT,
        'paid_amount', v_order.paid_amount,
        'amount_due_now', v_order.amount_due_now,
        'total_amount', v_order.total_amount,
        'rejection_reason', v_payment.rejection_reason
    );
END;
$$;

COMMENT ON FUNCTION public.verify_order_payment(UUID, BOOLEAN, TEXT) IS
    'Travel memverifikasi atau menolak bukti transfer; paid_amount dan status order disinkronkan trigger.';

REVOKE ALL ON FUNCTION public.verify_order_payment(UUID, BOOLEAN, TEXT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.verify_order_payment(UUID, BOOLEAN, TEXT)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 6. TRAVEL MENYELESAIKAN ORDER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.complete_order(
    target_order_id UUID,
    completion_note TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order public.orders%ROWTYPE;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Harus login untuk menyelesaikan order.';
    END IF;

    SELECT *
    INTO v_order
    FROM public.orders AS o
    WHERE o.id = target_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order tidak ditemukan.';
    END IF;

    IF NOT public.is_travel_owner(v_order.travel_id) THEN
        RAISE EXCEPTION 'Hanya travel pemilik order yang dapat menyelesaikan order.';
    END IF;

    IF v_order.status <> 'confirmed'::public.order_status THEN
        RAISE EXCEPTION
            'Hanya order terkonfirmasi yang dapat diselesaikan (status saat ini %).',
            v_order.status;
    END IF;

    UPDATE public.orders AS o
    SET status = 'completed'::public.order_status,
        travel_notes = COALESCE(
            NULLIF(pg_catalog.btrim(COALESCE(completion_note, '')), ''),
            o.travel_notes
        )
    WHERE o.id = v_order.id
    RETURNING * INTO v_order;

    RETURN pg_catalog.jsonb_build_object(
        'order_id', v_order.id,
        'order_number', v_order.order_number,
        'status', v_order.status::TEXT,
        'completed_at', v_order.completed_at
    );
END;
$$;

COMMENT ON FUNCTION public.complete_order(UUID, TEXT) IS
    'Travel menandai order terkonfirmasi sebagai selesai.';

REVOKE ALL ON FUNCTION public.complete_order(UUID, TEXT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.complete_order(UUID, TEXT)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 7. PEMBATALAN ORDER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.cancel_order(
    target_order_id UUID,
    cancellation_note TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order public.orders%ROWTYPE;
    v_is_customer BOOLEAN;
    v_is_travel BOOLEAN;
    v_is_admin BOOLEAN;
    v_reason TEXT;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Harus login untuk membatalkan order.';
    END IF;

    v_reason := NULLIF(pg_catalog.btrim(COALESCE(cancellation_note, '')), '');

    IF v_reason IS NULL THEN
        RAISE EXCEPTION 'Alasan pembatalan wajib diisi.';
    END IF;

    SELECT *
    INTO v_order
    FROM public.orders AS o
    WHERE o.id = target_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order tidak ditemukan.';
    END IF;

    v_is_customer := (v_order.customer_profile_id = auth.uid());
    v_is_travel := public.is_travel_owner(v_order.travel_id);
    v_is_admin := public.is_platform_admin();

    IF NOT (v_is_customer OR v_is_travel OR v_is_admin) THEN
        RAISE EXCEPTION 'Akses ditolak: Anda bukan pihak pada order ini.';
    END IF;

    IF v_order.status = 'requested'::public.order_status THEN
        IF NOT (v_is_customer OR v_is_admin) THEN
            RAISE EXCEPTION
                'Travel harus menolak booking request melalui respond_booking_request.';
        END IF;
    ELSIF v_order.status IN (
        'awaiting_payment'::public.order_status,
        'confirmed'::public.order_status
    ) THEN
        IF NOT (v_is_customer OR v_is_travel OR v_is_admin) THEN
            RAISE EXCEPTION 'Akses ditolak.';
        END IF;
    ELSE
        RAISE EXCEPTION
            'Order berstatus % tidak dapat dibatalkan. Selesaikan verifikasi pembayaran terlebih dahulu.',
            v_order.status;
    END IF;

    UPDATE public.orders AS o
    SET status = 'cancelled'::public.order_status,
        cancellation_reason = v_reason
    WHERE o.id = v_order.id
    RETURNING * INTO v_order;

    RETURN pg_catalog.jsonb_build_object(
        'order_id', v_order.id,
        'order_number', v_order.order_number,
        'status', v_order.status::TEXT,
        'cancellation_reason', v_order.cancellation_reason,
        'cancelled_at', v_order.cancelled_at
    );
END;
$$;

COMMENT ON FUNCTION public.cancel_order(UUID, TEXT) IS
    'Jamaah, travel pemilik, atau platform admin membatalkan order dengan alasan wajib; kuota otomatis lepas.';

REVOKE ALL ON FUNCTION public.cancel_order(UUID, TEXT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_order(UUID, TEXT)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 8. DETAIL ORDER UNTUK PIHAK BERWENANG
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_order_detail(target_order_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order public.orders%ROWTYPE;
    v_is_customer BOOLEAN;
    v_is_travel BOOLEAN;
    v_is_admin BOOLEAN;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Harus login untuk melihat detail order.';
    END IF;

    SELECT *
    INTO v_order
    FROM public.orders AS o
    WHERE o.id = target_order_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order tidak ditemukan.';
    END IF;

    v_is_customer := (v_order.customer_profile_id = auth.uid());
    v_is_travel := public.is_travel_owner(v_order.travel_id);
    v_is_admin := public.is_platform_admin();

    -- Verifikator izin dan pengguna lain sengaja tidak diberi akses.
    IF NOT (v_is_customer OR v_is_travel OR v_is_admin) THEN
        RAISE EXCEPTION 'Akses ditolak: Anda bukan pihak pada order ini.';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
        'order', pg_catalog.jsonb_build_object(
            'id', v_order.id,
            'order_number', v_order.order_number,
            'status', v_order.status::TEXT,
            'traveler_count', v_order.traveler_count,
            'unit_price', v_order.unit_price,
            'total_amount', v_order.total_amount,
            'amount_due_now', v_order.amount_due_now,
            'paid_amount', v_order.paid_amount,
            'payment_due_at', v_order.payment_due_at,
            'quota_reserved_until', v_order.quota_reserved_until,
            'customer_notes', v_order.customer_notes,
            'travel_notes', v_order.travel_notes,
            'rejection_reason', v_order.rejection_reason,
            'cancellation_reason', v_order.cancellation_reason,
            'accepted_at', v_order.accepted_at,
            'confirmed_at', v_order.confirmed_at,
            'completed_at', v_order.completed_at,
            'cancelled_at', v_order.cancelled_at,
            'created_at', v_order.created_at,
            'updated_at', v_order.updated_at
        ),
        'customer', (
            SELECT pg_catalog.jsonb_build_object(
                'profile_id', pr.id,
                'full_name', pr.full_name,
                'phone', pr.phone
            )
            FROM public.profiles AS pr
            WHERE pr.id = v_order.customer_profile_id
        ),
        'package', (
            SELECT pg_catalog.jsonb_build_object(
                'id', p.id,
                'slug', p.slug,
                'name', p.name,
                'category', p.category::TEXT,
                'type', p.type,
                'departure_city', p.departure_city,
                'departure_date', p.departure_date,
                'return_date', p.return_date,
                'duration', p.duration,
                'cover_image_path', p.cover_image_path
            )
            FROM public.packages AS p
            WHERE p.id = v_order.package_id
        ),
        'travel', (
            SELECT pg_catalog.jsonb_build_object(
                'id', t.id,
                'name', t.name,
                'slug', t.slug,
                'logo_path', t.logo_path,
                'address', t.address
            )
            FROM public.travels AS t
            WHERE t.id = v_order.travel_id
        ),
        'travelers', COALESCE((
            SELECT pg_catalog.jsonb_agg(
                pg_catalog.jsonb_build_object(
                    'id', ot.id,
                    'full_name', ot.full_name,
                    'nik', ot.nik,
                    'passport_number', ot.passport_number,
                    'birth_date', ot.birth_date,
                    'gender', ot.gender,
                    'phone', ot.phone,
                    'address', ot.address,
                    'relationship', ot.relationship,
                    'is_primary', ot.is_primary,
                    'documents', COALESCE((
                        SELECT pg_catalog.jsonb_agg(
                            pg_catalog.jsonb_build_object(
                                'id', d.id,
                                'document_type', d.document_type::TEXT,
                                'file_path', d.file_path,
                                'status', d.status::TEXT,
                                'notes', d.notes,
                                'verified_at', d.verified_at
                            )
                            ORDER BY d.document_type
                        )
                        FROM public.traveler_documents AS d
                        WHERE d.order_traveler_id = ot.id
                    ), '[]'::JSONB)
                )
                ORDER BY ot.is_primary DESC, ot.created_at ASC
            )
            FROM public.order_travelers AS ot
            WHERE ot.order_id = v_order.id
        ), '[]'::JSONB),
        'payments', COALESCE((
            SELECT pg_catalog.jsonb_agg(
                pg_catalog.jsonb_build_object(
                    'id', pay.id,
                    'amount', pay.amount,
                    'payment_kind', pay.payment_kind::TEXT,
                    'payment_method', pay.payment_method::TEXT,
                    'bank_name', pay.bank_name,
                    'reference_number', pay.reference_number,
                    'proof_file_path', pay.proof_file_path,
                    'status', pay.status::TEXT,
                    'rejection_reason', pay.rejection_reason,
                    'verified_at', pay.verified_at,
                    'created_at', pay.created_at
                )
                ORDER BY pay.created_at DESC
            )
            FROM public.order_payments AS pay
            WHERE pay.order_id = v_order.id
        ), '[]'::JSONB),
        'bank_account', (
            SELECT pg_catalog.jsonb_build_object(
                'id', b.id,
                'bank_name', b.bank_name,
                'account_number', b.account_number,
                'account_holder', b.account_holder,
                'is_primary', b.is_primary
            )
            FROM public.travel_bank_accounts AS b
            WHERE b.travel_id = v_order.travel_id
            ORDER BY b.is_primary DESC, b.created_at ASC
            LIMIT 1
        ),
        'viewer', pg_catalog.jsonb_build_object(
            'is_customer', v_is_customer,
            'is_travel', v_is_travel,
            'is_platform_admin', v_is_admin
        )
    );
END;
$$;

COMMENT ON FUNCTION public.get_order_detail(UUID) IS
    'Detail order lengkap untuk jamaah pemilik, travel pemilik, atau platform admin; verifikator ditolak.';

REVOKE ALL ON FUNCTION public.get_order_detail(UUID)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_order_detail(UUID)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 9. CATATAN OPERASIONAL
-- ---------------------------------------------------------------------------
-- - Anon tidak memiliki EXECUTE pada satu pun RPC order.
-- - Verifikator izin tidak dapat memanggil get_order_detail() karena bukan
--   pemilik order, bukan pemilik travel, dan bukan platform admin.
-- - Pembatalan dan kedaluwarsa tidak perlu menghapus baris order: kuota
--   dihitung dari status aktif sehingga otomatis kembali tersedia.
-- - Platform tidak memegang dana. Rekening tujuan diambil dari
--   travel_bank_accounts milik travel dan hanya dikirim lewat get_order_detail().
