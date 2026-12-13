import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212110000_marketplace_order_triggers.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');
const normalized = sql.toLowerCase();

function expectContains(fragment) {
  assert.ok(
    normalized.includes(fragment.toLowerCase()),
    `fragment "${fragment}" tidak ditemukan di migration`,
  );
}

test('kuota mengunci baris paket sebelum menghitung pemakaian', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.assert_package_quota(');
  expectContains('FOR UPDATE;');
  expectContains('FOR UPDATE');
  expectContains('SELECT COALESCE(SUM(o.traveler_count), 0)');
  for (const status of [
    'awaiting_payment',
    'payment_submitted',
    'confirmed',
    'completed',
  ]) {
    expectContains(`'${status}'::public.order_status`);
  }
  expectContains('Kuota paket tidak mencukupi.');
});

test('kuota tidak dihitung untuk order requested, rejected, cancelled, atau expired', () => {
  const quotaBlock = normalized.slice(
    normalized.indexOf('create or replace function public.assert_package_quota'),
    normalized.indexOf('comment on function public.assert_package_quota'),
  );

  for (const status of ['requested', 'rejected', 'cancelled', 'expired']) {
    assert.ok(
      !quotaBlock.includes(`'${status}'::public.order_status`),
      `status ${status} tidak boleh dihitung sebagai pemakai kuota`,
    );
  }
});

test('harga order memakai snapshot paket dan tidak dapat diubah', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.validate_order_pricing()');
  expectContains('NEW.unit_price := v_package.price;');
  expectContains('NEW.total_amount := NEW.unit_price * NEW.traveler_count;');
  expectContains('Harga satuan order bersifat snapshot dan tidak dapat diubah.');
  expectContains('Pemilik, travel, dan paket order tidak dapat diubah.');
  expectContains('NEW.paid_amount := 0;');
  expectContains("NEW.status := 'requested'::public.order_status;");
});

test('nominal tagihan hanya divalidasi saat nilainya berubah', () => {
  expectContains('IF NEW.amount_due_now IS DISTINCT FROM OLD.amount_due_now THEN');
  expectContains('Nominal tagihan harus berada di antara 0 dan total order.');
  expectContains('Nominal tagihan tidak boleh lebih kecil dari yang sudah dibayar.');
  expectContains('Hanya travel yang dapat menetapkan nominal tagihan.');
  expectContains('Tagihan order yang sudah dikonfirmasi tidak dapat diubah.');
});

test('order baru hanya boleh berasal dari paket yang tayang dan berizin valid', () => {
  expectContains("IF v_package.is_published IS NOT TRUE");
  expectContains("v_package.moderation_status <> 'approved'::public.package_moderation_status");
  expectContains('Paket sudah tidak dapat dipesan.');
  expectContains('Travel paket belum terverifikasi.');
  expectContains('Izin travel untuk kategori paket tidak valid.');
  expectContains('Order hanya boleh dibuat untuk akun sendiri.');
});

test('state machine menolak transisi yang tidak dikenal', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.validate_order_transition()');
  expectContains('Transisi status order dari % ke % tidak diizinkan.');
  expectContains('BEFORE UPDATE ON public.orders');
  expectContains('FOR EACH ROW EXECUTE FUNCTION public.validate_order_transition();');
});

test('hanya travel yang menerima request dan mengunci kuota', () => {
  expectContains('Hanya travel yang dapat menerima booking request.');
  expectContains('PERFORM public.assert_package_quota(OLD.package_id, OLD.traveler_count);');
  expectContains('NEW.payment_due_at := COALESCE(NEW.payment_due_at, pg_catalog.now() + INTERVAL \'3 days\');');
  expectContains('NEW.quota_reserved_until := COALESCE(NEW.quota_reserved_until, NEW.payment_due_at);');
});

test('penolakan dan pembatalan mewajibkan alasan serta melepas kuota', () => {
  expectContains('Hanya travel yang dapat menolak booking request.');
  expectContains('Alasan penolakan wajib diisi.');
  expectContains('Hanya jamaah yang dapat membatalkan booking request.');
  expectContains('NEW.quota_reserved_until := NULL;');
});

test('bukti transfer masuk mengubah order menjadi payment_submitted', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.mark_order_payment_status()');
  expectContains("SET status = 'payment_submitted'::public.order_status");
  expectContains("AND status = 'awaiting_payment'::public.order_status");
  expectContains('AFTER INSERT OR UPDATE OR DELETE ON public.order_payments');
});

test('bukti yang ditolak atau dihapus mengembalikan order ke awaiting_payment', () => {
  expectContains("NEW.status = 'rejected'::public.payment_status");
  expectContains("OLD.status = 'pending'::public.payment_status");
  expectContains("SET status = 'awaiting_payment'::public.order_status");
  expectContains("AND status = 'payment_submitted'::public.order_status");
});

test('hanya travel yang boleh memverifikasi pembayaran', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.validate_order_payment()');
  expectContains('Hanya pemilik order yang dapat mengunggah pembayaran.');
  expectContains('Hanya travel yang dapat memverifikasi pembayaran.');
  expectContains('Alasan penolakan pembayaran wajib diisi.');
  expectContains('Data pembayaran tidak dapat diubah setelah diunggah.');
  expectContains('Pembayaran marketplace hanya melalui transfer manual.');
});

test('satu bukti transfer pending per order', () => {
  expectContains('CREATE UNIQUE INDEX IF NOT EXISTS uq_order_payments_pending');
  expectContains("WHERE status = 'pending'::public.payment_status");
});

test('fungsi kedaluwarsa hanya untuk sistem', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.expire_stale_orders()');
  expectContains("auth.role() = 'service_role'");
  expectContains("SET status = 'expired'::public.order_status");
  expectContains('Kedaluwarsa otomatis.');
  expectContains("GRANT EXECUTE ON FUNCTION public.expire_stale_orders()");
});

test('kolom finansial tidak dapat diubah langsung oleh client', () => {
  expectContains('REVOKE UPDATE ON TABLE public.orders FROM PUBLIC, anon, authenticated;');
  expectContains('REVOKE UPDATE ON TABLE public.order_payments FROM PUBLIC, anon, authenticated;');

  const ordersGrant = normalized.slice(
    normalized.indexOf('GRANT UPDATE ('),
    normalized.indexOf(') ON TABLE public.orders TO authenticated;'),
  );
  assert.ok(!ordersGrant.includes('paid_amount'));
  assert.ok(!ordersGrant.includes('total_amount'));
  assert.ok(!ordersGrant.includes('traveler_count'));
  assert.ok(!ordersGrant.includes('unit_price'));

  const paymentsGrant = normalized.slice(
    normalized.indexOf('GRANT UPDATE (', normalized.indexOf('public.order_payments')),
    normalized.indexOf(') ON TABLE public.order_payments TO authenticated;'),
  );
  assert.ok(!paymentsGrant.includes('amount'));
  assert.ok(!paymentsGrant.includes('proof_file_path'));
  assert.ok(!paymentsGrant.includes('order_id'));
});

test('tidak menghapus tabel dan tidak membuka akses publik', () => {
  assert.doesNotMatch(sql, /DROP TABLE/i);
  assert.doesNotMatch(sql, /GRANT EXECUTE ON FUNCTION[\s\S]*TO anon/i);
  assert.doesNotMatch(sql, /TO PUBLIC/i);
});
