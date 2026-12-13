import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212105000_marketplace_order_payments.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');
const normalized = sql.toLowerCase();

function expectContains(fragment) {
  assert.ok(
    normalized.includes(fragment.toLowerCase()),
    `fragment "${fragment}" tidak ditemukan di migration`,
  );
}

test('mendefinisikan jenis pembayaran dp, installment, dan full', () => {
  expectContains('CREATE TYPE public.payment_kind AS ENUM');
  for (const kind of ['dp', 'installment', 'full']) {
    expectContains(`'${kind}'`);
  }
});

test('membuat tabel order_payments dengan bukti transfer dan verifikasi travel', () => {
  expectContains('CREATE TABLE IF NOT EXISTS public.order_payments');
  for (const column of [
    'order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE',
    'amount NUMERIC(15, 2) NOT NULL',
    'payment_kind public.payment_kind NOT NULL',
    'payment_method public.payment_method NOT NULL DEFAULT',
    'proof_file_path TEXT',
    'status public.payment_status NOT NULL DEFAULT',
    'rejection_reason TEXT',
    'verified_by UUID REFERENCES public.profiles(id)',
    'verified_at TIMESTAMPTZ',
  ]) {
    expectContains(column);
  }
  expectContains('CHECK (amount > 0)');
});

test('menyediakan index pembayaran per order dan status', () => {
  expectContains('idx_order_payments_order_status');
  expectContains('idx_order_payments_status_created');
});

test('menghitung paid_amount hanya dari pembayaran verified', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.sync_order_paid_amount()');
  expectContains('COALESCE(SUM(amount), 0)');
  expectContains("AND status = 'verified'");
  expectContains('SET paid_amount = v_paid');
});

test('mengonfirmasi order saat amount_due_now terpenuhi', () => {
  expectContains('v_paid >= v_due');
  expectContains("v_status IN ('awaiting_payment', 'payment_submitted')");
  expectContains("SET status = 'confirmed'");
  expectContains('confirmed_at = COALESCE(confirmed_at, NOW())');
  expectContains('AFTER INSERT OR UPDATE OR DELETE ON public.order_payments');
  expectContains('REVOKE ALL ON FUNCTION public.sync_order_paid_amount()');
});

test('mengaktifkan RLS deny-by-default pada order_payments', () => {
  expectContains('ALTER TABLE public.order_payments ENABLE ROW LEVEL SECURITY');
});

test('tidak menghapus tabel pembayaran lama', () => {
  assert.doesNotMatch(sql, /DROP TABLE/i);
  assert.doesNotMatch(sql, /ALTER TABLE public\.payments/i);
});
