-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 9: PROVISIONING ROLE & BOOTSTRAP AKUN OAUTH
-- File: supabase/migrations/20261212108000_marketplace_role_provisioning.sql
-- ============================================================================
-- Tujuan:
-- 1. Menyiapkan profil yang ramah Google OAuth: nama diambil dari metadata
--    `full_name` atau `name`, lalu fallback ke prefix email.
-- 2. Menyediakan RPC khusus Platform Admin untuk mengangkat akun Jamaah
--    menjadi verifikator Kemenhaj/Kemenag beserta nama institusinya.
-- 3. Menyediakan RPC untuk mencabut role verifikator.
--
-- Catatan:
-- - Registrasi publik (termasuk Google) selalu menjadi `jamaah`.
-- - Role `travel` dan `kemenhaj_verifier` tidak pernah berasal dari metadata
--   OAuth; hanya dapat diberikan lewat RPC Platform Admin.
-- - Verifikator tidak memiliki akses ke PII, order, dokumen, atau pembayaran.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. BOOTSTRAP PROFIL DARI AUTH (TERMASUK GOOGLE)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    INSERT INTO public.profiles (id, full_name, role, phone)
    VALUES (
        NEW.id,
        COALESCE(
            NULLIF(NEW.raw_user_meta_data->>'full_name', ''),
            NULLIF(NEW.raw_user_meta_data->>'name', ''),
            NULLIF(split_part(COALESCE(NEW.email, ''), '@', 1), ''),
            'User Baru'
        ),
        'jamaah'::public.user_role,
        NULLIF(NEW.raw_user_meta_data->>'phone', '')
    )
    ON CONFLICT (id) DO UPDATE SET
        full_name = COALESCE(
            NULLIF(EXCLUDED.full_name, ''),
            public.profiles.full_name
        ),
        phone = COALESCE(EXCLUDED.phone, public.profiles.phone);

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.handle_new_user() IS
    'Membuat profil jamaah dari auth.users. Metadata role dari client/OAuth diabaikan.';

REVOKE ALL ON FUNCTION public.handle_new_user()
    FROM PUBLIC, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2. RPC PLATFORM ADMIN: ANGKAT VERIFIKATOR
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_grant_verifier_role(
    target_user_id UUID,
    target_institution_name TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_institution TEXT;
BEGIN
    IF public.is_platform_admin() IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION 'Akses ditolak: hanya Platform Admin yang dapat mengangkat verifikator.';
    END IF;

    v_institution := NULLIF(btrim(COALESCE(target_institution_name, '')), '');

    IF v_institution IS NULL THEN
        RAISE EXCEPTION 'Nama institusi verifikator wajib diisi.';
    END IF;

    IF char_length(v_institution) > 150 THEN
        RAISE EXCEPTION 'Nama institusi verifikator maksimal 150 karakter.';
    END IF;

    UPDATE public.profiles
    SET role = 'kemenhaj_verifier'::public.user_role,
        institution_name = v_institution
    WHERE id = target_user_id
      AND role = 'jamaah'::public.user_role;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Akun target tidak ditemukan atau bukan Jamaah. Cabut role lama terlebih dahulu.';
    END IF;
END;
$$;

COMMENT ON FUNCTION public.admin_grant_verifier_role(UUID, TEXT) IS
    'Mengangkat akun Jamaah menjadi verifikator Kemenhaj/Kemenag. Hanya Platform Admin.';

REVOKE ALL ON FUNCTION public.admin_grant_verifier_role(UUID, TEXT)
    FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_grant_verifier_role(UUID, TEXT)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 3. RPC PLATFORM ADMIN: CABUT VERIFIKATOR
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_revoke_verifier_role(target_user_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF public.is_platform_admin() IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION 'Akses ditolak: hanya Platform Admin yang dapat mencabut verifikator.';
    END IF;

    UPDATE public.profiles
    SET role = 'jamaah'::public.user_role,
        institution_name = NULL
    WHERE id = target_user_id
      AND role = 'kemenhaj_verifier'::public.user_role;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Akun target bukan verifikator.';
    END IF;
END;
$$;

COMMENT ON FUNCTION public.admin_revoke_verifier_role(UUID) IS
    'Mengembalikan akun verifikator menjadi Jamaah. Riwayat keputusan tetap tersimpan.';

REVOKE ALL ON FUNCTION public.admin_revoke_verifier_role(UUID)
    FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_revoke_verifier_role(UUID)
    TO authenticated;

-- ---------------------------------------------------------------------------
-- 4. PROFIL: HANYA PLATFORM ADMIN YANG DAPAT MELIHAT SEMUA AKUN
-- ---------------------------------------------------------------------------
-- Policy profil untuk admin dan pengguna sendiri sudah dibuat pada migration
-- core. Tidak ada policy baru yang membuka profil ke verifikator.

-- Pastikan verifikator tetap tidak dapat mengubah role/institution_name sendiri.
REVOKE UPDATE (role, institution_name)
    ON TABLE public.profiles
    FROM PUBLIC, anon, authenticated;
