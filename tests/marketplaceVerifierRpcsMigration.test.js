import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212113000_marketplace_verifier_rpcs.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');
const normalized = sql.toLowerCase();

function expectContains(fragment) {
  assert.ok(
    normalized.includes(fragment.toLowerCase()),
    `fragment "${fragment}" tidak ditemukan di migration`,
  );
}

function section(startFragment, endFragment) {
  const start = normalized.indexOf(startFragment.toLowerCase());
  assert.ok(start >= 0, `section "${startFragment}" tidak ditemukan`);
  const end = endFragment
    ? normalized.indexOf(endFragment.toLowerCase(), start)
    : normalized.length;
  assert.ok(end > start, `batas section "${endFragment}" tidak ditemukan`);
  return normalized.slice(start, end);
}

function assertNoPii(body, label) {
  for (const fragment of [
    'public.orders',
    'public.order_payments',
    'public.order_travelers',
    'public.traveler_documents',
    'passport_number',
    "'nik'",
  ]) {
    assert.ok(
      !body.includes(fragment),
      `${label} tidak boleh menyentuh ${fragment}`,
    );
  }
}

test('semua RPC verifikator Fase 13 didefinisikan', () => {
  for (const signature of [
    'public.get_verifier_queue()',
    'public.get_travel_verification_history(',
    'public.review_travel_license(',
    'public.suspend_travel(',
  ]) {
    expectContains(`CREATE OR REPLACE FUNCTION ${signature}`);
  }
});

test('get_verifier_queue hanya untuk verifikator dan mengembalikan izin pending', () => {
  const body = section(
    'create or replace function public.get_verifier_queue()',
    'comment on function public.get_verifier_queue',
  );

  assert.ok(body.includes('auth.uid() is null'));
  assert.ok(body.includes('not public.is_kemenhaj_verifier()'));
  assert.ok(body.includes("l.status = 'pending'::public.license_status"));
  assert.ok(body.includes('from public.travel_licenses as l'));
  assert.ok(body.includes('join public.travels as t'));
  assert.ok(body.includes("'license_id', l.id"));
  assert.ok(body.includes("'document_path', l.document_path"));
  assert.ok(body.includes("'is_expired'"));
  assert.ok(body.includes('order by submitted_at asc'));
  assertNoPii(body, 'get_verifier_queue');
});

test('get_travel_verification_history mengembalikan izin dan keputusan tanpa PII', () => {
  const body = section(
    'create or replace function public.get_travel_verification_history(',
    'comment on function public.get_travel_verification_history',
  );

  assert.ok(body.includes('auth.uid() is null'));
  assert.ok(body.includes('not public.is_kemenhaj_verifier()'));
  assert.ok(body.includes('travel tidak ditemukan'));
  assert.ok(body.includes("'travel', pg_catalog.jsonb_build_object("));
  assert.ok(body.includes("'licenses'"));
  assert.ok(body.includes("'reviews'"));
  assert.ok(body.includes("'summary'"));
  assert.ok(body.includes('from public.travel_verification_reviews as r'));
  assert.ok(body.includes('verifier_institution'));
  assertNoPii(body, 'get_travel_verification_history');
});

test('review_travel_license hanya untuk verifikator dan hanya izin pending', () => {
  const body = section(
    'create or replace function public.review_travel_license(',
    'comment on function public.review_travel_license',
  );

  assert.ok(body.includes('auth.uid() is null'));
  assert.ok(body.includes('not public.is_kemenhaj_verifier()'));
  assert.ok(body.includes('decision_value public.verification_decision'));
  assert.ok(body.includes('for update'));
  assert.ok(body.includes("v_license.status <> 'pending'::public.license_status"));
  assert.ok(body.includes('izin sudah kedaluwarsa'));
  assert.ok(
    body.includes("'rejected'::public.verification_decision"),
    'harus menangani rejected',
  );
  assert.ok(
    body.includes("'suspended'::public.verification_decision"),
    'harus menangani suspended',
  );
  assert.ok(body.includes('alasan wajib diisi'));
  assert.ok(body.includes('insert into public.travel_verification_reviews'));
  assert.ok(body.includes('verifier_profile_id'));
  assert.ok(body.includes('auth.uid()'));
});

test('review_travel_license tidak memberi jalan bagi platform admin atau travel', () => {
  const body = section(
    'create or replace function public.review_travel_license(',
    'comment on function public.review_travel_license',
  );

  assert.ok(
    body.includes('not public.is_kemenhaj_verifier()'),
    'otorisasi harus memeriksa role verifikator, bukan pemilik travel',
  );
  assert.ok(
    !body.includes('public.is_platform_admin()'),
    'platform admin tidak boleh mendapat jalur keputusan',
  );
  assert.ok(
    !body.includes('public.is_travel_owner('),
    'travel tidak boleh memberi keputusan atas izinnya sendiri',
  );
});

test('suspend_travel mewajibkan alasan dan menangguhkan semua izin verified', () => {
  const body = section(
    'create or replace function public.suspend_travel(',
    'comment on function public.suspend_travel',
  );

  assert.ok(body.includes('not public.is_kemenhaj_verifier()'));
  assert.ok(body.includes('alasan penangguhan wajib diisi'));
  assert.ok(body.includes("status = 'verified'::public.license_status"));
  assert.ok(body.includes("'suspended'::public.verification_decision"));
  assert.ok(body.includes('insert into public.travel_verification_reviews'));
  assert.ok(body.includes('for update'));
  assert.ok(body.includes('suspended_license_ids'));
});

test('RPC verifikator tidak dapat dipanggil anon dan hanya authenticated', () => {
  for (const signature of [
    'public.get_verifier_queue()',
    'public.get_travel_verification_history(uuid)',
    'public.review_travel_license(uuid, public.verification_decision, text)',
    'public.suspend_travel(uuid, text)',
  ]) {
    assert.ok(
      normalized.includes(`revoke all on function ${signature}`),
      `REVOKE untuk ${signature} tidak ditemukan`,
    );
    assert.ok(
      normalized.includes(`grant execute on function ${signature}`),
      `GRANT untuk ${signature} tidak ditemukan`,
    );
  }

  expectContains('FROM PUBLIC, anon, authenticated');
  expectContains('TO authenticated');
});

test('semua RPC verifikator memakai SECURITY DEFINER dan search_path kosong', () => {
  const definerCount = (normalized.match(/security definer/g) ?? []).length;
  assert.ok(definerCount >= 4, 'semua fungsi harus SECURITY DEFINER');

  const searchPathCount = (normalized.match(/set search_path = ''/g) ?? []).length;
  assert.ok(searchPathCount >= 4, 'semua fungsi harus memakai search_path kosong');
});

test('migration tidak membuka tabel order atau dokumen jamaah', () => {
  for (const table of [
    'public.orders',
    'public.order_payments',
    'public.order_travelers',
    'public.traveler_documents',
    'public.order_status',
  ]) {
    assert.ok(
      !normalized.includes(table),
      `migration tidak boleh menyentuh ${table}`,
    );
  }
});

test('migration tidak memakai kolom profil yang tidak ada', () => {
  assert.ok(!normalized.includes('pr.email'), 'profiles tidak punya kolom email');
  assert.ok(!normalized.includes('profiles.email'), 'profiles tidak punya kolom email');
});

test('dollar quote migration seimbang', () => {
  const count = (sql.match(/\$\$/g) ?? []).length;
  assert.ok(count > 0);
  assert.equal(count % 2, 0, 'jumlah $$ harus genap');
});
