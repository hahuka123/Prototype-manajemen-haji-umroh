import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  createVerifierService,
  validateVerifierUuid
} from '../src/services/verifierService.js';
import {
  decisionMeta,
  formatDate,
  licenseStatusMeta,
  travelStatusMeta,
  waitingLabel
} from '../src/pages/verifier/verifierUi.js';

const VALID_TRAVEL_ID = 'a1111111-1111-4111-8111-111111111111';
const VALID_LICENSE_ID = 'b3333333-3333-4333-8333-333333333333';

function buildMockClient({
  rpcData = {},
  rpcError = null,
  signedUrlResult = { data: { signedUrl: 'https://signed.example/legal.pdf' }, error: null }
} = {}) {
  const calls = {
    rpcs: [],
    buckets: [],
    signedUrlArgs: null
  };

  const client = {
    rpc: async (fnName, params) => {
      calls.rpcs.push({ fnName, params });
      if (rpcError) return { data: null, error: rpcError };
      const data = typeof rpcData === 'function' ? rpcData(fnName, params) : rpcData;
      return { data, error: null };
    },
    storage: {
      from: (bucket) => {
        calls.buckets.push(bucket);
        return {
          createSignedUrl: async (filePath, ttl) => {
            calls.signedUrlArgs = { filePath, ttl };
            return signedUrlResult;
          }
        };
      }
    }
  };

  return { client, calls };
}

