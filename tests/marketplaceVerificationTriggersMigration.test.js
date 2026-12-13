import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212109000_marketplace_verification_triggers.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');
const normalized = sql.toLowerCase();

function expectContains(fragment) {
  assert.ok(
    normalized.includes(fragment.toLowerCase()),
    `fragment "${fragment}" tidak ditemukan di migration`,
  );
}

test('helper izin memetakan umrah ke PPIU dan haji khusus ke PIHK', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.travel_has_valid_license(');
  expectContains("WHEN 'umrah' THEN 'PPIU'::public.license_type");
  expectContains("WHEN 'haji_khusus' THEN 'PIHK'::public.license_type");
  expectContains("l.status = 'verified'::public.license_status");
  expectContains('l.expires_at >= CURRENT_DATE');
});

test('hanya satu izin verified per jenis per travel', () => {
  expectContains('CREATE UNIQUE INDEX IF NOT EXISTS uq_travel_licenses_verified_type');
  expectContains("WHERE status = 'verified'::public.license_status");
});

test('pengajuan izin baru wajib pending dan tidak boleh mengisi metadata verifikasi', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.validate_travel_license_submission()');
  expectContains("IF NEW.status <> 'pending'::public.license_status THEN");
  expectContains('Pengajuan izin baru wajib berstatus pending.');
  expectContains('Metadata verifikasi tidak boleh diisi saat pengajuan.');
  expectContains('Path dokumen izin harus berada di folder travel.');
  expectContains('Tanggal kedaluwarsa izin harus setelah hari ini.');
});

test('hanya verifikator yang boleh mengubah status izin', () => {
  expectContains("IF NOT v_is_verifier THEN");
  expectContains('Hanya verifikator Kemenhaj/Kemenag yang dapat mengubah status izin.');
  expectContains('Alasan wajib diisi untuk izin yang ditolak atau ditangguhkan.');
  expectContains('Izin yang sudah kedaluwarsa tidak dapat diverifikasi.');
});

test('keputusan verifikator disinkronkan ke izin, travel, dan paket', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.review_travel_license()');
  expectContains('AFTER INSERT ON public.travel_verification_reviews');
  expectContains("WHEN 'PPIU' THEN 'umrah'::public.package_category");
  expectContains("WHEN 'PIHK' THEN 'haji_khusus'::public.package_category");
  expectContains("SET status = 'expired'::public.license_status");
  expectContains("SET status = 'verified'::public.license_status");
  expectContains("SET status = 'rejected'::public.license_status");
  expectContains("SET status = 'suspended'::public.license_status");
  expectContains("SET verification_status = 'verified'::public.travel_verification_status");
  expectContains("SET is_published = FALSE");
});

test('travel tidak dapat memverifikasi dirinya sendiri', () => {
  expectContains("IF NOT (");
  expectContains("OLD.verification_status IN (");
  expectContains("NEW.verification_status = 'pending'::public.travel_verification_status");
  expectContains('Travel hanya dapat mengajukan status pending dari draft atau rejected.');
});

test('platform admin hanya boleh menangguhkan travel', () => {
  expectContains("IF NEW.verification_status = 'suspended'::public.travel_verification_status THEN");
  expectContains('Platform Admin tidak dapat menetapkan status verified atau rejected.');
  expectContains('NEW.verified_by := OLD.verified_by;');
  expectContains('NEW.verified_at := OLD.verified_at;');
});

test('verifikator wajib punya izin valid sebelum set travel verified', () => {
  expectContains('Travel belum memiliki izin verified yang valid.');
  expectContains("l.expires_at >= CURRENT_DATE");
  expectContains('NEW.verified_by := auth.uid();');
  expectContains('NEW.verified_at := pg_catalog.now();');
});

test('publikasi paket wajib travel verified, izin valid, dan moderasi approved', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.validate_package_publication()');
  expectContains('BEFORE INSERT OR UPDATE ON public.packages');
  expectContains("NEW.moderation_status <> 'approved'::public.package_moderation_status");
  expectContains('Paket publik wajib memiliki slug.');
  expectContains('Paket publik wajib memiliki kuota minimal 1.');
  expectContains('Travel belum terverifikasi sehingga paket tidak dapat dipublikasikan.');
  expectContains('Paket % wajib memiliki izin % yang verified dan belum kedaluwarsa.');
});

test('tidak menghapus tabel atau memverifikasi dari client', () => {
  assert.doesNotMatch(sql, /DROP TABLE/i);
  assert.doesNotMatch(
    sql,
    /grant execute on function public\.review_travel_license\(\) to authenticated/i,
  );
});
