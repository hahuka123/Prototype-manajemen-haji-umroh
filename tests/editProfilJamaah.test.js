import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { sanitizeProfilePayload, jamaahService } from '../src/services/jamaahService.js';

describe('Fitur Edit Profil Jamaah (Allowlist, Validasi, & Keamanan)', () => {

  // ========================================================
  // 1. Uji Sanitasi & Allowlist Payload
  // ========================================================
  describe('1. Sanitasi Allowlist (sanitizeProfilePayload)', () => {
    it('1.1 Memetakan field yang sah ke objek profiles dan jamaah secara tepat', () => {
      const input = {
        nama_lengkap: 'Ahmad Fauzi',
        no_telepon: '081234567890',
        alamat: 'Jl. Merpati No. 12, Surabaya',
        nomor_paspor: 'A1234567',
        jenis_kelamin: 'Laki-laki',
        tanggal_lahir: '1990-05-15',
      };

      const { profileData, jamaahData } = sanitizeProfilePayload(input);

      assert.deepEqual(profileData, {
        full_name: 'Ahmad Fauzi',
        phone: '081234567890',
      });

      assert.deepEqual(jamaahData, {
        phone: '081234567890',
        address: 'Jl. Merpati No. 12, Surabaya',
        passport_number: 'A1234567',
        gender: 'Laki-laki',
        birth_date: '1990-05-15',
      });
    });

    it('1.2 Membuang secara mutlak field sensitif (role, status, package_id, profile_id, id, nik)', () => {
      const maliciousInput = {
        nama_lengkap: 'Hacker Jamaah',
        no_telepon: '081234567899',
        alamat: 'Jl. Rahasia',
        // Injeksi field berbahaya
        role: 'admin',
        status: 'Sudah Berangkat',
        package_id: 'b6f2c3e1-0000-0000-0000-000000000000',
        paket_id: 'b6f2c3e1-0000-0000-0000-000000000000',
        profile_id: 'victim-profile-uuid',
        id: 'victim-jamaah-uuid',
        nik: '3201999999999999',
      };

      const { profileData, jamaahData } = sanitizeProfilePayload(maliciousInput);

      // Verifikasi profileData bersih dari field sensitif
      assert.equal(profileData.role, undefined);
      assert.equal(profileData.id, undefined);
      assert.equal(profileData.profile_id, undefined);
      assert.equal(profileData.full_name, 'Hacker Jamaah');

      // Verifikasi jamaahData bersih dari field sensitif
      assert.equal(jamaahData.status, undefined);
      assert.equal(jamaahData.package_id, undefined);
      assert.equal(jamaahData.paket_id, undefined);
      assert.equal(jamaahData.profile_id, undefined);
      assert.equal(jamaahData.id, undefined);
      assert.equal(jamaahData.nik, undefined);
      assert.equal(jamaahData.role, undefined);
    });

    it('1.3 Menangani paspor kosong/null dengan mengonversi menjadi null', () => {
      const input = {
        nama_lengkap: 'Siti Aminah',
        no_telepon: '081299998888',
        nomor_paspor: '   ',
      };

      const { jamaahData } = sanitizeProfilePayload(input);
      assert.equal(jamaahData.passport_number, null);
    });
  });

  // ========================================================
  // 2. Uji Aturan Validasi Input pada updateMyProfile
  // ========================================================
  describe('2. Validasi Input updateMyProfile', () => {
    it('2.1 Menolak pembaruan jika nama lengkap kosong atau hanya spasi', async () => {
      await assert.rejects(
        () => jamaahService.updateMyProfile({ nama_lengkap: '   ', no_telepon: '081234567890' }),
        /Nama lengkap wajib diisi/i
      );
    });

    it('2.2 Menolak pembaruan jika nama lengkap kurang dari 2 karakter', async () => {
      await assert.rejects(
        () => jamaahService.updateMyProfile({ nama_lengkap: 'A', no_telepon: '081234567890' }),
        /Nama lengkap minimal 2 karakter/i
      );
    });

    it('2.3 Menolak pembaruan jika nomor telepon kosong', async () => {
      await assert.rejects(
        () => jamaahService.updateMyProfile({ nama_lengkap: 'Budi Utomo', no_telepon: '' }),
        /Nomor telepon \/ WhatsApp wajib diisi/i
      );
    });

    it('2.4 Menolak pembaruan jika nomor telepon tidak valid (< 9 digit angka)', async () => {
      await assert.rejects(
        () => jamaahService.updateMyProfile({ nama_lengkap: 'Budi Utomo', no_telepon: '12345' }),
        /Format nomor telepon tidak valid/i
      );
    });

    it('2.5 Menolak pembaruan jika tanggal lahir berada di masa depan', async () => {
      const futureDate = '2099-12-31';
      await assert.rejects(
        () => jamaahService.updateMyProfile({
          nama_lengkap: 'Budi Utomo',
          no_telepon: '081234567890',
          tanggal_lahir: futureDate,
        }),
        /Tanggal lahir tidak boleh di masa depan/i
      );
    });

    it('2.6 Menolak pembaruan jika jenis kelamin bukan Laki-laki atau Perempuan', async () => {
      await assert.rejects(
        () => jamaahService.updateMyProfile({
          nama_lengkap: 'Budi Utomo',
          no_telepon: '081234567890',
          jenis_kelamin: 'InvalidGender',
        }),
        /Jenis kelamin harus dipilih antara "Laki-laki" atau "Perempuan"/i
      );
    });
  });

  // ========================================================
  // 3. Uji Pembaruan Profil Mandiri pada Mode Demo
  // ========================================================
  describe('3. Eksekusi updateMyProfile pada Akun Demo', () => {
    it('3.1 Berhasil memperbarui data profil akun demo dengan data sah', async () => {
      const payload = {
        profile_id: 'demo-jamaah-id-456',
        nama_lengkap: 'H. Muhammad Fauzan Al-Banjari',
        no_telepon: '081298765432',
        alamat: 'Jl. Flamboyan Baru No. 99, Bandung',
        nomor_paspor: 'C7654321',
        jenis_kelamin: 'Laki-laki',
        tanggal_lahir: '1986-08-20',
      };

      const res = await jamaahService.updateMyProfile(payload);
      assert.equal(res.success, true);
      assert.match(res.message, /Profil berhasil diperbarui/i);

      // Verifikasi data demo ter-update
      const updated = await jamaahService.getMyJamaah('demo-jamaah-id-456');
      assert.equal(updated.nama_lengkap, 'H. Muhammad Fauzan Al-Banjari');
      assert.equal(updated.no_telepon, '081298765432');
      assert.equal(updated.alamat, 'Jl. Flamboyan Baru No. 99, Bandung');
      assert.equal(updated.nomor_paspor, 'C7654321');
      assert.equal(updated.tanggal_lahir, '1986-08-20');
      // Pastikan status dan NIK demo tetap utuh
      assert.equal(updated.nik, '3201123456780001');
      assert.equal(updated.status, 'Dokumen Diproses');
    });
  });
});
