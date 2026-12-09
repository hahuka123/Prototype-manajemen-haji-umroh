import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  calculateTermStatus,
  validatePaymentAgainstTerm,
  validateTermInput,
  mapInstallmentTerm,
  getJakartaCurrentDateStr,
  installmentService
} from '../src/services/installmentService.js';
import { canCreateInstallmentTerm } from '../src/pages/admin/installmentTermAccess.js';

describe('Model Data & Logika Termin Cicilan (Haji & Umrah)', () => {
  const mockTerm = {
    id: 'term-uuid-001',
    jamaah_id: 'jamaah-uuid-001',
    term_number: 1,
    title: 'Uang Muka (DP)',
    target_amount: 10000000,
    amount: 10000000,
    due_date: '2026-11-01',
    verified_amount: 5000000,
    pending_amount: 0,
    remaining_amount: 5000000,
    status: 'unpaid'
  };

  describe('1. Mesin Penentu Status Termin Dinamis', () => {
    it('1.1 Pembayaran terverifikasi memenuhi target: status harus "paid"', () => {
      const status = calculateTermStatus({
        target_amount: 10000000,
        verified_amount: 10000000,
        pending_amount: 0,
        due_date: '2026-11-01',
        currentDateStr: '2026-10-24'
      });
      assert.equal(status, 'paid');
    });

    it('1.2 Pembayaran terverifikasi melebihi target: status harus tetap "paid"', () => {
      const status = calculateTermStatus({
        target_amount: 10000000,
        verified_amount: 12000000,
        pending_amount: 0,
        due_date: '2026-11-01',
        currentDateStr: '2026-10-24'
      });
      assert.equal(status, 'paid');
    });

    it('1.3 Belum lunas dan ada transaksi transfer berstatus pending: status harus "pending"', () => {
      const status = calculateTermStatus({
        target_amount: 10000000,
        verified_amount: 5000000,
        pending_amount: 5000000,
        due_date: '2026-11-01',
        currentDateStr: '2026-10-24'
      });
      assert.equal(status, 'pending');
    });

    it('1.4 Belum lunas, tidak ada pending, dan tanggal melampaui due_date: status harus "overdue"', () => {
      const status = calculateTermStatus({
        target_amount: 10000000,
        verified_amount: 5000000,
        pending_amount: 0,
        due_date: '2026-10-20', // Jatuh tempo sudah lewat
        currentDateStr: '2026-10-24' // Hari ini
      });
      assert.equal(status, 'overdue');
    });

    it('1.5 Belum lunas dan belum jatuh tempo: status harus "unpaid"', () => {
      const status = calculateTermStatus({
        target_amount: 10000000,
        verified_amount: 3000000,
        pending_amount: 0,
        due_date: '2026-11-15',
        currentDateStr: '2026-10-24'
      });
      assert.equal(status, 'unpaid');
    });

    it('1.6 Jatuh tempo lewat tetapi ada bukti transfer pending: status diprioritaskan "pending"', () => {
      // Jamaah sudah transfer sebelum/saat jatuh tempo, admin belum periksa; jangan beri cap overdue yang menyesatkan
      const status = calculateTermStatus({
        target_amount: 10000000,
        verified_amount: 5000000,
        pending_amount: 5000000,
        due_date: '2026-10-20',
        currentDateStr: '2026-10-24'
      });
      assert.equal(status, 'pending');
    });

    it('1.7 Status lunas (paid) tidak terpengaruh jika tanggal sudah lewat', () => {
      const status = calculateTermStatus({
        target_amount: 10000000,
        verified_amount: 10000000,
        pending_amount: 0,
        due_date: '2026-09-01',
        currentDateStr: '2026-10-24'
      });
      assert.equal(status, 'paid');
    });
  });

  describe('2. Validasi Nominal Pembayaran & Anti Over-Alokasi', () => {
    it('2.1 Pembayaran tepat sebesar sisa kewajiban: valid', () => {
      const result = validatePaymentAgainstTerm({
        term: mockTerm, // sisa = 5.000.000
        paymentAmount: 5000000
      });
      assert.equal(result.isValid, true);
      assert.equal(result.error, null);
    });

    it('2.2 Pembayaran sebagian (cicilan bertahap): valid', () => {
      const result = validatePaymentAgainstTerm({
        term: mockTerm, // sisa = 5.000.000
        paymentAmount: 2500000
      });
      assert.equal(result.isValid, true);
      assert.equal(result.error, null);
    });

    it('2.3 Pembayaran melebihi sisa kewajiban termin: ditolak (invalid)', () => {
      const result = validatePaymentAgainstTerm({
        term: mockTerm, // sisa = 5.000.000
        paymentAmount: 6000000
      });
      assert.equal(result.isValid, false);
      assert.match(result.error, /melebihi sisa kewajiban termin/i);
    });

    it('2.4 Nominal pembayaran 0 atau negatif: ditolak', () => {
      const resZero = validatePaymentAgainstTerm({ term: mockTerm, paymentAmount: 0 });
      assert.equal(resZero.isValid, false);

      const resNeg = validatePaymentAgainstTerm({ term: mockTerm, paymentAmount: -500000 });
      assert.equal(resNeg.isValid, false);
    });

    it('2.5 Memperhitungkan pending_amount: sisa yang dapat diajukan dikurangi verifikasi tertunda', () => {
      const termWithPending = {
        ...mockTerm,
        target_amount: 10000000,
        verified_amount: 5000000,
        pending_amount: 3000000 // Sisa kuota riil = 10jt - 5jt - 3jt = 2jt
      };

      // Bayar pas 2jt: valid
      const validRes = validatePaymentAgainstTerm({ term: termWithPending, paymentAmount: 2000000 });
      assert.equal(validRes.isValid, true);

      // Bayar 2.5jt: ditolak karena melebihi kuota tersedia (2jt)
      const overRes = validatePaymentAgainstTerm({ term: termWithPending, paymentAmount: 2500000 });
      assert.equal(overRes.isValid, false);
      assert.match(overRes.error, /melebihi sisa kewajiban termin/i);
    });

    it('2.6 Sisa kuota habis karena pending + verified mencapai target: pembayaran baru ditolak', () => {
      const fullPendingTerm = {
        ...mockTerm,
        target_amount: 10000000,
        verified_amount: 6000000,
        pending_amount: 4000000 // 6jt + 4jt = 10jt -> sisa kuota = 0
      };

      const res = validatePaymentAgainstTerm({ term: fullPendingTerm, paymentAmount: 500000 });
      assert.equal(res.isValid, false);
      assert.match(res.error, /melebihi sisa kewajiban termin/i);
    });

    it('2.7 Export installmentService.validatePaymentAgainstTerm dapat dipanggil langsung dari object service', () => {
      assert.equal(typeof installmentService.validatePaymentAgainstTerm, 'function');
      const res = installmentService.validatePaymentAgainstTerm({
        term: mockTerm,
        paymentAmount: 5000000
      });
      assert.equal(res.isValid, true);
    });

    it('2.8 Pembayaran tanpa termin (bayar penuh / cicilan tanpa termin) lolos validasi jika nominal > 0', () => {
      const resFull = installmentService.validatePaymentAgainstTerm({
        term: null,
        paymentAmount: 35000000
      });
      assert.equal(resFull.isValid, true);
      assert.equal(resFull.error, null);
    });
  });

  describe('3. Hak Akses dan Validasi Form Input Termin', () => {
    it('3.1 Role Travel dapat menambahkan termin', () => {
      assert.equal(canCreateInstallmentTerm('travel'), true);
    });

    it('3.2 Role Jamaah tidak dapat menambahkan termin', () => {
      assert.equal(canCreateInstallmentTerm('jamaah'), false);
    });

    it('3.3 Role Platform Admin tidak otomatis dapat menambahkan termin', () => {
      assert.equal(canCreateInstallmentTerm('platform_admin'), false);
    });

    it('3.4 Role kosong atau tidak dikenal ditolak', () => {
      assert.equal(canCreateInstallmentTerm(undefined), false);
      assert.equal(canCreateInstallmentTerm(null), false);
      assert.equal(canCreateInstallmentTerm(''), false);
      assert.equal(canCreateInstallmentTerm('unknown'), false);
    });

    it('3.5 Data input valid: lolos validasi', () => {
      const validPayload = {
        jamaah_id: 'jamaah-uuid-001',
        term_number: 2,
        title: 'Cicilan Tahap 2',
        amount: 15000000,
        due_date: '2026-12-15'
      };
      const result = validateTermInput(validPayload);
      assert.equal(result.isValid, true);
      assert.equal(result.errors.length, 0);
    });

    it('3.6 Data input dengan nominal <= 0 atau nomor termin <= 0: ditolak', () => {
      const invalidPayload = {
        jamaah_id: 'jamaah-uuid-001',
        term_number: 0,
        title: '',
        amount: -1000,
        due_date: 'invalid-date'
      };
      const result = validateTermInput(invalidPayload);
      assert.equal(result.isValid, false);
      assert.equal(result.errors.length >= 3, true);
    });
  });

  describe('4. Pemetaan Entitas Termin (mapInstallmentTerm)', () => {
    it('4.1 Memetakan field DB ke properti camelCase dan alias bahasa Indonesia', () => {
      const raw = {
        id: 'term-1',
        jamaah_id: 'j-1',
        term_number: 1,
        title: 'Termin DP',
        target_amount: 10000000,
        due_date: '2026-11-01',
        verified_amount: 4000000,
        pending_amount: 0,
        remaining_amount: 6000000,
        status: 'unpaid'
      };
      const mapped = mapInstallmentTerm(raw);

      assert.equal(mapped.nominal_target, 10000000);
      assert.equal(mapped.terbayar_sah, 4000000);
      assert.equal(mapped.sisa_kewajiban, 6000000);
      assert.equal(mapped.nomor_termin, 1);
      assert.equal(mapped.status, 'unpaid');
    });
  });

  describe('5. Penanganan Zona Waktu Jakarta (WIB)', () => {
    it('5.1 Format tanggal Jakarta konsisten YYYY-MM-DD', () => {
      const str = getJakartaCurrentDateStr(new Date('2026-10-24T02:00:00Z'));
      assert.match(str, /^\d{4}-\d{2}-\d{2}$/);
    });
  });
});
