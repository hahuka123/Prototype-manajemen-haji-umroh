-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 10: HELPER & TRIGGER VERIFIKASI
-- File: supabase/migrations/20261212109000_marketplace_verification_triggers.sql
-- ============================================================================
-- Tujuan:
-- 1. Menyediakan helper `travel_has_valid_license` untuk validasi izin PPIU/PIHK.
-- 2. Menegakkan aturan pengajuan izin travel.
-- 3. Menegakkan keputusan verifikator dan menyinkronkan status travel.
-- 4. Menolak publikasi paket tanpa izin valid dan moderasi approved.
--
-- Prinsip:
-- - Hanya verifikator Kemenhaj/Kemenag yang boleh memberi status `verified`.
-- - Platform admin hanya boleh menangguhkan (`suspended`).
-- - Travel hanya boleh mengajukan izin dan tidak dapat memverifikasi dirinya.
-- - Publikasi paket umrah wajib PPIU valid; haji khusus wajib PIHK valid.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. HELPER IZIN VALID
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.travel_has_valid_license(
    target_travel_id UUID,
    target_category public.package_category
)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_license_type public.license_type;
BEGIN
    IF target_travel_id IS NULL OR target_category IS NULL THEN
        RETURN FALSE;
    END IF;

    v_license_type := CASE target_category
        WHEN 'umrah' THEN 'PPIU'::public.license_type
        WHEN 'haji_khusus' THEN 'PIHK'::public.license_type
        ELSE NULL
    END;

    IF v_license_type IS NULL THEN
        RETURN FALSE;
    END IF;

    RETURN EXISTS (
        SELECT 1
        FROM public.travel_licenses AS l
        WHERE l.travel_id = target_travel_id
          AND l.license_type = v_license_type
          AND l.status = 'verified'::public.license_status
          AND l.expires_at >= CURRENT_DATE
    );
END;
$$;

COMMENT ON FUNCTION public.travel_has_valid_license(UUID, public.package_category) IS
    'True jika travel memiliki izin verified dan belum kedaluwarsa untuk kategori paket.';

REVOKE ALL ON FUNCTION public.travel_has_valid_license(UUID, public.package_category)
    FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.travel_has_valid_license(UUID, public.package_category)
    TO authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2. SATU IZIN VERIFIED PER JENIS PER TRAVEL
-- ---------------------------------------------------------------------------
CREATE UNIQUE INDEX IF NOT EXISTS uq_travel_licenses_verified_type
    ON public.travel_licenses(travel_id, license_type)
    WHERE status = 'verified'::public.license_status;

-- ---------------------------------------------------------------------------
-- 3. VALIDASI PENGAJUAN & PERUBAHAN IZIN
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.validate_travel_license_submission()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_is_system BOOLEAN;
    v_is_verifier BOOLEAN;
    v_is_owner BOOLEAN;
