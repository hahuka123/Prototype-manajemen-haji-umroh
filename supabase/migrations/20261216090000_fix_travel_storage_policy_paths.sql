-- ============================================================================
-- SAFAR MIGRATION: PERBAIKAN PATH POLICY STORAGE TRAVEL & ORDER
-- File: supabase/migrations/20261216090000_fix_storage_policy_paths.sql
-- ============================================================================
-- Masalah:
-- Policy storage sebelumnya memakai `split_part(name, '/', 1)` di dalam
-- subquery yang JOIN ke `public.travels AS t`. Karena tabel travel juga punya
-- kolom `name`, PostgreSQL mengikat `name` ke `t.name` (nama biro), bukan
-- `storage.objects.name` (path objek). Akibatnya policy selalu FALSE:
-- - Travel tidak dapat mengunggah logo/dokumen legal/izin dan gambar paket.
-- - Verifikator tidak dapat membuat signed URL dokumen izin.
-- - Travel tidak dapat mengakses dokumen/pembayaran order miliknya.
--
-- Perbaikan:
-- Semua policy yang terdampak dibuat ulang dengan merujuk eksplisit
-- `objects.name` (nama tabel storage.objects) dan membandingkannya dengan
-- ID travel/order yang benar.
-- ============================================================================

-- 1. travel-assets: verifikator Kemenhaj/Kemenag membaca dokumen izin travel.
DROP POLICY IF EXISTS "SAFAR verifikator baca travel-assets" ON storage.objects;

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
        WHERE t.id::TEXT = split_part(objects.name, '/', 1)
    )
);

-- 2. travel-assets: pemilik travel mengelola dokumennya.
DROP POLICY IF EXISTS "SAFAR travel kelola travel-assets" ON storage.objects;
DROP POLICY IF EXISTS "Travel kelola storage travel-assets miliknya" ON storage.objects;

CREATE POLICY "SAFAR travel kelola travel-assets"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'travel-assets'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'travel-assets'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
);

CREATE POLICY "Travel kelola storage travel-assets miliknya"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'travel-assets'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
          AND public.is_travel_owner(t.id)
    )
)
WITH CHECK (
    bucket_id = 'travel-assets'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
          AND public.is_travel_owner(t.id)
    )
);

-- 3. travel-logos: pemilik travel mengelola logo.
DROP POLICY IF EXISTS "Travel kelola storage travel-logos miliknya" ON storage.objects;

CREATE POLICY "Travel kelola storage travel-logos miliknya"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'travel-logos'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
          AND public.is_travel_owner(t.id)
    )
)
WITH CHECK (
    bucket_id = 'travel-logos'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
          AND public.is_travel_owner(t.id)
    )
);

-- 4. package-images: pemilik travel mengelola gambar paket.
DROP POLICY IF EXISTS "SAFAR travel kelola package-images" ON storage.objects;

CREATE POLICY "SAFAR travel kelola package-images"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'package-images'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'package-images'
    AND EXISTS (
        SELECT 1
        FROM public.travels AS t
        WHERE t.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
);

-- 5. order-documents: travel pemilik order.
DROP POLICY IF EXISTS "SAFAR travel akses order-documents" ON storage.objects;

CREATE POLICY "SAFAR travel akses order-documents"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'order-documents'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        JOIN public.travels AS t ON t.id = o.travel_id
        WHERE o.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'order-documents'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        JOIN public.travels AS t ON t.id = o.travel_id
        WHERE o.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
);

-- 6. payment-proofs: travel pemilik order.
DROP POLICY IF EXISTS "SAFAR travel akses payment-proofs order" ON storage.objects;

CREATE POLICY "SAFAR travel akses payment-proofs order"
ON storage.objects FOR ALL
TO authenticated
USING (
    bucket_id = 'payment-proofs'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        JOIN public.travels AS t ON t.id = o.travel_id
        WHERE o.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
)
WITH CHECK (
    bucket_id = 'payment-proofs'
    AND EXISTS (
        SELECT 1
        FROM public.orders AS o
        JOIN public.travels AS t ON t.id = o.travel_id
        WHERE o.id::TEXT = split_part(objects.name, '/', 1)
          AND t.owner_profile_id = auth.uid()
    )
);
