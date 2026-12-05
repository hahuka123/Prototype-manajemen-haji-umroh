-- ============================================================================
-- SAFAR MULTI-TENANT MIGRATION 3/4: ROW LEVEL SECURITY & STORAGE POLICIES
-- File: supabase/migrations/20261205120200_safar_rls_storage.sql
-- ============================================================================

-- 1. AKTIFKAN RLS & CABUT HAK ANON / PUBLIC PADA SELURUH TABEL INTERNAL
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.travels ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.packages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.schedules ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.jamaah ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.installment_terms ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ml_models ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ml_model_evaluations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ml_predictions ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.profiles FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.travels FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.packages FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.schedules FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.jamaah FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.documents FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.installment_terms FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.payments FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.notifications FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.ml_models FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.ml_model_evaluations FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.ml_predictions FROM PUBLIC, anon;

GRANT SELECT, UPDATE ON TABLE public.profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.travels TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.packages TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.schedules TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.jamaah TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.documents TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.installment_terms TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.payments TO authenticated;
GRANT SELECT, DELETE ON TABLE public.notifications TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.ml_models TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.ml_model_evaluations TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.ml_predictions TO authenticated;

-- 2. PROFILES POLICIES
DROP POLICY IF EXISTS "Admin dapat mengelola semua profil" ON public.profiles;
DROP POLICY IF EXISTS "Pengguna dapat membaca profil sendiri" ON public.profiles;
DROP POLICY IF EXISTS "Pengguna dapat mengupdate profil sendiri" ON public.profiles;
DROP POLICY IF EXISTS "Platform Admin dapat membaca dan mengelola semua profil" ON public.profiles;
DROP POLICY IF EXISTS "Travel dapat membaca profil jamaah miliknya" ON public.profiles;

CREATE POLICY "Platform Admin dapat membaca dan mengelola semua profil"
ON public.profiles FOR ALL
TO authenticated
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

CREATE POLICY "Travel dapat membaca profil jamaah miliknya"
ON public.profiles FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.profile_id = profiles.id
          AND public.is_travel_owner(j.travel_id)
    )
);

CREATE POLICY "Pengguna dapat membaca profil sendiri"
ON public.profiles FOR SELECT
TO authenticated
USING (auth.uid() = id);

CREATE POLICY "Pengguna dapat mengupdate profil sendiri"
ON public.profiles FOR UPDATE
TO authenticated
USING (auth.uid() = id)
WITH CHECK (auth.uid() = id);

-- 3. TRAVELS POLICIES
DROP POLICY IF EXISTS "Platform Admin dapat mengelola semua travel" ON public.travels;
DROP POLICY IF EXISTS "Travel dapat membaca profil travel sendiri" ON public.travels;
DROP POLICY IF EXISTS "Travel dapat mendaftarkan profil travel sendiri" ON public.travels;
DROP POLICY IF EXISTS "Travel dapat mengupdate profil travel sendiri" ON public.travels;
DROP POLICY IF EXISTS "Authenticated dapat membaca travel terverifikasi" ON public.travels;

CREATE POLICY "Platform Admin dapat mengelola semua travel"
ON public.travels FOR ALL
TO authenticated
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

CREATE POLICY "Travel dapat membaca profil travel sendiri"
ON public.travels FOR SELECT
TO authenticated
USING (owner_profile_id = auth.uid());

CREATE POLICY "Travel dapat mendaftarkan profil travel sendiri"
ON public.travels FOR INSERT
TO authenticated
WITH CHECK (
    owner_profile_id = auth.uid()
    AND verification_status IN ('draft', 'pending')
    AND EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'travel')
);

CREATE POLICY "Travel dapat mengupdate profil travel sendiri"
ON public.travels FOR UPDATE
TO authenticated
USING (owner_profile_id = auth.uid())
WITH CHECK (owner_profile_id = auth.uid());

CREATE POLICY "Authenticated dapat membaca travel terverifikasi"
ON public.travels FOR SELECT
TO authenticated
USING (verification_status = 'verified');

