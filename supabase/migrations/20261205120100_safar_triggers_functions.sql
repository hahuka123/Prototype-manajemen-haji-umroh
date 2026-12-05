-- ============================================================================
-- SAFAR MULTI-TENANT MIGRATION 2/4: TRIGGERS, SECURITY GUARDS, NOTIFICATIONS
-- File: supabase/migrations/20261205120100_safar_triggers_functions.sql
-- ============================================================================

-- 1. TIMESTAMP TRIGGER
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

DO $$ BEGIN
    DROP TRIGGER IF EXISTS trg_profiles_updated_at ON public.profiles;
    CREATE TRIGGER trg_profiles_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trg_travels_updated_at ON public.travels;
    CREATE TRIGGER trg_travels_updated_at BEFORE UPDATE ON public.travels FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trg_packages_updated_at ON public.packages;
    CREATE TRIGGER trg_packages_updated_at BEFORE UPDATE ON public.packages FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trg_schedules_updated_at ON public.schedules;
    CREATE TRIGGER trg_schedules_updated_at BEFORE UPDATE ON public.schedules FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trg_jamaah_updated_at ON public.jamaah;
    CREATE TRIGGER trg_jamaah_updated_at BEFORE UPDATE ON public.jamaah FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trg_documents_updated_at ON public.documents;
    CREATE TRIGGER trg_documents_updated_at BEFORE UPDATE ON public.documents FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trg_installment_terms_updated_at ON public.installment_terms;
    CREATE TRIGGER trg_installment_terms_updated_at BEFORE UPDATE ON public.installment_terms FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trg_payments_updated_at ON public.payments;
    CREATE TRIGGER trg_payments_updated_at BEFORE UPDATE ON public.payments FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trg_ml_models_updated_at ON public.ml_models;
    CREATE TRIGGER trg_ml_models_updated_at BEFORE UPDATE ON public.ml_models FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
END $$;

-- 2. AUTH SIGNUP TRIGGER (Selalu memaksa role = 'jamaah')
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    -- Seluruh registrasi publik wajib menghasilkan role 'jamaah'.
    -- Metadata role dari client diabaikan sepenuhnya untuk mencegah privilege escalation.
    INSERT INTO public.profiles (id, full_name, role, phone)
    VALUES (
        NEW.id,
        COALESCE(NEW.raw_user_meta_data->>'full_name', 'User Baru'),
        'jamaah'::public.user_role,
        NEW.raw_user_meta_data->>'phone'
    )
    ON CONFLICT (id) DO UPDATE SET
        full_name = EXCLUDED.full_name,
        phone = COALESCE(EXCLUDED.phone, public.profiles.phone);
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;

-- 3. HELPER OTORISASI MULTI-TENANT (SECURITY DEFINER, NON-RECURSIVE)
CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = auth.uid() AND role = 'platform_admin'
    );
END;
$$;

REVOKE ALL ON FUNCTION public.is_platform_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_platform_admin() TO authenticated;

