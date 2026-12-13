import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212100000_marketplace_enum_and_role.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');

test('menambahkan role verifikator Kemenhaj/Kemenag ke enum resmi', () => {
  assert.match(sql, /ALTER TYPE public\.user_role/i);
  assert.match(sql, /ADD VALUE IF NOT EXISTS 'kemenhaj_verifier'/i);
});

test('memverifikasi role verifikator benar-benar terdaftar di katalog enum', () => {
  assert.match(sql, /pg_catalog\.pg_enum/i);
  assert.match(sql, /e\.enumlabel = 'kemenhaj_verifier'/i);
  assert.match(sql, /RAISE EXCEPTION 'Role kemenhaj_verifier gagal ditambahkan/i);
});
