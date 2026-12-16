-- ============================================================================
-- SAFAR MIGRATION 24: KONTEKS AMAN UNTUK ASSISTANT (SAFAR AI)
-- File: supabase/migrations/20261216100000_assistant_context.sql
-- ============================================================================
-- Tujuan:
-- 1. Menyediakan satu RPC read-only `get_assistant_context()` yang mengembalikan
--    ringkasan data minimum sesuai role pengguna yang sedang login.
-- 2. Tidak pernah mengembalikan PII (nama, NIK, paspor, telepon, alamat, email,
--    path dokumen/bukti transfer, nomor rekening) atau isi catatan pribadi.
-- 3. Verifikator hanya menerima ringkasan antrean izin legal; tidak menerima
--    data jamaah, order, dokumen, atau pembayaran.
-- 4. Platform Admin hanya menerima agregat; Travel hanya menerima agregat
--    tenant miliknya; Jamaah hanya menerima data miliknya sendiri.
--
-- Prinsip:
-- - SECURITY DEFINER dengan search_path kosong.
-- - Wajib auth.uid() valid dan profil resmi; anon ditolak.
-- - Hanya EXECUTE untuk authenticated.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.get_assistant_context()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_profile public.profiles%ROWTYPE;
    v_jamaah public.jamaah%ROWTYPE;
    v_travel public.travels%ROWTYPE;
    v_today DATE := (pg_catalog.now() AT TIME ZONE 'Asia/Jakarta')::DATE;
    v_result JSONB;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Akses ditolak: sesi login diperlukan.';
    END IF;

    SELECT *
    INTO v_profile
    FROM public.profiles
    WHERE id = v_uid;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Profil akun tidak ditemukan.';
    END IF;

    -- ------------------------------------------------------------------------
    -- JAMAAH: hanya data perjalanan, dokumen, tagihan, dan order milik sendiri
    -- ------------------------------------------------------------------------
    IF v_profile.role = 'jamaah'::public.user_role THEN
        SELECT *
        INTO v_jamaah
        FROM public.jamaah
        WHERE profile_id = v_uid
        LIMIT 1;

        v_result := pg_catalog.jsonb_build_object(
            'role', 'jamaah',
            'today', v_today,
            'has_jamaah_record', (v_jamaah.id IS NOT NULL)
        );

        IF v_jamaah.id IS NOT NULL THEN
            v_result := v_result || pg_catalog.jsonb_build_object(
                'legacy', pg_catalog.jsonb_build_object(
                    'status_jamaah', v_jamaah.status::TEXT,
                    'billing', COALESCE((
                        SELECT pg_catalog.jsonb_build_object(
                            'package_name', b.package_name,
                            'package_price', b.package_price,
                            'total_terbayar', b.total_terbayar,
                            'pending_verifikasi', b.pending_verifikasi,
                            'sisa_tagihan', b.sisa_tagihan,
                            'status_pelunasan', b.status_pelunasan,
                            'persentase_dokumen', b.persentase_dokumen,
                            'status_dokumen', b.status_dokumen
                        )
                        FROM public.v_jamaah_billing_summary AS b
                        WHERE b.jamaah_id = v_jamaah.id
                    ), '{}'::JSONB),
                    'documents', COALESCE((
                        SELECT pg_catalog.jsonb_agg(
                            pg_catalog.jsonb_build_object(
                                'type', d.document_type::TEXT,
                                'status', d.status::TEXT
                            )
                            ORDER BY d.document_type
                        )
                        FROM public.documents AS d
                        WHERE d.jamaah_id = v_jamaah.id
                    ), '[]'::JSONB),
                    'terms', COALESCE((
                        SELECT pg_catalog.jsonb_agg(
                            pg_catalog.jsonb_build_object(
                                'term_number', t.term_number,
                                'title', t.title,
                                'amount', t.amount,
                                'due_date', t.due_date,
                                'verified_amount', t.verified_amount,
                                'pending_amount', t.pending_amount,
                                'remaining_amount', t.remaining_amount,
                                'status', t.status
                            )
                            ORDER BY t.term_number
                        )
                        FROM (
                            SELECT *
                            FROM public.v_installment_terms_summary
                            WHERE jamaah_id = v_jamaah.id
                            ORDER BY term_number
                            LIMIT 8
                        ) AS t
                    ), '[]'::JSONB)
                ),
                'package', COALESCE((
                    SELECT pg_catalog.jsonb_build_object(
                        'name', p.name,
                        'type', p.type,
                        'category', p.category::TEXT,
                        'price', p.price,
                        'departure_date', p.departure_date,
                        'return_date', p.return_date,
                        'duration', p.duration,
                        'travel_name', tr.name
                    )
                    FROM public.packages AS p
                    LEFT JOIN public.travels AS tr ON tr.id = p.travel_id
                    WHERE p.id = v_jamaah.package_id
                ), '{}'::JSONB),
                'upcoming_schedules', COALESCE((
                    SELECT pg_catalog.jsonb_agg(
                        pg_catalog.jsonb_build_object(
                            'date', s.date,
                            'time', s.time,
                            'activity', s.activity,
                            'location', s.location
                        )
                        ORDER BY s.date, s.time
                    )
                    FROM (
                        SELECT s.date, s.time, s.activity, s.location
                        FROM public.schedules AS s
                        WHERE s.package_id = v_jamaah.package_id
                          AND s.date >= v_today
                        ORDER BY s.date, s.time
                        LIMIT 5
                    ) AS s
                ), '[]'::JSONB)
            );
        END IF;

        v_result := v_result || pg_catalog.jsonb_build_object(
            'orders', COALESCE((
                SELECT pg_catalog.jsonb_agg(
                    pg_catalog.jsonb_build_object(
                        'order_number', o.order_number,
                        'status', o.status::TEXT,
                        'package_name', o.package_name,
                        'travel_name', o.travel_name,
                        'traveler_count', o.traveler_count,
                        'total_amount', o.total_amount,
                        'paid_amount', o.paid_amount,
                        'amount_due_now', o.amount_due_now,
                        'payment_due_at', o.payment_due_at,
                        'created_at', o.created_at,
                        'pending_payment_count', o.pending_payment_count,
                        'pending_payment_amount', o.pending_payment_amount,
                        'complete_document_count', o.complete_document_count,
                        'pending_document_count', o.pending_document_count,
                        'rejected_document_count', o.rejected_document_count
                    )
                    ORDER BY o.created_at DESC
                )
                FROM (
                    SELECT
                        ord.order_number,
                        ord.status,
                        ord.package_name,
                        ord.travel_name,
                        ord.traveler_count,
                        ord.total_amount,
                        ord.paid_amount,
                        ord.amount_due_now,
                        ord.payment_due_at,
                        ord.created_at,
                        (
                            SELECT COUNT(*)::INT
                            FROM public.order_payments AS op
                            WHERE op.order_id = ord.id
                              AND op.status = 'pending'::public.payment_status
                        ) AS pending_payment_count,
                        (
                            SELECT COALESCE(SUM(op.amount), 0)
                            FROM public.order_payments AS op
                            WHERE op.order_id = ord.id
                              AND op.status = 'pending'::public.payment_status
                        ) AS pending_payment_amount,
                        (
                            SELECT COUNT(*)::INT
                            FROM public.order_travelers AS ot
                            JOIN public.traveler_documents AS td
                              ON td.order_traveler_id = ot.id
                            WHERE ot.order_id = ord.id
                              AND td.status = 'Lengkap'::public.document_status
                        ) AS complete_document_count,
                        (
                            SELECT COUNT(*)::INT
                            FROM public.order_travelers AS ot
                            JOIN public.traveler_documents AS td
                              ON td.order_traveler_id = ot.id
                            WHERE ot.order_id = ord.id
                              AND td.status = 'Menunggu Verifikasi'::public.document_status
                        ) AS pending_document_count,
                        (
                            SELECT COUNT(*)::INT
                            FROM public.order_travelers AS ot
                            JOIN public.traveler_documents AS td
                              ON td.order_traveler_id = ot.id
                            WHERE ot.order_id = ord.id
                              AND td.status = 'Ditolak'::public.document_status
                        ) AS rejected_document_count
                    FROM (
                        SELECT
                            o.id,
                            o.order_number,
                            o.status,
                            p.name AS package_name,
                            tr.name AS travel_name,
                            o.traveler_count,
                            o.total_amount,
                            o.paid_amount,
                            o.amount_due_now,
                            o.payment_due_at,
                            o.created_at
                        FROM public.orders AS o
                        JOIN public.packages AS p ON p.id = o.package_id
                        JOIN public.travels AS tr ON tr.id = o.travel_id
                        WHERE o.customer_profile_id = v_uid
                        ORDER BY o.created_at DESC
                        LIMIT 5
                    ) AS ord
                ) AS o
            ), '[]'::JSONB),
            'order_counts', COALESCE((
                SELECT pg_catalog.jsonb_object_agg(s.status, s.total)
                FROM (
                    SELECT o.status::TEXT AS status, COUNT(*)::INT AS total
                    FROM public.orders AS o
                    WHERE o.customer_profile_id = v_uid
                    GROUP BY o.status
                ) AS s
            ), '{}'::JSONB)
        );

        RETURN v_result;
    END IF;

    -- ------------------------------------------------------------------------
    -- TRAVEL: agregat tenant sendiri, data legal, tanpa PII jamaah
    -- ------------------------------------------------------------------------
    IF v_profile.role = 'travel'::public.user_role THEN
        SELECT *
        INTO v_travel
        FROM public.travels
        WHERE owner_profile_id = v_uid
        LIMIT 1;

        IF v_travel.id IS NULL THEN
            RETURN pg_catalog.jsonb_build_object(
                'role', 'travel',
                'today', v_today,
                'has_travel_record', FALSE
            );
        END IF;

        RETURN pg_catalog.jsonb_build_object(
            'role', 'travel',
            'today', v_today,
            'has_travel_record', TRUE,
            'travel', pg_catalog.jsonb_build_object(
                'name', v_travel.name,
                'verification_status', v_travel.verification_status::TEXT,
                'verified_at', v_travel.verified_at,
                'rejection_reason', v_travel.rejection_reason
            ),
            'licenses', COALESCE((
                SELECT pg_catalog.jsonb_agg(
                    pg_catalog.jsonb_build_object(
                        'type', l.license_type::TEXT,
                        'number', l.license_number,
                        'status', l.status::TEXT,
                        'expires_at', l.expires_at,
                        'is_expired', (l.expires_at < v_today)
                    )
                    ORDER BY l.license_type, l.expires_at DESC
                )
                FROM public.travel_licenses AS l
                WHERE l.travel_id = v_travel.id
            ), '[]'::JSONB),
            'counts', pg_catalog.jsonb_build_object(
                'jamaah_total', (
                    SELECT COUNT(*)::INT
                    FROM public.jamaah AS j
                    WHERE j.travel_id = v_travel.id
                ),
                'packages_total', (
                    SELECT COUNT(*)::INT
                    FROM public.packages AS p
                    WHERE p.travel_id = v_travel.id
                ),
                'packages_published', (
                    SELECT COUNT(*)::INT
                    FROM public.packages AS p
                    WHERE p.travel_id = v_travel.id
                      AND p.is_published IS TRUE
                      AND p.moderation_status = 'approved'::public.package_moderation_status
                ),
                'legacy_pending_documents', (
                    SELECT COUNT(*)::INT
                    FROM public.documents AS d
                    JOIN public.jamaah AS j ON j.id = d.jamaah_id
                    WHERE j.travel_id = v_travel.id
                      AND d.status = 'Menunggu Verifikasi'::public.document_status
                ),
                'legacy_pending_payments', (
                    SELECT COUNT(*)::INT
                    FROM public.payments AS pay
                    JOIN public.jamaah AS j ON j.id = pay.jamaah_id
                    WHERE j.travel_id = v_travel.id
                      AND pay.status = 'pending'::public.payment_status
                      AND pay.payment_method = 'transfer'::public.payment_method
                ),
                'order_pending_payments', (
                    SELECT COUNT(*)::INT
                    FROM public.order_payments AS op
                    JOIN public.orders AS o ON o.id = op.order_id
                    WHERE o.travel_id = v_travel.id
                      AND op.status = 'pending'::public.payment_status
                ),
                'order_pending_documents', (
                    SELECT COUNT(*)::INT
                    FROM public.traveler_documents AS td
                    JOIN public.order_travelers AS ot ON ot.id = td.order_traveler_id
                    JOIN public.orders AS o ON o.id = ot.order_id
                    WHERE o.travel_id = v_travel.id
                      AND td.status = 'Menunggu Verifikasi'::public.document_status
                ),
                'order_counts', COALESCE((
                    SELECT pg_catalog.jsonb_object_agg(s.status, s.total)
                    FROM (
                        SELECT o.status::TEXT AS status, COUNT(*)::INT AS total
                        FROM public.orders AS o
                        WHERE o.travel_id = v_travel.id
                        GROUP BY o.status
                    ) AS s
                ), '{}'::JSONB)
            ),
            'packages', COALESCE((
                SELECT pg_catalog.jsonb_agg(
                    pg_catalog.jsonb_build_object(
                        'name', p.name,
                        'category', p.category::TEXT,
                        'type', p.type,
                        'price', p.price,
                        'departure_date', p.departure_date,
                        'return_date', p.return_date,
                        'duration', p.duration,
                        'quota', p.quota,
                        'is_published', p.is_published,
                        'moderation_status', p.moderation_status::TEXT
                    )
                    ORDER BY p.departure_date
                )
                FROM (
                    SELECT *
                    FROM public.packages AS p
                    WHERE p.travel_id = v_travel.id
                    ORDER BY p.departure_date
                    LIMIT 10
                ) AS p
            ), '[]'::JSONB)
        );
    END IF;

    -- ------------------------------------------------------------------------
    -- PLATFORM ADMIN: agregat lintas tenant tanpa PII
    -- ------------------------------------------------------------------------
    IF v_profile.role = 'platform_admin'::public.user_role THEN
        RETURN pg_catalog.jsonb_build_object(
            'role', 'platform_admin',
            'today', v_today,
            'travel_counts', COALESCE((
                SELECT pg_catalog.jsonb_object_agg(s.status, s.total)
                FROM (
                    SELECT t.verification_status::TEXT AS status, COUNT(*)::INT AS total
                    FROM public.travels AS t
                    GROUP BY t.verification_status
                ) AS s
            ), '{}'::JSONB),
            'package_counts', COALESCE((
                SELECT pg_catalog.jsonb_object_agg(s.status, s.total)
                FROM (
                    SELECT p.moderation_status::TEXT AS status, COUNT(*)::INT AS total
                    FROM public.packages AS p
                    GROUP BY p.moderation_status
                ) AS s
            ), '{}'::JSONB),
            'user_counts_by_role', COALESCE((
                SELECT pg_catalog.jsonb_object_agg(s.role, s.total)
                FROM (
                    SELECT pr.role::TEXT AS role, COUNT(*)::INT AS total
                    FROM public.profiles AS pr
                    GROUP BY pr.role
                ) AS s
            ), '{}'::JSONB),
            'jamaah_total', (
                SELECT COUNT(*)::INT
                FROM public.jamaah
            ),
            'order_counts', COALESCE((
                SELECT pg_catalog.jsonb_object_agg(s.status, s.total)
                FROM (
                    SELECT o.status::TEXT AS status, COUNT(*)::INT AS total
                    FROM public.orders AS o
                    GROUP BY o.status
                ) AS s
            ), '{}'::JSONB),
            'pending_license_count', (
                SELECT COUNT(*)::INT
                FROM public.travel_licenses AS l
                WHERE l.status = 'pending'::public.license_status
            ),
            'verified_license_count', (
                SELECT COUNT(*)::INT
                FROM public.travel_licenses AS l
                WHERE l.status = 'verified'::public.license_status
                  AND l.expires_at >= v_today
            )
        );
    END IF;

    -- ------------------------------------------------------------------------
    -- VERIFIKATOR: ringkasan antrean izin legal, tanpa data jamaah/order
    -- ------------------------------------------------------------------------
    IF v_profile.role = 'kemenhaj_verifier'::public.user_role THEN
        RETURN pg_catalog.jsonb_build_object(
            'role', 'kemenhaj_verifier',
            'today', v_today,
            'institution_name', v_profile.institution_name,
            'pending_license_count', (
                SELECT COUNT(*)::INT
                FROM public.travel_licenses AS l
                WHERE l.status = 'pending'::public.license_status
            ),
            'pending_licenses', COALESCE((
                SELECT pg_catalog.jsonb_agg(
                    pg_catalog.jsonb_build_object(
                        'license_type', l.license_type::TEXT,
                        'license_number', l.license_number,
                        'travel_name', t.name,
                        'submitted_at', l.submitted_at,
                        'expires_at', l.expires_at,
                        'is_expired', (l.expires_at < v_today),
                        'waiting_days', GREATEST(0, v_today - l.submitted_at::DATE)
                    )
                    ORDER BY l.submitted_at ASC
                )
                FROM (
                    SELECT *
                    FROM public.travel_licenses AS l
                    WHERE l.status = 'pending'::public.license_status
                    ORDER BY l.submitted_at ASC
                    LIMIT 10
                ) AS l
                JOIN public.travels AS t ON t.id = l.travel_id
            ), '[]'::JSONB),
            'travel_counts', COALESCE((
                SELECT pg_catalog.jsonb_object_agg(s.status, s.total)
                FROM (
                    SELECT t.verification_status::TEXT AS status, COUNT(*)::INT AS total
                    FROM public.travels AS t
                    GROUP BY t.verification_status
                ) AS s
            ), '{}'::JSONB)
        );
    END IF;

    RAISE EXCEPTION 'Role akun tidak dikenali untuk SAFAR AI.';
END;
$$;

COMMENT ON FUNCTION public.get_assistant_context() IS
    'Konteks read-only minimum untuk SAFAR AI sesuai role login. Tanpa PII, tanpa path dokumen, tanpa data pembayaran mentah.';

REVOKE ALL ON FUNCTION public.get_assistant_context() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_assistant_context() TO authenticated;
