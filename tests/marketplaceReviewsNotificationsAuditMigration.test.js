import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212106000_marketplace_reviews_notifications_audit.sql',
);

const sql = fs.readFileSync(migrationPath, 'utf8');
const normalized = sql.toLowerCase();

function expectContains(fragment) {
  assert.ok(
    normalized.includes(fragment.toLowerCase()),
    `fragment "${fragment}" tidak ditemukan di migration`,
  );
}

test('mendefinisikan status review dan tabel reviews', () => {
  expectContains('CREATE TYPE public.review_status AS ENUM');
  for (const status of ['pending', 'published', 'hidden']) {
    expectContains(`'${status}'`);
  }
  expectContains('CREATE TABLE IF NOT EXISTS public.reviews');
  expectContains('order_id UUID NOT NULL REFERENCES public.orders(id)');
  expectContains('customer_profile_id UUID NOT NULL REFERENCES public.profiles(id)');
  expectContains('travel_id UUID NOT NULL REFERENCES public.travels(id)');
  expectContains('package_id UUID NOT NULL REFERENCES public.packages(id)');
  expectContains('rating INT NOT NULL');
  expectContains('CHECK (rating BETWEEN 1 AND 5)');
  expectContains('CONSTRAINT reviews_order_unique UNIQUE (order_id)');
});

test('membuat audit log append-only dengan index pencarian', () => {
  expectContains('CREATE TABLE IF NOT EXISTS public.audit_logs');
  expectContains('actor_profile_id UUID REFERENCES public.profiles(id)');
  expectContains('actor_role VARCHAR(50) NOT NULL');
  expectContains('entity_type VARCHAR(100) NOT NULL');
  expectContains('metadata JSONB NOT NULL');
  expectContains('idx_audit_logs_entity');
  expectContains('idx_audit_logs_actor');
});

test('memperluas notifications dengan relasi order dan review', () => {
  expectContains('ADD COLUMN IF NOT EXISTS related_order_id UUID');
  expectContains('ADD COLUMN IF NOT EXISTS related_review_id UUID');
  expectContains('DROP CONSTRAINT IF EXISTS notifications_type_check');
  for (const type of [
    'order_created',
    'order_accepted',
    'order_rejected',
    'order_payment_submitted',
    'order_payment_verified',
    'order_payment_rejected',
    'order_confirmed',
    'order_expired',
    'order_cancelled',
    'travel_license_verified',
    'review_published',
  ]) {
    expectContains(`'${type}'`);
  }
});

test('menolak review jika order belum selesai atau bukan milik jamaah', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.validate_review_eligibility()');
  expectContains("IF v_order.status <> 'completed' THEN");
  expectContains('Review hanya boleh dibuat oleh pemilik order.');
  expectContains('NEW.travel_id := v_order.travel_id');
  expectContains('NEW.package_id := v_order.package_id');
});

test('membuat notifikasi order, pembayaran, dan dokumen', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.notify_order_events()');
  expectContains('CREATE OR REPLACE FUNCTION public.notify_order_payment_events()');
  expectContains('CREATE OR REPLACE FUNCTION public.notify_traveler_document_events()');
  expectContains('AFTER INSERT OR UPDATE ON public.orders');
  expectContains('AFTER INSERT OR UPDATE ON public.order_payments');
  expectContains('AFTER UPDATE ON public.traveler_documents');
  expectContains('ON CONFLICT (dedup_key) DO NOTHING');
});

test('membuat audit untuk izin, status order, dan moderasi review', () => {
  expectContains('CREATE OR REPLACE FUNCTION public.audit_travel_license_change()');
  expectContains('CREATE OR REPLACE FUNCTION public.audit_order_status_change()');
  expectContains('CREATE OR REPLACE FUNCTION public.audit_review_moderation()');
  expectContains('AFTER INSERT OR UPDATE ON public.travel_licenses');
  expectContains('AFTER UPDATE ON public.orders');
  expectContains('AFTER UPDATE ON public.reviews');
});

test('mengaktifkan RLS deny-by-default pada reviews dan audit_logs', () => {
  expectContains('ALTER TABLE public.reviews ENABLE ROW LEVEL SECURITY');
  expectContains('ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY');
});

test('tidak menghapus tabel lama', () => {
  assert.doesNotMatch(sql, /DROP TABLE/i);
});
