-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 8: RLS & STORAGE POLICIES
-- File: supabase/migrations/20261212107000_marketplace_rls_storage_policies.sql
-- ============================================================================
-- Tujuan:
-- 1. Menyediakan helper otorisasi untuk order dan verifikator.
-- 2. Membuka akses tabel marketplace sesuai peran:
--    - Jamaah: order, jamaah dalam order, dokumen, pembayaran, review miliknya.
--    - Travel: order, dokumen, pembayaran milik tenant-nya.
--    - Verifikator: hanya izin travel, keputusan verifikasi, dan aset legal.
--    - Platform admin: moderasi, audit, dan pengawasan; tidak memverifikasi izin.
-- 3. Menjaga verifikator tetap tidak dapat melihat PII jamaah, order, dokumen,
--    pembayaran, atau rekening bank travel.
-- 4. Menambahkan bucket dan policy storage untuk marketplace.
--
-- Catatan:
-- - Semua policy bersifat aditif terhadap policy core yang sudah ada.
-- - Penegakan transisi status (state machine) dan validasi izin dilakukan
--   oleh trigger pada Fase 9-10, bukan oleh RLS.
-- - RLS tetap deny-by-default untuk peran yang tidak disebut.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. HELPER OTORISASI
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_kemenhaj_verifier()
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1
        FROM public.profiles
        WHERE id = auth.uid()
          AND role = 'kemenhaj_verifier'::public.user_role
    );
END;
$$;

COMMENT ON FUNCTION public.is_kemenhaj_verifier() IS
    'True jika pengguna saat ini adalah verifikator izin Kemenhaj/Kemenag.';

