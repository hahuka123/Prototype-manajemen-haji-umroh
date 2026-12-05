-- ============================================================================
-- SAFAR MULTI-TENANT MIGRATION 4/4: PUBLIC CATALOG RPCS & QUOTA HELPERS
-- File: supabase/migrations/20261205120300_safar_public_catalog.sql
-- ============================================================================
-- Tujuan:
-- 1. Menyediakan RPC katalog publik aman untuk anon & authenticated tanpa
--    membuka SELECT langsung ke tabel internal travels, packages, schedules, atau jamaah.
-- 2. Menjamin nol kebocoran PII dan hanya menampilkan Travel berstatus 'verified'
--    serta paket dengan is_published = TRUE.
-- 3. Membatasi fungsi kuota internal lama agar tidak dapat diakses anon.
-- ============================================================================

-- 1. DIREKTORI TRAVEL PUBLIK (Hanya kolom publik, Travel 'verified')
CREATE OR REPLACE FUNCTION public.get_public_travels()
RETURNS TABLE (
    id UUID,
    name VARCHAR(150),
    slug VARCHAR(160),
    ppiu_number VARCHAR(100),
    pihk_number VARCHAR(100),
    description TEXT,
    address TEXT,
    logo_path TEXT,
    published_package_count BIGINT
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        t.id,
        t.name,
        t.slug,
        t.ppiu_number,
        t.pihk_number,
        t.description,
        t.address,
        t.logo_path,
        COUNT(p.id) FILTER (WHERE p.is_published = TRUE) AS published_package_count
    FROM public.travels t
    LEFT JOIN public.packages p ON p.travel_id = t.id
    WHERE t.verification_status = 'verified'::public.travel_verification_status
    GROUP BY t.id, t.name, t.slug, t.ppiu_number, t.pihk_number, t.description, t.address, t.logo_path
    ORDER BY t.name ASC;
$$;

REVOKE ALL ON FUNCTION public.get_public_travels() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_travels() TO anon, authenticated;

-- 2. KATALOG PAKET PUBLIK (Hanya paket is_published = TRUE dari Travel 'verified')
CREATE OR REPLACE FUNCTION public.get_public_packages()
RETURNS TABLE (
    id UUID,
    travel_id UUID,
    travel_name VARCHAR(150),
    travel_slug VARCHAR(160),
    travel_logo_path TEXT,
    name VARCHAR(150),
    type VARCHAR(50),
    price NUMERIC(15, 2),
    departure_date DATE,
    return_date DATE,
    duration INT,
    quota INT,
    description TEXT,
    registered_count BIGINT
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        p.id,
        p.travel_id,
        t.name AS travel_name,
        t.slug AS travel_slug,
        t.logo_path AS travel_logo_path,
        p.name,
        p.type,
        p.price,
        p.departure_date,
        p.return_date,
        p.duration,
        p.quota,
        p.description,
        COUNT(DISTINCT COALESCE(j.profile_id, j.id)) AS registered_count
    FROM public.packages p
    JOIN public.travels t ON t.id = p.travel_id
    LEFT JOIN public.jamaah j ON j.package_id = p.id
    WHERE p.is_published = TRUE
      AND t.verification_status = 'verified'::public.travel_verification_status
    GROUP BY
        p.id, p.travel_id, t.name, t.slug, t.logo_path,
        p.name, p.type, p.price, p.departure_date, p.return_date,
        p.duration, p.quota, p.description
    ORDER BY p.departure_date ASC;
$$;

REVOKE ALL ON FUNCTION public.get_public_packages() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_packages() TO anon, authenticated;

-- 3. AGENDA JADWAL PAKET PUBLIK (Hanya untuk paket published & Travel verified)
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
    FROM public.schedules s
    JOIN public.packages p ON p.id = s.package_id
    JOIN public.travels t ON t.id = p.travel_id
    WHERE s.package_id = target_package_id
      AND p.is_published = TRUE
      AND t.verification_status = 'verified'::public.travel_verification_status
    ORDER BY s.date ASC, s.time ASC;
$$;

REVOKE ALL ON FUNCTION public.get_public_package_schedules(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_package_schedules(UUID) TO anon, authenticated;

-- 4. AGREGAT KUOTA PAKET PUBLIK (Hanya angka terisi tanpa PII)
CREATE OR REPLACE FUNCTION public.get_public_packages_registered_counts()
RETURNS TABLE (
    package_id UUID,
    registered_count BIGINT
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        j.package_id,
        COUNT(DISTINCT COALESCE(j.profile_id, j.id)) AS registered_count
    FROM public.jamaah j
    JOIN public.packages p ON p.id = j.package_id
    JOIN public.travels t ON t.id = p.travel_id
    WHERE j.package_id IS NOT NULL
      AND p.is_published = TRUE
      AND t.verification_status = 'verified'::public.travel_verification_status
    GROUP BY j.package_id;
$$;

REVOKE ALL ON FUNCTION public.get_public_packages_registered_counts() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_packages_registered_counts() TO anon, authenticated;

-- 5. FUNGSI KUOTA INTERNAL (Diperketat: hanya authenticated, cabut dari anon)
CREATE OR REPLACE FUNCTION public.get_packages_registered_counts()
RETURNS TABLE (
    package_id UUID,
    registered_count BIGINT
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $$
    SELECT
        j.package_id,
        COUNT(DISTINCT COALESCE(j.profile_id, j.id)) AS registered_count
    FROM public.jamaah j
    JOIN public.packages p ON p.id = j.package_id
    WHERE j.package_id IS NOT NULL
      AND (
          public.is_platform_admin()
          OR public.is_travel_owner(p.travel_id)
          OR (
              p.is_published = TRUE
              AND EXISTS (
                  SELECT 1 FROM public.travels t
                  WHERE t.id = p.travel_id AND t.verification_status = 'verified'::public.travel_verification_status
              )
          )
      )
    GROUP BY j.package_id;
$$;

REVOKE ALL ON FUNCTION public.get_packages_registered_counts() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_packages_registered_counts() TO authenticated;

CREATE OR REPLACE FUNCTION public.get_package_registered_count(target_package_id UUID)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    total INT;
BEGIN
    SELECT COUNT(DISTINCT COALESCE(j.profile_id, j.id)) INTO total
    FROM public.jamaah j
    JOIN public.packages p ON p.id = j.package_id
    WHERE j.package_id = target_package_id
      AND (
          public.is_platform_admin()
          OR public.is_travel_owner(p.travel_id)
          OR (
              p.is_published = TRUE
              AND EXISTS (
                  SELECT 1 FROM public.travels t
                  WHERE t.id = p.travel_id AND t.verification_status = 'verified'::public.travel_verification_status
              )
          )
      );
    RETURN COALESCE(total, 0);
END;
$$;

REVOKE ALL ON FUNCTION public.get_package_registered_count(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_package_registered_count(UUID) TO authenticated;
