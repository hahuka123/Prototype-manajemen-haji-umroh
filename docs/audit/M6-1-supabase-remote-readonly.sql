-- SAFAR M6.1: Inventaris metadata Supabase Remote secara READ-ONLY.
-- Jalankan manual melalui SQL Editor setelah memastikan proyek yang dipilih benar.
-- Seluruh statement di bawah adalah SELECT; file ini tidak membaca baris pengguna,
-- isi dokumen Storage, token, password, atau definisi source function.
--
-- Acuan lokal dari M6: profiles, travels, packages, schedules, jamaah,
-- documents, installment_terms, payments, notifications, serta tabel ML.
-- Policy penting lokal mencakup scope platform_admin/travel/jamaah, katalog
-- verified + is_published, dan bucket documents/payment-proofs/travel-assets/
-- travel-logos. Hasil query ini yang menentukan apakah objek tersebut ada Remote.
--
-- Catatan Auth: konfigurasi provider Google dikelola Supabase Auth/GoTrue dan
-- tidak tersedia melalui katalog SQL PostgreSQL yang stabil. Jangan query
-- auth.users, auth.identities, token, atau password untuk audit provider.

-- 1. Daftar relasi (tabel, view, dan materialized view) pada schema SAFAR,
-- Storage, serta schema migration history bila tersedia.
SELECT
    table_schema,
    table_name,
    table_type
FROM information_schema.tables
WHERE table_schema IN ('public', 'storage', 'supabase_migrations')
ORDER BY table_schema, table_name;

-- 2. Nama kolom dan tipe data; hanya metadata schema, tidak membaca nilai kolom.
SELECT
    table_schema,
    table_name,
    ordinal_position,
    column_name,
    data_type,
    udt_name,
    is_nullable,
    column_default,
    is_generated
FROM information_schema.columns
WHERE table_schema IN ('public', 'storage', 'supabase_migrations')
ORDER BY table_schema, table_name, ordinal_position;

-- 3. Tipe constraint yang dideklarasikan pada tabel.
SELECT
    constraint_schema,
    table_name,
    constraint_name,
    constraint_type,
    is_deferrable,
    initially_deferred
FROM information_schema.table_constraints
WHERE constraint_schema IN ('public', 'storage')
ORDER BY constraint_schema, table_name, constraint_name;

-- 4. Relasi foreign key beserta tabel dan kolom yang dirujuk.
SELECT
    tc.constraint_schema,
    tc.table_name,
    kcu.column_name,
    ccu.table_schema AS referenced_schema,
    ccu.table_name AS referenced_table,
    ccu.column_name AS referenced_column,
    tc.constraint_name
FROM information_schema.table_constraints AS tc
JOIN information_schema.key_column_usage AS kcu
  ON kcu.constraint_schema = tc.constraint_schema
 AND kcu.constraint_name = tc.constraint_name
 AND kcu.table_name = tc.table_name
JOIN information_schema.constraint_column_usage AS ccu
  ON ccu.constraint_schema = tc.constraint_schema
 AND ccu.constraint_name = tc.constraint_name
WHERE tc.constraint_type = 'FOREIGN KEY'
  AND tc.constraint_schema IN ('public', 'storage')
ORDER BY tc.constraint_schema, tc.table_name, tc.constraint_name, kcu.ordinal_position;

-- 5. Index dan constraint index; definisi index hanya metadata, bukan data tabel.
SELECT
    ns.nspname AS schema_name,
    tbl.relname AS table_name,
    idx.relname AS index_name,
    pi.indisprimary AS is_primary,
    pi.indisunique AS is_unique,
    pi.indisvalid AS is_valid,
    pi.indisready AS is_ready,
    pg_get_indexdef(idx.oid) AS index_definition
FROM pg_index AS pi
JOIN pg_class AS idx
  ON idx.oid = pi.indexrelid
JOIN pg_class AS tbl
  ON tbl.oid = pi.indrelid
JOIN pg_namespace AS ns
  ON ns.oid = tbl.relnamespace
WHERE ns.nspname IN ('public', 'storage')
ORDER BY ns.nspname, tbl.relname, idx.relname;

-- 6. Enum PostgreSQL dan seluruh label enum pada schema public.
SELECT
    ns.nspname AS schema_name,
    typ.typname AS enum_name,
    en.enumlabel AS enum_value,
    en.enumsortorder AS enum_order
FROM pg_type AS typ
JOIN pg_namespace AS ns
  ON ns.oid = typ.typnamespace
JOIN pg_enum AS en
  ON en.enumtypid = typ.oid
WHERE ns.nspname = 'public'
ORDER BY ns.nspname, typ.typname, en.enumsortorder;

-- 7. Policy RLS pada tabel public dan Storage, termasuk role target serta
-- ekspresi USING/WITH CHECK; tidak membaca baris yang dilindungi policy.
SELECT
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual AS using_expression,
    with_check AS check_expression
