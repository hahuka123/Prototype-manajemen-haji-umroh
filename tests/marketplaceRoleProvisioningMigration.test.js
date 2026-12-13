import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212108000_marketplace_role_provisioning.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');
const normalized = sql.toLowerCase();

function expectContains(fragment) {
  assert.ok(
    normalized.includes(fragment.toLowerCase()),
    `fragment "${fragment}" tidak ditemukan di migration`,
  );
}

test('profil Google mengambil nama dari full_name atau name', () => {
  expectContains("NULLIF(NEW.raw_user_meta_data->>'full_name', '')");
  expectContains("NULLIF(NEW.raw_user_meta_data->>'name', '')");
  expectContains("split_part(COALESCE(NEW.email, ''), '@', 1)");
});

test('registrasi publik tetap dipaksa menjadi jamaah', () => {
  expectContains("'jamaah'::public.user_role");
  assert.doesNotMatch(
    sql,
    /raw_user_meta_data->>'role'/i,
    'metadata role tidak boleh dipercaya',
  );
});

test('hanya platform admin yang dapat mengangkat verifikator', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.admin_grant_verifier_role(');
  expectContains('target_institution_name TEXT');
  expectContains('IF public.is_platform_admin() IS DISTINCT FROM TRUE THEN');
  expectContains("SET role = 'kemenhaj_verifier'::public.user_role");
  expectContains('institution_name = v_institution');
});

test('role verifikator hanya diberikan dari akun jamaah', () => {
  expectContains("AND role = 'jamaah'::public.user_role");
  expectContains('Akun target tidak ditemukan atau bukan Jamaah.');
});

test('nama institusi wajib dan dibatasi panjangnya', () => {
  expectContains('Nama institusi verifikator wajib diisi.');
  expectContains('char_length(v_institution) > 150');
});

test('role verifikator dapat dicabut kembali menjadi jamaah', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.admin_revoke_verifier_role(target_user_id UUID)');
  expectContains("AND role = 'kemenhaj_verifier'::public.user_role");
  expectContains('institution_name = NULL');
});

test('RPC tidak dapat dipanggil anon dan profil tidak dapat diubah sendiri', () => {
  expectContains('REVOKE ALL ON FUNCTION public.admin_grant_verifier_role(UUID, TEXT)');
  expectContains('REVOKE ALL ON FUNCTION public.admin_revoke_verifier_role(UUID)');
  expectContains('REVOKE UPDATE (role, institution_name)');
});