BEGIN
    v_is_system := (
        auth.role() = 'service_role'
        OR session_user = 'postgres'
    );
    v_is_verifier := public.is_kemenhaj_verifier();
    v_is_owner := public.is_travel_owner(NEW.travel_id);

    NEW.license_number := upper(btrim(COALESCE(NEW.license_number, '')));
    NEW.document_path := btrim(COALESCE(NEW.document_path, ''));

    IF NEW.license_number = '' THEN
        RAISE EXCEPTION 'Nomor izin wajib diisi.';
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NOT v_is_system THEN
            IF NOT v_is_owner THEN
                RAISE EXCEPTION 'Hanya pemilik travel yang dapat mengajukan izin.';
            END IF;

            IF NEW.status <> 'pending'::public.license_status THEN
                RAISE EXCEPTION 'Pengajuan izin baru wajib berstatus pending.';
            END IF;

            IF NEW.verified_by IS NOT NULL OR NEW.verified_at IS NOT NULL THEN
                RAISE EXCEPTION 'Metadata verifikasi tidak boleh diisi saat pengajuan.';
            END IF;

            IF NEW.document_path = '' THEN
                RAISE EXCEPTION 'Dokumen izin wajib diunggah.';
            END IF;

            IF split_part(NEW.document_path, '/', 1) <> NEW.travel_id::TEXT THEN
                RAISE EXCEPTION 'Path dokumen izin harus berada di folder travel.';
            END IF;
        END IF;

        IF NEW.expires_at IS NULL OR NEW.expires_at <= CURRENT_DATE THEN
            RAISE EXCEPTION 'Tanggal kedaluwarsa izin harus setelah hari ini.';
        END IF;

        IF NEW.issued_at IS NOT NULL AND NEW.expires_at <= NEW.issued_at THEN
            RAISE EXCEPTION 'Tanggal kedaluwarsa harus setelah tanggal terbit.';
        END IF;

        IF NOT v_is_system THEN
            NEW.status := 'pending'::public.license_status;
            NEW.verified_by := NULL;
            NEW.verified_at := NULL;
            NEW.rejection_reason := NULL;
        END IF;

        RETURN NEW;
    END IF;

    -- UPDATE
    IF NEW.travel_id IS DISTINCT FROM OLD.travel_id
       OR NEW.license_type IS DISTINCT FROM OLD.license_type THEN
        RAISE EXCEPTION 'Travel dan jenis izin tidak dapat diubah.';
    END IF;

    IF NEW.expires_at IS NULL
       OR (NEW.issued_at IS NOT NULL AND NEW.expires_at <= NEW.issued_at) THEN
        RAISE EXCEPTION 'Tanggal izin tidak valid.';
    END IF;

    IF NEW.status IS DISTINCT FROM OLD.status THEN
        IF NOT v_is_verifier THEN
            RAISE EXCEPTION 'Hanya verifikator Kemenhaj/Kemenag yang dapat mengubah status izin.';
        END IF;

        IF NEW.status IN (
            'verified'::public.license_status,
            'rejected'::public.license_status,
            'suspended'::public.license_status
        ) THEN
            NEW.verified_by := auth.uid();
            NEW.verified_at := pg_catalog.now();

            IF NEW.status = 'verified'::public.license_status
               AND NEW.expires_at < CURRENT_DATE THEN
                RAISE EXCEPTION 'Izin yang sudah kedaluwarsa tidak dapat diverifikasi.';
            END IF;

            IF NEW.status IN (
                'rejected'::public.license_status,
                'suspended'::public.license_status
            ) AND NULLIF(btrim(COALESCE(NEW.rejection_reason, '')), '') IS NULL THEN
                RAISE EXCEPTION 'Alasan wajib diisi untuk izin yang ditolak atau ditangguhkan.';
            END IF;

            IF NEW.status = 'verified'::public.license_status THEN
                NEW.rejection_reason := NULL;
            END IF;
        ELSIF NEW.status = 'expired'::public.license_status THEN
            NEW.verified_by := COALESCE(OLD.verified_by, auth.uid());
            NEW.verified_at := COALESCE(OLD.verified_at, pg_catalog.now());
        ELSIF NEW.status = 'pending'::public.license_status THEN
            NEW.verified_by := NULL;
            NEW.verified_at := NULL;
            NEW.rejection_reason := NULL;
        ELSE
            RAISE EXCEPTION 'Transisi status izin tidak dikenali.';
        END IF;
    ELSE
        IF NOT v_is_system AND NOT v_is_verifier THEN
            IF NEW.verified_by IS DISTINCT FROM OLD.verified_by
               OR NEW.verified_at IS DISTINCT FROM OLD.verified_at
               OR NEW.rejection_reason IS DISTINCT FROM OLD.rejection_reason THEN
                RAISE EXCEPTION 'Metadata verifikasi izin tidak dapat diubah.';
            END IF;

            RAISE EXCEPTION 'Izin yang sudah diajukan tidak dapat diubah. Hapus dan ajukan ulang.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.validate_travel_license_submission() IS
    'Menjaga pengajuan izin tetap pending dan hanya verifikator yang dapat mengubah status.';

DROP TRIGGER IF EXISTS trg_validate_travel_license_submission ON public.travel_licenses;
CREATE TRIGGER trg_validate_travel_license_submission
    BEFORE INSERT OR UPDATE ON public.travel_licenses
    FOR EACH ROW EXECUTE FUNCTION public.validate_travel_license_submission();

REVOKE ALL ON FUNCTION public.validate_travel_license_submission()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. KEPUTUSAN VERIFIKATOR DISINKRONKAN KE IZIN & TRAVEL
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.review_travel_license()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_license public.travel_licenses%ROWTYPE;
    v_category public.package_category;
    v_notes TEXT;
    v_has_valid BOOLEAN;
