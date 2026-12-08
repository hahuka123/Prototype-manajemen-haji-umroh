-- SAFAR: inspeksi read-only sebelum bootstrap Platform Admin pertama.
-- Jalankan manual pada Supabase SQL Editor untuk proyek yang sudah dipastikan benar.
-- Seluruh statement di bawah hanya membaca katalog PostgreSQL.

-- 1. Nilai enum role yang tersedia.
SELECT
    n.nspname AS schema_name,
    t.typname AS enum_name,
    e.enumlabel AS role_label,
    e.enumsortorder
FROM pg_catalog.pg_type AS t
JOIN pg_catalog.pg_namespace AS n ON n.oid = t.typnamespace
LEFT JOIN pg_catalog.pg_enum AS e ON e.enumtypid = t.oid
WHERE n.nspname = 'public'
  AND t.typname = 'user_role'
ORDER BY e.enumsortorder;

-- 2. Keberadaan tabel profiles, status RLS, dan trigger proteksi role.
WITH target_table AS (
    SELECT pg_catalog.to_regclass('public.profiles') AS relation_oid
)
SELECT
    tt.relation_oid IS NOT NULL AS profiles_exists,
    c.relrowsecurity AS rls_enabled,
    c.relforcerowsecurity AS rls_forced,
    pg_catalog.pg_get_userbyid(c.relowner) AS table_owner,
    tr.tgname AS trigger_name,
    tr.tgenabled AS trigger_enabled_state,
    pg_catalog.pg_get_triggerdef(tr.oid, true) AS trigger_definition,
    pn.nspname || '.' || p.proname AS trigger_function,
    pg_catalog.pg_get_functiondef(p.oid) AS trigger_function_definition
FROM target_table AS tt
LEFT JOIN pg_catalog.pg_class AS c ON c.oid = tt.relation_oid
LEFT JOIN pg_catalog.pg_trigger AS tr
    ON tr.tgrelid = c.oid
   AND NOT tr.tgisinternal
   AND (
       tr.tgname IN (
           'trg_profiles_prevent_role_escalation',
           'trg_protect_profile_role_update'
       )
       OR tr.tgfoid IN (
           SELECT fp.oid
           FROM pg_catalog.pg_proc AS fp
           JOIN pg_catalog.pg_namespace AS fn ON fn.oid = fp.pronamespace
           WHERE fn.nspname = 'public'
             AND fp.proname IN (
                 'prevent_profile_role_escalation',
                 'protect_profile_role_update'
             )
       )
   )
LEFT JOIN pg_catalog.pg_proc AS p ON p.oid = tr.tgfoid
LEFT JOIN pg_catalog.pg_namespace AS pn ON pn.oid = p.pronamespace
ORDER BY tr.tgname;

-- 3. Definisi dan properti fungsi yang relevan.
WITH expected_functions(function_name, argument_count, function_status) AS (
    VALUES
        ('prevent_profile_role_escalation', 0, 'canonical trigger'),
        ('is_platform_admin', 0, 'authorization helper'),
        ('admin_grant_travel_role', 1, 'canonical RPC'),
        ('protect_profile_role_update', 0, 'legacy trigger'),
        ('provision_travel_role', 1, 'legacy RPC')
)
SELECT
    e.function_name AS expected_function,
    e.argument_count AS expected_argument_count,
    e.function_status,
    p.oid IS NOT NULL AS function_exists,
    CASE
        WHEN p.oid IS NOT NULL THEN
            pn.nspname || '.' || p.proname || '(' ||
            pg_catalog.pg_get_function_identity_arguments(p.oid) || ')'
    END AS function_signature,
    pg_catalog.pg_get_userbyid(p.proowner) AS function_owner,
    p.prosecdef AS security_definer,
    p.proconfig AS function_settings,
    CASE
        WHEN p.oid IS NOT NULL THEN pg_catalog.pg_get_functiondef(p.oid)
    END AS function_definition
FROM expected_functions AS e
LEFT JOIN pg_catalog.pg_proc AS p
    ON p.proname = e.function_name
   AND p.pronargs = e.argument_count
   AND p.pronamespace = (
       SELECT n.oid
       FROM pg_catalog.pg_namespace AS n
       WHERE n.nspname = 'public'
   )
LEFT JOIN pg_catalog.pg_namespace AS pn
    ON pn.oid = p.pronamespace
ORDER BY e.function_name, function_signature;

