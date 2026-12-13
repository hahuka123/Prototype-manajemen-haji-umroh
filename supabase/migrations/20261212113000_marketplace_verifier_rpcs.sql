-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 14: RPC VERIFIKATOR IZIN TRAVEL
-- File: supabase/migrations/20261212113000_marketplace_verifier_rpcs.sql
-- ============================================================================
-- Tujuan:
-- 1. Menyediakan antrean izin yang menunggu keputusan verifikator.
-- 2. Menyediakan riwayat verifikasi satu travel beserta seluruh keputusannya.
-- 3. Menyediakan satu pintu keputusan verifikasi izin yang konsisten dengan
--    trigger Fase 9.
-- 4. Menyediakan RPC penangguhan travel yang menonaktifkan seluruh izin aktif.
--
-- Prinsip:
-- - Semua RPC SECURITY DEFINER dengan search_path kosong.
-- - Hanya role kemenhaj_verifier yang boleh membaca antrean/riwayat dan
--   memberi keputusan. Platform Admin dan pemilik travel ditolak.
-- - Verifikator tidak menerima data order, pembayaran, atau PII jamaah.
-- - Keputusan tetap dicatat ke travel_verification_reviews sehingga trigger
--   Fase 9 menyinkronkan status izin, travel, dan publikasi paket.
-- - Riwayat keputusan bersifat append-only lewat tabel; RPC hanya menambah.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. ANTREAN IZIN UNTUK VERIFIKATOR
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_verifier_queue()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_queue JSONB;
BEGIN
    IF auth.uid() IS NULL OR NOT public.is_kemenhaj_verifier() THEN
        RAISE EXCEPTION 'Akses ditolak: hanya verifikator Kemenhaj/Kemenag yang dapat melihat antrean izin.';
    END IF;

    SELECT COALESCE(
        pg_catalog.jsonb_agg(item ORDER BY submitted_at ASC),
        '[]'::JSONB
    )
    INTO v_queue
    FROM (
        SELECT
            l.submitted_at,
            pg_catalog.jsonb_build_object(
                'license_id', l.id,
                'travel_id', t.id,
                'travel_name', t.name,
                'travel_slug', t.slug,
                'travel_address', t.address,
                'travel_verification_status', t.verification_status::TEXT,
                'license_type', l.license_type::TEXT,
                'license_number', l.license_number,
                'issued_at', l.issued_at,
                'expires_at', l.expires_at,
                'document_path', l.document_path,
                'submitted_at', l.submitted_at,
                'waiting_days', GREATEST(
                    0,
                    pg_catalog.date_part('day', pg_catalog.now() - l.submitted_at)
                )::INT,
                'is_expired', (l.expires_at < CURRENT_DATE),
                'last_decision', (
                    SELECT r.decision::TEXT
                    FROM public.travel_verification_reviews AS r
                    JOIN public.travel_licenses AS prev
                      ON prev.id = r.license_id
                    WHERE r.travel_id = l.travel_id
                      AND prev.license_type = l.license_type
                      AND r.license_id <> l.id
                    ORDER BY r.created_at DESC
                    LIMIT 1
                )
            ) AS item
        FROM public.travel_licenses AS l
        JOIN public.travels AS t ON t.id = l.travel_id
        WHERE l.status = 'pending'::public.license_status
    ) AS queue_rows;

    RETURN v_queue;
END;
$$;

COMMENT ON FUNCTION public.get_verifier_queue() IS
    'Antrean izin pending untuk verifikator Kemenhaj/Kemenag; tanpa data order atau jamaah.';

