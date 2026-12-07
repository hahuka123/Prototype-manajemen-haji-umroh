-- SAFAR M6.2: Pelengkap metadata Remote yang belum memiliki hasil lengkap.
-- Jalankan setiap query secara manual melalui Supabase Dashboard SQL Editor,
-- setelah memverifikasi bahwa proyek yang dipilih adalah proyek SAFAR yang benar.
-- Semua statement hanya SELECT metadata; file ini tidak membaca data jamaah,
-- profil, pembayaran, dokumen, Auth users, atau objek Storage.

-- Query 1 — Inventaris ordinary/partitioned table, view, materialized view,
-- dan foreign table pada schema public, storage, dan migration history.
SELECT
    ns.nspname AS schema_name,
    cls.relname AS object_name,
    CASE cls.relkind
        WHEN 'r' THEN 'ordinary table'
        WHEN 'p' THEN 'partitioned table'
        WHEN 'v' THEN 'view'
        WHEN 'm' THEN 'materialized view'
        WHEN 'f' THEN 'foreign table'
    END AS object_type
FROM pg_class AS cls
JOIN pg_namespace AS ns
  ON ns.oid = cls.relnamespace
WHERE ns.nspname IN ('public', 'storage', 'supabase_migrations')
  AND cls.relkind IN ('r', 'p', 'v', 'm', 'f')
ORDER BY ns.nspname, cls.relname;

-- Query 2 — Nama kolom dan tipe data pada schema SAFAR, Storage, dan
-- migration history. Default sengaja tidak dipilih agar ekspresi literal
-- tidak terekspos.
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

-- Query 3 — Metadata tipe constraint yang dideklarasikan pada tabel.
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

-- Query 4 — Foreign key beserta tabel dan kolom yang dirujuk.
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

-- Query 5 — Metadata index dan constraint index; definisi index adalah
-- metadata skema, bukan isi baris tabel.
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

-- Query 10 — Signature, return type, SECURITY DEFINER, ACL, dan hanya entri
-- search_path function/procedure. Source function dan pengaturan lain tidak
-- ditampilkan. NULL search_path_setting berarti tidak ada entri eksplisit
-- pada konfigurasi function; itu bukan bukti bahwa search_path efektif aman.
SELECT
    ns.nspname AS schema_name,
    proc.proname AS routine_name,
    pg_get_function_identity_arguments(proc.oid) AS arguments,
    pg_get_function_result(proc.oid) AS result_type,
    proc.prokind AS routine_kind,
    proc.provolatile AS volatility,
    proc.prosecdef AS is_security_definer,
    cfg.setting AS search_path_setting,
    proc.proacl::text AS routine_acl
FROM pg_proc AS proc
JOIN pg_namespace AS ns
  ON ns.oid = proc.pronamespace
LEFT JOIN LATERAL
    unnest(COALESCE(proc.proconfig, ARRAY[]::text[])) AS cfg(setting)
    ON cfg.setting LIKE 'search_path=%'
WHERE ns.nspname IN ('public', 'auth', 'storage')
ORDER BY ns.nspname, proc.proname, pg_get_function_identity_arguments(proc.oid);

-- Query 11 — Hak EXECUTE function yang terlihat melalui information_schema.
-- Hasil bergantung pada privilege metadata yang terlihat oleh role SQL Editor.
SELECT
    routine_schema,
    routine_name,
    grantee,
    privilege_type,
    is_grantable
FROM information_schema.routine_privileges
WHERE routine_schema IN ('public', 'auth', 'storage')
ORDER BY routine_schema, routine_name, grantee, privilege_type;

-- Query 12 — Metadata trigger non-internal pada schema public, Storage, dan
-- Auth. Tidak membaca baris Auth/Storage atau source function.
SELECT
    relns.nspname AS table_schema,
    rel.relname AS table_name,
    trg.tgname AS trigger_name,
    trg.tgenabled AS enabled_state,
    CASE trg.tgenabled
        WHEN 'O' THEN 'origin'
        WHEN 'D' THEN 'disabled'
        WHEN 'R' THEN 'replica'
        WHEN 'A' THEN 'always'
        ELSE 'unknown'
    END AS enabled_mode,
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