BEGIN
    SELECT *
    INTO v_license
    FROM public.travel_licenses
    WHERE id = NEW.license_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Izin yang direview tidak ditemukan.';
    END IF;

    IF v_license.travel_id <> NEW.travel_id THEN
        RAISE EXCEPTION 'Izin tidak berasal dari travel yang direview.';
    END IF;

    IF auth.uid() IS NOT NULL THEN
        IF NOT public.is_kemenhaj_verifier() THEN
            RAISE EXCEPTION 'Hanya verifikator Kemenhaj/Kemenag yang dapat memberi keputusan.';
        END IF;

        IF NEW.verifier_profile_id <> auth.uid() THEN
            RAISE EXCEPTION 'Verifikator harus mencatat keputusan atas namanya sendiri.';
        END IF;
    END IF;

    v_notes := NULLIF(btrim(COALESCE(NEW.notes, '')), '');
    v_category := CASE v_license.license_type
        WHEN 'PPIU' THEN 'umrah'::public.package_category
        WHEN 'PIHK' THEN 'haji_khusus'::public.package_category
    END;

    IF NEW.decision IN (
        'rejected'::public.verification_decision,
        'suspended'::public.verification_decision
    ) AND v_notes IS NULL THEN
        RAISE EXCEPTION 'Alasan wajib diisi untuk keputusan ditolak atau ditangguhkan.';
    END IF;

    IF NEW.decision = 'approved'::public.verification_decision THEN
        -- Izin verified lama otomatis menjadi expired agar hanya ada satu izin aktif.
        UPDATE public.travel_licenses
        SET status = 'expired'::public.license_status,
            rejection_reason = 'Digantikan oleh izin yang lebih baru.'
        WHERE travel_id = v_license.travel_id
          AND license_type = v_license.license_type
          AND status = 'verified'::public.license_status
          AND id <> v_license.id;

        UPDATE public.travel_licenses
        SET status = 'verified'::public.license_status,
            verified_by = NEW.verifier_profile_id,
            verified_at = pg_catalog.now(),
            rejection_reason = NULL
        WHERE id = v_license.id;

        UPDATE public.travels
        SET verification_status = 'verified'::public.travel_verification_status,
            verified_by = NEW.verifier_profile_id,
            verified_at = pg_catalog.now(),
            rejection_reason = NULL
        WHERE id = v_license.travel_id
          AND verification_status <> 'suspended'::public.travel_verification_status;
    ELSIF NEW.decision = 'rejected'::public.verification_decision THEN
        UPDATE public.travel_licenses
        SET status = 'rejected'::public.license_status,
            verified_by = NEW.verifier_profile_id,
            verified_at = pg_catalog.now(),
            rejection_reason = v_notes
        WHERE id = v_license.id;

        SELECT public.travel_has_valid_license(v_license.travel_id, v_category)
        INTO v_has_valid;

        IF NOT v_has_valid THEN
            UPDATE public.travels
            SET verification_status = 'rejected'::public.travel_verification_status,
                verified_by = NEW.verifier_profile_id,
                verified_at = pg_catalog.now(),
                rejection_reason = v_notes
            WHERE id = v_license.travel_id
              AND verification_status <> 'suspended'::public.travel_verification_status;

            UPDATE public.packages
            SET is_published = FALSE
            WHERE travel_id = v_license.travel_id
              AND category = v_category;
        END IF;
    ELSIF NEW.decision = 'suspended'::public.verification_decision THEN
        UPDATE public.travel_licenses
        SET status = 'suspended'::public.license_status,
            verified_by = NEW.verifier_profile_id,
            verified_at = pg_catalog.now(),
            rejection_reason = v_notes
        WHERE id = v_license.id;

        UPDATE public.travels
        SET verification_status = 'suspended'::public.travel_verification_status,
            verified_by = COALESCE(verified_by, NEW.verifier_profile_id),
            verified_at = COALESCE(verified_at, pg_catalog.now()),
            rejection_reason = v_notes
        WHERE id = v_license.travel_id;

        UPDATE public.packages
        SET is_published = FALSE
        WHERE travel_id = v_license.travel_id
          AND category = v_category;
    ELSE
        RAISE EXCEPTION 'Keputusan verifikasi tidak dikenali.';
    END IF;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.review_travel_license() IS
    'Menerapkan keputusan verifikator ke izin, status travel, dan publikasi paket.';

