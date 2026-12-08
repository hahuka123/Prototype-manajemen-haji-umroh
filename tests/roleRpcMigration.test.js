import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261208210000_safar_role_rpc_profile_hardening.sql',
);
const sql = fs.readFileSync(migrationPath, 'utf8');

test('defines the canonical admin travel-role RPC and validates its contract', () => {
  assert.match(sql, /RLS must be enabled on public\.profiles/i);
  assert.match(sql, /unreviewed column/i);
  assert.match(sql, /Required public\.profiles RLS policies are missing/i);
  assert.match(sql, /active on_auth_user_created trigger is missing/i);
  assert.match(sql, /signup_function_is_security_definer IS DISTINCT FROM TRUE/i);
  assert.match(sql, /handle_new_user\(\) owner or security settings differ/i);
  assert.match(sql, /public\.is_platform_admin\(\) is missing/i);
  assert.match(sql, /admin_helper_return_type IS DISTINCT FROM 'boolean'/i);
  assert.match(sql, /admin_helper_is_security_definer IS DISTINCT FROM TRUE/i);
  assert.match(sql, /has_function_privilege\('authenticated', admin_helper_oid, 'EXECUTE'\)/i);
  assert.match(sql, /CREATE OR REPLACE FUNCTION public\.admin_grant_travel_role\(target_user_id UUID\)/i);
  assert.match(sql, /RETURNS VOID/i);
  assert.match(sql, /public\.is_platform_admin\(\)\s+IS DISTINCT FROM TRUE/i);
  assert.match(sql, /WHERE id = target_user_id\s+AND role = 'jamaah'::public\.user_role/i);
  assert.match(sql, /IF NOT FOUND THEN\s+RAISE EXCEPTION 'Akun target tidak ditemukan atau bukan Jamaah\.'/i);
  assert.match(sql, /function_return_type IS DISTINCT FROM 'void'/i);
  assert.match(sql, /function_is_security_definer IS DISTINCT FROM TRUE/i);
  assert.match(sql, /function_has_empty_search_path IS DISTINCT FROM TRUE/i);
  assert.match(sql, /function_owner IS DISTINCT FROM 'postgres'/i);
  assert.match(sql, /GRANT EXECUTE ON FUNCTION public\.admin_grant_travel_role\(UUID\) TO authenticated/i);
  assert.match(sql, /REVOKE ALL ON FUNCTION public\.admin_grant_travel_role\(UUID\)\s+FROM PUBLIC,\s*anon,\s*service_role/i);
  assert.match(sql, /DROP FUNCTION IF EXISTS public\.provision_travel_role\(UUID\)/i);
});

test('standardizes the role-protection function and keeps one canonical trigger', () => {
  assert.match(sql, /CREATE OR REPLACE FUNCTION public\.prevent_profile_role_escalation\(\)/i);
  assert.match(sql, /SECURITY INVOKER/i);
  assert.match(sql, /legacy_trigger_function_oid IS DISTINCT FROM/i);
  assert.match(sql, /unrecognized UPDATE trigger exists on public\.profiles/i);
  assert.match(sql, /DROP TRIGGER IF EXISTS trg_protect_profile_role_update ON public\.profiles/i);
  assert.match(sql, /CREATE TRIGGER trg_profiles_prevent_role_escalation/i);
  assert.match(sql, /AND NOT p\.prosecdef/i);
  assert.match(sql, /must be SECURITY INVOKER with an empty search_path/i);
  assert.match(sql, /Expected exactly one canonical profile role-protection trigger/i);
  assert.match(sql, /uses a different function; inspect it before migration/i);
  assert.match(sql, /DROP FUNCTION IF EXISTS public\.protect_profile_role_update\(\)/i);
});

test('restricts direct execution of trigger-only functions', () => {
  assert.match(
    sql,
    /REVOKE ALL ON FUNCTION public\.handle_new_user\(\)\s+FROM PUBLIC,\s*anon,\s*authenticated,\s*service_role/i,
  );
  assert.match(
    sql,
    /REVOKE ALL ON FUNCTION public\.prevent_profile_role_escalation\(\)\s+FROM PUBLIC,\s*anon,\s*authenticated,\s*service_role/i,
  );
});
