import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261208193000_harden_profiles_authenticated_privileges.sql',
);
const sql = fs.readFileSync(migrationPath, 'utf8');

test('limits direct authenticated access to profiles to SELECT and UPDATE', () => {
  assert.match(
    sql,
    /REVOKE\s+ALL\s+ON\s+TABLE\s+public\.profiles\s+FROM\s+PUBLIC,\s*anon,\s*authenticated;/i,
  );
  assert.match(
    sql,
    /GRANT\s+SELECT,\s*UPDATE\s+ON\s+TABLE\s+public\.profiles\s+TO\s+authenticated;/i,
  );
  assert.doesNotMatch(
    sql,
    /GRANT\s+[^;]*\b(?:INSERT|DELETE)\b[^;]*ON\s+TABLE\s+public\.profiles\s+TO\s+authenticated/i,
  );
});