FROM pg_policies
WHERE schemaname IN ('public', 'storage')
ORDER BY schemaname, tablename, policyname;

-- 8. GRANT tingkat tabel yang terlihat oleh role sesi SQL Editor.
SELECT
    table_schema,
    table_name,
    grantee,
    privilege_type,
    is_grantable
FROM information_schema.table_privileges
WHERE table_schema IN ('public', 'storage')
ORDER BY table_schema, table_name, grantee, privilege_type;

-- 9. GRANT tingkat kolom untuk mendeteksi akses kolom internal, termasuk
-- legal_doc_path; hasil hanya nama kolom dan privilege, bukan nilainya.
SELECT
    table_schema,
    table_name,
    column_name,
    grantee,
    privilege_type,
    is_grantable
FROM information_schema.column_privileges
WHERE table_schema IN ('public', 'storage')
ORDER BY table_schema, table_name, column_name, grantee, privilege_type;

-- 10. Metadata function/procedure public: signature, return type, volatility,
-- SECURITY DEFINER, konfigurasi, dan ACL. Source function tidak ditampilkan.
SELECT
    ns.nspname AS schema_name,
    proc.proname AS routine_name,
    pg_get_function_identity_arguments(proc.oid) AS arguments,
    pg_get_function_result(proc.oid) AS result_type,
    proc.prokind AS routine_kind,
    proc.provolatile AS volatility,
    proc.prosecdef AS is_security_definer,
    proc.proconfig AS routine_settings,
    proc.proacl::text AS routine_acl
FROM pg_proc AS proc
JOIN pg_namespace AS ns
  ON ns.oid = proc.pronamespace
WHERE ns.nspname = 'public'
ORDER BY ns.nspname, proc.proname, pg_get_function_identity_arguments(proc.oid);

-- 11. Hak EXECUTE function yang terlihat melalui information_schema.
SELECT
    routine_schema,
    routine_name,
    grantee,
    privilege_type,
    is_grantable
FROM information_schema.routine_privileges
WHERE routine_schema = 'public'
ORDER BY routine_schema, routine_name, grantee, privilege_type;

-- 12. Trigger non-internal pada schema public, Storage, dan Auth; hanya definisi
-- pemicu dan nama function, tidak membaca baris atau payload Auth.
SELECT
    relns.nspname AS table_schema,
    rel.relname AS table_name,
    trg.tgname AS trigger_name,
    trg.tgenabled AS enabled_state,
    fns.nspname AS function_schema,
    fn.proname AS function_name,
    pg_get_triggerdef(trg.oid, true) AS trigger_definition
FROM pg_trigger AS trg
JOIN pg_class AS rel
  ON rel.oid = trg.tgrelid
JOIN pg_namespace AS relns
  ON relns.oid = rel.relnamespace
JOIN pg_proc AS fn
  ON fn.oid = trg.tgfoid
JOIN pg_namespace AS fns
  ON fns.oid = fn.pronamespace
WHERE NOT trg.tgisinternal
  AND relns.nspname IN ('public', 'storage', 'auth')
ORDER BY relns.nspname, rel.relname, trg.tgname;

-- 13. Periksa apakah tabel migration history standar Supabase tersedia.
-- Jika tidak ada baris hasil, jangan jalankan query 14.
SELECT
    ns.nspname AS schema_name,
    cls.relname AS relation_name,
    cls.relkind AS relation_kind
FROM pg_class AS cls
JOIN pg_namespace AS ns
  ON ns.oid = cls.relnamespace
WHERE ns.nspname = 'supabase_migrations'
  AND cls.relname = 'schema_migrations';

-- 14. Migration version/name yang tercatat. Jalankan hanya jika query 13
-- mengonfirmasi tabel supabase_migrations.schema_migrations tersedia.
-- Tidak memilih kolom statements atau menjalankan isi migration.
SELECT version
FROM supabase_migrations.schema_migrations
ORDER BY version;

-- 15. Metadata bucket Storage saja; tidak membaca storage.objects atau file.
SELECT
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types,
    created_at,
    updated_at
FROM storage.buckets
ORDER BY name;

-- 16. Status RLS dan tipe relasi dari pg_class/pg_namespace, termasuk tabel
-- migration history dan relasi Auth tanpa membaca isi tabel.
SELECT
    ns.nspname AS schema_name,
    cls.relname AS relation_name,
    cls.relkind AS relation_kind,
    cls.reloptions AS relation_options,
    cls.relrowsecurity AS row_level_security_enabled,
    cls.relforcerowsecurity AS row_level_security_forced
FROM pg_class AS cls
JOIN pg_namespace AS ns
  ON ns.oid = cls.relnamespace
WHERE ns.nspname IN ('public', 'storage', 'auth', 'supabase_migrations')
  AND cls.relkind IN ('r', 'p', 'v', 'm', 'f')
ORDER BY ns.nspname, cls.relname;