-- 4. PACKAGES POLICIES
DROP POLICY IF EXISTS "Semua user terotentikasi dapat melihat paket" ON public.packages;
DROP POLICY IF EXISTS "Hanya Admin yang dapat CRUD paket" ON public.packages;
DROP POLICY IF EXISTS "Platform Admin dapat mengelola seluruh paket" ON public.packages;
DROP POLICY IF EXISTS "Travel dapat mengelola paket miliknya" ON public.packages;
DROP POLICY IF EXISTS "Authenticated dapat melihat paket terpublikasi atau paketnya" ON public.packages;

CREATE POLICY "Platform Admin dapat mengelola seluruh paket"
ON public.packages FOR ALL
TO authenticated
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

CREATE POLICY "Travel dapat mengelola paket miliknya"
ON public.packages FOR ALL
TO authenticated
USING (public.is_travel_owner(travel_id))
WITH CHECK (public.is_travel_owner(travel_id));

CREATE POLICY "Authenticated dapat melihat paket terpublikasi atau paketnya"
ON public.packages FOR SELECT
TO authenticated
USING (
    (
        is_published = TRUE
        AND EXISTS (
            SELECT 1 FROM public.travels t
            WHERE t.id = travel_id AND t.verification_status = 'verified'
        )
    )
    OR EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.package_id = packages.id AND j.profile_id = auth.uid()
    )
);

-- 5. SCHEDULES POLICIES
DROP POLICY IF EXISTS "Semua user terotentikasi dapat melihat jadwal" ON public.schedules;
DROP POLICY IF EXISTS "Hanya Admin yang dapat CRUD jadwal" ON public.schedules;
DROP POLICY IF EXISTS "Platform Admin dapat mengelola seluruh jadwal" ON public.schedules;
DROP POLICY IF EXISTS "Travel dapat mengelola jadwal paket miliknya" ON public.schedules;
DROP POLICY IF EXISTS "Jamaah dapat melihat jadwal paket terpublikasi atau paketnya" ON public.schedules;

CREATE POLICY "Platform Admin dapat mengelola seluruh jadwal"
ON public.schedules FOR ALL
TO authenticated
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

CREATE POLICY "Travel dapat mengelola jadwal paket miliknya"
ON public.schedules FOR ALL
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.packages p
        WHERE p.id = package_id AND public.is_travel_owner(p.travel_id)
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.packages p
        WHERE p.id = package_id AND public.is_travel_owner(p.travel_id)
    )
);

CREATE POLICY "Jamaah dapat melihat jadwal paket terpublikasi atau paketnya"
ON public.schedules FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.packages p
        JOIN public.travels t ON t.id = p.travel_id
        WHERE p.id = package_id
          AND p.is_published = TRUE
          AND t.verification_status = 'verified'
    )
    OR EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.package_id = schedules.package_id AND j.profile_id = auth.uid()
    )
);

-- 6. JAMAAH POLICIES
DROP POLICY IF EXISTS "Admin dapat mengelola seluruh data jamaah" ON public.jamaah;
DROP POLICY IF EXISTS "Jamaah dapat melihat data jamaahnya sendiri" ON public.jamaah;
DROP POLICY IF EXISTS "Jamaah dapat mendaftarkan data jamaah sendiri" ON public.jamaah;
DROP POLICY IF EXISTS "Jamaah dapat memperbarui data jamaah sendiri" ON public.jamaah;
DROP POLICY IF EXISTS "Platform Admin dapat melihat seluruh data jamaah" ON public.jamaah;
DROP POLICY IF EXISTS "Travel dapat mengelola jamaah miliknya" ON public.jamaah;

CREATE POLICY "Platform Admin dapat melihat seluruh data jamaah"
ON public.jamaah FOR SELECT
TO authenticated
USING (public.is_platform_admin());

CREATE POLICY "Travel dapat mengelola jamaah miliknya"
ON public.jamaah FOR ALL
TO authenticated
USING (public.is_travel_owner(travel_id))
WITH CHECK (public.is_travel_owner(travel_id));

CREATE POLICY "Jamaah dapat melihat data jamaahnya sendiri"
ON public.jamaah FOR SELECT
TO authenticated
USING (profile_id = auth.uid());

CREATE POLICY "Jamaah dapat mendaftarkan data jamaah sendiri"
ON public.jamaah FOR INSERT
TO authenticated
WITH CHECK (
    profile_id = auth.uid()
    AND (status IS NULL OR status = 'Pendaftaran')
);

