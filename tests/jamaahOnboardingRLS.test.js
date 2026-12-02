import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

// ========================================================
// Simulator Evaluasi Kebijakan RLS & Trigger Tabel public.jamaah
// ========================================================

/**
 * Mensimulasikan evaluasi RLS PostgreSQL untuk tabel jamaah
 */
function evaluateJamaahRLS({ operation, authUser, targetRow, existingRow, role = 'authenticated' }) {
  const isAdmin = authUser?.role === 'admin';
  const uid = authUser?.id;

  // 1. Policy: "Admin dapat mengelola seluruh data jamaah" (FOR ALL USING is_admin())
  if (isAdmin) {
    return { allowed: true, reason: 'Admin full access via is_admin()' };
  }

  // Pengguna non-admin / Jamaah
  if (operation === 'SELECT') {
    // Policy: "Jamaah dapat melihat data jamaahnya sendiri" (FOR SELECT USING profile_id = auth.uid())
    if (targetRow.profile_id === uid) {
      return { allowed: true, reason: 'Jamaah membaca data miliknya sendiri' };
    }
    return { allowed: false, reason: 'RLS: Akses baca baris jamaah lain ditolak' };
  }

  if (operation === 'INSERT') {
    // Policy: "Jamaah dapat mendaftarkan data jamaah sendiri"
    // WITH CHECK (profile_id = auth.uid() AND (status IS NULL OR status = 'Pendaftaran'))
    const ownershipMatch = targetRow.profile_id === uid;
    const initialStatusValid = !targetRow.status || targetRow.status === 'Pendaftaran';

    if (ownershipMatch && initialStatusValid) {
      return { allowed: true, reason: 'Jamaah menyisipkan data miliknya dengan status Pendaftaran' };
    }
    return {
      allowed: false,
      reason: 'new row violates row-level security policy for table "jamaah"'
    };
  }

  if (operation === 'UPDATE') {
    // Policy: "Jamaah dapat memperbarui data jamaah sendiri"
    // USING (profile_id = auth.uid()) WITH CHECK (profile_id = auth.uid())
    const usingMatch = existingRow?.profile_id === uid;
    const checkMatch = targetRow.profile_id === uid;

    if (!usingMatch || !checkMatch) {
      return {
        allowed: false,
        reason: 'RLS: Pembaruan data jamaah lain atau pemindahan kepemilikan ditolak'
      };
    }

    // Trigger Proteksi: protect_jamaah_status_update()
    // 1. Mencegah non-admin mengubah status administrasi
    if (existingRow && targetRow.status !== undefined && targetRow.status !== existingRow.status) {
      return {
        allowed: false,
        isTriggerViolation: true,
        reason: 'Akses ditolak: Hanya administrator yang berhak memperbarui status administrasi jamaah.'
      };
    }

    // 2. Mencegah non-admin memindahkan profile_id
    if (existingRow && targetRow.profile_id !== undefined && targetRow.profile_id !== existingRow.profile_id) {
      return {
        allowed: false,
        isTriggerViolation: true,
        reason: 'Akses ditolak: Relasi profil akun jamaah tidak dapat dipindahtangankan.'
      };
    }

    return { allowed: true, reason: 'Jamaah memperbarui data pribadi miliknya' };
  }

  return { allowed: false, reason: 'Operasi tidak didukung untuk peran ini' };
}

