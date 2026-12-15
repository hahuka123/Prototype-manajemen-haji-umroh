-- ============================================================================
-- SAFAR MIGRATION 21: PERBAIKAN TARGET NOTIFIKASI DOKUMEN
-- File: supabase/migrations/20261215100000_fix_document_notification_targets.sql
-- ============================================================================
-- Tujuan:
-- 1. Memastikan notifikasi "berkas masuk" hanya dikirim ke travel pemilik
--    dengan tipe admin_new_document (bukan document_submitted yang merupakan
--    tipe notifikasi jamaah).
-- 2. Memberi konfirmasi document_submitted yang benar kepada jamaah saat
--    berkasnya berhasil diunggah dan menunggu verifikasi.
--
-- Prinsip:
-- - Tidak mengubah skema maupun kebijakan RLS.
-- - Seluruh fungsi tetap SECURITY DEFINER dengan search_path kosong.
-- - Dedup key tetap deterministik per dokumen + status + waktu perubahan.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. TRIGGER DOKUMEN LAMA (public.documents)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.trg_handle_document_notification()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_profile_id UUID;
    v_travel_owner_id UUID;
    v_jamaah_name TEXT;
    v_doc_title TEXT;
    v_timestamp_epoch TEXT;
BEGIN
    BEGIN
        SELECT j.profile_id, t.owner_profile_id, COALESCE(p.full_name, 'Jamaah')
        INTO v_profile_id, v_travel_owner_id, v_jamaah_name
        FROM public.jamaah j
        LEFT JOIN public.profiles p ON p.id = j.profile_id
        LEFT JOIN public.travels t ON t.id = j.travel_id
        WHERE j.id = NEW.jamaah_id;

        v_doc_title := CASE NEW.document_type::text
            WHEN 'ktp' THEN 'KTP'
            WHEN 'kk' THEN 'Kartu Keluarga (KK)'
            WHEN 'passport' THEN 'Paspor'
            WHEN 'foto' THEN 'Pas Foto'
            WHEN 'buku-nikah' THEN 'Buku Nikah'
            WHEN 'kesehatan' THEN 'Surat Kesehatan'
            ELSE NEW.document_type::text
        END;

        v_timestamp_epoch := EXTRACT(EPOCH FROM COALESCE(NEW.updated_at, NOW()))::bigint::text;

        IF NEW.status = 'Menunggu Verifikasi' AND (
            TG_OP = 'INSERT' OR
            (TG_OP = 'UPDATE' AND (OLD.status IS DISTINCT FROM 'Menunggu Verifikasi' OR OLD.file_path IS DISTINCT FROM NEW.file_path))
        ) THEN
            -- Notifikasi operasional hanya untuk travel pemilik berkas
            IF v_travel_owner_id IS NOT NULL THEN
                INSERT INTO public.notifications (
                    profile_id, jamaah_id, type, title, message, dedup_key
                ) VALUES (
                    v_travel_owner_id, NEW.jamaah_id, 'admin_new_document', 'Berkas Dokumen Masuk',
                    'Jamaah ' || v_jamaah_name || ' telah mengunggah berkas ' || v_doc_title || '. Harap lakukan verifikasi.',
                    'admin_doc_' || NEW.id::text || '_' || v_travel_owner_id::text || '_' || v_timestamp_epoch
                ) ON CONFLICT (dedup_key) DO NOTHING;
            END IF;

            -- Konfirmasi unggah untuk jamaah pemilik berkas
            IF v_profile_id IS NOT NULL THEN
                INSERT INTO public.notifications (
                    profile_id, jamaah_id, type, title, message, dedup_key
                ) VALUES (
                    v_profile_id, NEW.jamaah_id, 'document_submitted', 'Dokumen Berhasil Diunggah',
                    'Berkas ' || v_doc_title || ' Anda berhasil diunggah dan sedang menunggu verifikasi travel.',
                    'doc_submitted_' || NEW.id::text || '_' || v_timestamp_epoch
                ) ON CONFLICT (dedup_key) DO NOTHING;
            END IF;
        END IF;

        IF TG_OP = 'UPDATE' AND v_profile_id IS NOT NULL AND OLD.status IS DISTINCT FROM 'Lengkap' AND NEW.status = 'Lengkap' THEN
            INSERT INTO public.notifications (
                profile_id, jamaah_id, type, title, message, dedup_key
            ) VALUES (
                v_profile_id, NEW.jamaah_id, 'document_verified', 'Dokumen Diverifikasi',
                'Alhamdulillah, berkas ' || v_doc_title || ' Anda telah diverifikasi dan dinyatakan Lengkap.',
                'doc_verified_' || NEW.id::text || '_' || v_timestamp_epoch
            ) ON CONFLICT (dedup_key) DO NOTHING;
        END IF;

        IF TG_OP = 'UPDATE' AND v_profile_id IS NOT NULL AND OLD.status IS DISTINCT FROM 'Ditolak' AND NEW.status = 'Ditolak' THEN
            INSERT INTO public.notifications (
                profile_id, jamaah_id, type, title, message, dedup_key
            ) VALUES (
                v_profile_id, NEW.jamaah_id, 'document_rejected', 'Dokumen Perlu Perbaikan',
                'Berkas ' || v_doc_title || ' Anda ditolak. Catatan: ' || COALESCE(NEW.notes, 'Berkas tidak valid.'),
                'doc_rejected_' || NEW.id::text || '_' || v_timestamp_epoch
            ) ON CONFLICT (dedup_key) DO NOTHING;
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            RAISE WARNING 'trg_handle_document_notification failure: [doc_id: %, sqlstate: %, sqlerrm: %]', NEW.id, SQLSTATE, SQLERRM;
    END;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.trg_handle_document_notification() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. TRIGGER DOKUMEN ORDER MARKETPLACE (public.traveler_documents)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.notify_traveler_document_events()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_customer UUID;
    v_travel_owner UUID;
    v_target UUID;
    v_type TEXT;
    v_title TEXT;
    v_message TEXT;
    v_epoch BIGINT;
