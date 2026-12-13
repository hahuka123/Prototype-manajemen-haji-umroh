import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212104000_marketplace_order_documents.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');
const normalized = sql.toLowerCase();

function expectContains(fragment) {
  assert.ok(
    normalized.includes(fragment.toLowerCase()),
    `fragment "${fragment}" tidak ditemukan di migration`,
  );
}

test('membuat tabel traveler_documents per jamaah dalam order', () => {
  expectContains('CREATE TABLE IF NOT EXISTS public.traveler_documents');
  expectContains('order_traveler_id UUID NOT NULL');
  expectContains('REFERENCES public.order_travelers(id) ON DELETE CASCADE');
  expectContains('document_type public.document_type NOT NULL');
  expectContains('file_path TEXT');
  expectContains("status public.document_status NOT NULL DEFAULT 'Belum Ada'");
  expectContains('verified_by UUID REFERENCES public.profiles(id)');
});

test('mencegah duplikasi jenis dokumen per jamaah', () => {
  expectContains('CONSTRAINT traveler_documents_type_unique');
  expectContains('UNIQUE (order_traveler_id, document_type)');
});

test('membuat enam dokumen wajib secara otomatis', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.seed_traveler_documents()');
  for (const docType of ['ktp', 'kk', 'passport', 'foto', 'buku-nikah', 'kesehatan']) {
    expectContains(`'${docType}'`);
  }
  expectContains('ON CONFLICT (order_traveler_id, document_type) DO NOTHING');
  expectContains('AFTER INSERT ON public.order_travelers');
  expectContains('REVOKE ALL ON FUNCTION public.seed_traveler_documents()');
});

test('mengaktifkan RLS deny-by-default pada traveler_documents', () => {
  expectContains('ALTER TABLE public.traveler_documents ENABLE ROW LEVEL SECURITY');
});

test('tidak mengubah atau menghapus tabel dokumen lama', () => {
  assert.doesNotMatch(sql, /DROP TABLE/i);
  assert.doesNotMatch(sql, /ALTER TABLE public\.documents/i);
});