describe('Audit & Implementasi RLS Onboarding Jamaah', () => {
  const userJamaahA = { id: 'uuid-jamaah-a-001', role: 'jamaah' };
  const userJamaahB = { id: 'uuid-jamaah-b-002', role: 'jamaah' };
  const userAdmin = { id: 'uuid-admin-001', role: 'admin' };

  // ========================================================
  // SKENARIO 1 & 2: Kebijakan INSERT
  // ========================================================
  describe('1. Pengujian Policy INSERT (Pendaftaran Awal Jamaah)', () => {
    it('1.1 Jamaah A dapat membuat data dengan profile_id miliknya sendiri dan status default Pendaftaran', () => {
      const target = {
        profile_id: userJamaahA.id,
        nik: '3201123456780001',
        phone: '081234567890',
        address: 'Jl. Melati No. 10',
        status: 'Pendaftaran'
      };
      const res = evaluateJamaahRLS({
        operation: 'INSERT',
        authUser: userJamaahA,
        targetRow: target
      });
      assert.equal(res.allowed, true);
    });

    it('1.2 Jamaah A dapat membuat data saat status tidak dikirim (mengikuti DEFAULT Pendaftaran)', () => {
      const target = {
        profile_id: userJamaahA.id,
        nik: '3201123456780001',
        phone: '081234567890',
        address: 'Jl. Melati No. 10',
        status: null
      };
      const res = evaluateJamaahRLS({
        operation: 'INSERT',
        authUser: userJamaahA,
        targetRow: target
      });
      assert.equal(res.allowed, true);
    });

    it('1.3 Jamaah A TIDAK DAPAT membuat data dengan profile_id milik Jamaah B (Anti Cross-Jamaah)', () => {
      const target = {
        profile_id: userJamaahB.id, // Milik Jamaah B
        nik: '3201123456789999',
        phone: '081999999999',
        address: 'Jl. Hacker No. 1',
        status: 'Pendaftaran'
      };
      const res = evaluateJamaahRLS({
        operation: 'INSERT',
        authUser: userJamaahA, // Percobaan oleh Jamaah A
        targetRow: target
      });
      assert.equal(res.allowed, false);
      assert.match(res.reason, /violates row-level security policy/i);
    });

    it('1.4 Jamaah A TIDAK DAPAT memotong jalur dengan menetapkan status selain Pendaftaran (misal: "Sudah Berangkat")', () => {
      const target = {
        profile_id: userJamaahA.id,
        nik: '3201123456780001',
        status: 'Sudah Berangkat' // Manipulasi status sepihak
      };
      const res = evaluateJamaahRLS({
        operation: 'INSERT',
        authUser: userJamaahA,
        targetRow: target
      });
      assert.equal(res.allowed, false);
      assert.match(res.reason, /violates row-level security policy/i);
    });
  });

  // ========================================================
  // SKENARIO 3: Kebijakan SELECT (Isolasi Data Antar-Jamaah)
  // ========================================================
  describe('2. Pengujian Isolasi Data (Policy SELECT)', () => {
    const rowJamaahA = { id: 'j-01', profile_id: userJamaahA.id, full_name: 'Fauzan' };
    const rowJamaahB = { id: 'j-02', profile_id: userJamaahB.id, full_name: 'Rudi' };

    it('2.1 Jamaah A dapat membaca data jamaah miliknya sendiri', () => {
      const res = evaluateJamaahRLS({
        operation: 'SELECT',
        authUser: userJamaahA,
        targetRow: rowJamaahA
      });
      assert.equal(res.allowed, true);
    });

    it('2.2 Jamaah A TIDAK DAPAT membaca data milik Jamaah B', () => {
      const res = evaluateJamaahRLS({
        operation: 'SELECT',
        authUser: userJamaahA,
        targetRow: rowJamaahB
      });
      assert.equal(res.allowed, false);
      assert.match(res.reason, /ditolak/i);
    });
  });

  // ========================================================
  // SKENARIO 4 & 5: Kebijakan UPDATE & Proteksi Status
  // ========================================================
  describe('3. Pengujian Policy UPDATE & Proteksi Status Administrasi', () => {
    const existingJamaahA = {
      id: 'j-01',
      profile_id: userJamaahA.id,
      nik: '3201123456780001',
      phone: '081234567890',
      address: 'Jl. Melati No. 10',
      status: 'Pendaftaran'
    };

    it('3.1 Jamaah A dapat memperbarui data pribadi miliknya sendiri (telepon, alamat, nomor paspor)', () => {
      const updated = {
        ...existingJamaahA,
        phone: '081299998888',
        address: 'Jl. Baru No. 25',
        passport_number: 'B9876543'
      };
      const res = evaluateJamaahRLS({
        operation: 'UPDATE',
        authUser: userJamaahA,
        existingRow: existingJamaahA,
        targetRow: updated
      });
      assert.equal(res.allowed, true);
    });

    it('3.2 Jamaah A TIDAK DAPAT memperbarui data milik Jamaah B', () => {
      const existingJamaahB = {
        id: 'j-02',
        profile_id: userJamaahB.id,
        phone: '081333333333',
        status: 'Pendaftaran'
      };
      const res = evaluateJamaahRLS({
        operation: 'UPDATE',
        authUser: userJamaahA, // Jamaah A mencoba edit Jamaah B
        existingRow: existingJamaahB,
        targetRow: { ...existingJamaahB, phone: '081999999999' }
      });
      assert.equal(res.allowed, false);
      assert.match(res.reason, /ditolak/i);
    });

    it('3.3 Jamaah A TIDAK DAPAT memindahkan profile_id ke pengguna lain', () => {
      const hackedRow = {
        ...existingJamaahA,
        profile_id: userJamaahB.id
      };
      const res = evaluateJamaahRLS({
        operation: 'UPDATE',
        authUser: userJamaahA,
        existingRow: existingJamaahA,
        targetRow: hackedRow
      });
      assert.equal(res.allowed, false);
    });

    it('3.4 Jamaah A TIDAK DAPAT mengubah status administrasi secara sepihak (misal: "Siap Berangkat" / "Selesai")', () => {
      const hackedStatus = {
        ...existingJamaahA,
        status: 'Siap Berangkat'
      };
      const res = evaluateJamaahRLS({
        operation: 'UPDATE',
        authUser: userJamaahA,
        existingRow: existingJamaahA,
        targetRow: hackedStatus
      });
      assert.equal(res.allowed, false);
      assert.equal(res.isTriggerViolation, true);
      assert.match(res.reason, /Hanya administrator yang berhak memperbarui status administrasi jamaah/i);
    });
  });

  // ========================================================
  // SKENARIO 6: Hak Akses Penuh Admin Tetap Berfungsi
  // ========================================================
  describe('4. Pengujian Hak Akses Administrator', () => {
    const existingJamaahA = {
      id: 'j-01',
      profile_id: userJamaahA.id,
      status: 'Dokumen Terverifikasi'
    };

    it('4.1 Admin dapat membaca data jamaah manapun', () => {
      const res = evaluateJamaahRLS({
        operation: 'SELECT',
        authUser: userAdmin,
        targetRow: existingJamaahA
      });
      assert.equal(res.allowed, true);
    });

    it('4.2 Admin dapat mengubah status administrasi jamaah (misal: menjadi "Siap Berangkat" atau "Sudah Berangkat")', () => {
      const updatedByAdmin = {
        ...existingJamaahA,
        status: 'Sudah Berangkat'
      };
      const res = evaluateJamaahRLS({
        operation: 'UPDATE',
        authUser: userAdmin,
        existingRow: existingJamaahA,
        targetRow: updatedByAdmin
      });
      assert.equal(res.allowed, true);
    });
  });

  // ========================================================
  // SKENARIO 7: Uji Integritas Statis Skrip Migrasi SQL Lokal
  // ========================================================
  describe('5. Uji Integritas Statis Skrip Migrasi SQL (20261116143000)', () => {
    const migrationPath = path.resolve('supabase/migrations/20261116143000_add_jamaah_onboarding_rls_policies.sql');
    let sqlContent = '';

    it('5.1 Berkas migrasi lokal tersedia dan tidak kosong', () => {
      assert.ok(fs.existsSync(migrationPath), 'File migrasi SQL tidak ditemukan.');
      sqlContent = fs.readFileSync(migrationPath, 'utf8');
      assert.ok(sqlContent.length > 0, 'File migrasi SQL kosong.');
    });

    it('5.2 Memuat policy INSERT dengan WITH CHECK kepemilikan dan status awal', () => {
      assert.match(sqlContent, /CREATE\s+POLICY\s+"Jamaah dapat mendaftarkan data jamaah sendiri"/i);
      assert.match(sqlContent, /ON\s+public\.jamaah\s+FOR\s+INSERT/i);
      assert.match(sqlContent, /TO\s+authenticated/i);
      assert.match(sqlContent, /WITH\s+CHECK\s*\(\s*profile_id\s*=\s*auth\.uid\(\)\s+AND\s+\(status\s+IS\s+NULL\s+OR\s+status\s*=\s*'Pendaftaran'\)\s*\)/i);
    });

    it('5.3 Memuat policy UPDATE dengan USING dan WITH CHECK profile_id = auth.uid()', () => {
      assert.match(sqlContent, /CREATE\s+POLICY\s+"Jamaah dapat memperbarui data jamaah sendiri"/i);
      assert.match(sqlContent, /ON\s+public\.jamaah\s+FOR\s+UPDATE/i);
      assert.match(sqlContent, /TO\s+authenticated/i);
      assert.match(sqlContent, /USING\s*\(\s*profile_id\s*=\s*auth\.uid\(\)\s*\)/i);
      assert.match(sqlContent, /WITH\s+CHECK\s*\(\s*profile_id\s*=\s*auth\.uid\(\)\s*\)/i);
    });

    it('5.4 Memuat fungsi trigger protect_jamaah_status_update dengan SECURITY DEFINER dan search_path aman', () => {
      assert.match(sqlContent, /CREATE\s+OR\s+REPLACE\s+FUNCTION\s+public\.protect_jamaah_status_update\(\)/i);
      assert.match(sqlContent, /SECURITY\s+DEFINER/i);
      assert.match(sqlContent, /SET\s+search_path\s*=\s*public,\s*pg_temp/i);
    });

    it('5.5 Memuat validasi anti manipulasi status dan anti pemindahan relasi akun via public.is_admin()', () => {
      assert.match(sqlContent, /IF\s+NEW\.status\s+IS\s+DISTINCT\s+FROM\s+OLD\.status\s+THEN/i);
      assert.match(sqlContent, /IF\s+NOT\s+public\.is_admin\(\)\s+THEN/i);
      assert.match(sqlContent, /IF\s+NEW\.profile_id\s+IS\s+DISTINCT\s+FROM\s+OLD\.profile_id\s+THEN/i);
    });

    it('5.6 Memuat trigger BEFORE UPDATE pada public.jamaah', () => {
      assert.match(sqlContent, /CREATE\s+TRIGGER\s+trg_protect_jamaah_status_update/i);
      assert.match(sqlContent, /BEFORE\s+UPDATE\s+ON\s+public\.jamaah/i);
      assert.match(sqlContent, /FOR\s+EACH\s+ROW/i);
      assert.match(sqlContent, /EXECUTE\s+FUNCTION\s+public\.protect_jamaah_status_update\(\)/i);
    });

    it('5.7 Mencabut hak eksekusi langsung fungsi dari PUBLIC', () => {
      assert.match(sqlContent, /REVOKE\s+ALL\s+ON\s+FUNCTION\s+public\.protect_jamaah_status_update\(\)\s+FROM\s+PUBLIC;/i);
    });
  });

  // ========================================================
  // SKENARIO 8: Uji Konsistensi Skrip Fondasi Staging
  // ========================================================
  describe('6. Uji Konsistensi staging_foundation.sql', () => {
    const foundationPath = path.resolve('supabase/staging_foundation.sql');
    let fContent = '';

    it('6.1 staging_foundation.sql tersedia dan memuat policy RLS INSERT dan UPDATE', () => {
      assert.ok(fs.existsSync(foundationPath), 'staging_foundation.sql tidak ditemukan.');
      fContent = fs.readFileSync(foundationPath, 'utf8');
      assert.match(fContent, /CREATE\s+POLICY\s+"Jamaah dapat mendaftarkan data jamaah sendiri"/i);
      assert.match(fContent, /CREATE\s+POLICY\s+"Jamaah dapat memperbarui data jamaah sendiri"/i);
    });

    it('6.2 staging_foundation.sql memuat fungsi dan trigger protect_jamaah_status_update', () => {
      assert.match(fContent, /CREATE\s+OR\s+REPLACE\s+FUNCTION\s+public\.protect_jamaah_status_update\(\)/i);
      assert.match(fContent, /CREATE\s+TRIGGER\s+trg_protect_jamaah_status_update/i);
      assert.match(fContent, /REVOKE\s+ALL\s+ON\s+FUNCTION\s+public\.protect_jamaah_status_update\(\)\s+FROM\s+PUBLIC;/i);
    });
  });
});
