-- ========================================================
-- MIGRASI: Kebijakan RLS Pendaftaran & Pembaruan Data Jamaah (Onboarding)
-- File: supabase/migrations/20261116143000_add_jamaah_onboarding_rls_policies.sql
-- ========================================================
-- Tujuan:
-- 1. Mengizinkan akun Jamaah (authenticated) untuk membuat baris data miliknya
--    sendiri pada tabel public.jamaah saat menyelesaikan proses onboarding
--    di halaman /jamaah/lengkapi-data.
-- 2. Mengizinkan akun Jamaah (authenticated) untuk memperbarui data identitas pribadi
--    miliknya sendiri (profile_id = auth.uid()).
-- 3. Mencegah manipulasi cross-jamaah: Jamaah A tidak dapat membuat, membaca,
--    maupun memperbarui data atas nama Jamaah B.
-- 4. Mengunci status awal pendaftaran hanya pada default tabel ('Pendaftaran')
--    melalui klausa WITH CHECK pada policy INSERT.
-- 5. Mencegah eskalasi hak akses dan manipulasi sepihak terhadap status administrasi
--    keberangkatan/dokumen (misal: 'Siap Berangkat', 'Sudah Berangkat', 'Selesai', 'Batal')
--    oleh non-admin melalui trigger fungsi validasi BEFORE UPDATE.
-- 6. Mempertahankan akses CRUD penuh bagi Administrator sistem (public.is_admin()).
--
-- PENTING / BATASAN LINGKUNGAN:
-- - Skrip ini disimpan sebagai berkas migrasi lokal repositori.
-- - TIDAK dieksekusi ke Supabase Remote tanpa persetujuan eksplisit pengguna.
-- ========================================================

-- 1. Kebijakan INSERT: Jamaah hanya dapat menyisipkan data miliknya sendiri
DROP POLICY IF EXISTS "Jamaah dapat mendaftarkan data jamaah sendiri" ON public.jamaah;
CREATE POLICY "Jamaah dapat mendaftarkan data jamaah sendiri"
ON public.jamaah FOR INSERT
TO authenticated
WITH CHECK (
    profile_id = auth.uid()
    AND (status IS NULL OR status = 'Pendaftaran')
);

COMMENT ON POLICY "Jamaah dapat mendaftarkan data jamaah sendiri" ON public.jamaah IS 
'Mengizinkan pengguna authenticated membuat data jamaah dengan profile_id miliknya sendiri dan status awal pendaftaran.';


-- 2. Kebijakan UPDATE: Jamaah hanya dapat memperbarui data miliknya sendiri
DROP POLICY IF EXISTS "Jamaah dapat memperbarui data jamaah sendiri" ON public.jamaah;
CREATE POLICY "Jamaah dapat memperbarui data jamaah sendiri"
ON public.jamaah FOR UPDATE
TO authenticated
USING (profile_id = auth.uid())
WITH CHECK (profile_id = auth.uid());

COMMENT ON POLICY "Jamaah dapat memperbarui data jamaah sendiri" ON public.jamaah IS 
'Mengizinkan pengguna authenticated memperbarui data profil jamaah miliknya sendiri dengan pembatasan kepemilikan profile_id.';


-- 3. Fungsi & Trigger Proteksi Status Administrasi & Relasi Akun
-- Memastikan non-admin tidak dapat memodifikasi status administrasi atau memindahkan kepemilikan profile_id
CREATE OR REPLACE FUNCTION public.protect_jamaah_status_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    -- Validasi 1: Mencegah non-admin mengubah status administrasi jamaah
    IF NEW.status IS DISTINCT FROM OLD.status THEN
        IF NOT public.is_admin() THEN
            RAISE EXCEPTION 'Akses ditolak: Hanya administrator yang berhak memperbarui status administrasi jamaah.';
        END IF;
    END IF;

    -- Validasi 2: Mencegah non-admin mengubah relasi akun (profile_id)
    IF NEW.profile_id IS DISTINCT FROM OLD.profile_id THEN
        IF NOT public.is_admin() THEN
            RAISE EXCEPTION 'Akses ditolak: Relasi profil akun jamaah tidak dapat dipindahtangankan.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

-- Cabut hak eksekusi langsung dari publik (hanya dipanggil via trigger)
REVOKE ALL ON FUNCTION public.protect_jamaah_status_update() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_protect_jamaah_status_update ON public.jamaah;
CREATE TRIGGER trg_protect_jamaah_status_update
    BEFORE UPDATE ON public.jamaah
    FOR EACH ROW
    EXECUTE FUNCTION public.protect_jamaah_status_update();

COMMENT ON FUNCTION public.protect_jamaah_status_update() IS 
'Mencegah pengguna non-admin memanipulasi status administrasi jamaah atau memindahkan relasi profile_id secara sepihak.';
