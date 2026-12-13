import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212101000_marketplace_travel_licenses.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');

test('mendefinisikan enum izin PPIU/PIHK dan status verifikasi', () => {
  assert.match(sql, /CREATE TYPE public\.license_type AS ENUM \('PPIU', 'PIHK'\)/i);
  assert.match(sql, /CREATE TYPE public\.license_status AS ENUM/i);
  for (const status of ['pending', 'verified', 'rejected', 'expired', 'suspended']) {
    assert.match(sql, new RegExp(`'${status}'`, 'i'));
  }
  assert.match(sql, /CREATE TYPE public\.verification_decision AS ENUM/i);
  assert.match(sql, /'approved'/i);
  assert.match(sql, /'rejected'/i);
  assert.match(sql, /'suspended'/i);
});

test('membuat tabel travel_licenses dengan constraint integritas izin', () => {
  assert.match(sql, /CREATE TABLE IF NOT EXISTS public\.travel_licenses/i);
  assert.match(sql, /license_type public\.license_type NOT NULL/i);
  assert.match(sql, /license_number VARCHAR\(100\) NOT NULL/i);
  assert.match(sql, /expires_at DATE NOT NULL/i);
  assert.match(sql, /document_path TEXT NOT NULL/i);
  assert.match(sql, /status public\.license_status NOT NULL DEFAULT 'pending'/i);
  assert.match(sql, /UNIQUE \(license_number\)/i);
  assert.match(sql, /CHECK \(issued_at IS NULL OR expires_at > issued_at\)/i);
  assert.match(sql, /CREATE INDEX IF NOT EXISTS idx_travel_licenses_expiry/i);
});

test('membuat audit verifikasi yang tidak boleh diubah', () => {
  assert.match(sql, /CREATE TABLE IF NOT EXISTS public\.travel_verification_reviews/i);
  assert.match(sql, /verifier_profile_id UUID NOT NULL REFERENCES public\.profiles\(id\)/i);
  assert.match(sql, /decision public\.verification_decision NOT NULL/i);
  assert.match(sql, /append-only/i);
});

test('membuat rekening travel dengan satu rekening utama per travel', () => {
  assert.match(sql, /CREATE TABLE IF NOT EXISTS public\.travel_bank_accounts/i);
  assert.match(sql, /account_number VARCHAR\(50\) NOT NULL/i);
  assert.match(sql, /account_holder VARCHAR\(150\) NOT NULL/i);
  assert.match(sql, /uq_travel_bank_accounts_primary/i);
  assert.match(sql, /WHERE is_primary = TRUE/i);
});

test('menambahkan identitas institusi verifikator ke profiles', () => {
  assert.match(sql, /ALTER TABLE public\.profiles/i);
  assert.match(sql, /ADD COLUMN IF NOT EXISTS institution_name VARCHAR\(150\)/i);
});

test('mengaktifkan RLS deny-by-default pada seluruh tabel baru', () => {
  assert.match(sql, /ALTER TABLE public\.travel_licenses ENABLE ROW LEVEL SECURITY/i);
  assert.match(sql, /ALTER TABLE public\.travel_verification_reviews ENABLE ROW LEVEL SECURITY/i);
  assert.match(sql, /ALTER TABLE public\.travel_bank_accounts ENABLE ROW LEVEL SECURITY/i);
});

test('tidak membuat izin verified palsu dari data lama', () => {
  assert.doesNotMatch(sql, /INSERT INTO public\.travel_licenses/i);
  assert.doesNotMatch(sql, /ppiu_number\s*,\s*CURRENT_DATE/i);
});
