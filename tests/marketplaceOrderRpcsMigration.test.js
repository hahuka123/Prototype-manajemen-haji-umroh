import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const migrationPath = path.resolve(
  process.cwd(),
  'supabase/migrations/20261212112000_marketplace_order_rpcs.sql',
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

test('semua RPC order Fase 12 didefinisikan', () => {
  for (const signature of [
    'public.create_booking_request(',
    'public.respond_booking_request(',
    'public.submit_order_payment(',
    'public.verify_order_payment(',
    'public.complete_order(',
    'public.cancel_order(',
    'public.get_order_detail(',
  ]) {
    expectContains(`CREATE OR REPLACE FUNCTION ${signature}`);
  }
});

test('create_booking_request hanya untuk jamaah dan memakai katalog publik', () => {
  const body = section(
    'create or replace function public.create_booking_request(',
    'comment on function public.create_booking_request',
  );

  assert.ok(body.includes("pr.role = 'jamaah'::public.user_role"));
  assert.ok(body.includes('pg_catalog.jsonb_typeof(travelers) <> \'array\''));
  assert.ok(body.includes('pg_catalog.jsonb_array_length(travelers)'));
  assert.ok(body.includes('v_count < 1'));
  assert.ok(body.includes('v_count > 50'));
  assert.ok(body.includes('from public.get_public_package_catalog_internal()'));
  assert.ok(body.includes("'requested'::public.order_status"));
  assert.ok(body.includes('insert into public.orders'));
  assert.ok(body.includes('insert into public.order_travelers'));
  assert.ok(body.includes('v_package.price'));
  assert.ok(body.includes('v_package.price * v_count'));
  assert.ok(body.includes("v_nik !~ '^[0-9]{16}$'"));
  assert.ok(body.includes("v_gender not in ('laki-laki', 'perempuan')"));
  assert.ok(body.includes('v_birth_date >= current_date'));
  assert.ok(body.includes('nik jamaah tidak boleh duplikat'));
});

test('create_booking_request menetapkan satu jamaah utama', () => {
  const body = section(
    'create or replace function public.create_booking_request(',
    'comment on function public.create_booking_request',
  );

  assert.ok(body.includes('v_has_primary'));
  assert.ok(body.includes('set is_primary = true'));
  assert.ok(body.includes('order by first_traveler.created_at asc'));
});

test('respond_booking_request hanya untuk travel pemilik dan mengecek izin', () => {
  const body = section(
    'create or replace function public.respond_booking_request(',
    'comment on function public.respond_booking_request',
  );

  assert.ok(body.includes('for update'));
  assert.ok(body.includes('public.is_travel_owner(v_order.travel_id)'));
  assert.ok(body.includes('public.travel_has_valid_license('));
  assert.ok(
    body.includes("t.verification_status = 'verified'::public.travel_verification_status"),
  );
  assert.ok(body.includes("v_order.status <> 'requested'::public.order_status"));
  assert.ok(body.includes('paket order tidak ditemukan'));
  assert.ok(body.includes('tanggal keberangkatan paket sudah lewat'));
  assert.ok(body.includes("status = 'awaiting_payment'::public.order_status"));
  assert.ok(body.includes("status = 'rejected'::public.order_status"));
  assert.ok(body.includes('alasan penolakan wajib diisi'));
  assert.ok(body.includes('payment_due_at = coalesce('));
  assert.ok(body.includes("interval '3 days'"));
});

test('submit_order_payment hanya untuk pemilik order dan wajib bukti transfer', () => {
  const body = section(
    'create or replace function public.submit_order_payment(',
    'comment on function public.submit_order_payment',
  );

  assert.ok(body.includes('for update'));
  assert.ok(body.includes('v_order.customer_profile_id <> auth.uid()'));
  assert.ok(body.includes("v_order.status <> 'awaiting_payment'::public.order_status"));
  assert.ok(body.includes('batas waktu pembayaran sudah lewat'));
  assert.ok(body.includes('v_remaining := v_order.total_amount - v_order.paid_amount'));
  assert.ok(body.includes('payment_amount > v_remaining'));
  assert.ok(body.includes("payment_kind_value not in ('dp', 'installment', 'full')"));
  assert.ok(body.includes("'transfer'::public.payment_method"));
  assert.ok(body.includes("p.status = 'pending'::public.payment_status"));
  assert.ok(body.includes("insert into public.order_payments"));
  assert.ok(
    body.includes("v_proof !~ ('^' || v_order.id::text || '/')"),
    'path bukti harus divalidasi berada di folder order',
  );
});

test('verify_order_payment hanya untuk travel pemilik order', () => {
  const body = section(
    'create or replace function public.verify_order_payment(',
    'comment on function public.verify_order_payment',
  );

  assert.ok(body.includes('for update'));
  assert.ok(body.includes('public.is_order_travel_owner(v_payment.order_id)'));
  assert.ok(body.includes("v_payment.status <> 'pending'::public.payment_status"));
  assert.ok(body.includes("status = 'verified'::public.payment_status"));
  assert.ok(body.includes("status = 'rejected'::public.payment_status"));
  assert.ok(body.includes('alasan penolakan pembayaran wajib diisi'));
  assert.ok(body.includes("'paid_amount', v_order.paid_amount"));
  assert.ok(body.includes("'order_status', v_order.status::text"));
});

test('complete_order hanya dari status confirmed oleh travel', () => {
  const body = section(
    'create or replace function public.complete_order(',
    'comment on function public.complete_order',
  );

  assert.ok(body.includes('for update'));
  assert.ok(body.includes('public.is_travel_owner(v_order.travel_id)'));
  assert.ok(body.includes("v_order.status <> 'confirmed'::public.order_status"));
  assert.ok(body.includes("status = 'completed'::public.order_status"));
  assert.ok(body.includes('completion_note'));
});

test('cancel_order mewajibkan alasan dan mendukung jamaah, travel, admin', () => {
  const body = section(
    'create or replace function public.cancel_order(',
    'comment on function public.cancel_order',
  );

  assert.ok(body.includes('alasan pembatalan wajib diisi'));
  assert.ok(body.includes('v_is_customer := (v_order.customer_profile_id = auth.uid())'));
  assert.ok(body.includes('v_is_travel := public.is_travel_owner(v_order.travel_id)'));
  assert.ok(body.includes('v_is_admin := public.is_platform_admin()'));
  assert.ok(body.includes("status = 'cancelled'::public.order_status"));
  assert.ok(body.includes('respond_booking_request'));
});

test('get_order_detail membatasi akses dan mengembalikan data lengkap', () => {
  const body = section(
    'create or replace function public.get_order_detail(',
    'comment on function public.get_order_detail',
  );

  assert.ok(body.includes('public.is_travel_owner(v_order.travel_id)'));
  assert.ok(body.includes('public.is_platform_admin()'));
  assert.ok(body.includes('v_is_customer'));
  assert.ok(body.includes('akses ditolak'));
  assert.ok(body.includes("'travelers', coalesce("));
  assert.ok(body.includes('from public.order_travelers as ot'));
  assert.ok(body.includes('from public.traveler_documents as d'));
  assert.ok(body.includes("'payments', coalesce("));
  assert.ok(body.includes('from public.order_payments as pay'));
  assert.ok(body.includes("'bank_account', ("));
  assert.ok(body.includes('from public.travel_bank_accounts as b'));
  assert.ok(body.includes("'viewer', pg_catalog.jsonb_build_object("));
});

test('state machine order diperbarui agar platform admin dapat membatalkan', () => {  const body = section(
    'create or replace function public.validate_order_transition()',
    'comment on function public.validate_order_transition',
  );

  assert.ok(body.includes('v_is_admin := public.is_platform_admin()'));
  assert.ok(body.includes('v_is_customer or v_is_admin'));
  assert.ok(body.includes('v_is_customer or v_is_travel or v_is_admin'));
  assert.ok(body.includes("'cancelled'::public.order_status"));
});

test('pembayaran parsial yang verified membuka pembayaran berikutnya', () => {
  const body = section(
    'create or replace function public.mark_order_payment_status()',
    'comment on function public.mark_order_payment_status',
  );

  assert.ok(body.includes("new.status = 'verified'::public.payment_status"));
  assert.ok(body.includes("old.status = 'pending'::public.payment_status"));
  assert.ok(body.includes('v_paid < v_due'));
  assert.ok(body.includes("status = 'awaiting_payment'::public.order_status"));
  assert.ok(body.includes("status = 'payment_submitted'::public.order_status"));
  expectContains('DROP TRIGGER IF EXISTS trg_mark_order_payment_status');
  expectContains(
    'CREATE TRIGGER trg_mark_order_payment_status',
  );
});

test('RPC order tidak dapat dipanggil anon dan tidak membuka tabel', () => {
  assert.doesNotMatch(sql, /GRANT\s+EXECUTE\s+ON\s+FUNCTION[\s\S]*?TO\s+[^;]*\banon\b/i);
  assert.doesNotMatch(sql, /GRANT\s+SELECT\s+ON\s+TABLE/i);
  assert.doesNotMatch(sql, /GRANT\s+ALL\s+ON\s+TABLE/i);

  for (const signature of [
    'public.create_booking_request\\(UUID, JSONB, TEXT\\)',
    'public.respond_booking_request\\(UUID, BOOLEAN, TEXT, NUMERIC, TIMESTAMPTZ\\)',
    'public.submit_order_payment\\(UUID, NUMERIC, TEXT, TEXT, TEXT, TEXT\\)',
    'public.verify_order_payment\\(UUID, BOOLEAN, TEXT\\)',
    'public.complete_order\\(UUID, TEXT\\)',
    'public.cancel_order\\(UUID, TEXT\\)',
    'public.get_order_detail\\(UUID\\)',
  ]) {
    assert.match(
      sql,
      new RegExp(
        `GRANT EXECUTE ON FUNCTION ${signature}[\\s\\S]*?TO authenticated;`,
        'i',
      ),
      `RPC ${signature} harus dapat dipanggil authenticated`,
    );
  }
});

test('semua RPC order memakai SECURITY DEFINER dan search_path kosong', () => {
  const matches = normalized.match(/create or replace function public\.(create_booking_request|respond_booking_request|submit_order_payment|verify_order_payment|complete_order|cancel_order|get_order_detail)\(/g);
  assert.ok(matches, 'tidak ada RPC order yang ditemukan');
  assert.equal(matches.length, 7);

  const securityDefinerCount = (normalized.match(/security definer/g) ?? []).length;
  assert.ok(securityDefinerCount >= 9, 'semua fungsi harus SECURITY DEFINER');
  const searchPathCount = (normalized.match(/set search_path = ''/g) ?? []).length;
  assert.ok(searchPathCount >= 9, 'semua fungsi harus memakai search_path kosong');
});

test('dollar quote migration seimbang', () => {
  const markers = sql.match(/\$\$/g) ?? [];
  assert.equal(markers.length % 2, 0, 'jumlah $$ harus genap');
  assert.ok(markers.length >= 16, 'setiap fungsi memakai blok $$');
});

test('migration tidak memuat kolom profil yang tidak ada', () => {
  assert.doesNotMatch(sql, /pr\.email/i);
  assert.doesNotMatch(sql, /\bprofiles\.email\b/i);
});
