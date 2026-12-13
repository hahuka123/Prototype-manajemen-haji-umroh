-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 7: REVIEW, NOTIFIKASI, DAN AUDIT LOG
-- File: supabase/migrations/20261212106000_marketplace_reviews_notifications_audit.sql
-- ============================================================================
-- Tujuan:
-- 1. Membuat enum dan tabel reviews (satu review per order selesai).
-- 2. Membuat tabel audit_logs untuk jejak keputusan verifikator dan order.
-- 3. Memperluas notifications dengan relasi order/review dan tipe marketplace.
-- 4. Menambahkan trigger notifikasi order, pembayaran, dan dokumen.
-- 5. Menambahkan trigger audit untuk izin travel, status order, dan moderasi review.
--
-- Catatan:
-- - RLS pada reviews dan audit_logs masih deny-by-default.
-- - Policy baca/tulis ditambahkan pada Fase 8.
-- - Trigger verifikasi izin yang mengubah status tetap dibuat pada Fase 9.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. ENUM REVIEW
-- ---------------------------------------------------------------------------
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'review_status') THEN
        CREATE TYPE public.review_status AS ENUM (
            'pending',
            'published',
            'hidden'
        );
    END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 2. TABEL REVIEWS
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.reviews (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
    customer_profile_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    travel_id UUID NOT NULL REFERENCES public.travels(id) ON DELETE RESTRICT,
    package_id UUID NOT NULL REFERENCES public.packages(id) ON DELETE RESTRICT,
    rating INT NOT NULL,
    comment TEXT,
    status public.review_status NOT NULL DEFAULT 'pending',
    moderated_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    moderated_at TIMESTAMPTZ,
    moderation_notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT reviews_order_unique UNIQUE (order_id),
    CONSTRAINT reviews_rating_range CHECK (rating BETWEEN 1 AND 5)
);

COMMENT ON TABLE public.reviews IS
    'Ulasan jamaah setelah order selesai. Satu order hanya boleh memiliki satu review.';
COMMENT ON COLUMN public.reviews.status IS
    'pending menunggu moderasi, published tampil publik, hidden disembunyikan admin.';

