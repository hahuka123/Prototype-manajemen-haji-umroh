import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212102000_marketplace_package_fields.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');

test('mendefinisikan kategori paket dan status moderasi', () => {
  assert.match(sql, /CREATE TYPE public\.package_category AS ENUM \('umrah', 'haji_khusus'\)/i);
  assert.match(sql, /CREATE TYPE public\.package_moderation_status AS ENUM/i);
  for (const status of ['draft', 'pending_review', 'approved', 'rejected', 'archived']) {
    assert.match(sql, new RegExp(`'${status}'`, 'i'));
  }
});

test('menambahkan field katalog publik yang dibutuhkan marketplace', () => {
  const requiredColumns = [
    'slug VARCHAR(180)',
    'category public.package_category',
    'cover_image_path TEXT',
    'gallery_paths TEXT[]',
    'departure_city VARCHAR(100)',
    'airline VARCHAR(100)',
    'hotel_makkah VARCHAR(150)',
    'hotel_madinah VARCHAR(150)',
    'hotel_distance_makkah VARCHAR(100)',
    'hotel_distance_madinah VARCHAR(100)',
    'room_type VARCHAR(50)',
    'facilities TEXT[]',
    'inclusions TEXT[]',
    'exclusions TEXT[]',
    'terms TEXT',
    'moderation_status public.package_moderation_status',
    'published_at TIMESTAMPTZ',
  ];

  const normalized = sql.toLowerCase();
  for (const column of requiredColumns) {
    assert.ok(
      normalized.includes(column.toLowerCase()),
      `kolom "${column}" tidak ditemukan di migration`,
    );
  }
});

test('mengisi slug dan kategori data lama tanpa menghapus data', () => {
  assert.match(sql, /UPDATE public\.packages\s+SET category = CASE/i);
  assert.match(sql, /WHEN LOWER\(type\) LIKE '%haji%' THEN 'haji_khusus'/i);
  assert.match(sql, /UPDATE public\.packages\s+SET slug = LOWER\(REGEXP_REPLACE\(name/i);
  assert.match(sql, /ALTER COLUMN category SET NOT NULL/i);
  assert.doesNotMatch(sql, /DROP COLUMN/i);
});

test('menjaga paket lama yang sudah published agar tidak hilang', () => {
  assert.match(sql, /SET moderation_status = 'approved'/i);
  assert.match(sql, /WHERE is_published = TRUE/i);
});

test('menyediakan index katalog publik dan slug unik', () => {
  assert.match(sql, /CREATE UNIQUE INDEX IF NOT EXISTS uq_packages_slug/i);
  assert.match(sql, /idx_packages_public_catalog/i);
  assert.match(sql, /WHERE is_published = TRUE AND moderation_status = 'approved'/i);
});

test('menambahkan constraint tanggal tanpa memblokir data lama', () => {
  assert.match(sql, /packages_return_after_departure/i);
  assert.match(sql, /CHECK \(return_date > departure_date\) NOT VALID/i);
});