describe('SAFAR Verifikator Kemenhaj/Kemenag Service', () => {
  it('1. Memvalidasi UUID Travel dan Izin', () => {
    assert.equal(validateVerifierUuid(VALID_TRAVEL_ID, 'ID Travel'), VALID_TRAVEL_ID);
    assert.throws(() => validateVerifierUuid('', 'ID Travel'), /tidak valid/);
    assert.throws(() => validateVerifierUuid('bukan-uuid', 'ID Izin'), /tidak valid/);
  });

  it('2. Antrean memanggil RPC get_verifier_queue tanpa parameter', async () => {
    const queue = [{ license_id: VALID_LICENSE_ID, travel_id: VALID_TRAVEL_ID, license_type: 'PPIU' }];
    const { client, calls } = buildMockClient({
      rpcData: (fnName) => (fnName === 'get_verifier_queue' ? queue : null)
    });
    const result = await createVerifierService(client).getQueue();
    assert.deepEqual(result, queue);
    assert.equal(calls.rpcs.length, 1);
    assert.equal(calls.rpcs[0].fnName, 'get_verifier_queue');
    assert.deepEqual(calls.rpcs[0].params, {});
  });

  it('3. Antrean mengembalikan array kosong bila respons tidak berbentuk array', async () => {
    const { client } = buildMockClient({ rpcData: { not: 'array' } });
    let result = await createVerifierService(client).getQueue();
    assert.deepEqual(result, []);
    const { client: nullClient } = buildMockClient({ rpcData: null });
    result = await createVerifierService(nullClient).getQueue();
    assert.deepEqual(result, []);
  });

  it('4. Riwayat memanggil RPC get_travel_verification_history dengan target_travel_id', async () => {
    const history = {
      travel: { id: VALID_TRAVEL_ID, name: 'Safar Travel Nusantara' },
      licenses: [],
      reviews: [],
      summary: {}
    };
    const { client, calls } = buildMockClient({ rpcData: history });
    const result = await createVerifierService(client).getTravelHistory(VALID_TRAVEL_ID);
    assert.deepEqual(result, history);
    assert.equal(calls.rpcs[0].fnName, 'get_travel_verification_history');
    assert.deepEqual(calls.rpcs[0].params, { target_travel_id: VALID_TRAVEL_ID });
    await assert.rejects(
      () => createVerifierService(client).getTravelHistory('invalid-id'),
      /ID Travel tidak valid/
    );
  });

  it('5. Riwayat menolak respons kosong dan meneruskan error RPC', async () => {
    const { client: emptyClient } = buildMockClient({ rpcData: null });
    await assert.rejects(
      () => createVerifierService(emptyClient).getTravelHistory(VALID_TRAVEL_ID),
      /Riwayat verifikasi Travel tidak tersedia/
    );

    const { client: errorClient } = buildMockClient({
      rpcError: { message: 'Akses ditolak: hanya verifikator' }
    });
    await assert.rejects(
      () => createVerifierService(errorClient).getTravelHistory(VALID_TRAVEL_ID),
      /Gagal memuat riwayat verifikasi Travel: Akses ditolak: hanya verifikator/
    );
  });

  it('6. Keputusan izin memvalidasi decision dan mewajibkan alasan penolakan', async () => {
    const { client } = buildMockClient({ rpcData: { decision: 'approved' } });
    const svc = createVerifierService(client);

    await assert.rejects(
      () => svc.reviewLicense(VALID_LICENSE_ID, 'pending', 'catatan'),
      /Keputusan verifikasi izin tidak valid/
    );
    await assert.rejects(
      () => svc.reviewLicense(VALID_LICENSE_ID, 'rejected', '   '),
      /Alasan penolakan izin wajib diisi/
    );
    await assert.rejects(
      () => svc.reviewLicense('bukan-uuid', 'approved', ''),
      /ID Izin tidak valid/
    );
  });

  it('7. Keputusan izin mengirim kontrak RPC review_travel_license yang benar', async () => {
    const { client, calls } = buildMockClient({
      rpcData: (fnName) => (fnName === 'review_travel_license' ? { decision: 'approved' } : null)
    });
    const svc = createVerifierService(client);

    await svc.reviewLicense(VALID_LICENSE_ID, 'approved', '  Dokumen lengkap  ');
    assert.equal(calls.rpcs[0].fnName, 'review_travel_license');
    assert.deepEqual(calls.rpcs[0].params, {
      target_license_id: VALID_LICENSE_ID,
      decision_value: 'approved',
      review_notes: 'Dokumen lengkap'
    });

    await svc.reviewLicense(VALID_LICENSE_ID, 'approved', '');
    assert.equal(calls.rpcs[1].params.review_notes, null);

    await svc.reviewLicense(VALID_LICENSE_ID, 'rejected', 'Masa berlaku tidak jelas');
    assert.deepEqual(calls.rpcs[2].params, {
      target_license_id: VALID_LICENSE_ID,
      decision_value: 'rejected',
      review_notes: 'Masa berlaku tidak jelas'
    });
  });

  it('8. Penangguhan travel mewajibkan alasan dan mengirim suspension_reason', async () => {
    const { client, calls } = buildMockClient({
      rpcData: { travel_id: VALID_TRAVEL_ID, verification_status: 'suspended' }
    });
    const svc = createVerifierService(client);

    await assert.rejects(
      () => svc.suspendTravel(VALID_TRAVEL_ID, '   '),
      /Alasan penangguhan wajib diisi/
    );

    await svc.suspendTravel(VALID_TRAVEL_ID, '  Izin dicabut Kemenag  ');
    assert.equal(calls.rpcs[0].fnName, 'suspend_travel');
    assert.deepEqual(calls.rpcs[0].params, {
      target_travel_id: VALID_TRAVEL_ID,
      suspension_reason: 'Izin dicabut Kemenag'
    });
  });

  it('9. Signed URL dokumen izin memakai bucket privat travel-assets dan validasi path', async () => {
    const { client, calls } = buildMockClient();
    const svc = createVerifierService(client);
    const docPath = `${VALID_TRAVEL_ID}/licenses/ppiu-renewal-2027.pdf`;

    const url = await svc.getLicenseDocumentUrl(docPath, VALID_TRAVEL_ID);
    assert.equal(url, 'https://signed.example/legal.pdf');
    assert.deepEqual(calls.buckets, ['travel-assets']);
    assert.deepEqual(calls.signedUrlArgs, { filePath: docPath, ttl: 300 });

    await assert.rejects(() => svc.getLicenseDocumentUrl('', VALID_TRAVEL_ID), /Dokumen izin tidak tersedia/);
    await assert.rejects(() => svc.getLicenseDocumentUrl('../secret.pdf', VALID_TRAVEL_ID), /Path dokumen izin tidak diizinkan/);
    await assert.rejects(() => svc.getLicenseDocumentUrl('https://evil.example/a.pdf', VALID_TRAVEL_ID), /Path dokumen izin tidak diizinkan/);
    await assert.rejects(
      () => svc.getLicenseDocumentUrl('11111111-1111-4111-8111-111111111111/licenses/a.pdf', VALID_TRAVEL_ID),
      /tidak sesuai dengan Travel terkait/
    );
  });

  it('10. Signed URL meneruskan error storage dengan konteks jelas', async () => {
    const { client } = buildMockClient({
      signedUrlResult: { data: null, error: { message: 'Object not found' } }
    });
    await assert.rejects(
      () => createVerifierService(client).getLicenseDocumentUrl(
        `${VALID_TRAVEL_ID}/licenses/a.pdf`,
        VALID_TRAVEL_ID
      ),
      /Gagal membuka dokumen izin: Object not found/
    );
  });

  it('11. Error RPC diteruskan dengan konteks masing-masing aksi', async () => {
    const { client } = buildMockClient({ rpcError: { message: 'Akses ditolak' } });
    const svc = createVerifierService(client);
    await assert.rejects(() => svc.getQueue(), /Gagal memuat antrean izin Travel: Akses ditolak/);
    await assert.rejects(
      () => svc.reviewLicense(VALID_LICENSE_ID, 'approved', ''),
      /Gagal menyimpan keputusan verifikasi izin: Akses ditolak/
    );
    await assert.rejects(
      () => svc.suspendTravel(VALID_TRAVEL_ID, 'Alasan'),
      /Gagal menangguhkan Travel: Akses ditolak/
    );
  });

  it('12. Label UI verifier konsisten untuk status izin, keputusan, dan travel', () => {
    assert.equal(licenseStatusMeta('pending').label, 'Menunggu Verifikasi');
    assert.equal(licenseStatusMeta('verified').label, 'Terverifikasi');
    assert.equal(licenseStatusMeta('unknown').label, 'unknown');
    assert.equal(decisionMeta('approved').label, 'Disetujui');
    assert.equal(decisionMeta('rejected').label, 'Ditolak');
    assert.equal(decisionMeta('suspended').label, 'Ditangguhkan');
    assert.equal(travelStatusMeta('verified').label, 'Terverifikasi');
    assert.equal(waitingLabel(0), 'Hari ini');
    assert.equal(waitingLabel(3), '3 hari');
    assert.equal(formatDate(null), '-');
    assert.equal(formatDate('bukan-tanggal'), '-');
  });
});