CREATE POLICY "Jamaah dapat memperbarui data jamaah sendiri"
ON public.jamaah FOR UPDATE
TO authenticated
USING (profile_id = auth.uid())
WITH CHECK (profile_id = auth.uid());

-- 7. DOCUMENTS POLICIES
DROP POLICY IF EXISTS "Admin dapat mengelola seluruh berkas dokumen" ON public.documents;
DROP POLICY IF EXISTS "Jamaah dapat melihat dokumen miliknya sendiri" ON public.documents;
DROP POLICY IF EXISTS "Jamaah dapat mengunggah berkas dokumen sendiri" ON public.documents;
DROP POLICY IF EXISTS "Jamaah dapat memperbarui berkas dokumen sendiri" ON public.documents;
DROP POLICY IF EXISTS "Platform Admin dapat melihat seluruh dokumen" ON public.documents;
DROP POLICY IF EXISTS "Travel dapat mengelola dokumen jamaah miliknya" ON public.documents;

CREATE POLICY "Platform Admin dapat melihat seluruh dokumen"
ON public.documents FOR SELECT
TO authenticated
USING (public.is_platform_admin());

CREATE POLICY "Travel dapat mengelola dokumen jamaah miliknya"
ON public.documents FOR ALL
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND public.is_travel_owner(j.travel_id)
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND public.is_travel_owner(j.travel_id)
    )
);

CREATE POLICY "Jamaah dapat melihat dokumen miliknya sendiri"
ON public.documents FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND j.profile_id = auth.uid()
    )
);

CREATE POLICY "Jamaah dapat mengunggah berkas dokumen sendiri"
ON public.documents FOR INSERT
TO authenticated
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND j.profile_id = auth.uid()
    )
);

CREATE POLICY "Jamaah dapat memperbarui berkas dokumen sendiri"
ON public.documents FOR UPDATE
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND j.profile_id = auth.uid()
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND j.profile_id = auth.uid()
    )
);

-- 8. INSTALLMENT_TERMS POLICIES
DROP POLICY IF EXISTS "Admin dapat mengelola seluruh termin cicilan" ON public.installment_terms;
DROP POLICY IF EXISTS "Jamaah dapat melihat termin cicilan sendiri" ON public.installment_terms;
DROP POLICY IF EXISTS "Platform Admin dapat melihat seluruh termin cicilan" ON public.installment_terms;
DROP POLICY IF EXISTS "Travel dapat mengelola termin cicilan jamaah miliknya" ON public.installment_terms;

CREATE POLICY "Platform Admin dapat melihat seluruh termin cicilan"
ON public.installment_terms FOR SELECT
TO authenticated
USING (public.is_platform_admin());

CREATE POLICY "Travel dapat mengelola termin cicilan jamaah miliknya"
ON public.installment_terms FOR ALL
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND public.is_travel_owner(j.travel_id)
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND public.is_travel_owner(j.travel_id)
    )
);

CREATE POLICY "Jamaah dapat melihat termin cicilan sendiri"
ON public.installment_terms FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND j.profile_id = auth.uid()
    )
);

-- 9. PAYMENTS POLICIES
DROP POLICY IF EXISTS "Admin dapat melihat dan mengelola seluruh pembayaran" ON public.payments;
DROP POLICY IF EXISTS "Jamaah dapat melihat riwayat pembayaran sendiri" ON public.payments;
DROP POLICY IF EXISTS "Jamaah dapat mengajukan pembayaran transfer" ON public.payments;
DROP POLICY IF EXISTS "Platform Admin dapat melihat seluruh pembayaran" ON public.payments;
DROP POLICY IF EXISTS "Travel dapat mengelola pembayaran jamaah miliknya" ON public.payments;

CREATE POLICY "Platform Admin dapat melihat seluruh pembayaran"
ON public.payments FOR SELECT
TO authenticated
USING (public.is_platform_admin());

CREATE POLICY "Travel dapat mengelola pembayaran jamaah miliknya"
ON public.payments FOR ALL
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND public.is_travel_owner(j.travel_id)
    )
)
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND public.is_travel_owner(j.travel_id)
    )
);