-- 4. Policy SELECT, INSERT, UPDATE (termasuk policy FOR ALL) pada profiles.
WITH expected_commands(command_name) AS (
    VALUES ('SELECT'), ('INSERT'), ('UPDATE')
)
SELECT
    pg_catalog.to_regclass('public.profiles') IS NOT NULL AS profiles_exists,
    c.command_name,
    p.policyname AS policy_name,
    p.permissive,
    p.roles AS policy_roles,
    p.cmd AS policy_command,
    p.qual AS using_expression,
    p.with_check AS with_check_expression
FROM expected_commands AS c
LEFT JOIN pg_catalog.pg_policies AS p
    ON p.schemaname = 'public'
   AND p.tablename = 'profiles'
   AND (p.cmd = c.command_name OR p.cmd = 'ALL')
ORDER BY c.command_name, p.policyname;

-- 5. Hak akses efektif pada tabel dan kolom role untuk role yang diminta.
-- Hak UPDATE kolom role saja tidak membuktikan role dapat berubah:
-- trigger proteksi harus aktif dan memvalidasi aktor.
WITH target_roles(role_name) AS (
    VALUES ('anon'), ('authenticated'), ('service_role'), ('postgres')
)
SELECT
    tr.role_name,
    r.oid IS NOT NULL AS role_exists,
    r.rolsuper AS is_superuser,
    r.rolbypassrls AS bypasses_rls,
    r.rolcreaterole AS can_create_roles,
    ti.relation_oid IS NOT NULL AS profiles_exists,
    CASE WHEN r.oid IS NOT NULL AND ti.relation_oid IS NOT NULL
        THEN pg_catalog.has_table_privilege(r.oid, ti.relation_oid, 'SELECT')
    END AS can_select_profiles,
    CASE WHEN r.oid IS NOT NULL AND ti.relation_oid IS NOT NULL
        THEN pg_catalog.has_table_privilege(r.oid, ti.relation_oid, 'INSERT')
    END AS can_insert_profiles,
    CASE WHEN r.oid IS NOT NULL AND ti.relation_oid IS NOT NULL
        THEN pg_catalog.has_table_privilege(r.oid, ti.relation_oid, 'UPDATE')
    END AS can_update_profiles,
    CASE WHEN r.oid IS NOT NULL AND ti.relation_oid IS NOT NULL
        THEN pg_catalog.has_table_privilege(r.oid, ti.relation_oid, 'DELETE')
    END AS can_delete_profiles,
    CASE WHEN r.oid IS NOT NULL AND ti.relation_oid IS NOT NULL
        THEN pg_catalog.has_column_privilege(r.oid, ti.relation_oid, 'role', 'UPDATE')
    END AS can_update_role_column
FROM target_roles AS tr
LEFT JOIN pg_catalog.pg_roles AS r ON r.rolname = tr.role_name
CROSS JOIN (
    SELECT pg_catalog.to_regclass('public.profiles') AS relation_oid
) AS ti
ORDER BY tr.role_name;

-- 6. Hak EXECUTE efektif atas fungsi terkait untuk role yang diminta.
WITH expected_functions(function_name, argument_count, function_status) AS (
    VALUES
        ('prevent_profile_role_escalation', 0, 'canonical trigger'),
        ('is_platform_admin', 0, 'authorization helper'),
        ('admin_grant_travel_role', 1, 'canonical RPC'),
        ('protect_profile_role_update', 0, 'legacy trigger'),
        ('provision_travel_role', 1, 'legacy RPC')
),
target_roles(role_name) AS (
    VALUES ('anon'), ('authenticated'), ('service_role'), ('postgres')
)
SELECT
    e.function_name AS expected_function,
    e.function_status,
    p.oid IS NOT NULL AS function_exists,
    CASE
        WHEN p.oid IS NOT NULL THEN
            pn.nspname || '.' || p.proname || '(' ||
            pg_catalog.pg_get_function_identity_arguments(p.oid) || ')'
    END AS function_signature,
    tr.role_name,
    r.oid IS NOT NULL AS role_exists,
    CASE WHEN p.oid IS NOT NULL AND r.oid IS NOT NULL
        THEN pg_catalog.has_function_privilege(r.oid, p.oid, 'EXECUTE')
    END AS can_execute_function
FROM expected_functions AS e
CROSS JOIN target_roles AS tr
LEFT JOIN pg_catalog.pg_proc AS p
    ON p.proname = e.function_name
   AND p.pronargs = e.argument_count
   AND p.pronamespace = (
       SELECT n.oid
       FROM pg_catalog.pg_namespace AS n
       WHERE n.nspname = 'public'
   )
LEFT JOIN pg_catalog.pg_namespace AS pn
    ON pn.oid = p.pronamespace
LEFT JOIN pg_catalog.pg_roles AS r ON r.rolname = tr.role_name
ORDER BY e.function_name, function_signature, tr.role_name;
