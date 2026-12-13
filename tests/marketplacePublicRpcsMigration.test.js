import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212111000_marketplace_public_rpcs.sql',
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

test('helper katalog hanya menampilkan paket yang layak publik', () => {
  const helper = section(
    'create or replace function public.get_public_package_catalog_internal()',
    'comment on function public.get_public_package_catalog_internal',
  );

  expectContains('CREATE OR REPLACE FUNCTION public.get_public_package_catalog_internal()');
  expectContains('SECURITY DEFINER');
  expectContains("SET search_path = ''");
  expectContains('p.is_published IS TRUE');
  expectContains("p.moderation_status = 'approved'::public.package_moderation_status");
  expectContains('p.departure_date >= CURRENT_DATE');
  expectContains("t.verification_status = 'verified'::public.travel_verification_status");
  expectContains("l.status = 'verified'::public.license_status");
  expectContains('l.expires_at >= CURRENT_DATE');
  expectContains("WHEN 'umrah'::public.package_category");
  expectContains("THEN 'PPIU'::public.license_type");
  expectContains("WHEN 'haji_khusus'::public.package_category");
  expectContains("THEN 'PIHK'::public.license_type");
  expectContains('JOIN LATERAL');

  // Kuota terpakai mengikuti status order yang mengunci kuota.
  for (const status of [
    'awaiting_payment',
    'payment_submitted',
    'confirmed',
    'completed',
  ]) {
    assert.ok(
      helper.includes(`'${status}'::public.order_status`),
      `status order ${status} harus dihitung ke kuota`,
    );
  }
});

test('helper menghitung sisa kursi dan rating hanya dari review terbit', () => {
  const helper = section(
    'create or replace function public.get_public_package_catalog_internal()',
    'comment on function public.get_public_package_catalog_internal',
  );

  assert.ok(helper.includes('greatest(p.quota - coalesce(used.used_count, 0), 0)'));
  assert.ok(helper.includes('when p.quota is null then null'));
  expectContains("r.status = 'published'::public.review_status");
  expectContains('COUNT(*)::BIGINT AS review_count');
});

test('pencarian publik mendukung semua filter dan urutan yang aman', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.search_public_packages(');
  for (const parameter of [
    'search_query TEXT DEFAULT NULL',
    'filter_category public.package_category DEFAULT NULL',
    'filter_departure_city TEXT DEFAULT NULL',
    'filter_departure_month DATE DEFAULT NULL',
    'filter_price_min NUMERIC DEFAULT NULL',
    'filter_price_max NUMERIC DEFAULT NULL',
    "sort_by TEXT DEFAULT 'departure_asc'",
    'page_limit INT DEFAULT 12',
    'page_offset INT DEFAULT 0',
    'filter_travel_id UUID DEFAULT NULL',
  ]) {
    expectContains(parameter);
  }

  expectContains('c.name ILIKE');
  expectContains('c.travel_name ILIKE');
  expectContains('COALESCE(c.departure_city, \'\') ILIKE');
  expectContains('c.price >= filter_price_min');
  expectContains('c.price <= filter_price_max');
  expectContains("CASE WHEN sort_by = 'price_asc'");
  expectContains("CASE WHEN sort_by = 'price_desc'");
  expectContains("CASE WHEN sort_by = 'rating_desc'");
  expectContains("CASE WHEN sort_by = 'newest'");
  expectContains('LIMIT GREATEST(LEAST(COALESCE(page_limit, 12), 100), 1)');
  expectContains('OFFSET GREATEST(COALESCE(page_offset, 0), 0)');
});

test('detail paket publik memakai slug dan helper katalog', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.get_public_package_detail(target_slug TEXT)');
  expectContains('FROM public.get_public_package_catalog_internal() AS c');
  expectContains("c.slug = pg_catalog.lower(pg_catalog.btrim(COALESCE(target_slug, '')))");
  expectContains('LIMIT 1');
});

