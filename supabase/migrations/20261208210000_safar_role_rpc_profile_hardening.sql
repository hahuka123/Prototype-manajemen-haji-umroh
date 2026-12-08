-- Align role provisioning and profile privileges without changing prior migrations.

DO $$
DECLARE
    legacy_trigger_function_oid OID;
    canonical_trigger_type SMALLINT;
    canonical_trigger_enabled "char";
    rpc_owner TEXT;
    admin_helper_oid OID;
    admin_helper_return_type TEXT;
    admin_helper_is_security_definer BOOLEAN;
    admin_helper_has_empty_search_path BOOLEAN;
    admin_helper_owner TEXT;
    signup_trigger_function_oid OID;
    signup_trigger_type SMALLINT;
    signup_function_is_security_definer BOOLEAN;
    signup_function_has_empty_search_path BOOLEAN;
    signup_function_owner TEXT;
    profiles_rls_enabled BOOLEAN;
BEGIN
    SELECT c.relrowsecurity
    INTO profiles_rls_enabled
    FROM pg_catalog.pg_class AS c
    WHERE c.oid = 'public.profiles'::regclass;

    IF profiles_rls_enabled IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION
            'RLS must be enabled on public.profiles before restricting client privileges.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM pg_catalog.pg_attribute AS a
        WHERE a.attrelid = 'public.profiles'::regclass
          AND a.attnum > 0
          AND NOT a.attisdropped
          AND a.attname NOT IN ('id', 'full_name', 'role', 'phone', 'created_at', 'updated_at')
    ) THEN
        RAISE EXCEPTION
            'public.profiles has an unreviewed column; inspect column-level privileges before migration.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM (
            VALUES
                ('Platform Admin dapat membaca dan mengelola semua profil', '*'::"char"),
                ('Travel dapat membaca profil jamaah miliknya', 'r'::"char"),
                ('Pengguna dapat membaca profil sendiri', 'r'::"char"),
                ('Pengguna dapat mengupdate profil sendiri', 'w'::"char")
        ) AS required_policy(policy_name, policy_command)
        WHERE NOT EXISTS (
            SELECT 1
            FROM pg_catalog.pg_policy AS p
            WHERE p.polrelid = 'public.profiles'::regclass
              AND p.polname = required_policy.policy_name
              AND p.polcmd = required_policy.policy_command
        )
    ) THEN
        RAISE EXCEPTION
            'Required public.profiles RLS policies are missing or have unexpected commands.';
    END IF;

    SELECT t.tgfoid, t.tgtype
    INTO signup_trigger_function_oid, signup_trigger_type
    FROM pg_catalog.pg_trigger AS t
    WHERE t.tgrelid = 'auth.users'::regclass
      AND t.tgname = 'on_auth_user_created'
      AND NOT t.tgisinternal
      AND t.tgenabled IN ('O', 'A');

    IF signup_trigger_function_oid IS DISTINCT FROM
       pg_catalog.to_regprocedure('public.handle_new_user()')::oid
       OR signup_trigger_type IS DISTINCT FROM 5 THEN
        RAISE EXCEPTION
            'Active on_auth_user_created trigger is missing or has an unexpected definition.';
    END IF;

    SELECT
        p.prosecdef,
        EXISTS (
            SELECT 1
            FROM unnest(COALESCE(p.proconfig, ARRAY[]::TEXT[])) AS config(setting)
            WHERE replace(config.setting, '"', '') = 'search_path='
        ),
        pg_catalog.pg_get_userbyid(p.proowner)
    INTO
        signup_function_is_security_definer,
        signup_function_has_empty_search_path,
        signup_function_owner
    FROM pg_catalog.pg_proc AS p
    WHERE p.oid = signup_trigger_function_oid;

    IF signup_function_is_security_definer IS DISTINCT FROM TRUE
       OR signup_function_has_empty_search_path IS DISTINCT FROM TRUE
       OR signup_function_owner IS DISTINCT FROM 'postgres' THEN
        RAISE EXCEPTION
            'handle_new_user() owner or security settings differ; inspect before migration.';
    END IF;

    admin_helper_oid := pg_catalog.to_regprocedure('public.is_platform_admin()')::oid;

    IF admin_helper_oid IS NULL THEN
        RAISE EXCEPTION
            'public.is_platform_admin() is missing; inspect the authorization dependency before migration.';
    END IF;

    SELECT
        pg_catalog.pg_get_function_result(p.oid),
        p.prosecdef,
        EXISTS (
            SELECT 1
            FROM unnest(COALESCE(p.proconfig, ARRAY[]::TEXT[])) AS config(setting)
            WHERE replace(config.setting, '"', '') = 'search_path='
        ),
        pg_catalog.pg_get_userbyid(p.proowner)
    INTO
        admin_helper_return_type,
        admin_helper_is_security_definer,
        admin_helper_has_empty_search_path,
        admin_helper_owner
    FROM pg_catalog.pg_proc AS p
    WHERE p.oid = admin_helper_oid;

    IF admin_helper_return_type IS DISTINCT FROM 'boolean'
       OR admin_helper_is_security_definer IS DISTINCT FROM TRUE
       OR admin_helper_has_empty_search_path IS DISTINCT FROM TRUE
       OR admin_helper_owner IS DISTINCT FROM 'postgres'
       OR NOT pg_catalog.has_function_privilege('authenticated', admin_helper_oid, 'EXECUTE') THEN
        RAISE EXCEPTION
            'public.is_platform_admin() contract, owner, security settings, or authenticated EXECUTE grant differ.';
    END IF;

    IF pg_catalog.to_regprocedure('public.admin_grant_travel_role(uuid)') IS NOT NULL THEN
        SELECT pg_catalog.pg_get_userbyid(p.proowner)
        INTO rpc_owner
        FROM pg_catalog.pg_proc AS p
        WHERE p.oid = pg_catalog.to_regprocedure('public.admin_grant_travel_role(uuid)')::oid;

        IF rpc_owner IS DISTINCT FROM 'postgres' THEN
            RAISE EXCEPTION
                'admin_grant_travel_role is not owned by postgres; inspect ownership before migration.';
        END IF;
    END IF;

    SELECT t.tgfoid
    INTO legacy_trigger_function_oid
    FROM pg_catalog.pg_trigger AS t
    WHERE t.tgrelid = 'public.profiles'::regclass
      AND t.tgname = 'trg_protect_profile_role_update'
      AND NOT t.tgisinternal;

    IF legacy_trigger_function_oid IS NOT NULL
       AND legacy_trigger_function_oid IS DISTINCT FROM
           pg_catalog.to_regprocedure('public.protect_profile_role_update()')::oid THEN
        RAISE EXCEPTION
            'Legacy role trigger uses an unexpected function; inspect it before migration.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM pg_catalog.pg_trigger AS t
        WHERE t.tgrelid = 'public.profiles'::regclass
          AND NOT t.tgisinternal
          AND (t.tgtype & 16) = 16
          AND t.tgname NOT IN (
              'trg_profiles_updated_at',
              'trg_profiles_prevent_role_escalation',
              'trg_protect_profile_role_update'
          )
    ) THEN
        RAISE EXCEPTION
            'An unrecognized UPDATE trigger exists on public.profiles; inspect all triggers before migration.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM pg_catalog.pg_trigger AS t
        WHERE t.tgrelid = 'public.profiles'::regclass
          AND NOT t.tgisinternal
          AND t.tgname = 'trg_profiles_prevent_role_escalation'
          AND t.tgfoid IS DISTINCT FROM
              pg_catalog.to_regprocedure('public.prevent_profile_role_escalation()')::oid
    ) THEN
        RAISE EXCEPTION
            'Canonical role trigger uses an unexpected function; inspect it before migration.';
    END IF;

    SELECT t.tgtype, t.tgenabled
    INTO canonical_trigger_type, canonical_trigger_enabled
    FROM pg_catalog.pg_trigger AS t
    WHERE t.tgrelid = 'public.profiles'::regclass
      AND NOT t.tgisinternal
      AND t.tgname = 'trg_profiles_prevent_role_escalation';

    IF canonical_trigger_type IS NOT NULL
       AND (canonical_trigger_type & 19) <> 19 THEN
        RAISE EXCEPTION
            'Canonical role trigger must be a BEFORE UPDATE FOR EACH ROW trigger.';
    END IF;

    IF canonical_trigger_type IS NOT NULL
       AND canonical_trigger_enabled NOT IN ('O', 'A') THEN
        RAISE EXCEPTION
            'Canonical role trigger must be enabled for normal application sessions.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM pg_catalog.pg_trigger AS t
        WHERE t.tgrelid = 'public.profiles'::regclass
          AND NOT t.tgisinternal
          AND t.tgname = 'trg_profiles_updated_at'
          AND t.tgfoid IS DISTINCT FROM
              pg_catalog.to_regprocedure('public.update_updated_at_column()')::oid
    ) THEN
        RAISE EXCEPTION
            'Profile updated_at trigger uses an unexpected function; inspect it before migration.';
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_grant_travel_role(target_user_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function_body$
BEGIN
    IF public.is_platform_admin() IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION 'Akses ditolak: hanya Platform Admin yang dapat memprovisi role Travel.';
    END IF;

    UPDATE public.profiles
    SET role = 'travel'::public.user_role
    WHERE id = target_user_id
      AND role = 'jamaah'::public.user_role;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Akun target tidak ditemukan atau bukan Jamaah.';
    END IF;
END;
$function_body$;

DO $$
DECLARE
    function_argument_name TEXT;
    function_return_type TEXT;
    function_is_security_definer BOOLEAN;
    function_has_empty_search_path BOOLEAN;
    function_owner TEXT;
BEGIN
    SELECT
        p.proargnames[1],
        pg_catalog.pg_get_function_result(p.oid),
        p.prosecdef,
        EXISTS (
            SELECT 1
            FROM unnest(COALESCE(p.proconfig, ARRAY[]::TEXT[])) AS config(setting)
            WHERE replace(config.setting, '"', '') = 'search_path='
        ),
        pg_catalog.pg_get_userbyid(p.proowner)
    INTO
        function_argument_name,
        function_return_type,
        function_is_security_definer,
        function_has_empty_search_path,
        function_owner
    FROM pg_catalog.pg_proc AS p
    WHERE p.oid = pg_catalog.to_regprocedure('public.admin_grant_travel_role(uuid)')::oid;

    IF function_argument_name IS DISTINCT FROM 'target_user_id'
       OR function_return_type IS DISTINCT FROM 'void'
       OR function_is_security_definer IS DISTINCT FROM TRUE
       OR function_has_empty_search_path IS DISTINCT FROM TRUE
       OR function_owner IS DISTINCT FROM 'postgres' THEN
        RAISE EXCEPTION
            'admin_grant_travel_role contract, owner, or security settings differ; inspect before migration.';
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_grant_travel_role(UUID)
    FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.admin_grant_travel_role(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.prevent_profile_role_escalation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function_body$
BEGIN
    IF NEW.role IS DISTINCT FROM OLD.role
       AND auth.role() IS DISTINCT FROM 'service_role'
       AND session_user <> 'postgres'
       AND public.is_platform_admin() IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION 'Akses ditolak: role profil hanya dapat diubah oleh Platform Admin.';
    END IF;

    RETURN NEW;
END;
$function_body$;

DROP TRIGGER IF EXISTS trg_protect_profile_role_update ON public.profiles;

DO $$
DECLARE
    trigger_function_oid OID;
BEGIN
    SELECT t.tgfoid
    INTO trigger_function_oid
    FROM pg_catalog.pg_trigger AS t
    WHERE t.tgrelid = 'public.profiles'::regclass
      AND t.tgname = 'trg_profiles_prevent_role_escalation'
      AND NOT t.tgisinternal;

    IF trigger_function_oid IS NULL THEN
        EXECUTE $create_trigger$
            CREATE TRIGGER trg_profiles_prevent_role_escalation
            BEFORE UPDATE ON public.profiles
            FOR EACH ROW
            EXECUTE FUNCTION public.prevent_profile_role_escalation()
        $create_trigger$;
    ELSIF trigger_function_oid <>
          pg_catalog.to_regprocedure('public.prevent_profile_role_escalation()')::oid THEN
        RAISE EXCEPTION
            'trg_profiles_prevent_role_escalation exists but uses a different function; inspect it before migration.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_catalog.pg_proc AS p
        WHERE p.oid = pg_catalog.to_regprocedure('public.prevent_profile_role_escalation()')::oid
          AND NOT p.prosecdef
          AND EXISTS (
              SELECT 1
              FROM unnest(COALESCE(p.proconfig, ARRAY[]::TEXT[])) AS config(setting)
              WHERE replace(config.setting, '"', '') = 'search_path='
          )
    ) THEN
        RAISE EXCEPTION
            'prevent_profile_role_escalation must be SECURITY INVOKER with an empty search_path.';
    END IF;

    IF (
        SELECT COUNT(*)
        FROM pg_catalog.pg_trigger AS t
        WHERE t.tgrelid = 'public.profiles'::regclass
          AND NOT t.tgisinternal
          AND t.tgname = 'trg_profiles_prevent_role_escalation'
          AND (t.tgtype & 16) = 16
          AND t.tgenabled IN ('O', 'A')
    ) <> 1 THEN
        RAISE EXCEPTION
            'Expected exactly one canonical profile role-protection trigger.';
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.handle_new_user()
    FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.prevent_profile_role_escalation()
    FROM PUBLIC, anon, authenticated, service_role;

DROP FUNCTION IF EXISTS public.protect_profile_role_update();
DROP FUNCTION IF EXISTS public.provision_travel_role(UUID);

REVOKE SELECT (id, full_name, role, phone, created_at, updated_at),
       INSERT (id, full_name, role, phone, created_at, updated_at),
       UPDATE (id, full_name, role, phone, created_at, updated_at),
       REFERENCES (id, full_name, role, phone, created_at, updated_at)
ON TABLE public.profiles
FROM PUBLIC, anon, authenticated;

REVOKE ALL PRIVILEGES ON TABLE public.profiles
FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE public.profiles TO authenticated;
GRANT UPDATE (full_name, phone) ON TABLE public.profiles TO authenticated;