REVOKE ALL ON FUNCTION public.get_verifier_queue()
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_verifier_queue()
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 2. RIWAYAT VERIFIKASI SATU TRAVEL
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_travel_verification_history(
    target_travel_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_travel public.travels%ROWTYPE;
BEGIN
    IF auth.uid() IS NULL OR NOT public.is_kemenhaj_verifier() THEN
        RAISE EXCEPTION 'Akses ditolak: hanya verifikator Kemenhaj/Kemenag yang dapat melihat riwayat verifikasi.';
    END IF;

    IF target_travel_id IS NULL THEN
        RAISE EXCEPTION 'Travel wajib dipilih.';
    END IF;

    SELECT *
    INTO v_travel
    FROM public.travels
    WHERE id = target_travel_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Travel tidak ditemukan.';
    END IF;

    RETURN pg_catalog.jsonb_build_object(
        'travel', pg_catalog.jsonb_build_object(
            'id', v_travel.id,
            'name', v_travel.name,
            'slug', v_travel.slug,
            'description', v_travel.description,
            'address', v_travel.address,
            'phone', v_travel.phone,
            'email', v_travel.email,
            'logo_path', v_travel.logo_path,
            'verification_status', v_travel.verification_status::TEXT,
            'verified_by', v_travel.verified_by,
            'verified_at', v_travel.verified_at,
            'rejection_reason', v_travel.rejection_reason,
            'created_at', v_travel.created_at,
            'updated_at', v_travel.updated_at
        ),
        'licenses', COALESCE((
            SELECT pg_catalog.jsonb_agg(
                pg_catalog.jsonb_build_object(
                    'id', l.id,
                    'license_type', l.license_type::TEXT,
                    'license_number', l.license_number,
                    'issued_at', l.issued_at,
                    'expires_at', l.expires_at,
                    'document_path', l.document_path,
                    'status', l.status::TEXT,
                    'submitted_at', l.submitted_at,
                    'verified_at', l.verified_at,
                    'rejection_reason', l.rejection_reason,
                    'is_expired', (l.expires_at < CURRENT_DATE),
                    'reviews', COALESCE((
                        SELECT pg_catalog.jsonb_agg(
                            pg_catalog.jsonb_build_object(
                                'id', r.id,
                                'decision', r.decision::TEXT,
                                'notes', r.notes,
                                'verifier_profile_id', r.verifier_profile_id,
                                'verifier_name', pr.full_name,
                                'verifier_institution', pr.institution_name,
                                'created_at', r.created_at
                            )
                            ORDER BY r.created_at DESC
                        )
                        FROM public.travel_verification_reviews AS r
                        LEFT JOIN public.profiles AS pr
                          ON pr.id = r.verifier_profile_id
                        WHERE r.license_id = l.id
                    ), '[]'::JSONB)
                )
                ORDER BY l.submitted_at DESC
            )
            FROM public.travel_licenses AS l
            WHERE l.travel_id = v_travel.id
        ), '[]'::JSONB),
        'reviews', COALESCE((
            SELECT pg_catalog.jsonb_agg(
                pg_catalog.jsonb_build_object(
                    'id', r.id,
                    'license_id', r.license_id,
                    'license_type', l.license_type::TEXT,
                    'license_number', l.license_number,
                    'decision', r.decision::TEXT,
                    'notes', r.notes,
                    'verifier_profile_id', r.verifier_profile_id,
                    'verifier_name', pr.full_name,
                    'verifier_institution', pr.institution_name,
                    'created_at', r.created_at
                )
                ORDER BY r.created_at DESC
            )
            FROM public.travel_verification_reviews AS r
            JOIN public.travel_licenses AS l ON l.id = r.license_id
            LEFT JOIN public.profiles AS pr ON pr.id = r.verifier_profile_id
            WHERE r.travel_id = v_travel.id
        ), '[]'::JSONB),
        'summary', pg_catalog.jsonb_build_object(
            'pending_licenses', (
                SELECT pg_catalog.count(*)
                FROM public.travel_licenses AS l
                WHERE l.travel_id = v_travel.id
                  AND l.status = 'pending'::public.license_status
            ),
            'verified_licenses', (
                SELECT pg_catalog.count(*)
                FROM public.travel_licenses AS l
                WHERE l.travel_id = v_travel.id
                  AND l.status = 'verified'::public.license_status
            ),
            'rejected_licenses', (
                SELECT pg_catalog.count(*)
                FROM public.travel_licenses AS l
                WHERE l.travel_id = v_travel.id
                  AND l.status = 'rejected'::public.license_status
            ),
            'suspended_licenses', (
                SELECT pg_catalog.count(*)
                FROM public.travel_licenses AS l
                WHERE l.travel_id = v_travel.id
                  AND l.status = 'suspended'::public.license_status
            ),
            'total_reviews', (
                SELECT pg_catalog.count(*)
                FROM public.travel_verification_reviews AS r
                WHERE r.travel_id = v_travel.id
            )
        )
    );
END;
$$;

COMMENT ON FUNCTION public.get_travel_verification_history(UUID) IS
    'Riwayat izin dan keputusan verifikasi satu travel untuk verifikator Kemenhaj/Kemenag.';

REVOKE ALL ON FUNCTION public.get_travel_verification_history(UUID)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_travel_verification_history(UUID)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 3. KEPUTUSAN VERIFIKASI IZIN
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.review_travel_license(
    target_license_id UUID,
    decision_value public.verification_decision,
    review_notes TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_license public.travel_licenses%ROWTYPE;
    v_travel public.travels%ROWTYPE;
    v_review public.travel_verification_reviews%ROWTYPE;
    v_notes TEXT;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Harus login untuk memberi keputusan verifikasi.';
    END IF;

    IF NOT public.is_kemenhaj_verifier() THEN
        RAISE EXCEPTION 'Akses ditolak: hanya verifikator Kemenhaj/Kemenag yang dapat memberi keputusan izin.';
    END IF;

    IF target_license_id IS NULL THEN
        RAISE EXCEPTION 'Izin wajib dipilih.';
    END IF;

    IF decision_value IS NULL THEN
        RAISE EXCEPTION 'Keputusan verifikasi wajib dipilih.';
    END IF;

    SELECT *
    INTO v_license
    FROM public.travel_licenses
    WHERE id = target_license_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Izin tidak ditemukan.';
    END IF;

    IF v_license.status <> 'pending'::public.license_status THEN
        RAISE EXCEPTION 'Hanya izin berstatus pending yang dapat direview. Gunakan suspend_travel untuk izin aktif.';
    END IF;

    v_notes := NULLIF(pg_catalog.btrim(COALESCE(review_notes, '')), '');

    IF decision_value IN (
        'rejected'::public.verification_decision,
        'suspended'::public.verification_decision
    ) AND v_notes IS NULL THEN
        RAISE EXCEPTION 'Alasan wajib diisi untuk keputusan ditolak atau ditangguhkan.';
    END IF;

    IF decision_value = 'approved'::public.verification_decision
       AND v_license.expires_at < CURRENT_DATE THEN
        RAISE EXCEPTION 'Izin sudah kedaluwarsa dan tidak dapat disetujui.';
    END IF;

    INSERT INTO public.travel_verification_reviews (
        travel_id,
        license_id,
        verifier_profile_id,
        decision,
        notes
    )
    VALUES (
        v_license.travel_id,
        v_license.id,
        auth.uid(),
        decision_value,
        v_notes
    )
    RETURNING * INTO v_review;

    -- Trigger Fase 9 sudah memperbarui izin dan travel; baca ulang hasilnya.
    SELECT *
    INTO v_license
    FROM public.travel_licenses
    WHERE id = target_license_id;

    SELECT *
    INTO v_travel
    FROM public.travels
    WHERE id = v_license.travel_id;

    RETURN pg_catalog.jsonb_build_object(
        'review_id', v_review.id,
        'license_id', v_license.id,
        'travel_id', v_license.travel_id,
        'decision', v_review.decision::TEXT,
        'notes', v_review.notes,
        'created_at', v_review.created_at,
        'verifier_profile_id', v_review.verifier_profile_id,
        'license_status', v_license.status::TEXT,
        'license_verified_at', v_license.verified_at,
        'license_rejection_reason', v_license.rejection_reason,
        'travel_verification_status', v_travel.verification_status::TEXT,
        'travel_verified_at', v_travel.verified_at,
        'travel_rejection_reason', v_travel.rejection_reason
    );
END;
$$;

COMMENT ON FUNCTION public.review_travel_license(UUID, public.verification_decision, TEXT) IS
    'Mencatat keputusan verifikator atas izin pending dan menyinkronkan status travel.';

REVOKE ALL ON FUNCTION public.review_travel_license(UUID, public.verification_decision, TEXT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.review_travel_license(UUID, public.verification_decision, TEXT)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 4. PENANGGUHAN TRAVEL
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.suspend_travel(
    target_travel_id UUID,
    suspension_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_travel public.travels%ROWTYPE;
    v_license public.travel_licenses%ROWTYPE;
    v_reason TEXT;
    v_suspended_ids UUID[] := ARRAY[]::UUID[];
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Harus login untuk menangguhkan travel.';
    END IF;

    IF NOT public.is_kemenhaj_verifier() THEN
        RAISE EXCEPTION 'Akses ditolak: hanya verifikator Kemenhaj/Kemenag yang dapat menangguhkan travel.';
    END IF;

    IF target_travel_id IS NULL THEN
        RAISE EXCEPTION 'Travel wajib dipilih.';
    END IF;

    v_reason := NULLIF(pg_catalog.btrim(COALESCE(suspension_reason, '')), '');

    IF v_reason IS NULL THEN
        RAISE EXCEPTION 'Alasan penangguhan wajib diisi.';
    END IF;

    SELECT *
    INTO v_travel
    FROM public.travels
    WHERE id = target_travel_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Travel tidak ditemukan.';
    END IF;

    FOR v_license IN
        SELECT *
        FROM public.travel_licenses
        WHERE travel_id = target_travel_id
          AND status = 'verified'::public.license_status
        ORDER BY license_type
        FOR UPDATE
    LOOP
        INSERT INTO public.travel_verification_reviews (
            travel_id,
            license_id,
            verifier_profile_id,
            decision,
            notes
        )
        VALUES (
            target_travel_id,
            v_license.id,
            auth.uid(),
            'suspended'::public.verification_decision,
            v_reason
        );

        v_suspended_ids := pg_catalog.array_append(v_suspended_ids, v_license.id);
    END LOOP;

    IF pg_catalog.array_length(v_suspended_ids, 1) IS NULL THEN
        RAISE EXCEPTION 'Tidak ada izin verified yang dapat ditangguhkan untuk travel ini.';
    END IF;

    SELECT *
    INTO v_travel
    FROM public.travels
    WHERE id = target_travel_id;

    RETURN pg_catalog.jsonb_build_object(
        'travel_id', v_travel.id,
        'travel_name', v_travel.name,
        'verification_status', v_travel.verification_status::TEXT,
        'rejection_reason', v_travel.rejection_reason,
        'verified_at', v_travel.verified_at,
        'suspended_license_ids', pg_catalog.to_jsonb(v_suspended_ids)
    );
END;
$$;

COMMENT ON FUNCTION public.suspend_travel(UUID, TEXT) IS
    'Menangguhkan seluruh izin verified milik travel dan mencatat alasan pada riwayat verifikasi.';

REVOKE ALL ON FUNCTION public.suspend_travel(UUID, TEXT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.suspend_travel(UUID, TEXT)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 5. CATATAN OPERASIONAL
-- ---------------------------------------------------------------------------
-- - Antrean dan riwayat hanya mengembalikan data legal travel dan verifikator.
--   Tidak ada tabel orders, order_payments, order_travelers, atau
--   traveler_documents yang disentuh.
-- - Approval hanya berlaku untuk izin pending dan izin yang belum kedaluwarsa.
-- - Penolakan/penangguhan wajib menyertakan alasan sehingga audit trail jelas.
-- - Penangguhan travel menonaktifkan semua izin verified dan memakai ulang
--   trigger Fase 9 untuk mencabut publikasi paket terkait.
-- - Platform Admin tetap dapat membaca tabel lewat RLS, tetapi tidak memiliki
--   jalur RPC untuk menyetujui izin.
-- ============================================================================