BEGIN
    IF TG_OP = 'UPDATE' AND NEW.status IS NOT DISTINCT FROM OLD.status THEN
        RETURN NEW;
    END IF;

    SELECT o.customer_profile_id, t.owner_profile_id
    INTO v_customer, v_travel_owner
    FROM public.order_travelers AS ot
    JOIN public.orders AS o ON o.id = ot.order_id
    JOIN public.travels AS t ON t.id = o.travel_id
    WHERE ot.id = NEW.order_traveler_id;

    IF NEW.status = 'Menunggu Verifikasi' THEN
        -- Tipe admin_new_document agar konsisten dengan notifikasi travel
        -- lainnya dan tidak pernah dipetakan sebagai notifikasi jamaah.
        v_target := v_travel_owner;
        v_type := 'admin_new_document';
        v_title := 'Dokumen jamaah menunggu verifikasi';
        v_message := 'Ada dokumen jamaah yang perlu diverifikasi.';
    ELSIF NEW.status = 'Lengkap' THEN
        v_target := v_customer;
        v_type := 'document_verified';
        v_title := 'Dokumen diverifikasi';
        v_message := 'Salah satu dokumen jamaah telah diverifikasi travel.';
    ELSIF NEW.status = 'Ditolak' THEN
        v_target := v_customer;
        v_type := 'document_rejected';
        v_title := 'Dokumen ditolak';
        v_message := COALESCE(
            'Dokumen ditolak: ' || NEW.notes,
            'Salah satu dokumen jamaah ditolak. Silakan unggah ulang.'
        );
    ELSE
        RETURN NEW;
    END IF;

    v_epoch := EXTRACT(EPOCH FROM COALESCE(NEW.updated_at, NOW()))::BIGINT;

    IF v_target IS NOT NULL THEN
        INSERT INTO public.notifications (
            profile_id, type, title, message, related_order_id, dedup_key
        )
        VALUES (
            v_target, v_type, v_title, v_message,
            (SELECT ot.order_id FROM public.order_travelers AS ot
             WHERE ot.id = NEW.order_traveler_id),
            'document_' || v_type || '_' || NEW.id::TEXT || '_' || v_epoch::TEXT
        )
        ON CONFLICT (dedup_key) DO NOTHING;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.notify_traveler_document_events()
    FROM PUBLIC, anon, authenticated;