CREATE INDEX IF NOT EXISTS idx_reviews_travel_status
    ON public.reviews(travel_id, status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_reviews_package_status
    ON public.reviews(package_id, status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_reviews_customer
    ON public.reviews(customer_profile_id, created_at DESC);

-- ---------------------------------------------------------------------------
-- 3. TABEL AUDIT_LOGS
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.audit_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    actor_profile_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    actor_role VARCHAR(50) NOT NULL DEFAULT 'system',
    action VARCHAR(100) NOT NULL,
    entity_type VARCHAR(100) NOT NULL,
    entity_id UUID,
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE public.audit_logs IS
    'Jejak audit keputusan verifikator, perubahan status order, dan moderasi. Bersifat append-only.';

CREATE INDEX IF NOT EXISTS idx_audit_logs_entity
    ON public.audit_logs(entity_type, entity_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_audit_logs_actor
    ON public.audit_logs(actor_profile_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_audit_logs_created
    ON public.audit_logs(created_at DESC);

-- ---------------------------------------------------------------------------
-- 4. PERLUASAN NOTIFICATIONS
-- ---------------------------------------------------------------------------
ALTER TABLE public.notifications
    ADD COLUMN IF NOT EXISTS related_order_id UUID
        REFERENCES public.orders(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS related_review_id UUID
        REFERENCES public.reviews(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_notifications_related_order
    ON public.notifications(related_order_id);

CREATE INDEX IF NOT EXISTS idx_notifications_related_review
    ON public.notifications(related_review_id);

ALTER TABLE public.notifications
    DROP CONSTRAINT IF EXISTS notifications_type_check;

ALTER TABLE public.notifications
    ADD CONSTRAINT notifications_type_check CHECK (
        type IN (
            -- Tipe lama
            'payment_verified',
            'payment_rejected',
            'payment_submitted',
            'payment_cash',
            'due_h7',
            'due_h1',
            'overdue',
            'document_submitted',
            'document_verified',
            'document_rejected',
            'admin_new_payment',
            'admin_new_document',
            'general',
            -- Tipe marketplace
            'order_created',
            'order_accepted',
            'order_rejected',
            'order_payment_submitted',
            'order_payment_verified',
            'order_payment_rejected',
            'order_confirmed',
            'order_expired',
            'order_cancelled',
            'travel_license_verified',
            'travel_license_rejected',
            'travel_license_suspended',
            'review_published'
        )
    );

-- ---------------------------------------------------------------------------
-- 5. TRIGGER UPDATED_AT REVIEW
-- ---------------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_reviews_updated_at ON public.reviews;
CREATE TRIGGER trg_reviews_updated_at
    BEFORE UPDATE ON public.reviews
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ---------------------------------------------------------------------------
-- 6. VALIDASI KELAYAKAN REVIEW
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.validate_review_eligibility()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order public.orders%ROWTYPE;
BEGIN
    SELECT *
    INTO v_order
    FROM public.orders
    WHERE id = NEW.order_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order untuk review tidak ditemukan.';
    END IF;

    IF v_order.customer_profile_id <> NEW.customer_profile_id THEN
        RAISE EXCEPTION 'Review hanya boleh dibuat oleh pemilik order.';
    END IF;

    IF v_order.status <> 'completed' THEN
        RAISE EXCEPTION 'Review hanya boleh dibuat setelah order selesai.';
    END IF;

    -- Travel dan paket selalu diambil dari order agar tidak bisa dipalsukan.
    NEW.travel_id := v_order.travel_id;
    NEW.package_id := v_order.package_id;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.validate_review_eligibility() IS
    'Menolak review jika order belum selesai atau bukan milik jamaah yang bersangkutan.';

DROP TRIGGER IF EXISTS trg_validate_review_eligibility ON public.reviews;
CREATE TRIGGER trg_validate_review_eligibility
    BEFORE INSERT ON public.reviews
    FOR EACH ROW EXECUTE FUNCTION public.validate_review_eligibility();

REVOKE ALL ON FUNCTION public.validate_review_eligibility()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 7. NOTIFIKASI ORDER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.notify_order_events()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_travel_owner UUID;
    v_target UUID;
    v_type TEXT;
    v_title TEXT;
    v_message TEXT;
BEGIN
    IF TG_OP = 'UPDATE' AND NEW.status IS NOT DISTINCT FROM OLD.status THEN
        RETURN NEW;
    END IF;

    SELECT owner_profile_id
    INTO v_travel_owner
    FROM public.travels
    WHERE id = NEW.travel_id;

    IF NEW.status = 'requested' THEN
        v_target := v_travel_owner;
        v_type := 'order_created';
        v_title := 'Booking request baru';
        v_message := 'Ada booking request baru untuk paket yang Anda tawarkan.';
    ELSIF NEW.status = 'awaiting_payment' THEN
        v_target := NEW.customer_profile_id;
        v_type := 'order_accepted';
        v_title := 'Booking request diterima';
        v_message := 'Travel menerima booking request Anda. Silakan lanjutkan pembayaran.';
    ELSIF NEW.status = 'rejected' THEN
        v_target := NEW.customer_profile_id;
        v_type := 'order_rejected';
        v_title := 'Booking request ditolak';
        v_message := COALESCE(
            'Booking request ditolak: ' || NEW.rejection_reason,
            'Booking request Anda ditolak oleh travel.'
        );
    ELSIF NEW.status = 'confirmed' THEN
        v_target := NEW.customer_profile_id;
        v_type := 'order_confirmed';
        v_title := 'Pembayaran terkonfirmasi';
        v_message := 'Pembayaran Anda telah diverifikasi. Order sudah dikonfirmasi.';
    ELSIF NEW.status = 'expired' THEN
        v_target := NEW.customer_profile_id;
        v_type := 'order_expired';
        v_title := 'Order kedaluwarsa';
        v_message := 'Batas waktu order telah habis. Silakan buat booking request baru.';
    ELSIF NEW.status = 'cancelled' THEN
        v_target := NEW.customer_profile_id;
        v_type := 'order_cancelled';
        v_title := 'Order dibatalkan';
        v_message := COALESCE(
            'Order dibatalkan: ' || NEW.cancellation_reason,
            'Order Anda telah dibatalkan.'
        );
    ELSE
        RETURN NEW;
    END IF;

    IF v_target IS NOT NULL THEN
        INSERT INTO public.notifications (
            profile_id, type, title, message, related_order_id, dedup_key
        )
        VALUES (
            v_target, v_type, v_title, v_message, NEW.id,
            'order_' || v_type || '_' || NEW.id::TEXT
        )
        ON CONFLICT (dedup_key) DO NOTHING;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_order_events ON public.orders;
CREATE TRIGGER trg_notify_order_events
    AFTER INSERT OR UPDATE ON public.orders
    FOR EACH ROW EXECUTE FUNCTION public.notify_order_events();

REVOKE ALL ON FUNCTION public.notify_order_events()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 8. NOTIFIKASI PEMBAYARAN ORDER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.notify_order_payment_events()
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
BEGIN
    SELECT o.customer_profile_id, t.owner_profile_id
    INTO v_customer, v_travel_owner
    FROM public.orders AS o
    JOIN public.travels AS t ON t.id = o.travel_id
    WHERE o.id = NEW.order_id;

    IF TG_OP = 'INSERT' AND NEW.status = 'pending' THEN
        v_target := v_travel_owner;
        v_type := 'order_payment_submitted';
        v_title := 'Bukti transfer masuk';
        v_message := 'Jamaah mengunggah bukti transfer. Silakan verifikasi.';
    ELSIF TG_OP = 'UPDATE' AND NEW.status IS DISTINCT FROM OLD.status THEN
        IF NEW.status = 'verified' THEN
            v_target := v_customer;
            v_type := 'order_payment_verified';
            v_title := 'Pembayaran diverifikasi';
            v_message := 'Bukti transfer Anda telah diverifikasi travel.';
        ELSIF NEW.status = 'rejected' THEN
            v_target := v_customer;
            v_type := 'order_payment_rejected';
            v_title := 'Pembayaran ditolak';
            v_message := COALESCE(
                'Pembayaran ditolak: ' || NEW.rejection_reason,
                'Bukti transfer Anda ditolak. Silakan unggah ulang.'
            );
        ELSE
            RETURN NEW;
        END IF;
    ELSE
        RETURN NEW;
    END IF;

    IF v_target IS NOT NULL THEN
        INSERT INTO public.notifications (
            profile_id, type, title, message, related_order_id, dedup_key
        )
        VALUES (
            v_target, v_type, v_title, v_message, NEW.order_id,
            'order_payment_' || v_type || '_' || NEW.id::TEXT
        )
        ON CONFLICT (dedup_key) DO NOTHING;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_order_payment_events ON public.order_payments;
CREATE TRIGGER trg_notify_order_payment_events
    AFTER INSERT OR UPDATE ON public.order_payments
    FOR EACH ROW EXECUTE FUNCTION public.notify_order_payment_events();

REVOKE ALL ON FUNCTION public.notify_order_payment_events()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 9. NOTIFIKASI DOKUMEN ORDER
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
        v_target := v_travel_owner;
        v_type := 'document_submitted';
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

DROP TRIGGER IF EXISTS trg_notify_traveler_document_events ON public.traveler_documents;
CREATE TRIGGER trg_notify_traveler_document_events
    AFTER UPDATE ON public.traveler_documents
    FOR EACH ROW EXECUTE FUNCTION public.notify_traveler_document_events();

REVOKE ALL ON FUNCTION public.notify_traveler_document_events()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 10. AUDIT IZIN TRAVEL
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.audit_travel_license_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_actor UUID;
    v_role TEXT;
BEGIN
    IF TG_OP = 'UPDATE' AND NEW.status IS NOT DISTINCT FROM OLD.status THEN
        RETURN NEW;
    END IF;

    v_actor := auth.uid();
    SELECT role::TEXT
    INTO v_role
    FROM public.profiles
    WHERE id = v_actor;

    IF NOT FOUND THEN
        v_actor := NULL;
    END IF;

    INSERT INTO public.audit_logs (
        actor_profile_id, actor_role, action, entity_type, entity_id, metadata
    )
    VALUES (
        v_actor,
        COALESCE(v_role, 'system'),
        'travel_license_' || NEW.status::TEXT,
        'travel_license',
        NEW.id,
        pg_catalog.jsonb_build_object(
            'travel_id', NEW.travel_id,
            'license_type', NEW.license_type,
            'old_status', CASE WHEN TG_OP = 'UPDATE' THEN OLD.status::TEXT ELSE NULL END,
            'new_status', NEW.status::TEXT
        )
    );

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_travel_license_change ON public.travel_licenses;
CREATE TRIGGER trg_audit_travel_license_change
    AFTER INSERT OR UPDATE ON public.travel_licenses
    FOR EACH ROW EXECUTE FUNCTION public.audit_travel_license_change();

REVOKE ALL ON FUNCTION public.audit_travel_license_change()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 11. AUDIT STATUS ORDER
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.audit_order_status_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_actor UUID;
    v_role TEXT;
BEGIN
    IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
        RETURN NEW;
    END IF;

    v_actor := auth.uid();
    SELECT role::TEXT
    INTO v_role
    FROM public.profiles
    WHERE id = v_actor;

    IF NOT FOUND THEN
        v_actor := NULL;
    END IF;

    INSERT INTO public.audit_logs (
        actor_profile_id, actor_role, action, entity_type, entity_id, metadata
    )
    VALUES (
        v_actor,
        COALESCE(v_role, 'system'),
        'order_' || NEW.status::TEXT,
        'order',
        NEW.id,
        pg_catalog.jsonb_build_object(
            'order_number', NEW.order_number,
            'travel_id', NEW.travel_id,
            'old_status', OLD.status::TEXT,
            'new_status', NEW.status::TEXT
        )
    );

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_order_status_change ON public.orders;
CREATE TRIGGER trg_audit_order_status_change
    AFTER UPDATE ON public.orders
    FOR EACH ROW EXECUTE FUNCTION public.audit_order_status_change();

REVOKE ALL ON FUNCTION public.audit_order_status_change()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 12. AUDIT MODERASI REVIEW
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.audit_review_moderation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_actor UUID;
    v_role TEXT;
BEGIN
    IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
        RETURN NEW;
    END IF;

    v_actor := auth.uid();
    SELECT role::TEXT
    INTO v_role
    FROM public.profiles
    WHERE id = v_actor;

    IF NOT FOUND THEN
        v_actor := NULL;
    END IF;

    INSERT INTO public.audit_logs (
        actor_profile_id, actor_role, action, entity_type, entity_id, metadata
    )
    VALUES (
        v_actor,
        COALESCE(v_role, 'system'),
        'review_' || NEW.status::TEXT,
        'review',
        NEW.id,
        pg_catalog.jsonb_build_object(
            'order_id', NEW.order_id,
            'travel_id', NEW.travel_id,
            'old_status', OLD.status::TEXT,
            'new_status', NEW.status::TEXT
        )
    );

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_review_moderation ON public.reviews;
CREATE TRIGGER trg_audit_review_moderation
    AFTER UPDATE ON public.reviews
    FOR EACH ROW EXECUTE FUNCTION public.audit_review_moderation();

REVOKE ALL ON FUNCTION public.audit_review_moderation()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 13. RLS DENY-BY-DEFAULT
-- ---------------------------------------------------------------------------
ALTER TABLE public.reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