DROP TRIGGER IF EXISTS trg_review_travel_license ON public.travel_verification_reviews;
CREATE TRIGGER trg_review_travel_license
    AFTER INSERT ON public.travel_verification_reviews
    FOR EACH ROW EXECUTE FUNCTION public.review_travel_license();

REVOKE ALL ON FUNCTION public.review_travel_license()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. STATUS VERIFIKASI TRAVEL: SIAPA BOLEH MENGUBAH APA
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.protect_travels_verification_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_is_system BOOLEAN;
    v_is_admin BOOLEAN;
    v_is_verifier BOOLEAN;
    v_is_owner BOOLEAN;
BEGIN
    v_is_system := (
        auth.role() = 'service_role'
        OR session_user = 'postgres'
    );

    IF v_is_system THEN
        RETURN NEW;
    END IF;

    v_is_admin := public.is_platform_admin();
    v_is_verifier := public.is_kemenhaj_verifier();
    v_is_owner := (NEW.owner_profile_id = auth.uid());

    IF TG_OP = 'INSERT' THEN
        IF NOT v_is_owner THEN
            RAISE EXCEPTION 'Hanya pengguna yang bersangkutan yang dapat mendaftarkan travel.';
        END IF;

        IF NEW.verification_status NOT IN (
            'draft'::public.travel_verification_status,
            'pending'::public.travel_verification_status
        ) THEN
            RAISE EXCEPTION 'Status awal travel hanya boleh draft atau pending.';
        END IF;

        NEW.verified_by := NULL;
        NEW.verified_at := NULL;
        NEW.rejection_reason := NULL;
        RETURN NEW;
    END IF;

    IF NEW.owner_profile_id IS DISTINCT FROM OLD.owner_profile_id THEN
        RAISE EXCEPTION 'Kepemilikan travel tidak dapat dipindahtangankan.';
    END IF;

    IF NEW.verification_status IS NOT DISTINCT FROM OLD.verification_status THEN
        IF NEW.verified_by IS DISTINCT FROM OLD.verified_by
           OR NEW.verified_at IS DISTINCT FROM OLD.verified_at
           OR NEW.rejection_reason IS DISTINCT FROM OLD.rejection_reason THEN
            IF NOT (v_is_verifier OR v_is_admin) THEN
                RAISE EXCEPTION 'Metadata verifikasi travel tidak dapat diubah.';
            END IF;
        END IF;

        RETURN NEW;
    END IF;

    IF v_is_verifier THEN
        IF NEW.verification_status = 'verified'::public.travel_verification_status THEN
            IF NOT EXISTS (
                SELECT 1
                FROM public.travel_licenses AS l
                WHERE l.travel_id = NEW.id
                  AND l.status = 'verified'::public.license_status
                  AND l.expires_at >= CURRENT_DATE
            ) THEN
                RAISE EXCEPTION 'Travel belum memiliki izin verified yang valid.';
            END IF;

            NEW.verified_by := auth.uid();
            NEW.verified_at := pg_catalog.now();
            NEW.rejection_reason := NULL;
        ELSIF NEW.verification_status = 'rejected'::public.travel_verification_status THEN
            IF NULLIF(btrim(COALESCE(NEW.rejection_reason, '')), '') IS NULL THEN
                RAISE EXCEPTION 'Alasan penolakan travel wajib diisi.';
            END IF;

            NEW.verified_by := auth.uid();
            NEW.verified_at := pg_catalog.now();
        ELSIF NEW.verification_status = 'suspended'::public.travel_verification_status THEN
            IF NULLIF(btrim(COALESCE(NEW.rejection_reason, '')), '') IS NULL THEN
                RAISE EXCEPTION 'Alasan penangguhan travel wajib diisi.';
            END IF;

            NEW.verified_by := COALESCE(OLD.verified_by, auth.uid());
            NEW.verified_at := COALESCE(OLD.verified_at, pg_catalog.now());
        ELSE
            RAISE EXCEPTION 'Verifikator hanya dapat menetapkan verified, rejected, atau suspended.';
        END IF;

        RETURN NEW;
    END IF;

    IF v_is_admin THEN
        IF NEW.verification_status = 'suspended'::public.travel_verification_status THEN
            IF NULLIF(btrim(COALESCE(NEW.rejection_reason, '')), '') IS NULL THEN
                RAISE EXCEPTION 'Alasan penangguhan travel wajib diisi.';
            END IF;

            NEW.verified_by := OLD.verified_by;
            NEW.verified_at := OLD.verified_at;
            RETURN NEW;
        END IF;

        RAISE EXCEPTION 'Platform Admin tidak dapat menetapkan status verified atau rejected.';
    END IF;

    IF v_is_owner THEN
        IF NOT (
            OLD.verification_status IN (
                'draft'::public.travel_verification_status,
                'rejected'::public.travel_verification_status
            )
            AND NEW.verification_status = 'pending'::public.travel_verification_status
        ) THEN
            RAISE EXCEPTION 'Travel hanya dapat mengajukan status pending dari draft atau rejected.';
        END IF;

        NEW.verified_by := NULL;
        NEW.verified_at := NULL;
        NEW.rejection_reason := NULL;
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'Akses ditolak: status verifikasi travel tidak dapat diubah.';
END;
$$;