test('direktori travel hanya memuat travel verified dengan izin valid', () => {
  expectContains('DROP FUNCTION IF EXISTS public.get_public_travels();');
  expectContains('CREATE OR REPLACE FUNCTION public.get_public_travels()');
  expectContains("t.verification_status = 'verified'::public.travel_verification_status");
  expectContains("l.license_type = 'PPIU'::public.license_type");
  expectContains("l.license_type = 'PIHK'::public.license_type");
  expectContains("l.status = 'verified'::public.license_status");
  expectContains('l.expires_at >= CURRENT_DATE');
  expectContains('ppiu.license_number IS NOT NULL OR pihk.license_number IS NOT NULL');
  expectContains('FROM public.get_public_package_catalog_internal() AS c');
});

test('detail travel memakai slug dan sumber data direktori yang sama', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.get_public_travel_detail(target_slug TEXT)');
  expectContains('FROM public.get_public_travels() AS t');
  expectContains("t.slug = pg_catalog.lower(pg_catalog.btrim(COALESCE(target_slug, '')))");
});

test('jadwal publik memakai helper katalog, bukan tabel langsung', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.get_public_package_schedules(target_package_id UUID)');
  expectContains('JOIN public.get_public_package_catalog_internal() AS c');
  expectContains('ON c.id = s.package_id');
  expectContains('ORDER BY s.date ASC, s.time ASC');
});

test('ulasan publik hanya review terbit dengan nama disamarkan', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.get_public_reviews(');
  expectContains('page_limit INT DEFAULT 10');
  expectContains('page_offset INT DEFAULT 0');
  expectContains("r.status = 'published'::public.review_status");
  expectContains('JOIN public.get_public_package_catalog_internal() AS c');
  expectContains("pg_catalog.split_part(pg_catalog.btrim(pr.full_name), ' ', 1)");
  expectContains('LIMIT GREATEST(LEAST(COALESCE(page_limit, 10), 50), 1)');
  expectContains('OFFSET GREATEST(COALESCE(page_offset, 0), 0)');
});

test('kompatibilitas storefront lama tetap memakai katalog aman', () => {
  expectContains('DROP FUNCTION IF EXISTS public.get_public_packages();');
  expectContains('CREATE OR REPLACE FUNCTION public.get_public_packages()');
  expectContains('FROM public.get_public_package_catalog_internal() AS c');
  expectContains('CREATE OR REPLACE FUNCTION public.get_public_packages_registered_counts()');
  expectContains('c.used_count::BIGINT AS registered_count');
});

test('anon dan authenticated hanya mendapat EXECUTE pada RPC publik', () => {
  for (const signature of [
    'public.search_public_packages(',
    'public.get_public_package_detail(TEXT)',
    'public.get_public_travels()',
    'public.get_public_travel_detail(TEXT)',
    'public.get_public_package_schedules(UUID)',
    'public.get_public_reviews(UUID, INT, INT)',
    'public.get_public_packages()',
    'public.get_public_packages_registered_counts()',
  ]) {
    const escaped = signature.replace(/[()]/g, '\\$&');
    assert.match(
      sql,
      new RegExp(`GRANT EXECUTE ON FUNCTION ${escaped}[\\s\\S]*?TO anon, authenticated;`, 'i'),
      `RPC ${signature} harus dapat dipanggil anon dan authenticated`,
    );
  }

  expectContains('REVOKE ALL ON FUNCTION public.get_public_package_catalog_internal()');
  expectContains('FROM PUBLIC, anon, authenticated;');
  assert.doesNotMatch(
    sql,
    /GRANT EXECUTE ON FUNCTION public\.get_public_package_catalog_internal\(\)/i,
  );
});

test('migration tidak membuka SELECT tabel langsung dan tidak memuat PII', () => {
  assert.doesNotMatch(sql, /GRANT\s+SELECT\s+ON\s+TABLE/i);
  assert.doesNotMatch(sql, /public\.jamaah/i);
  assert.doesNotMatch(sql, /\bnik\b/i);
  assert.doesNotMatch(sql, /\bpassport\b/i);
  assert.doesNotMatch(sql, /\bbirth_date\b/i);
  assert.doesNotMatch(sql, /\bemail\b/i);
  assert.doesNotMatch(sql, /\.phone\b/i);
});