CREATE OR REPLACE FUNCTION public.is_travel_owner(target_travel_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF target_travel_id IS NULL THEN
        RETURN FALSE;
    END IF;
    RETURN EXISTS (
        SELECT 1
        FROM public.travels t
        JOIN public.profiles p ON p.id = t.owner_profile_id
        WHERE t.id = target_travel_id
          AND t.owner_profile_id = auth.uid()
          AND p.role = 'travel'
    );
END;
$$;

REVOKE ALL ON FUNCTION public.is_travel_owner(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_travel_owner(UUID) TO authenticated;

-- 4. PROVISIONING ROLE TRAVEL TERPERCAYA (Hanya Platform Admin / Service Role / Postgres)
CREATE OR REPLACE FUNCTION public.provision_travel_role(target_profile_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF NOT (
        auth.role() = 'service_role'
        OR session_user = 'postgres'
        OR public.is_platform_admin()
    ) THEN
        RAISE EXCEPTION 'Akses ditolak: Hanya Platform Admin atau sistem tepercaya yang dapat memprovision role travel.';
    END IF;

    UPDATE public.profiles
    SET role = 'travel'::public.user_role
    WHERE id = target_profile_id
      AND role = 'jamaah'::public.user_role;

    RETURN FOUND;
END;
$$;

REVOKE ALL ON FUNCTION public.provision_travel_role(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.provision_travel_role(UUID) TO authenticated, service_role;

-- 5. PROTEKSI PERUBAHAN ROLE PROFIL (Kompatibel dengan Bootstrap Platform Admin)
CREATE OR REPLACE FUNCTION public.protect_profile_role_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF NEW.role IS DISTINCT FROM OLD.role THEN
        IF NOT (
            auth.role() = 'service_role'
            OR session_user = 'postgres'
            OR public.is_platform_admin()
        ) THEN
            RAISE EXCEPTION 'Akses ditolak: Role pengguna tidak dapat diubah sendiri oleh pengguna.';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.protect_profile_role_update() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_protect_profile_role_update ON public.profiles;
CREATE TRIGGER trg_protect_profile_role_update
    BEFORE UPDATE ON public.profiles
    FOR EACH ROW EXECUTE FUNCTION public.protect_profile_role_update();

-- 6. PROTEKSI VERIFIKASI & KEPEMILIKAN TRAVEL (INSERT & UPDATE)
CREATE OR REPLACE FUNCTION public.protect_travels_verification_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_is_privileged BOOLEAN;
    v_is_system_actor BOOLEAN;
BEGIN
    v_is_system_actor := (auth.role() = 'service_role' OR session_user = 'postgres');
    v_is_privileged := (v_is_system_actor OR public.is_platform_admin());

    IF NOT v_is_privileged THEN
        IF TG_OP = 'INSERT' THEN
            IF NEW.verification_status NOT IN ('draft', 'pending') THEN
                RAISE EXCEPTION 'Akses ditolak: Status awal Travel hanya boleh draft atau pending.';
            END IF;
            NEW.verified_by := NULL;
            NEW.verified_at := NULL;
            NEW.rejection_reason := NULL;
            RETURN NEW;
        END IF;

        IF NEW.owner_profile_id IS DISTINCT FROM OLD.owner_profile_id THEN
            RAISE EXCEPTION 'Akses ditolak: Kepemilikan Travel tidak dapat dipindahtangankan.';
        END IF;
        IF NEW.verified_by IS DISTINCT FROM OLD.verified_by OR NEW.verified_at IS DISTINCT FROM OLD.verified_at THEN
            RAISE EXCEPTION 'Akses ditolak: Metadata verifikasi hanya dapat diubah oleh Platform Admin.';
        END IF;
        IF NEW.rejection_reason IS DISTINCT FROM OLD.rejection_reason THEN
            RAISE EXCEPTION 'Akses ditolak: Alasan penolakan hanya dapat diubah oleh Platform Admin.';
        END IF;
        IF NEW.verification_status IS DISTINCT FROM OLD.verification_status THEN
            IF NOT (OLD.verification_status IN ('draft', 'rejected') AND NEW.verification_status = 'pending') THEN
                RAISE EXCEPTION 'Akses ditolak: Status verifikasi Travel hanya dapat diajukan menjadi pending.';
            END IF;
            NEW.verified_by := NULL;
            NEW.verified_at := NULL;
        END IF;
        RETURN NEW;
    END IF;

    -- Penetapan otoritatif metadata audit untuk Platform Admin (anti-spoofing dari client)
    IF TG_OP = 'INSERT' THEN
        IF NEW.verification_status = 'verified'::public.travel_verification_status THEN
            IF auth.uid() IS NOT NULL THEN
                NEW.verified_by := auth.uid();
            END IF;
            NEW.verified_at := COALESCE(NEW.verified_at, NOW());
            NEW.rejection_reason := NULL;
        ELSE
            NEW.verified_by := NULL;
            NEW.verified_at := NULL;
        END IF;
        RETURN NEW;
    END IF;

    IF NEW.verification_status IS DISTINCT FROM OLD.verification_status THEN
        IF NEW.verification_status = 'verified'::public.travel_verification_status THEN
            IF auth.uid() IS NOT NULL THEN
                NEW.verified_by := auth.uid();
            END IF;
            NEW.verified_at := NOW();
            NEW.rejection_reason := NULL;
        ELSIF NEW.verification_status IN ('draft', 'pending', 'rejected') THEN
            NEW.verified_by := NULL;
            NEW.verified_at := NULL;
        ELSIF NEW.verification_status = 'suspended'::public.travel_verification_status THEN
            NEW.verified_by := OLD.verified_by;
            NEW.verified_at := OLD.verified_at;
        END IF;
    ELSIF NOT v_is_system_actor THEN
        -- Mencegah manipulasi langsung verified_by / verified_at tanpa perubahan status
        NEW.verified_by := OLD.verified_by;
        NEW.verified_at := OLD.verified_at;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.protect_travels_verification_update() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_protect_travels_verification_update ON public.travels;
CREATE TRIGGER trg_protect_travels_verification_update
    BEFORE INSERT OR UPDATE ON public.travels
    FOR EACH ROW EXECUTE FUNCTION public.protect_travels_verification_update();

-- 7. PROTEKSI KEPEMILIKAN TENANT PAKET (INSERT & UPDATE)
CREATE OR REPLACE FUNCTION public.protect_package_travel_ownership()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_is_privileged BOOLEAN;
    v_has_jamaah BOOLEAN;
BEGIN
    v_is_privileged := (
        auth.role() = 'service_role'
        OR session_user = 'postgres'
        OR public.is_platform_admin()
    );

    IF TG_OP = 'INSERT' THEN
        IF NOT v_is_privileged THEN
            IF NEW.travel_id IS NULL OR NOT public.is_travel_owner(NEW.travel_id) THEN
                RAISE EXCEPTION 'Akses ditolak: Paket wajib memiliki travel_id milik Travel Anda sendiri.';
            END IF;
        END IF;
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' AND NEW.travel_id IS DISTINCT FROM OLD.travel_id THEN
        IF OLD.travel_id IS NULL THEN
            -- Pengisian travel_id dari NULL (backfill) hanya oleh aktor tepercaya
            IF NOT v_is_privileged THEN
                RAISE EXCEPTION 'Akses ditolak: Hanya Platform Admin yang dapat menetapkan tenant awal paket.';
            END IF;
        ELSE
            -- Paket yang sudah memiliki jamaah tidak boleh dipindahkan ke Travel lain
            SELECT EXISTS (SELECT 1 FROM public.jamaah WHERE package_id = OLD.id) INTO v_has_jamaah;
            IF v_has_jamaah THEN
                RAISE EXCEPTION 'Kepemilikan paket tidak dapat dipindahkan karena sudah memiliki jamaah terdaftar.';
            END IF;
            IF NOT v_is_privileged THEN
                RAISE EXCEPTION 'Akses ditolak: Travel tidak dapat memindahkan kepemilikan paket.';
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.protect_package_travel_ownership() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_protect_package_travel_ownership ON public.packages;
CREATE TRIGGER trg_protect_package_travel_ownership
    BEFORE INSERT OR UPDATE ON public.packages
    FOR EACH ROW EXECUTE FUNCTION public.protect_package_travel_ownership();

-- 7B. PROTEKSI PENGHAPUSAN PAKET & TERMIN CICILAN
CREATE OR REPLACE FUNCTION public.protect_package_delete()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM public.jamaah WHERE package_id = OLD.id) THEN
        RAISE EXCEPTION 'Paket tidak dapat dihapus karena masih memiliki jamaah terdaftar.';
    END IF;
    RETURN OLD;
END;
$$;

REVOKE ALL ON FUNCTION public.protect_package_delete() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_protect_package_delete ON public.packages;
CREATE TRIGGER trg_protect_package_delete
    BEFORE DELETE ON public.packages
    FOR EACH ROW EXECUTE FUNCTION public.protect_package_delete();

CREATE OR REPLACE FUNCTION public.protect_installment_term_delete()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM public.payments WHERE installment_term_id = OLD.id) THEN
        RAISE EXCEPTION 'Termin cicilan tidak dapat dihapus karena sudah memiliki riwayat pembayaran.';
    END IF;
    RETURN OLD;
END;
$$;

REVOKE ALL ON FUNCTION public.protect_installment_term_delete() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_protect_installment_term_delete ON public.installment_terms;
CREATE TRIGGER trg_protect_installment_term_delete
    BEFORE DELETE ON public.installment_terms
    FOR EACH ROW EXECUTE FUNCTION public.protect_installment_term_delete();

-- 8. SINKRONISASI JAMAAH.TRAVEL_ID & PROTEKSI TENANT + STATUS JAMAAH
CREATE OR REPLACE FUNCTION public.sync_jamaah_and_protect_tenant()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_is_privileged BOOLEAN;
    v_is_owner_travel BOOLEAN;
    v_pkg_travel_id UUID;
    v_pkg_published BOOLEAN;
    v_travel_status public.travel_verification_status;
BEGIN
    v_is_privileged := (
        auth.role() = 'service_role'
        OR session_user = 'postgres'
        OR public.is_platform_admin()
    );

    v_is_owner_travel := CASE
        WHEN TG_OP = 'UPDATE' THEN public.is_travel_owner(OLD.travel_id)
        ELSE public.is_travel_owner(NEW.travel_id)
    END;

    -- Validasi UPDATE: proteksi status, profile_id, dan perubahan package_id
    IF TG_OP = 'UPDATE' THEN
        IF NEW.status IS DISTINCT FROM OLD.status AND NOT (v_is_privileged OR v_is_owner_travel) THEN
            RAISE EXCEPTION 'Akses ditolak: Hanya Travel pengelola atau Platform Admin yang berhak mengubah status jamaah.';
        END IF;

        IF NEW.profile_id IS DISTINCT FROM OLD.profile_id AND NOT v_is_privileged THEN
            RAISE EXCEPTION 'Akses ditolak: Relasi profil akun jamaah tidak dapat dipindahtangankan.';
        END IF;

        IF NEW.package_id IS DISTINCT FROM OLD.package_id AND NOT v_is_privileged THEN
            -- Jamaah tidak dapat berpindah paket/tenant sendiri setelah memilih paket
            IF NOT v_is_owner_travel AND OLD.package_id IS NOT NULL THEN
                RAISE EXCEPTION 'Akses ditolak: Jamaah tidak dapat mengubah paket setelah terdaftar.';
            END IF;
            -- Travel tidak dapat mengosongkan package_id jamaah yang sudah terdaftar
            IF v_is_owner_travel AND OLD.package_id IS NOT NULL AND NEW.package_id IS NULL THEN
                RAISE EXCEPTION 'Akses ditolak: Paket jamaah terdaftar tidak dapat dikosongkan.';
            END IF;
        END IF;
    END IF;

    -- Sinkronisasi travel_id berdasarkan package_id
    IF NEW.package_id IS NULL THEN
        NEW.travel_id := NULL;
        RETURN NEW;
    END IF;

    SELECT p.travel_id, p.is_published, t.verification_status
    INTO v_pkg_travel_id, v_pkg_published, v_travel_status
    FROM public.packages p
    LEFT JOIN public.travels t ON t.id = p.travel_id
    WHERE p.id = NEW.package_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Paket perjalanan tidak ditemukan.';
    END IF;

    IF v_pkg_travel_id IS NULL THEN
        RAISE EXCEPTION 'Paket perjalanan belum terhubung ke Travel yang sah.';
    END IF;

    -- Travel hanya boleh memindahkan jamaah ke paket di dalam tenant yang sama
    IF TG_OP = 'UPDATE' AND v_is_owner_travel AND NOT v_is_privileged THEN
        IF OLD.travel_id IS NOT NULL AND v_pkg_travel_id IS DISTINCT FROM OLD.travel_id THEN
            RAISE EXCEPTION 'Akses ditolak: Tidak dapat memindahkan jamaah ke paket milik Travel lain.';
        END IF;
    END IF;

    -- Pemilihan paket oleh Jamaah wajib memvalidasi paket published & Travel verified
    IF NOT v_is_privileged AND NOT public.is_travel_owner(v_pkg_travel_id) THEN
        IF NOT COALESCE(v_pkg_published, FALSE) OR v_travel_status IS DISTINCT FROM 'verified'::public.travel_verification_status THEN
            RAISE EXCEPTION 'Paket tidak tersedia untuk pendaftaran publik (belum dipublikasikan atau Travel belum terverifikasi).';
        END IF;
    END IF;

    NEW.travel_id := v_pkg_travel_id;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.sync_jamaah_and_protect_tenant() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_protect_jamaah_status_update ON public.jamaah;
DROP TRIGGER IF EXISTS trg_sync_jamaah_and_protect_tenant ON public.jamaah;
CREATE TRIGGER trg_sync_jamaah_and_protect_tenant
    BEFORE INSERT OR UPDATE ON public.jamaah
    FOR EACH ROW EXECUTE FUNCTION public.sync_jamaah_and_protect_tenant();

-- 9. PROTEKSI VERIFIKASI DOKUMEN (Mencegah Jamaah memverifikasi dokumen sendiri)
CREATE OR REPLACE FUNCTION public.protect_document_verification_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_travel_id UUID;
    v_is_privileged BOOLEAN;
    v_is_owner_travel BOOLEAN;
BEGIN
    SELECT travel_id INTO v_travel_id FROM public.jamaah WHERE id = NEW.jamaah_id;

    v_is_privileged := (
        auth.role() = 'service_role'
        OR session_user = 'postgres'
        OR public.is_platform_admin()
    );
    v_is_owner_travel := public.is_travel_owner(v_travel_id);

    IF NOT (v_is_privileged OR v_is_owner_travel) THEN
        IF TG_OP = 'INSERT' THEN
            IF NEW.status NOT IN ('Belum Ada', 'Menunggu Verifikasi') THEN
                RAISE EXCEPTION 'Akses ditolak: Status awal dokumen tidak boleh langsung terverifikasi.';
            END IF;
            NEW.verified_at := NULL;
            NEW.notes := NULL;
        ELSIF TG_OP = 'UPDATE' THEN
            IF NEW.jamaah_id IS DISTINCT FROM OLD.jamaah_id OR NEW.document_type IS DISTINCT FROM OLD.document_type THEN
                RAISE EXCEPTION 'Akses ditolak: Identitas dokumen tidak dapat diubah.';
            END IF;
            IF NEW.status NOT IN ('Belum Ada', 'Menunggu Verifikasi') THEN
                RAISE EXCEPTION 'Akses ditolak: Hanya Travel pengelola yang berhak memverifikasi atau menolak dokumen.';
            END IF;
            NEW.verified_at := OLD.verified_at;
            NEW.notes := OLD.notes;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.protect_document_verification_update() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_protect_document_verification_update ON public.documents;
CREATE TRIGGER trg_protect_document_verification_update
    BEFORE INSERT OR UPDATE ON public.documents
    FOR EACH ROW EXECUTE FUNCTION public.protect_document_verification_update();

-- 10. INTEGRITAS PEMBAYARAN PENUH & TERMIN CICILAN
CREATE OR REPLACE FUNCTION public.validate_payment_term_integrity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_package_id pg_catalog.UUID;
    v_package_price pg_catalog.NUMERIC(15, 2);
    v_pkg_verified pg_catalog.NUMERIC(15, 2) := 0;
    v_pkg_pending pg_catalog.NUMERIC(15, 2) := 0;
    v_sisa_tagihan pg_catalog.NUMERIC(15, 2) := 0;
    v_term_jamaah_id pg_catalog.UUID;
    v_target_amount pg_catalog.NUMERIC(15, 2);
    v_existing_verified pg_catalog.NUMERIC(15, 2) := 0;
    v_existing_pending pg_catalog.NUMERIC(15, 2) := 0;
    v_available_quota pg_catalog.NUMERIC(15, 2) := 0;
BEGIN
    -- Cegah pemindahan jamaah_id dan penghapusan relasi termin saat UPDATE
    IF TG_OP = 'UPDATE' THEN
        IF NEW.jamaah_id IS DISTINCT FROM OLD.jamaah_id THEN
            RAISE EXCEPTION 'Identitas jamaah pada transaksi pembayaran tidak dapat dipindahkan.';
        END IF;
        IF OLD.installment_term_id IS NOT NULL AND NEW.installment_term_id IS NULL THEN
            RAISE EXCEPTION 'Relasi termin cicilan pada transaksi pembayaran tidak dapat dihapus.';
        END IF;
    END IF;

    IF NEW.amount IS NULL OR NEW.amount <= 0 THEN
        RAISE EXCEPTION 'Nominal pembayaran tidak valid: Nilai harus lebih besar dari Rp 0.';
    END IF;

    IF NEW.status IS NULL OR NEW.status NOT IN ('pending', 'verified', 'rejected') THEN
        RAISE EXCEPTION 'Status pembayaran tidak valid.';
    END IF;

    -- Validasi konsistensi relasi termin & jenis pembayaran (termasuk untuk status rejected)
    IF NEW.payment_type = 'full' AND NEW.installment_term_id IS NOT NULL THEN
        RAISE EXCEPTION 'Pembayaran penuh (full) tidak boleh dialokasikan ke termin cicilan tertentu.';
    END IF;

    IF NEW.installment_term_id IS NOT NULL THEN
        SELECT t.jamaah_id, t.amount
        INTO v_term_jamaah_id, v_target_amount
        FROM public.installment_terms t
        WHERE t.id = NEW.installment_term_id
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Termin cicilan tidak ditemukan (ID: %).', NEW.installment_term_id;
        END IF;

        IF v_target_amount IS NULL OR v_target_amount <= 0 THEN
            RAISE EXCEPTION 'Target nominal termin tidak valid.';
        END IF;

        IF NEW.jamaah_id IS NULL OR NEW.jamaah_id IS DISTINCT FROM v_term_jamaah_id THEN
            RAISE EXCEPTION 'Akses ditolak: Termin cicilan tidak sesuai dengan identitas jamaah.';
        END IF;
    END IF;

    -- Transaksi rejected tidak memengaruhi akumulasi tagihan atau kuota termin
    IF NEW.status = 'rejected' THEN
        RETURN NEW;
    END IF;

    -- Kunci baris jamaah & ambil harga paket terkait
    SELECT j.package_id, p.price
    INTO v_package_id, v_package_price
    FROM public.jamaah j
    LEFT JOIN public.packages p ON p.id = j.package_id
    WHERE j.id = NEW.jamaah_id
    FOR UPDATE OF j;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Data jamaah tidak ditemukan.';
    END IF;

    IF v_package_id IS NOT NULL AND v_package_price IS NOT NULL THEN
        SELECT
            COALESCE(pg_catalog.SUM(p.amount) FILTER (WHERE p.status = 'verified'), 0),
            COALESCE(pg_catalog.SUM(p.amount) FILTER (WHERE p.status = 'pending'), 0)
        INTO v_pkg_verified, v_pkg_pending
        FROM public.payments p
        WHERE p.jamaah_id = NEW.jamaah_id
          AND (TG_OP = 'INSERT' OR p.id != NEW.id);

        v_sisa_tagihan := GREATEST(0, v_package_price - v_pkg_verified);
    END IF;

    -- Validasi khusus pembayaran penuh (full)
    IF NEW.payment_type = 'full' THEN
        IF NEW.installment_term_id IS NOT NULL THEN
            RAISE EXCEPTION 'Pembayaran penuh (full) tidak boleh dialokasikan ke termin cicilan tertentu.';
        END IF;

        IF v_package_id IS NULL OR v_package_price IS NULL THEN
            RAISE EXCEPTION 'Jamaah belum memiliki paket perjalanan yang sah untuk pembayaran penuh.';
        END IF;

        IF v_sisa_tagihan <= 0 THEN
            RAISE EXCEPTION 'Tagihan paket sudah lunas. Pembayaran penuh ganda tidak diizinkan.';
        END IF;

        IF (v_pkg_verified + v_pkg_pending + NEW.amount) > v_package_price THEN
            RAISE EXCEPTION 'Total pembayaran melebihi harga paket. Sisa tagihan: Rp %.',
                pg_catalog.to_char(v_sisa_tagihan, 'FM999,999,999,999');
        END IF;

        IF NEW.amount IS DISTINCT FROM v_sisa_tagihan THEN
            RAISE EXCEPTION 'Nominal pembayaran penuh harus sesuai sisa tagihan paket sebesar Rp %.',
                pg_catalog.to_char(v_sisa_tagihan, 'FM999,999,999,999');
        END IF;

        RETURN NEW;
    END IF;

    -- Validasi batas atas paket untuk pembayaran cicilan (installment)
    IF v_package_id IS NOT NULL AND v_package_price IS NOT NULL THEN
        IF (v_pkg_verified + v_pkg_pending + NEW.amount) > v_package_price THEN
            RAISE EXCEPTION 'Total pembayaran cicilan melebihi harga paket. Sisa kuota tagihan: Rp %.',
                pg_catalog.to_char(GREATEST(0, v_package_price - (v_pkg_verified + v_pkg_pending)), 'FM999,999,999,999');
        END IF;
    END IF;

    IF NEW.installment_term_id IS NULL THEN
        RETURN NEW;
    END IF;

    SELECT
        COALESCE(pg_catalog.SUM(p.amount) FILTER (WHERE p.status = 'verified'), 0),
        COALESCE(pg_catalog.SUM(p.amount) FILTER (WHERE p.status = 'pending'), 0)
    INTO v_existing_verified, v_existing_pending
    FROM public.payments p
    WHERE p.installment_term_id = NEW.installment_term_id
      AND (TG_OP = 'INSERT' OR p.id != NEW.id);

    IF (v_existing_verified + v_existing_pending + NEW.amount) > v_target_amount THEN
        v_available_quota := GREATEST(0, v_target_amount - (v_existing_verified + v_existing_pending));
        RAISE EXCEPTION 'Pembayaran melebihi target termin. Sisa kuota tersedia: Rp %.',
            pg_catalog.to_char(v_available_quota, 'FM999,999,999,999');
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.validate_payment_term_integrity() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_validate_payment_term_integrity ON public.payments;
CREATE TRIGGER trg_validate_payment_term_integrity
    BEFORE INSERT OR UPDATE ON public.payments
    FOR EACH ROW EXECUTE FUNCTION public.validate_payment_term_integrity();

-- 11. NOTIFIKASI SCOPED PER TRAVEL (Pembayaran, Dokumen, Read RPC, & Reminder Cicilan)
CREATE OR REPLACE FUNCTION public.mark_notification_as_read(target_notification_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    affected_rows INT;
BEGIN
    UPDATE public.notifications
    SET is_read = TRUE, read_at = NOW()
    WHERE id = target_notification_id
      AND profile_id = auth.uid()
      AND is_read = FALSE;
    GET DIAGNOSTICS affected_rows = ROW_COUNT;
    RETURN affected_rows > 0;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_notification_as_read(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_notification_as_read(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.mark_all_notifications_as_read()
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    affected_rows INT;
BEGIN
    UPDATE public.notifications
    SET is_read = TRUE, read_at = NOW()
    WHERE profile_id = auth.uid()
      AND is_read = FALSE;
    GET DIAGNOSTICS affected_rows = ROW_COUNT;
    RETURN affected_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_all_notifications_as_read() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_all_notifications_as_read() TO authenticated;

CREATE OR REPLACE FUNCTION public.trg_handle_payment_notification()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_profile_id UUID;
    v_travel_owner_id UUID;
    v_jamaah_name TEXT;
    v_dedup_key VARCHAR(150);
    v_title VARCHAR(200);
    v_message TEXT;
    v_type VARCHAR(50);
    v_nominal_formatted TEXT;
BEGIN
    SELECT j.profile_id, t.owner_profile_id, COALESCE(p.full_name, 'Jamaah')
    INTO v_profile_id, v_travel_owner_id, v_jamaah_name
    FROM public.jamaah j
    LEFT JOIN public.profiles p ON p.id = j.profile_id
    LEFT JOIN public.travels t ON t.id = j.travel_id
    WHERE j.id = NEW.jamaah_id;

    v_nominal_formatted := 'Rp ' || to_char(NEW.amount, 'FM999,999,999,999');

    IF TG_OP = 'INSERT' AND NEW.payment_method = 'transfer' AND NEW.status = 'pending' THEN
        IF v_profile_id IS NOT NULL THEN
            INSERT INTO public.notifications (
                profile_id, jamaah_id, type, title, message, related_payment_id, related_term_id, dedup_key
            ) VALUES (
                v_profile_id, NEW.jamaah_id, 'payment_submitted', 'Konfirmasi Transfer Terkirim',
                'Pengajuan pembayaran transfer sebesar ' || v_nominal_formatted || ' sedang menunggu verifikasi Travel.',
                NEW.id, NEW.installment_term_id, 'pay_submitted_' || NEW.id::text
            ) ON CONFLICT (dedup_key) DO NOTHING;
        END IF;

        IF v_travel_owner_id IS NOT NULL THEN
            INSERT INTO public.notifications (
                profile_id, jamaah_id, type, title, message, related_payment_id, related_term_id, dedup_key
            ) VALUES (
                v_travel_owner_id, NEW.jamaah_id, 'admin_new_payment', 'Pembayaran Transfer Masuk',
                'Jamaah ' || v_jamaah_name || ' mengajukan transfer sebesar ' || v_nominal_formatted || '. Harap verifikasi bukti transaksi.',
                NEW.id, NEW.installment_term_id, 'admin_pay_' || NEW.id::text || '_' || v_travel_owner_id::text
            ) ON CONFLICT (dedup_key) DO NOTHING;
        END IF;
        RETURN NEW;
    ELSIF TG_OP = 'INSERT' AND NEW.payment_method = 'cash' AND NEW.status = 'verified' THEN
        v_type := 'payment_cash';
        v_dedup_key := 'pay_cash_' || NEW.id::text;
        v_title := 'Pembayaran Tunai Diterima';
        v_message := 'Pembayaran tunai sebesar ' || v_nominal_formatted || ' telah sah dicatat dan mengurangi tagihan Anda.';
    ELSIF TG_OP = 'UPDATE' AND OLD.status = 'pending' AND NEW.status = 'verified' THEN
        v_type := 'payment_verified';
        v_dedup_key := 'pay_verified_' || NEW.id::text;
        v_title := 'Pembayaran Terverifikasi';
        v_message := 'Alhamdulillah, transfer pembayaran Anda sebesar ' || v_nominal_formatted || ' telah diverifikasi sah.';
    ELSIF TG_OP = 'UPDATE' AND OLD.status = 'pending' AND NEW.status = 'rejected' THEN
        v_type := 'payment_rejected';
        v_dedup_key := 'pay_rejected_' || NEW.id::text;
        v_title := 'Pembayaran Ditolak';
        v_message := 'Pengajuan pembayaran sebesar ' || v_nominal_formatted || ' ditolak. Alasan: ' || COALESCE(NEW.rejection_reason, 'Bukti transfer tidak valid.');
    ELSE
        RETURN NEW;
    END IF;

    IF v_profile_id IS NOT NULL THEN
        INSERT INTO public.notifications (
            profile_id, jamaah_id, type, title, message, related_payment_id, related_term_id, dedup_key
        ) VALUES (
            v_profile_id, NEW.jamaah_id, v_type, v_title, v_message, NEW.id, NEW.installment_term_id, v_dedup_key
        ) ON CONFLICT (dedup_key) DO NOTHING;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_payments_notification ON public.payments;
CREATE TRIGGER trg_payments_notification
    AFTER INSERT OR UPDATE OF status ON public.payments
    FOR EACH ROW EXECUTE FUNCTION public.trg_handle_payment_notification();

REVOKE ALL ON FUNCTION public.trg_handle_payment_notification() FROM PUBLIC, anon, authenticated;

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

        IF NEW.status = 'Menunggu Verifikasi' AND v_travel_owner_id IS NOT NULL AND (
            TG_OP = 'INSERT' OR
            (TG_OP = 'UPDATE' AND (OLD.status IS DISTINCT FROM 'Menunggu Verifikasi' OR OLD.file_path IS DISTINCT FROM NEW.file_path))
        ) THEN
            INSERT INTO public.notifications (
                profile_id, jamaah_id, type, title, message, dedup_key
            ) VALUES (
                v_travel_owner_id, NEW.jamaah_id, 'admin_new_document', 'Berkas Dokumen Masuk',
                'Jamaah ' || v_jamaah_name || ' telah mengunggah berkas ' || v_doc_title || '. Harap lakukan verifikasi.',
                'admin_doc_' || NEW.id::text || '_' || v_travel_owner_id::text || '_' || v_timestamp_epoch
            ) ON CONFLICT (dedup_key) DO NOTHING;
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

DROP TRIGGER IF EXISTS trg_documents_notification ON public.documents;
CREATE TRIGGER trg_documents_notification
    AFTER INSERT OR UPDATE OF status, file_path ON public.documents
    FOR EACH ROW EXECUTE FUNCTION public.trg_handle_document_notification();

REVOKE ALL ON FUNCTION public.trg_handle_document_notification() FROM PUBLIC, anon, authenticated;

-- Pengingat termin cicilan scoped per Travel (atau global untuk platform_admin/service_role)
CREATE OR REPLACE FUNCTION public.process_installment_reminders(target_travel_id UUID DEFAULT NULL)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_today DATE;
    v_month_cycle VARCHAR(7);
    v_created_count INT := 0;
    v_evaluated_count INT := 0;
    v_effective_travel_id UUID;
    v_is_global BOOLEAN := FALSE;
    r RECORD;
    v_days_diff INT;
    v_type VARCHAR(50);
    v_title VARCHAR(200);
    v_message TEXT;
    v_dedup_key VARCHAR(150);
BEGIN
    IF auth.role() = 'service_role' OR (session_user = 'postgres' AND (auth.role() IS NULL OR auth.role() = '')) OR public.is_platform_admin() THEN
        v_is_global := (target_travel_id IS NULL);
        v_effective_travel_id := target_travel_id;
    ELSIF auth.role() = 'authenticated' THEN
        SELECT id INTO v_effective_travel_id FROM public.travels WHERE owner_profile_id = auth.uid();
        IF v_effective_travel_id IS NULL OR (target_travel_id IS NOT NULL AND target_travel_id IS DISTINCT FROM v_effective_travel_id) THEN
            RAISE EXCEPTION 'Akses ditolak: Hanya pemilik Travel terkait atau Platform Admin yang dapat memproses pengingat.';
        END IF;
    ELSE
        RAISE EXCEPTION 'Akses ditolak.';
    END IF;

    v_today := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE;
    v_month_cycle := to_char(v_today, 'YYYY-MM');

    FOR r IN (
        SELECT
            t.id AS term_id, t.term_number, t.title, t.amount AS target_amount, t.due_date,
            j.id AS jamaah_id, j.profile_id, j.travel_id,
            COALESCE(s.total_verified, 0) AS verified_amount,
            COALESCE(s.total_pending, 0) AS pending_amount
        FROM public.installment_terms t
        JOIN public.jamaah j ON t.jamaah_id = j.id
        LEFT JOIN (
            SELECT installment_term_id,
                COALESCE(SUM(amount) FILTER (WHERE status = 'verified'), 0) AS total_verified,
                COALESCE(SUM(amount) FILTER (WHERE status = 'pending'), 0) AS total_pending
            FROM public.payments
            WHERE installment_term_id IS NOT NULL
            GROUP BY installment_term_id
        ) s ON t.id = s.installment_term_id
        WHERE j.profile_id IS NOT NULL
          AND (v_is_global OR j.travel_id = v_effective_travel_id)
    ) LOOP
        v_evaluated_count := v_evaluated_count + 1;
        IF r.verified_amount >= r.target_amount OR r.pending_amount > 0 THEN
            CONTINUE;
        END IF;

        v_days_diff := r.due_date - v_today;
        IF v_days_diff = 7 THEN
            v_type := 'due_h7';
            v_dedup_key := 'rem_h7_' || r.term_id::text;
            v_title := 'Pengingat Jatuh Tempo H-7: ' || r.title;
        ELSIF v_days_diff = 1 THEN
            v_type := 'due_h1';
            v_dedup_key := 'rem_h1_' || r.term_id::text;
            v_title := 'Pengingat Jatuh Tempo Besok: ' || r.title;
        ELSIF v_days_diff < 0 THEN
            v_type := 'overdue';
            v_dedup_key := 'rem_overdue_' || r.term_id::text || '_' || v_month_cycle;
            v_title := 'Tagihan Terlambat: ' || r.title;
        ELSE
            CONTINUE;
        END IF;

        v_message := 'Termin ' || r.title || ' jatuh tempo pada ' || to_char(r.due_date, 'DD-MM-YYYY') || '.';

        INSERT INTO public.notifications (
            profile_id, jamaah_id, type, title, message, related_term_id, dedup_key
        ) VALUES (
            r.profile_id, r.jamaah_id, v_type, v_title, v_message, r.term_id, v_dedup_key
        ) ON CONFLICT (dedup_key) DO NOTHING;

        IF FOUND THEN
            v_created_count := v_created_count + 1;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('evaluated', v_evaluated_count, 'created', v_created_count);
END;
$$;

REVOKE ALL ON FUNCTION public.process_installment_reminders(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.process_installment_reminders(UUID) TO authenticated, service_role;