CREATE OR REPLACE FUNCTION public.is_order_customer(target_order_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF target_order_id IS NULL THEN
        RETURN FALSE;
    END IF;

    RETURN EXISTS (
        SELECT 1
        FROM public.orders AS o
        WHERE o.id = target_order_id
          AND o.customer_profile_id = auth.uid()
    );
END;
$$;

COMMENT ON FUNCTION public.is_order_customer(UUID) IS
    'True jika pengguna saat ini adalah pemilik order.';

CREATE OR REPLACE FUNCTION public.is_order_travel_owner(target_order_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF target_order_id IS NULL THEN
        RETURN FALSE;
    END IF;

    RETURN EXISTS (
        SELECT 1
        FROM public.orders AS o
        JOIN public.travels AS t ON t.id = o.travel_id
        WHERE o.id = target_order_id
          AND t.owner_profile_id = auth.uid()
    );
END;
$$;

COMMENT ON FUNCTION public.is_order_travel_owner(UUID) IS
    'True jika pengguna saat ini adalah pemilik travel dari order.';

CREATE OR REPLACE FUNCTION public.is_order_traveler_customer(target_order_traveler_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF target_order_traveler_id IS NULL THEN
        RETURN FALSE;
    END IF;

    RETURN EXISTS (
        SELECT 1
        FROM public.order_travelers AS ot
        JOIN public.orders AS o ON o.id = ot.order_id
        WHERE ot.id = target_order_traveler_id
          AND o.customer_profile_id = auth.uid()
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.is_order_traveler_travel_owner(target_order_traveler_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF target_order_traveler_id IS NULL THEN
        RETURN FALSE;
    END IF;

    RETURN EXISTS (
        SELECT 1
        FROM public.order_travelers AS ot
        JOIN public.orders AS o ON o.id = ot.order_id
        JOIN public.travels AS t ON t.id = o.travel_id
        WHERE ot.id = target_order_traveler_id
          AND t.owner_profile_id = auth.uid()
    );
END;
$$;

REVOKE ALL ON FUNCTION public.is_kemenhaj_verifier() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_order_customer(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_order_travel_owner(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_order_traveler_customer(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_order_traveler_travel_owner(UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.is_kemenhaj_verifier() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_order_customer(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_order_travel_owner(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_order_traveler_customer(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_order_traveler_travel_owner(UUID) TO authenticated;

-- ---------------------------------------------------------------------------
-- 2. HAK TABEL
-- ---------------------------------------------------------------------------
-- Schema dibangun ulang dengan default privilege ALL untuk anon/authenticated.
-- Cabut semuanya lebih dulu, lalu beri hak minimum yang dibutuhkan.
REVOKE ALL ON TABLE public.travel_licenses FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.travel_verification_reviews FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.travel_bank_accounts FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.orders FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.order_travelers FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.traveler_documents FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.order_payments FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.reviews FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.audit_logs FROM PUBLIC, anon;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.travel_licenses TO authenticated;
GRANT SELECT, INSERT ON TABLE public.travel_verification_reviews TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.travel_bank_accounts TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.orders TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.order_travelers TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.traveler_documents TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.order_payments TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.reviews TO authenticated;
GRANT SELECT ON TABLE public.audit_logs TO authenticated;

-- ---------------------------------------------------------------------------
-- 3. POLICY TRAVEL_LICENSES
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "Travel membaca izin miliknya" ON public.travel_licenses;
DROP POLICY IF EXISTS "Travel mengajukan izin miliknya" ON public.travel_licenses;
DROP POLICY IF EXISTS "Travel menghapus pengajuan izin sendiri" ON public.travel_licenses;
DROP POLICY IF EXISTS "Verifikator membaca semua izin" ON public.travel_licenses;
DROP POLICY IF EXISTS "Verifikator memperbarui status izin" ON public.travel_licenses;
DROP POLICY IF EXISTS "Platform Admin membaca semua izin" ON public.travel_licenses;

CREATE POLICY "Travel membaca izin miliknya"
ON public.travel_licenses FOR SELECT
TO authenticated
USING (public.is_travel_owner(travel_id));

CREATE POLICY "Travel mengajukan izin miliknya"
ON public.travel_licenses FOR INSERT
TO authenticated
WITH CHECK (
    public.is_travel_owner(travel_id)
    AND status = 'pending'
    AND verified_by IS NULL
    AND verified_at IS NULL
);

CREATE POLICY "Travel menghapus pengajuan izin sendiri"
ON public.travel_licenses FOR DELETE
TO authenticated
USING (
    public.is_travel_owner(travel_id)
    AND status IN ('pending', 'rejected', 'expired')
);

CREATE POLICY "Verifikator membaca semua izin"
ON public.travel_licenses FOR SELECT
TO authenticated
USING (public.is_kemenhaj_verifier());

CREATE POLICY "Verifikator memperbarui status izin"
ON public.travel_licenses FOR UPDATE
TO authenticated
USING (public.is_kemenhaj_verifier())
WITH CHECK (
    public.is_kemenhaj_verifier()
    AND verified_by = auth.uid()
);

CREATE POLICY "Platform Admin membaca semua izin"
ON public.travel_licenses FOR SELECT
TO authenticated
USING (public.is_platform_admin());

-- Platform admin sengaja tidak mendapat policy INSERT/UPDATE/DELETE di sini.
-- Status `verified` hanya boleh diberikan oleh verifikator (Fase 9).

-- ---------------------------------------------------------------------------
-- 4. POLICY TRAVEL_VERIFICATION_REVIEWS (APPEND-ONLY)
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "Travel membaca keputusan atas izinnya" ON public.travel_verification_reviews;
DROP POLICY IF EXISTS "Verifikator membaca semua keputusan" ON public.travel_verification_reviews;
DROP POLICY IF EXISTS "Verifikator mencatat keputusan" ON public.travel_verification_reviews;
DROP POLICY IF EXISTS "Platform Admin membaca semua keputusan" ON public.travel_verification_reviews;

CREATE POLICY "Travel membaca keputusan atas izinnya"
ON public.travel_verification_reviews FOR SELECT
TO authenticated
USING (public.is_travel_owner(travel_id));

CREATE POLICY "Verifikator membaca semua keputusan"
ON public.travel_verification_reviews FOR SELECT
TO authenticated
USING (public.is_kemenhaj_verifier());

CREATE POLICY "Verifikator mencatat keputusan"
ON public.travel_verification_reviews FOR INSERT
TO authenticated
WITH CHECK (
    public.is_kemenhaj_verifier()
    AND verifier_profile_id = auth.uid()
);

CREATE POLICY "Platform Admin membaca semua keputusan"
ON public.travel_verification_reviews FOR SELECT
TO authenticated
USING (public.is_platform_admin());

-- Tidak ada policy UPDATE/DELETE dan tidak ada GRANT UPDATE/DELETE:
-- riwayat keputusan verifikator tidak dapat diubah.

-- ---------------------------------------------------------------------------
-- 5. POLICY TRAVEL_BANK_ACCOUNTS
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "Travel mengelola rekening miliknya" ON public.travel_bank_accounts;
DROP POLICY IF EXISTS "Platform Admin membaca rekening travel" ON public.travel_bank_accounts;

CREATE POLICY "Travel mengelola rekening miliknya"
ON public.travel_bank_accounts FOR ALL
TO authenticated
USING (public.is_travel_owner(travel_id))
WITH CHECK (public.is_travel_owner(travel_id));

CREATE POLICY "Platform Admin membaca rekening travel"
ON public.travel_bank_accounts FOR SELECT
TO authenticated
USING (public.is_platform_admin());

-- Verifikator tidak memiliki akses rekening. Jamaah menerima tujuan transfer
-- melalui RPC detail order pada Fase 11.

-- ---------------------------------------------------------------------------
-- 6. POLICY ORDERS
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "Jamaah membaca order miliknya" ON public.orders;
DROP POLICY IF EXISTS "Jamaah membuat order sendiri" ON public.orders;
DROP POLICY IF EXISTS "Travel membaca order miliknya" ON public.orders;
DROP POLICY IF EXISTS "Travel memperbarui order miliknya" ON public.orders;
DROP POLICY IF EXISTS "Platform Admin membaca semua order" ON public.orders;

CREATE POLICY "Jamaah membaca order miliknya"
ON public.orders FOR SELECT
TO authenticated
USING (customer_profile_id = auth.uid());

CREATE POLICY "Jamaah membuat order sendiri"
ON public.orders FOR INSERT
TO authenticated
WITH CHECK (
    customer_profile_id = auth.uid()
    AND status = 'requested'
    AND paid_amount = 0
    AND accepted_at IS NULL
    AND confirmed_at IS NULL
    AND completed_at IS NULL
    AND cancelled_at IS NULL
);

CREATE POLICY "Travel membaca order miliknya"
ON public.orders FOR SELECT
TO authenticated
USING (public.is_travel_owner(travel_id));

CREATE POLICY "Travel memperbarui order miliknya"
ON public.orders FOR UPDATE
TO authenticated
USING (public.is_travel_owner(travel_id))
WITH CHECK (public.is_travel_owner(travel_id));

CREATE POLICY "Platform Admin membaca semua order"
ON public.orders FOR SELECT
TO authenticated
USING (public.is_platform_admin());

-- Jamaah hanya dapat membatalkan lewat RPC pada Fase 12. Tidak ada policy
-- UPDATE untuk jamaah dan tidak ada policy DELETE untuk semua peran.

-- ---------------------------------------------------------------------------
-- 7. POLICY ORDER_TRAVELERS
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "Pemilik order membaca jamaah order" ON public.order_travelers;
DROP POLICY IF EXISTS "Pemilik order mengelola jamaah order" ON public.order_travelers;
DROP POLICY IF EXISTS "Travel membaca jamaah order miliknya" ON public.order_travelers;
DROP POLICY IF EXISTS "Platform Admin membaca semua jamaah order" ON public.order_travelers;

CREATE POLICY "Pemilik order membaca jamaah order"
ON public.order_travelers FOR SELECT
TO authenticated
USING (public.is_order_customer(order_id));

CREATE POLICY "Pemilik order mengelola jamaah order"
ON public.order_travelers FOR ALL
TO authenticated
USING (
    public.is_order_customer(order_id)
    AND EXISTS (
        SELECT 1 FROM public.orders AS o
        WHERE o.id = order_id AND o.status = 'requested'
    )
)
WITH CHECK (
    public.is_order_customer(order_id)
    AND EXISTS (
        SELECT 1 FROM public.orders AS o
        WHERE o.id = order_id AND o.status = 'requested'
    )
);

CREATE POLICY "Travel membaca jamaah order miliknya"
ON public.order_travelers FOR SELECT
TO authenticated
USING (public.is_order_travel_owner(order_id));

CREATE POLICY "Platform Admin membaca semua jamaah order"
ON public.order_travelers FOR SELECT
TO authenticated
USING (public.is_platform_admin());

-- ---------------------------------------------------------------------------
-- 8. POLICY TRAVELER_DOCUMENTS
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "Pemilik order membaca dokumen jamaah" ON public.traveler_documents;
DROP POLICY IF EXISTS "Pemilik order mengunggah dokumen" ON public.traveler_documents;
DROP POLICY IF EXISTS "Pemilik order memperbarui dokumen" ON public.traveler_documents;
DROP POLICY IF EXISTS "Travel membaca dokumen order miliknya" ON public.traveler_documents;
DROP POLICY IF EXISTS "Travel memverifikasi dokumen order miliknya" ON public.traveler_documents;
DROP POLICY IF EXISTS "Platform Admin membaca semua dokumen order" ON public.traveler_documents;

CREATE POLICY "Pemilik order membaca dokumen jamaah"
ON public.traveler_documents FOR SELECT
TO authenticated
USING (public.is_order_traveler_customer(order_traveler_id));

CREATE POLICY "Pemilik order mengunggah dokumen"
ON public.traveler_documents FOR INSERT
TO authenticated
WITH CHECK (
    public.is_order_traveler_customer(order_traveler_id)
    AND status IN ('Belum Ada', 'Menunggu Verifikasi')
    AND verified_by IS NULL
    AND verified_at IS NULL
);

CREATE POLICY "Pemilik order memperbarui dokumen"
ON public.traveler_documents FOR UPDATE
TO authenticated
USING (public.is_order_traveler_customer(order_traveler_id))
WITH CHECK (
    public.is_order_traveler_customer(order_traveler_id)
    AND status IN ('Belum Ada', 'Menunggu Verifikasi')
    AND verified_by IS NULL
    AND verified_at IS NULL
);

CREATE POLICY "Travel membaca dokumen order miliknya"
ON public.traveler_documents FOR SELECT
TO authenticated
USING (public.is_order_traveler_travel_owner(order_traveler_id));

CREATE POLICY "Travel memverifikasi dokumen order miliknya"
ON public.traveler_documents FOR UPDATE
TO authenticated
USING (public.is_order_traveler_travel_owner(order_traveler_id))
WITH CHECK (
    public.is_order_traveler_travel_owner(order_traveler_id)
    AND (status <> 'Lengkap' OR verified_by = auth.uid())
);

CREATE POLICY "Platform Admin membaca semua dokumen order"
ON public.traveler_documents FOR SELECT
TO authenticated
USING (public.is_platform_admin());

-- Verifikator tidak memiliki policy apa pun pada tabel dokumen jamaah.

-- ---------------------------------------------------------------------------
-- 9. POLICY ORDER_PAYMENTS
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "Jamaah membaca pembayaran order miliknya" ON public.order_payments;
DROP POLICY IF EXISTS "Jamaah mengunggah bukti transfer order" ON public.order_payments;
DROP POLICY IF EXISTS "Jamaah menghapus bukti transfer pending" ON public.order_payments;
DROP POLICY IF EXISTS "Travel membaca pembayaran order miliknya" ON public.order_payments;
DROP POLICY IF EXISTS "Travel memverifikasi pembayaran order" ON public.order_payments;
DROP POLICY IF EXISTS "Platform Admin membaca semua pembayaran order" ON public.order_payments;

CREATE POLICY "Jamaah membaca pembayaran order miliknya"
ON public.order_payments FOR SELECT
TO authenticated
USING (public.is_order_customer(order_id));

CREATE POLICY "Jamaah mengunggah bukti transfer order"
ON public.order_payments FOR INSERT
TO authenticated
WITH CHECK (
    public.is_order_customer(order_id)
    AND status = 'pending'
    AND payment_method = 'transfer'
    AND verified_by IS NULL
    AND verified_at IS NULL
    AND EXISTS (
        SELECT 1 FROM public.orders AS o
        WHERE o.id = order_id
          AND o.status IN ('awaiting_payment', 'payment_submitted')
    )
);

CREATE POLICY "Jamaah menghapus bukti transfer pending"
ON public.order_payments FOR DELETE
TO authenticated
USING (
    public.is_order_customer(order_id)
    AND status = 'pending'
);

CREATE POLICY "Travel membaca pembayaran order miliknya"
ON public.order_payments FOR SELECT
TO authenticated
USING (public.is_order_travel_owner(order_id));

CREATE POLICY "Travel memverifikasi pembayaran order"
ON public.order_payments FOR UPDATE
TO authenticated
USING (
    public.is_order_travel_owner(order_id)
    AND status = 'pending'
)
WITH CHECK (
    public.is_order_travel_owner(order_id)
    AND status IN ('verified', 'rejected')
    AND verified_by = auth.uid()
);

CREATE POLICY "Platform Admin membaca semua pembayaran order"
ON public.order_payments FOR SELECT
TO authenticated
USING (public.is_platform_admin());

-- Platform admin tidak mendapat policy UPDATE sehingga tidak bisa menandai
-- pembayaran sebagai verified.

-- ---------------------------------------------------------------------------
-- 10. POLICY REVIEWS
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "Publik terotentikasi membaca review terbit" ON public.reviews;
DROP POLICY IF EXISTS "Jamaah membaca review miliknya" ON public.reviews;
DROP POLICY IF EXISTS "Travel membaca review miliknya" ON public.reviews;
DROP POLICY IF EXISTS "Jamaah membuat review order selesai" ON public.reviews;
DROP POLICY IF EXISTS "Platform Admin memoderasi review" ON public.reviews;

CREATE POLICY "Publik terotentikasi membaca review terbit"
ON public.reviews FOR SELECT
TO authenticated
USING (status = 'published');

CREATE POLICY "Jamaah membaca review miliknya"
ON public.reviews FOR SELECT
TO authenticated
USING (customer_profile_id = auth.uid());

CREATE POLICY "Travel membaca review miliknya"
ON public.reviews FOR SELECT
TO authenticated
USING (public.is_travel_owner(travel_id));

CREATE POLICY "Jamaah membuat review order selesai"
ON public.reviews FOR INSERT
TO authenticated
WITH CHECK (
    customer_profile_id = auth.uid()
    AND status = 'pending'
    AND moderated_by IS NULL
    AND moderated_at IS NULL
);

CREATE POLICY "Platform Admin memoderasi review"
ON public.reviews FOR UPDATE
TO authenticated
USING (public.is_platform_admin())
WITH CHECK (public.is_platform_admin());

-- ---------------------------------------------------------------------------
-- 11. POLICY AUDIT_LOGS
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "Platform Admin membaca semua audit log" ON public.audit_logs;
DROP POLICY IF EXISTS "Verifikator membaca audit izin" ON public.audit_logs;

CREATE POLICY "Platform Admin membaca semua audit log"
ON public.audit_logs FOR SELECT
TO authenticated
USING (public.is_platform_admin());

CREATE POLICY "Verifikator membaca audit izin"
ON public.audit_logs FOR SELECT
TO authenticated
USING (
    public.is_kemenhaj_verifier()
    AND (
        actor_profile_id = auth.uid()
        OR entity_type = 'travel_license'
    )
);

-- Audit log ditulis oleh trigger SECURITY DEFINER, sehingga tidak memerlukan
-- policy INSERT untuk authenticated.

-- ---------------------------------------------------------------------------
-- 12. VERIFIKATOR DAPAT MELIHAT TRAVEL YANG MENGAJUKAN IZIN
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "Verifikator membaca travel pengaju izin" ON public.travels;

CREATE POLICY "Verifikator membaca travel pengaju izin"
ON public.travels FOR SELECT
TO authenticated
USING (
    public.is_kemenhaj_verifier()
    AND EXISTS (
        SELECT 1
        FROM public.travel_licenses AS l
        WHERE l.travel_id = travels.id
    )
);

-- ---------------------------------------------------------------------------
-- 13. STORAGE BUCKETS MARKETPLACE
-- ---------------------------------------------------------------------------
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
    ('package-images', 'package-images', true, 5242880,
        ARRAY['image/jpeg', 'image/png', 'image/webp']),
    ('order-documents', 'order-documents', false, 10485760,
        ARRAY['image/jpeg', 'image/png', 'application/pdf'])
ON CONFLICT (id) DO UPDATE SET
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

-- 13.1 travel-assets: pemilik travel, platform admin, dan verifikator izin.
DROP POLICY IF EXISTS "SAFAR verifikator baca travel-assets" ON storage.objects;
DROP POLICY IF EXISTS "SAFAR travel kelola travel-assets" ON storage.objects;

CREATE POLICY "SAFAR verifikator baca travel-assets"
ON storage.objects FOR SELECT
TO authenticated
USING (
    bucket_id = 'travel-assets'
    AND public.is_kemenhaj_verifier()
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        JOIN public.travel_licenses AS l ON l.travel_id = t.id
        WHERE t.id::TEXT = split_part(name, '/', 1)
    )
);

CREATE POLICY "SAFAR travel kelola travel-assets"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'travel-assets'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'travel-assets'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
);

-- 13.2 package-images: publik membaca, travel mengelola folder miliknya.
DROP POLICY IF EXISTS "SAFAR publik baca package-images" ON storage.objects;
DROP POLICY IF EXISTS "SAFAR travel kelola package-images" ON storage.objects;

CREATE POLICY "SAFAR publik baca package-images"
ON storage.objects FOR SELECT
USING (bucket_id = 'package-images');

CREATE POLICY "SAFAR travel kelola package-images"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'package-images'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'package-images'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
);

-- 13.3 order-documents: jamaah pemilik order dan travel pemilik order.
DROP POLICY IF EXISTS "SAFAR jamaah akses order-documents" ON storage.objects;
DROP POLICY IF EXISTS "SAFAR travel akses order-documents" ON storage.objects;
DROP POLICY IF EXISTS "SAFAR admin baca order-documents" ON storage.objects;

CREATE POLICY "SAFAR jamaah akses order-documents"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'order-documents'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        WHERE o.id::TEXT = split_part(name, '/', 1)
          AND o.customer_profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'order-documents'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        WHERE o.id::TEXT = split_part(name, '/', 1)
          AND o.customer_profile_id = auth.uid()
    )
);

CREATE POLICY "SAFAR travel akses order-documents"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'order-documents'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        JOIN public.travels AS t ON t.id = o.travel_id
        WHERE o.id::TEXT = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'order-documents'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        JOIN public.travels AS t ON t.id = o.travel_id
        WHERE o.id::TEXT = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
);

CREATE POLICY "SAFAR admin baca order-documents"
ON storage.objects FOR SELECT
TO authenticated
USING (
    bucket_id = 'order-documents'
    AND public.is_platform_admin()
);

-- 13.4 payment-proofs: dukung path berbasis order tanpa menghapus policy lama.
DROP POLICY IF EXISTS "SAFAR jamaah akses payment-proofs order" ON storage.objects;
DROP POLICY IF EXISTS "SAFAR travel akses payment-proofs order" ON storage.objects;

CREATE POLICY "SAFAR jamaah akses payment-proofs order"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'payment-proofs'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        WHERE o.id::TEXT = split_part(name, '/', 1)
          AND o.customer_profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'payment-proofs'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        WHERE o.id::TEXT = split_part(name, '/', 1)
          AND o.customer_profile_id = auth.uid()
    )
);

CREATE POLICY "SAFAR travel akses payment-proofs order"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'payment-proofs'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        JOIN public.travels AS t ON t.id = o.travel_id
        WHERE o.id::TEXT = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'payment-proofs'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        JOIN public.travels AS t ON t.id = o.travel_id
        WHERE o.id::TEXT = split_part(name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
);
