import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261208210000_safar_role_rpc_profile_hardening.sql',
);
const sql = fs.readFileSync(migrationPath, 'utf8');

test('revokes broad table and column privileges before granting minimum profile access', () => {
  assert.match(
    sql,
    /REVOKE\s+SELECT\s*\(id,\s*full_name,\s*role,\s*phone,\s*created_at,\s*updated_at\),\s*INSERT\s*\(id,\s*full_name,\s*role,\s*phone,\s*created_at,\s*updated_at\),\s*UPDATE\s*\(id,\s*full_name,\s*role,\s*phone,\s*created_at,\s*updated_at\),\s*REFERENCES\s*\(id,\s*full_name,\s*role,\s*phone,\s*created_at,\s*updated_at\)\s+ON TABLE public\.profiles\s+FROM PUBLIC,\s*anon,\s*authenticated;/i,
  );
  assert.match(
    sql,
    /REVOKE\s+ALL(?:\s+PRIVILEGES)?\s+ON\s+TABLE\s+public\.profiles\s+FROM\s+PUBLIC,\s*anon,\s*authenticated;/i,
  );
  assert.match(
    sql,
    /GRANT\s+SELECT\s+ON TABLE public\.profiles TO authenticated;/i,
  );
  assert.match(
    sql,
    /GRANT\s+UPDATE\s*\(full_name,\s*phone\)\s+ON TABLE public\.profiles TO authenticated;/i,
  );
  assert.doesNotMatch(
    sql,
    /GRANT\s+UPDATE\s+ON TABLE public\.profiles TO authenticated/i,
  );
  assert.doesNotMatch(
    sql,
    /GRANT\s+[^;]*\b(?:INSERT|DELETE)\b[^;]*ON\s+TABLE\s+public\.profiles\s+TO\s+(?:PUBLIC|anon|authenticated)/i,
  );
});
