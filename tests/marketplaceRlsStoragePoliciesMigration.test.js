import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212107000_marketplace_rls_storage_policies.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');
const normalized = sql.toLowerCase();

function expectContains(fragment) {
  assert.ok(
    normalized.includes(fragment.toLowerCase()),
    `fragment "${fragment}" tidak ditemukan di migration`,
  );
}

function expectNoPolicyOn(table, keyword) {
  const pattern = new RegExp(
    `create policy "[^"]*${keyword}[^"]*"\\s+on public\\.${table}`,
    'i',
  );
  assert.doesNotMatch(
    sql,
    pattern,
    `policy ${keyword} tidak boleh ada pada ${table}`,
  );
}

test('membuat helper otorisasi order dan verifikator', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.is_kemenhaj_verifier()');
  expectContains('CREATE OR REPLACE FUNCTION public.is_order_customer(target_order_id UUID)');
  expectContains('CREATE OR REPLACE FUNCTION public.is_order_travel_owner(target_order_id UUID)');
  expectContains('CREATE OR REPLACE FUNCTION public.is_order_traveler_customer(target_order_traveler_id UUID)');
  expectContains('CREATE OR REPLACE FUNCTION public.is_order_traveler_travel_owner(target_order_traveler_id UUID)');
  expectContains('GRANT EXECUTE ON FUNCTION public.is_kemenhaj_verifier() TO authenticated');
});

test('verifikator hanya mendapat akses izin, keputusan, dan audit izin', () => {
  expectContains('CREATE POLICY "Verifikator membaca semua izin"');
  expectContains('CREATE POLICY "Verifikator memperbarui status izin"');
  expectContains('CREATE POLICY "Verifikator mencatat keputusan"');
  expectContains('CREATE POLICY "Verifikator membaca audit izin"');
  expectContains("AND verified_by = auth.uid()");
  expectContains("entity_type = 'travel_license'");
  expectContains('CREATE POLICY "Verifikator membaca travel pengaju izin"');
});

test('verifikator tidak dapat mengakses PII, order, dokumen, pembayaran, dan rekening', () => {
  for (const table of [
    'orders',
    'order_travelers',
    'traveler_documents',
    'order_payments',
    'travel_bank_accounts',
    'reviews',
    'profiles',
  ]) {
    expectNoPolicyOn(table, 'verifikator');
  }
});

test('jamaah dan travel mendapat policy order sesuai kepemilikan', () => {
  expectContains('CREATE POLICY "Jamaah membaca order miliknya"');
  expectContains('CREATE POLICY "Jamaah membuat order sendiri"');
  expectContains('CREATE POLICY "Travel membaca order miliknya"');
  expectContains('CREATE POLICY "Travel memperbarui order miliknya"');
  expectContains('CREATE POLICY "Platform Admin membaca semua order"');
  expectContains('customer_profile_id = auth.uid()');
});

test('dokumen jamaah hanya dapat diverifikasi travel pemilik order', () => {
  expectContains('CREATE POLICY "Pemilik order mengunggah dokumen"');
  expectContains('CREATE POLICY "Travel memverifikasi dokumen order miliknya"');
  expectContains("AND (status <> 'Lengkap' OR verified_by = auth.uid())");
});

test('pembayaran hanya diverifikasi travel dan admin tidak dapat mengubah status', () => {
  expectContains('CREATE POLICY "Travel memverifikasi pembayaran order"');
  expectContains("AND status IN ('verified', 'rejected')");
  expectContains('CREATE POLICY "Platform Admin membaca semua pembayaran order"');
  expectNoPolicyOn('order_payments', 'platform admin memverifikasi');
});

test('review hanya dapat dibuat pemilik order dan dimoderasi platform admin', () => {
  expectContains('CREATE POLICY "Jamaah membuat review order selesai"');
  expectContains('CREATE POLICY "Platform Admin memoderasi review"');
  expectContains("AND status = 'pending'");
});

test('menambahkan bucket package-images dan order-documents', () => {
  expectContains("('package-images', 'package-images', true");
  expectContains("('order-documents', 'order-documents', false");
});

test('storage marketplace memakai path order dan travel yang tepat', () => {
  expectContains('CREATE POLICY "SAFAR verifikator baca travel-assets"');
  expectContains('CREATE POLICY "SAFAR travel kelola package-images"');
  expectContains('CREATE POLICY "SAFAR jamaah akses order-documents"');
  expectContains('CREATE POLICY "SAFAR travel akses order-documents"');
  expectContains('CREATE POLICY "SAFAR jamaah akses payment-proofs order"');
  expectContains("o.id::TEXT = split_part(name, '/', 1)");
});

test('audit log bersifat tulis-lewat-trigger tanpa policy insert', () => {
  expectContains('GRANT SELECT ON TABLE public.audit_logs TO authenticated');
  assert.doesNotMatch(
    sql,
    /create policy "[^"]*"\s+on public\.audit_logs\s+for insert/i,
    'audit_logs tidak boleh punya policy INSERT untuk client',
  );
});

test('tidak menghapus tabel atau membuat akses anon', () => {
  assert.doesNotMatch(sql, /DROP TABLE/i);
  assert.doesNotMatch(
    sql,
    /create policy "[^"]*"\s+on public\.[a-z_]+\s+.*\bto anon\b/i,
  );
});