CREATE POLICY "Jamaah dapat melihat riwayat pembayaran sendiri"
ON public.payments FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND j.profile_id = auth.uid()
    )
);

CREATE POLICY "Jamaah dapat mengajukan pembayaran transfer"
ON public.payments FOR INSERT
TO authenticated
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND j.profile_id = auth.uid()
    )
    AND payment_method = 'transfer'
    AND status = 'pending'
    AND verified_by IS NULL
    AND verified_at IS NULL
);

-- 10. NOTIFICATIONS POLICIES
DROP POLICY IF EXISTS "Pengguna dapat membaca notifikasi sendiri" ON public.notifications;
DROP POLICY IF EXISTS "Admin dapat menghapus notifikasi" ON public.notifications;
DROP POLICY IF EXISTS "Platform Admin dapat menghapus notifikasi" ON public.notifications;

CREATE POLICY "Pengguna dapat membaca notifikasi sendiri"
ON public.notifications FOR SELECT
TO authenticated
USING (profile_id = auth.uid());

CREATE POLICY "Platform Admin dapat menghapus notifikasi"
ON public.notifications FOR DELETE
TO authenticated
USING (public.is_platform_admin());

-- 11. MACHINE LEARNING POLICIES
DROP POLICY IF EXISTS "Admin dapat mengelola seluruh data ml_models" ON public.ml_models;
DROP POLICY IF EXISTS "Admin dapat mengelola seluruh data ml_model_evaluations" ON public.ml_model_evaluations;
DROP POLICY IF EXISTS "Admin dapat mengelola seluruh data ml_predictions" ON public.ml_predictions;
DROP POLICY IF EXISTS "Platform Admin mengelola ml_models" ON public.ml_models;
DROP POLICY IF EXISTS "Travel membaca ml_models aktif" ON public.ml_models;
DROP POLICY IF EXISTS "Platform Admin mengelola ml_model_evaluations" ON public.ml_model_evaluations;
DROP POLICY IF EXISTS "Platform Admin mengelola ml_predictions" ON public.ml_predictions;
DROP POLICY IF EXISTS "Travel membaca ml_predictions miliknya" ON public.ml_predictions;

CREATE POLICY "Platform Admin mengelola ml_models"
ON public.ml_models FOR ALL
TO authenticated
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

CREATE POLICY "Travel membaca ml_models aktif"
ON public.ml_models FOR SELECT
TO authenticated
USING (
    status = 'active'
    AND EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'travel')
);

CREATE POLICY "Platform Admin mengelola ml_model_evaluations"
ON public.ml_model_evaluations FOR ALL
TO authenticated
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

CREATE POLICY "Platform Admin mengelola ml_predictions"
ON public.ml_predictions FOR ALL
TO authenticated
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

CREATE POLICY "Travel membaca ml_predictions miliknya"
ON public.ml_predictions FOR SELECT
TO authenticated
USING (
    EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id = jamaah_id AND public.is_travel_owner(j.travel_id)
    )
);

-- 12. STORAGE BUCKETS & RELATIONAL STORAGE POLICIES
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
    ('documents', 'documents', false, 10485760, ARRAY['image/jpeg', 'image/png', 'application/pdf']),
    ('payment-proofs', 'payment-proofs', false, 5242880, ARRAY['image/jpeg', 'image/png', 'application/pdf']),
    ('travel-assets', 'travel-assets', false, 5242880, ARRAY['image/jpeg', 'image/png', 'application/pdf']),
    ('travel-logos', 'travel-logos', true, 2097152, ARRAY['image/jpeg', 'image/png', 'image/webp'])
ON CONFLICT (id) DO UPDATE SET
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Hapus policy storage lama
DROP POLICY IF EXISTS "Admin full akses storage documents" ON storage.objects;
DROP POLICY IF EXISTS "Jamaah dapat upload dokumen ke foldernya" ON storage.objects;
DROP POLICY IF EXISTS "Jamaah dapat membaca dokumen miliknya" ON storage.objects;
DROP POLICY IF EXISTS "Jamaah dapat memperbarui dokumen miliknya" ON storage.objects;
DROP POLICY IF EXISTS "Jamaah dapat menghapus dokumen miliknya" ON storage.objects;
DROP POLICY IF EXISTS "Admin full akses storage payment-proofs" ON storage.objects;
DROP POLICY IF EXISTS "Jamaah dapat upload bukti bayar ke foldernya" ON storage.objects;
DROP POLICY IF EXISTS "Jamaah dapat melihat bukti bayar miliknya" ON storage.objects;
DROP POLICY IF EXISTS "Jamaah dapat memperbarui bukti bayar miliknya" ON storage.objects;
DROP POLICY IF EXISTS "Jamaah dapat menghapus bukti bayar miliknya" ON storage.objects;