describe('SAFAR Verifikator UI, Route & Migration Guardrails', () => {
  it('13. Role kemenhaj_verifier masuk VALID_ROLES dan rute /verifier dilindungi', () => {
    const resolverSource = fs.readFileSync(path.resolve(process.cwd(), 'src/hooks/authProfileResolver.js'), 'utf8');
    const appSource = fs.readFileSync(path.resolve(process.cwd(), 'src/App.jsx'), 'utf8');
    const guardSource = fs.readFileSync(path.resolve(process.cwd(), 'src/components/ProtectedRoute.jsx'), 'utf8');
    const sidebarSource = fs.readFileSync(path.resolve(process.cwd(), 'src/components/Sidebar.jsx'), 'utf8');
    const loginSource = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/Login.jsx'), 'utf8');
    const layoutSource = fs.readFileSync(path.resolve(process.cwd(), 'src/components/Layout.jsx'), 'utf8');

    assert.match(resolverSource, /VALID_ROLES = \['platform_admin', 'travel', 'jamaah', 'kemenhaj_verifier'\]/);
    assert.match(appSource, /path="\/verifier"[\s\S]*?allowedRoles=\{\['kemenhaj_verifier'\]\}/);
    assert.match(appSource, /path="dashboard" element=\{<VerifierDashboard \/>\}/);
    assert.match(appSource, /path="antrean" element=\{<VerifierQueue \/>\}/);
    assert.match(appSource, /path="travel\/:id" element=\{<VerifierTravelDetail \/>\}/);
    assert.ok(appSource.indexOf('path="/verifier"') < appSource.indexOf('path="dashboard" element={<VerifierDashboard'));
    assert.match(guardSource, /role === 'kemenhaj_verifier'[\s\S]*?\/verifier\/dashboard/);
    assert.match(sidebarSource, /to="\/verifier\/antrean"/);
    assert.match(loginSource, /userRole === 'kemenhaj_verifier'[\s\S]*?\/verifier\/dashboard/);
    assert.match(layoutSource, /role === 'kemenhaj_verifier'[\s\S]*?'verifier'/);
  });

  it('14. Halaman verifikator hanya memakai RPC/legal data, tanpa akses tabel PII/order/pembayaran', () => {
    const serviceSource = fs.readFileSync(path.resolve(process.cwd(), 'src/services/verifierService.js'), 'utf8');
    const dashboardSource = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/verifier/Dashboard.jsx'), 'utf8');
    const queueSource = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/verifier/Queue.jsx'), 'utf8');
    const detailSource = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/verifier/TravelDetail.jsx'), 'utf8');
    const combined = [serviceSource, dashboardSource, queueSource, detailSource].join('\n');

    for (const table of ['orders', 'order_travelers', 'order_payments', 'traveler_documents', 'jamaah', 'payments', 'travel_bank_accounts']) {
      assert.doesNotMatch(combined, new RegExp(`from\\(['"]${table}['"]\\)`));
    }
    assert.match(serviceSource, /get_verifier_queue/);
    assert.match(serviceSource, /get_travel_verification_history/);
    assert.match(serviceSource, /review_travel_license/);
    assert.match(serviceSource, /suspend_travel/);
    assert.match(queueSource, /reviewLicense/);
    assert.match(detailSource, /suspendTravel/);
  });

  it('15. Travel dapat mengajukan izin PPIU/PIHK lewat ProfilVerifikasi', () => {
    const travelServiceSource = fs.readFileSync(path.resolve(process.cwd(), 'src/services/travelService.js'), 'utf8');
    const profileSource = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/travel/ProfilVerifikasi.jsx'), 'utf8');

    assert.match(travelServiceSource, /async getMyLicenses\(\)/);
    assert.match(travelServiceSource, /async submitLicense\(/);
    assert.match(travelServiceSource, /from\('travel_licenses'\)/);
    assert.match(travelServiceSource, /status: 'pending'/);
    assert.match(travelServiceSource, /async deleteLicense\(/);
    assert.match(profileSource, /Izin PPIU & PIHK \(Verifikasi Kemenhaj\/Kemenag\)/);
    assert.match(profileSource, /handleSubmitLicense/);
    assert.match(profileSource, /Ajukan Izin untuk Diverifikasi/);
    assert.doesNotMatch(profileSource, /ke Platform Admin/);
  });

  it('16. Migrasi perbaikan policy storage merujuk objects.name untuk folder travel/order', () => {
    const migrationPath = path.resolve(
      process.cwd(),
      'supabase/migrations/20261216090000_fix_travel_storage_policy_paths.sql'
    );
    assert.equal(fs.existsSync(migrationPath), true);
    const sql = fs.readFileSync(migrationPath, 'utf8');

    for (const policy of [
      'SAFAR verifikator baca travel-assets',
      'SAFAR travel kelola travel-assets',
      'Travel kelola storage travel-assets miliknya',
      'Travel kelola storage travel-logos miliknya',
      'SAFAR travel kelola package-images',
      'SAFAR travel akses order-documents',
      'SAFAR travel akses payment-proofs order'
    ]) {
      assert.ok(sql.includes(`"${policy}"`), `Policy ${policy} harus dibuat ulang`);
    }
    assert.ok(sql.includes("split_part(objects.name, '/', 1)"));
    assert.doesNotMatch(sql, /split_part\(t\.name/);
  });

  it('17. Seed verifikator mendokumentasikan akun demo dan pengajuan pending', () => {
    const seedPath = path.resolve(process.cwd(), 'supabase/seed_demo_verifier.sql');
    assert.equal(fs.existsSync(seedPath), true);
    const sql = fs.readFileSync(seedPath, 'utf8');
    assert.match(sql, /verifikator@safar\.id/);
    assert.match(sql, /kemenhaj_verifier/);
    assert.match(sql, /'PPIU'/);
    assert.match(sql, /'PIHK'/);
    assert.match(sql, /'pending'/);
  });
});
