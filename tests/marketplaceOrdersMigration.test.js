import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212103000_marketplace_orders.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');
const normalized = sql.toLowerCase();

function expectContains(fragment) {
  assert.ok(
    normalized.includes(fragment.toLowerCase()),
    `fragment "${fragment}" tidak ditemukan di migration`,
  );
}

test('mendefinisikan seluruh status order marketplace', () => {
  expectContains('CREATE TYPE public.order_status AS ENUM');
  for (const status of [
    'requested',
    'awaiting_payment',
    'payment_submitted',
    'confirmed',
    'completed',
    'rejected',
    'cancelled',
    'expired',
  ]) {
    expectContains(`'${status}'`);
  }
});

test('membuat nomor order otomatis berformat ORD', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.generate_order_number()');
  expectContains("'ORD-'");
  expectContains('pg_catalog.to_char');
  expectContains('DEFAULT public.generate_order_number()');
});

test('membuat tabel orders dengan snapshot harga dan field pembayaran', () => {
  expectContains('CREATE TABLE IF NOT EXISTS public.orders');
  for (const column of [
    'order_number VARCHAR(30)',
    'customer_profile_id UUID',
    'travel_id UUID',
    'package_id UUID',
    'status public.order_status',
    'traveler_count INT',
    'unit_price NUMERIC(15, 2)',
    'total_amount NUMERIC(15, 2)',
    'amount_due_now NUMERIC(15, 2)',
    'paid_amount NUMERIC(15, 2)',
    'payment_due_at TIMESTAMPTZ',
    'quota_reserved_until TIMESTAMPTZ',
    'accepted_at TIMESTAMPTZ',
    'confirmed_at TIMESTAMPTZ',
    'completed_at TIMESTAMPTZ',
    'cancelled_at TIMESTAMPTZ',
  ]) {
    expectContains(column);
  }
});

test('menjaga integritas jumlah jamaah dan total harga order', () => {
  expectContains('CONSTRAINT orders_number_unique UNIQUE (order_number)');
  expectContains('CHECK (traveler_count >= 1)');
  expectContains('CHECK (total_amount = unit_price * traveler_count)');
  expectContains('CHECK (paid_amount >= 0)');
  expectContains('amount_due_now IS NULL OR (amount_due_now >= 0 AND amount_due_now <= total_amount)');
});

test('membuat order_travelers untuk 1..n jamaah dengan nik unik per order', () => {
  expectContains('CREATE TABLE IF NOT EXISTS public.order_travelers');
  expectContains('order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE');
  expectContains('full_name VARCHAR(150)');
  expectContains('nik VARCHAR(20)');
  expectContains('passport_number VARCHAR(25)');
  expectContains('birth_date DATE');
  expectContains("CHECK (gender IN ('Laki-laki', 'Perempuan'))");
  expectContains('CONSTRAINT order_travelers_nik_unique UNIQUE (order_id, nik)');
  expectContains('uq_order_travelers_primary');
  expectContains('WHERE is_primary = TRUE');
});

test('menyinkronkan traveler_count dan total_amount lewat trigger', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.sync_order_traveler_totals()');
  expectContains('SET traveler_count = v_count');
  expectContains('total_amount = unit_price * v_count');
  expectContains('AFTER INSERT OR UPDATE OR DELETE ON public.order_travelers');
  expectContains('REVOKE ALL ON FUNCTION public.sync_order_traveler_totals()');
});

test('mengaktifkan RLS deny-by-default pada orders dan order_travelers', () => {
  expectContains('ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY');
  expectContains('ALTER TABLE public.order_travelers ENABLE ROW LEVEL SECURITY');
});

test('tidak menghapus tabel lama dan tidak membuat trigger kuota prematur', () => {
  assert.doesNotMatch(sql, /DROP TABLE/i);
  assert.doesNotMatch(sql, /trg_validate_order_quota/i);
});