-- 12.1 Bucket 'documents' (Privat, relasi jamaah & Travel)
CREATE POLICY "Platform Admin baca storage documents"
ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'documents' AND public.is_platform_admin());

CREATE POLICY "Travel kelola storage documents miliknya"
ON storage.objects FOR ALL TO authenticated
USING (
    bucket_id = 'documents'
    AND EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id::text = split_part(name, '/', 1)
          AND public.is_travel_owner(j.travel_id)
    )
)
WITH CHECK (
    bucket_id = 'documents'
    AND EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id::text = split_part(name, '/', 1)
          AND public.is_travel_owner(j.travel_id)
    )
);

CREATE POLICY "Jamaah akses storage documents miliknya"
ON storage.objects FOR ALL TO authenticated
USING (
    bucket_id = 'documents'
    AND EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id::text = split_part(name, '/', 1)
          AND j.profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'documents'
    AND EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id::text = split_part(name, '/', 1)
          AND j.profile_id = auth.uid()
    )
);

-- 12.2 Bucket 'payment-proofs' (Privat, relasi jamaah & Travel)
CREATE POLICY "Platform Admin baca storage payment-proofs"
ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'payment-proofs' AND public.is_platform_admin());

CREATE POLICY "Travel kelola storage payment-proofs miliknya"
ON storage.objects FOR ALL TO authenticated
USING (
    bucket_id = 'payment-proofs'
    AND EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id::text = split_part(name, '/', 1)
          AND public.is_travel_owner(j.travel_id)
    )
)
WITH CHECK (
    bucket_id = 'payment-proofs'
    AND EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id::text = split_part(name, '/', 1)
          AND public.is_travel_owner(j.travel_id)
    )
);

CREATE POLICY "Jamaah akses storage payment-proofs miliknya"
ON storage.objects FOR ALL TO authenticated
USING (
    bucket_id = 'payment-proofs'
    AND EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id::text = split_part(name, '/', 1)
          AND j.profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'payment-proofs'
    AND EXISTS (
        SELECT 1 FROM public.jamaah j
        WHERE j.id::text = split_part(name, '/', 1)
          AND j.profile_id = auth.uid()
    )
);

-- 12.3 Bucket 'travel-assets' (Privat, legalitas Travel)
CREATE POLICY "Platform Admin baca storage travel-assets"
ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'travel-assets' AND public.is_platform_admin());

CREATE POLICY "Travel kelola storage travel-assets miliknya"
ON storage.objects FOR ALL TO authenticated
USING (
    bucket_id = 'travel-assets'
    AND EXISTS (
        SELECT 1 FROM public.travels t
        WHERE t.id::text = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
          AND public.is_travel_owner(t.id)
    )
)
WITH CHECK (
    bucket_id = 'travel-assets'
    AND EXISTS (
        SELECT 1 FROM public.travels t
        WHERE t.id::text = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
          AND public.is_travel_owner(t.id)
    )
);

-- 12.4 Bucket 'travel-logos' (Publik read-only, tulis pemilik Travel)
CREATE POLICY "Publik baca storage travel-logos"
ON storage.objects FOR SELECT
USING (bucket_id = 'travel-logos');

CREATE POLICY "Travel kelola storage travel-logos miliknya"
ON storage.objects FOR ALL TO authenticated
USING (
    bucket_id = 'travel-logos'
    AND EXISTS (
        SELECT 1 FROM public.travels t
        WHERE t.id::text = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
          AND public.is_travel_owner(t.id)
    )
)
WITH CHECK (
    bucket_id = 'travel-logos'
    AND EXISTS (
        SELECT 1 FROM public.travels t
        WHERE t.id::text = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
          AND public.is_travel_owner(t.id)
    )
);
