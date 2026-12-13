-- ============================================================================
-- SAFAR MARKETPLACE MIGRATION 12: RPC KATALOG PUBLIK
-- File: supabase/migrations/20261212111000_marketplace_public_rpcs.sql
-- ============================================================================
-- Tujuan:
-- 1. Menyediakan katalog publik untuk storefront Jamaah (anon & authenticated).
-- 2. Hanya menampilkan paket yang layak: published, approved, travel verified,
--    izin PPIU/PIHK valid, dan belum kedaluwarsa.
-- 3. Tidak membuka akses SELECT langsung ke tabel dan tidak mengembalikan PII.
--
-- Catatan:
-- - Semua RPC SECURITY DEFINER dengan search_path kosong.
-- - Anon hanya mendapat EXECUTE pada RPC publik, bukan pada tabel.
-- - Helper katalog bersifat internal dan tidak dapat dipanggil anon.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. HELPER KATALOG PAKET PUBLIK (INTERNAL)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_public_package_catalog_internal()
RETURNS TABLE (
    id UUID,
    slug TEXT,
    name TEXT,
    category public.package_category,
    type VARCHAR(50),
    travel_id UUID,
    travel_name TEXT,
    travel_slug TEXT,
    travel_logo_path TEXT,
    travel_description TEXT,
    travel_address TEXT,
    travel_verified_at TIMESTAMPTZ,
    departure_city TEXT,
    departure_date DATE,
    return_date DATE,
    duration INT,
    price NUMERIC(15, 2),
    quota INT,
    used_count INT,
    seats_left INT,
    description TEXT,
    cover_image_path TEXT,
    gallery_paths TEXT[],
    airline TEXT,
    hotel_makkah TEXT,
    hotel_madinah TEXT,
    hotel_distance_makkah TEXT,
    hotel_distance_madinah TEXT,
    room_type TEXT,
    facilities TEXT[],
    inclusions TEXT[],
    exclusions TEXT[],
    terms TEXT,
    license_type public.license_type,
    license_number TEXT,
    license_expires_at DATE,
    average_rating NUMERIC(3, 2),
    review_count BIGINT,
    created_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        p.id,
        p.slug::TEXT,
        p.name::TEXT,
        p.category,
        p.type,
        p.travel_id,
        t.name::TEXT,
        t.slug::TEXT,
        t.logo_path,
        t.description,
        t.address,
        t.verified_at,
        p.departure_city,
        p.departure_date,
        p.return_date,
        p.duration,
        p.price,
        p.quota,
        COALESCE(used.used_count, 0)::INT AS used_count,
        CASE
            WHEN p.quota IS NULL THEN NULL
            ELSE GREATEST(p.quota - COALESCE(used.used_count, 0), 0)::INT
        END AS seats_left,
        p.description,
        p.cover_image_path,
        p.gallery_paths,
        p.airline,
        p.hotel_makkah,
        p.hotel_madinah,
        p.hotel_distance_makkah,
        p.hotel_distance_madinah,
        p.room_type,
        p.facilities,
        p.inclusions,
        p.exclusions,
        p.terms,
        lic.license_type,
        lic.license_number::TEXT,
        lic.expires_at,
        COALESCE(rev.average_rating, 0)::NUMERIC(3, 2) AS average_rating,
        COALESCE(rev.review_count, 0)::BIGINT AS review_count,
        p.created_at,
        p.updated_at
    FROM public.packages AS p
    JOIN public.travels AS t
      ON t.id = p.travel_id
    JOIN LATERAL (
        SELECT
            l.license_type,
            l.license_number,
            l.expires_at
        FROM public.travel_licenses AS l
        WHERE l.travel_id = p.travel_id
          AND l.status = 'verified'::public.license_status
          AND l.expires_at >= CURRENT_DATE
          AND l.license_type = CASE p.category
              WHEN 'umrah'::public.package_category
                  THEN 'PPIU'::public.license_type
              WHEN 'haji_khusus'::public.package_category
                  THEN 'PIHK'::public.license_type
          END
        ORDER BY l.expires_at DESC, l.verified_at DESC NULLS LAST
        LIMIT 1
    ) AS lic ON TRUE
    LEFT JOIN LATERAL (
        SELECT SUM(o.traveler_count)::INT AS used_count
        FROM public.orders AS o
        WHERE o.package_id = p.id
          AND o.status IN (
              'awaiting_payment'::public.order_status,
              'payment_submitted'::public.order_status,
              'confirmed'::public.order_status,
              'completed'::public.order_status
          )
    ) AS used ON TRUE
    LEFT JOIN LATERAL (
        SELECT
            ROUND(AVG(r.rating)::NUMERIC, 2) AS average_rating,
            COUNT(*)::BIGINT AS review_count
        FROM public.reviews AS r
        WHERE r.package_id = p.id
          AND r.status = 'published'::public.review_status
    ) AS rev ON TRUE
    WHERE p.is_published IS TRUE
      AND p.moderation_status = 'approved'::public.package_moderation_status
      AND p.departure_date >= CURRENT_DATE
      AND t.verification_status = 'verified'::public.travel_verification_status;
$$;

COMMENT ON FUNCTION public.get_public_package_catalog_internal() IS
    'Katalog internal paket publik: hanya travel verified dan izin PPIU/PIHK valid.';

REVOKE ALL ON FUNCTION public.get_public_package_catalog_internal()
    FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. PENCARIAN PAKET PUBLIK
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.search_public_packages(
    search_query TEXT DEFAULT NULL,
    filter_category public.package_category DEFAULT NULL,
    filter_departure_city TEXT DEFAULT NULL,
    filter_departure_month DATE DEFAULT NULL,
    filter_price_min NUMERIC DEFAULT NULL,
    filter_price_max NUMERIC DEFAULT NULL,
    sort_by TEXT DEFAULT 'departure_asc',
    page_limit INT DEFAULT 12,
    page_offset INT DEFAULT 0,
    filter_travel_id UUID DEFAULT NULL
)
RETURNS TABLE (
    id UUID,
    slug TEXT,
    name TEXT,
    category public.package_category,
    travel_id UUID,
    travel_name TEXT,
    travel_slug TEXT,
    travel_logo_path TEXT,
    departure_city TEXT,
    departure_date DATE,
    return_date DATE,
    duration INT,
    price NUMERIC(15, 2),
    quota INT,
    seats_left INT,
    cover_image_path TEXT,
    facilities TEXT[],
    description TEXT,
    license_type public.license_type,
    license_number TEXT,
    license_expires_at DATE,
    average_rating NUMERIC(3, 2),
    review_count BIGINT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        c.id,
        c.slug,
        c.name,
        c.category,
        c.travel_id,
        c.travel_name,
        c.travel_slug,
        c.travel_logo_path,
        c.departure_city,
        c.departure_date,
        c.return_date,
        c.duration,
        c.price,
        c.quota,
        c.seats_left,
        c.cover_image_path,
        c.facilities,
        c.description,
        c.license_type,
        c.license_number,
        c.license_expires_at,
        c.average_rating,
        c.review_count
    FROM public.get_public_package_catalog_internal() AS c
    WHERE (filter_category IS NULL OR c.category = filter_category)
      AND (filter_travel_id IS NULL OR c.travel_id = filter_travel_id)
      AND (
          search_query IS NULL
          OR pg_catalog.btrim(search_query) = ''
          OR c.name ILIKE '%' || pg_catalog.btrim(search_query) || '%'
          OR c.travel_name ILIKE '%' || pg_catalog.btrim(search_query) || '%'
          OR COALESCE(c.departure_city, '') ILIKE '%' || pg_catalog.btrim(search_query) || '%'
          OR COALESCE(c.description, '') ILIKE '%' || pg_catalog.btrim(search_query) || '%'
      )
      AND (
          filter_departure_city IS NULL
          OR pg_catalog.btrim(filter_departure_city) = ''
          OR COALESCE(c.departure_city, '') ILIKE '%' || pg_catalog.btrim(filter_departure_city) || '%'
      )
      AND (
          filter_departure_month IS NULL
          OR pg_catalog.date_trunc('month', c.departure_date::TIMESTAMP)
             = pg_catalog.date_trunc('month', filter_departure_month::TIMESTAMP)
      )
      AND (filter_price_min IS NULL OR c.price >= filter_price_min)
      AND (filter_price_max IS NULL OR c.price <= filter_price_max)
    ORDER BY
        CASE WHEN sort_by = 'price_asc' THEN c.price END ASC NULLS LAST,
        CASE WHEN sort_by = 'price_desc' THEN c.price END DESC NULLS LAST,
        CASE WHEN sort_by = 'rating_desc' THEN c.average_rating END DESC NULLS LAST,
        CASE WHEN sort_by = 'newest' THEN c.created_at END DESC NULLS LAST,
        c.departure_date ASC,
        c.id ASC
    LIMIT GREATEST(LEAST(COALESCE(page_limit, 12), 100), 1)
    OFFSET GREATEST(COALESCE(page_offset, 0), 0);
$$;

COMMENT ON FUNCTION public.search_public_packages(
    TEXT, public.package_category, TEXT, DATE, NUMERIC, NUMERIC, TEXT, INT, INT, UUID
) IS
    'Pencarian paket publik dengan filter kategori, kota, bulan, harga, travel, dan urutan.';

REVOKE ALL ON FUNCTION public.search_public_packages(
    TEXT, public.package_category, TEXT, DATE, NUMERIC, NUMERIC, TEXT, INT, INT, UUID
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.search_public_packages(
    TEXT, public.package_category, TEXT, DATE, NUMERIC, NUMERIC, TEXT, INT, INT, UUID
) TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. DETAIL PAKET PUBLIK BERDASARKAN SLUG
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_public_package_detail(target_slug TEXT)
RETURNS TABLE (
    id UUID,
    slug TEXT,
    name TEXT,
    category public.package_category,
    type VARCHAR(50),
    description TEXT,
    travel_id UUID,
    travel_name TEXT,
    travel_slug TEXT,
    travel_description TEXT,
    travel_logo_path TEXT,
    travel_address TEXT,
    travel_verified_at TIMESTAMPTZ,
    departure_city TEXT,
    departure_date DATE,
    return_date DATE,
    duration INT,
    price NUMERIC(15, 2),
    quota INT,
    seats_left INT,
    cover_image_path TEXT,
    gallery_paths TEXT[],
    airline TEXT,
    hotel_makkah TEXT,
    hotel_madinah TEXT,
    hotel_distance_makkah TEXT,
    hotel_distance_madinah TEXT,
    room_type TEXT,
    facilities TEXT[],
    inclusions TEXT[],
    exclusions TEXT[],
    terms TEXT,
    license_type public.license_type,
    license_number TEXT,
    license_expires_at DATE,
    average_rating NUMERIC(3, 2),
    review_count BIGINT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        c.id,
        c.slug,
        c.name,
        c.category,
        c.type,
        c.description,
        c.travel_id,
        c.travel_name,
        c.travel_slug,
        c.travel_description,
        c.travel_logo_path,
        c.travel_address,
        c.travel_verified_at,
        c.departure_city,
        c.departure_date,
        c.return_date,
        c.duration,
        c.price,
        c.quota,
        c.seats_left,
        c.cover_image_path,
        c.gallery_paths,
        c.airline,
        c.hotel_makkah,
        c.hotel_madinah,
        c.hotel_distance_makkah,
        c.hotel_distance_madinah,
        c.room_type,
        c.facilities,
        c.inclusions,
        c.exclusions,
        c.terms,
        c.license_type,
        c.license_number,
        c.license_expires_at,
        c.average_rating,
        c.review_count
    FROM public.get_public_package_catalog_internal() AS c
    WHERE c.slug = pg_catalog.lower(pg_catalog.btrim(COALESCE(target_slug, '')))
    LIMIT 1;
$$;

COMMENT ON FUNCTION public.get_public_package_detail(TEXT) IS
    'Detail paket publik berdasarkan slug, hanya untuk paket yang layak tampil.';

REVOKE ALL ON FUNCTION public.get_public_package_detail(TEXT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_package_detail(TEXT)
    TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. DIREKTORI TRAVEL PUBLIK
-- ---------------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.get_public_travels();

CREATE OR REPLACE FUNCTION public.get_public_travels()
RETURNS TABLE (
    id UUID,
    name TEXT,
    slug TEXT,
    description TEXT,
    address TEXT,
    logo_path TEXT,
    verified_at TIMESTAMPTZ,
    ppiu_number TEXT,
    ppiu_expires_at DATE,
    pihk_number TEXT,
    pihk_expires_at DATE,
    published_package_count BIGINT,
    average_rating NUMERIC(3, 2),
    review_count BIGINT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        t.id,
        t.name::TEXT,
        t.slug::TEXT,
        t.description,
        t.address,
        t.logo_path,
        t.verified_at,
        ppiu.license_number::TEXT,
        ppiu.expires_at,
        pihk.license_number::TEXT,
        pihk.expires_at,
        COALESCE(pkg.published_package_count, 0)::BIGINT,
        COALESCE(rev.average_rating, 0)::NUMERIC(3, 2),
        COALESCE(rev.review_count, 0)::BIGINT
    FROM public.travels AS t
    LEFT JOIN LATERAL (
        SELECT l.license_number, l.expires_at
        FROM public.travel_licenses AS l
        WHERE l.travel_id = t.id
          AND l.license_type = 'PPIU'::public.license_type
          AND l.status = 'verified'::public.license_status
          AND l.expires_at >= CURRENT_DATE
        ORDER BY l.expires_at DESC, l.verified_at DESC NULLS LAST
        LIMIT 1
    ) AS ppiu ON TRUE
    LEFT JOIN LATERAL (
        SELECT l.license_number, l.expires_at
        FROM public.travel_licenses AS l
        WHERE l.travel_id = t.id
          AND l.license_type = 'PIHK'::public.license_type
          AND l.status = 'verified'::public.license_status
          AND l.expires_at >= CURRENT_DATE
        ORDER BY l.expires_at DESC, l.verified_at DESC NULLS LAST
        LIMIT 1
    ) AS pihk ON TRUE
    LEFT JOIN LATERAL (
        SELECT COUNT(*)::BIGINT AS published_package_count
        FROM public.get_public_package_catalog_internal() AS c
        WHERE c.travel_id = t.id
    ) AS pkg ON TRUE
    LEFT JOIN LATERAL (
        SELECT
            ROUND(AVG(r.rating)::NUMERIC, 2) AS average_rating,
            COUNT(*)::BIGINT AS review_count
        FROM public.reviews AS r
        WHERE r.travel_id = t.id
          AND r.status = 'published'::public.review_status
    ) AS rev ON TRUE
    WHERE t.verification_status = 'verified'::public.travel_verification_status
      AND (ppiu.license_number IS NOT NULL OR pihk.license_number IS NOT NULL)
    ORDER BY t.name ASC;
$$;

COMMENT ON FUNCTION public.get_public_travels() IS
    'Direktori travel terverifikasi yang masih memiliki izin PPIU/PIHK valid.';

REVOKE ALL ON FUNCTION public.get_public_travels()
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_travels()
    TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- 5. DETAIL TRAVEL PUBLIK BERDASARKAN SLUG
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_public_travel_detail(target_slug TEXT)
RETURNS TABLE (
    id UUID,
    name TEXT,
    slug TEXT,
    description TEXT,
    address TEXT,
    logo_path TEXT,
    verified_at TIMESTAMPTZ,
    ppiu_number TEXT,
    ppiu_expires_at DATE,
    pihk_number TEXT,
    pihk_expires_at DATE,
    published_package_count BIGINT,
    average_rating NUMERIC(3, 2),
    review_count BIGINT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        t.id,
        t.name,
        t.slug,
        t.description,
        t.address,
        t.logo_path,
        t.verified_at,
        t.ppiu_number,
        t.ppiu_expires_at,
        t.pihk_number,
        t.pihk_expires_at,
        t.published_package_count,
        t.average_rating,
        t.review_count
    FROM public.get_public_travels() AS t
    WHERE t.slug = pg_catalog.lower(pg_catalog.btrim(COALESCE(target_slug, '')))
    LIMIT 1;
$$;

COMMENT ON FUNCTION public.get_public_travel_detail(TEXT) IS
    'Detail travel publik berdasarkan slug, hanya travel verified dengan izin valid.';

REVOKE ALL ON FUNCTION public.get_public_travel_detail(TEXT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_travel_detail(TEXT)
    TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- 6. JADWAL PAKET PUBLIK (VERSI MARKETPLACE)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_public_package_schedules(target_package_id UUID)
RETURNS TABLE (
    id UUID,
    package_id UUID,
    date DATE,
    "time" TIME,
    activity VARCHAR(150),
    location VARCHAR(150),
    description TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        s.id,
        s.package_id,
        s.date,
        s.time,
        s.activity,
        s.location,
        s.description
    FROM public.schedules AS s
    JOIN public.get_public_package_catalog_internal() AS c
      ON c.id = s.package_id
    WHERE s.package_id = target_package_id
    ORDER BY s.date ASC, s.time ASC;
$$;

COMMENT ON FUNCTION public.get_public_package_schedules(UUID) IS
    'Agenda paket publik; hanya tampil jika paket lolos syarat katalog.';

REVOKE ALL ON FUNCTION public.get_public_package_schedules(UUID)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_package_schedules(UUID)
    TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- 7. ULASAN PUBLIK
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_public_reviews(
    target_package_id UUID,
    page_limit INT DEFAULT 10,
    page_offset INT DEFAULT 0
)
RETURNS TABLE (
    id UUID,
    rating INT,
    comment TEXT,
    reviewer_name TEXT,
    created_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        r.id,
        r.rating,
        r.comment,
        CASE
            WHEN pg_catalog.btrim(COALESCE(pr.full_name, '')) = '' THEN 'Jamaah'
            ELSE pg_catalog.split_part(pg_catalog.btrim(pr.full_name), ' ', 1)
                 || CASE
                        WHEN pg_catalog.strpos(pg_catalog.btrim(pr.full_name), ' ') > 0
                            THEN ' ' || pg_catalog.left(
                                pg_catalog.split_part(pg_catalog.btrim(pr.full_name), ' ', 2), 1
                            ) || '.'
                        ELSE ''
                    END
        END AS reviewer_name,
        r.created_at
    FROM public.reviews AS r
    JOIN public.get_public_package_catalog_internal() AS c
      ON c.id = r.package_id
    JOIN public.profiles AS pr
      ON pr.id = r.customer_profile_id
    WHERE r.package_id = target_package_id
      AND r.status = 'published'::public.review_status
    ORDER BY r.created_at DESC
    LIMIT GREATEST(LEAST(COALESCE(page_limit, 10), 50), 1)
    OFFSET GREATEST(COALESCE(page_offset, 0), 0);
$$;

COMMENT ON FUNCTION public.get_public_reviews(UUID, INT, INT) IS
    'Ulasan terbit untuk paket publik dengan nama penulis disamarkan.';

REVOKE ALL ON FUNCTION public.get_public_reviews(UUID, INT, INT)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_reviews(UUID, INT, INT)
    TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- 8. KOMPATIBILITAS STOREFRONT LAMA
-- ---------------------------------------------------------------------------
-- packageService web masih memanggil get_public_packages() dan
-- get_public_packages_registered_counts(). Keduanya diarahkan ke helper katalog
-- baru agar filter izin dan moderasi tetap berlaku.
DROP FUNCTION IF EXISTS public.get_public_packages();

CREATE OR REPLACE FUNCTION public.get_public_packages()
RETURNS TABLE (
    id UUID,
    travel_id UUID,
    travel_name TEXT,
    travel_slug TEXT,
    travel_logo_path TEXT,
    is_published BOOLEAN,
    name TEXT,
    type VARCHAR(50),
    price NUMERIC(15, 2),
    departure_date DATE,
    return_date DATE,
    duration INT,
    quota INT,
    description TEXT,
    registered_count BIGINT,
    created_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ,
    slug TEXT,
    category public.package_category,
    departure_city TEXT,
    cover_image_path TEXT,
    license_type public.license_type,
    license_number TEXT,
    license_expires_at DATE,
    average_rating NUMERIC(3, 2),
    review_count BIGINT,
    facilities TEXT[],
    seats_left INT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        c.id,
        c.travel_id,
        c.travel_name,
        c.travel_slug,
        c.travel_logo_path,
        TRUE,
        c.name,
        c.type,
        c.price,
        c.departure_date,
        c.return_date,
        c.duration,
        c.quota,
        c.description,
        c.used_count::BIGINT AS registered_count,
        c.created_at,
        c.updated_at,
        c.slug,
        c.category,
        c.departure_city,
        c.cover_image_path,
        c.license_type,
        c.license_number,
        c.license_expires_at,
        c.average_rating,
        c.review_count,
        c.facilities,
        c.seats_left
    FROM public.get_public_package_catalog_internal() AS c
    ORDER BY c.departure_date ASC, c.id ASC
    LIMIT 100;
$$;

COMMENT ON FUNCTION public.get_public_packages() IS
    'Kompatibilitas storefront lama; memakai aturan katalog publik Fase 11.';

REVOKE ALL ON FUNCTION public.get_public_packages()
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_packages()
    TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_public_packages_registered_counts()
RETURNS TABLE (
    package_id UUID,
    registered_count BIGINT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        c.id AS package_id,
        c.used_count::BIGINT AS registered_count
    FROM public.get_public_package_catalog_internal() AS c
    WHERE c.used_count > 0;
$$;

COMMENT ON FUNCTION public.get_public_packages_registered_counts() IS
    'Jumlah jamaah aktif per paket publik berdasarkan order marketplace.';

REVOKE ALL ON FUNCTION public.get_public_packages_registered_counts()
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_packages_registered_counts()
    TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- 9. CATATAN OPERASIONAL
-- ---------------------------------------------------------------------------
-- - Anon tetap tidak memiliki policy SELECT pada tabel packages/travels.
-- - Nomor dan masa berlaku izin diambil dari travel_licenses yang verified.
-- - Paket yang izinnya kedaluwarsa otomatis hilang dari katalog tanpa perlu
--   mengubah is_published.
-- - get_public_reviews() hanya mengembalikan nama depan + inisial, bukan data
--   identitas lengkap seperti paspor, kontak, atau surel.