COMMENT ON FUNCTION public.protect_travels_verification_update() IS
    'Hanya verifikator yang dapat memberi verified/rejected; admin hanya suspended.';

-- Trigger existing tetap dipakai; function body sudah diganti di atas.

-- ---------------------------------------------------------------------------
-- 6. VALIDASI PUBLIKASI PAKET
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.validate_package_publication()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_travel_status public.travel_verification_status;
BEGIN
    IF NEW.is_published IS NOT TRUE
       OR NEW.moderation_status <> 'approved'::public.package_moderation_status THEN
        RETURN NEW;
    END IF;

    IF NEW.slug IS NULL OR btrim(NEW.slug) = '' THEN
        RAISE EXCEPTION 'Paket publik wajib memiliki slug.';
    END IF;

    IF NEW.quota IS NULL OR NEW.quota < 1 THEN
        RAISE EXCEPTION 'Paket publik wajib memiliki kuota minimal 1.';
    END IF;

    IF NEW.departure_date IS NULL OR NEW.departure_date < CURRENT_DATE THEN
        RAISE EXCEPTION 'Tanggal keberangkatan paket publik tidak boleh di masa lalu.';
    END IF;

    SELECT verification_status
    INTO v_travel_status
    FROM public.travels
    WHERE id = NEW.travel_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Travel paket tidak ditemukan.';
    END IF;

    IF v_travel_status = 'suspended'::public.travel_verification_status THEN
        RAISE EXCEPTION 'Travel sedang ditangguhkan sehingga paket tidak dapat dipublikasikan.';
    END IF;

    IF v_travel_status <> 'verified'::public.travel_verification_status THEN
        RAISE EXCEPTION 'Travel belum terverifikasi sehingga paket tidak dapat dipublikasikan.';
    END IF;

    IF NOT public.travel_has_valid_license(NEW.travel_id, NEW.category) THEN
        RAISE EXCEPTION
            'Paket % wajib memiliki izin % yang verified dan belum kedaluwarsa.',
            NEW.category,
            CASE NEW.category
                WHEN 'umrah' THEN 'PPIU'
                WHEN 'haji_khusus' THEN 'PIHK'
                ELSE 'yang sesuai'
            END;
    END IF;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.validate_package_publication() IS
    'Menolak publikasi paket tanpa travel verified dan izin PPIU/PIHK yang valid.';

DROP TRIGGER IF EXISTS trg_validate_package_publication ON public.packages;
CREATE TRIGGER trg_validate_package_publication
    BEFORE INSERT OR UPDATE ON public.packages
    FOR EACH ROW EXECUTE FUNCTION public.validate_package_publication();

REVOKE ALL ON FUNCTION public.validate_package_publication()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 7. CATATAN OPERASIONAL
-- ---------------------------------------------------------------------------
-- - Verifikator membuat baris travel_verification_reviews; trigger di atas
--   yang mengubah izin, status travel, dan mencabut publikasi paket terkait.
-- - Publikasi paket tetap memerlukan moderation_status = 'approved'.
-- - Pemeriksaan izin juga dilakukan ulang oleh RPC publik pada Fase 11,
--   sehingga paket yang izinnya kedaluwarsa tidak tampil di katalog.
