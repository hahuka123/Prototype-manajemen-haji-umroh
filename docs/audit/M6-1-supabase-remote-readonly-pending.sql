-- SAFAR M6.1: Query yang belum tersedia dari hasil audit sebelumnya.
-- Query 7, 8, 9, 15, dan 16 sengaja tidak disertakan karena hasilnya sudah ada.
-- Jalankan query ini secara manual di SQL Editor pada proyek SAFAR yang benar.
-- Semua statement adalah SELECT metadata; tidak membaca akun, kredensial,
-- nilai tabel operasional, atau isi objek Storage.

-- 1. Daftar relasi (tabel, view, dan materialized view) pada schema SAFAR,
-- Storage, serta schema migration history bila tersedia.
SELECT
    table_schema,
    table_name,
    table_type
FROM information_schema.tables
WHERE table_schema IN ('public', 'storage', 'supabase_migrations')
ORDER BY table_schema, table_name;

-- 2. Nama kolom dan tipe data pada schema SAFAR, Storage, dan migration history.
-- Column defaults sengaja tidak dipilih agar ekspresi literal tidak terekspos.
SELECT
    table_schema,
    table_name,
    ordinal_position,
    column_name,
    data_type,
    udt_name,
    is_nullable,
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

-- 10. Metadata function/procedure public: signature, return type, volatility,
-- SECURITY DEFINER, dan ACL. Source dan per-function settings tidak ditampilkan.
SELECT
    ns.nspname AS schema_name,
    proc.proname AS routine_name,
    pg_get_function_identity_arguments(proc.oid) AS arguments,
    pg_get_function_result(proc.oid) AS result_type,
    proc.prokind AS routine_kind,
    proc.provolatile AS volatility,
    proc.prosecdef AS is_security_definer,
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

-- 12. Metadata trigger non-internal pada schema public, Storage, dan Auth.
-- Tidak memilih definisi trigger atau membaca baris/payload Auth.
SELECT
    relns.nspname AS table_schema,
    rel.relname AS table_name,
    trg.tgname AS trigger_name,
    trg.tgenabled AS enabled_state,
    fns.nspname AS function_schema,
    fn.proname AS function_name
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
-- Jalankan query 14 hanya jika hasilnya menunjukkan schema_migrations.
SELECT
    ns.nspname AS schema_name,
    cls.relname AS relation_name,
    cls.relkind AS relation_kind
FROM pg_class AS cls
JOIN pg_namespace AS ns
  ON ns.oid = cls.relnamespace
WHERE ns.nspname = 'supabase_migrations'
  AND cls.relname = 'schema_migrations';

-- 14. Migration version yang tercatat; jalankan hanya jika query 13 menemukan
-- supabase_migrations.schema_migrations. Tidak membaca/menjalankan migration.
SELECT version
FROM supabase_migrations.schema_migrations
ORDER BY version;
