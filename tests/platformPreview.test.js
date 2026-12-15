import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  isPreviewModeEnabled,
  createPlatformPreviewService
} from '../src/preview/platformPreviewMock.js';

describe('SAFAR Platform Admin Preview Mode (Tahap D3.1)', () => {
  it('1 & 2. Preview Mode hanya aktif pada development (DEV=true) dan ditolak pada production (DEV=false)', () => {
    assert.equal(isPreviewModeEnabled(true), true);
    assert.equal(isPreviewModeEnabled(false), false);
    assert.equal(isPreviewModeEnabled(undefined), false);
  });

  it('3. Mock data mencakup 5 status Travel dan tidak menyentuh Supabase', async () => {
    const svc = createPlatformPreviewService();
    const all = await svc.getTravels();
    const statuses = new Set(all.map(t => t.verification_status));
    assert.equal(statuses.has('draft'), true);
    assert.equal(statuses.has('pending'), true);
    assert.equal(statuses.has('verified'), true);
    assert.equal(statuses.has('rejected'), true);
    assert.equal(statuses.has('suspended'), true);

    const stats = await svc.getPlatformStats();
    assert.equal(stats.totalTravels, 5);
    assert.equal(stats.pendingTravels, 1);
  });

  it('4. Approve, reject, dan suspend hanya memperbarui mock data lokal', async () => {
    const svc = createPlatformPreviewService();
    const pendingList = await svc.getTravels({ status: 'pending' });
    const pendingId = pendingList[0].id;

    const approved = await svc.approveTravel(pendingId);
    assert.equal(approved.verification_status, 'verified');

    const suspended = await svc.suspendTravel(pendingId, 'Penangguhan simulasi');
    assert.equal(suspended.verification_status, 'suspended');
    await assert.rejects(() => svc.suspendTravel(pendingId, ' '), /Alasan penangguhan wajib diisi/);

    // Instance baru tetap bersih (tidak ada persistensi ke Supabase)
    const freshSvc = createPlatformPreviewService();
    const freshRow = await freshSvc.getTravelById(pendingId);
    assert.equal(freshRow.verification_status, 'pending');

    await assert.rejects(() => freshSvc.rejectTravel(pendingId, ' '), /Alasan penolakan wajib diisi/);
    const rejected = await freshSvc.rejectTravel(pendingId, 'Dokumen buram');
    assert.equal(rejected.verification_status, 'rejected');
    assert.equal(rejected.rejection_reason, 'Dokumen buram');
  });

  it('5. Route produksi /platform/* tetap menggunakan ProtectedRoute allowedRoles platform_admin', () => {
    const appSource = fs.readFileSync(path.resolve(process.cwd(), 'src/App.jsx'), 'utf8');
    assert.match(appSource, /import\.meta\.env\.DEV && previewPlatformService/);
    assert.match(appSource, /path="\/platform"[\s\S]*allowedRoles=\{\['platform_admin'\]\}/);
  });

  it('6. Service produksi platformService.js tidak bergantung pada platformPreviewMock', () => {
    const prodServiceSource = fs.readFileSync(path.resolve(process.cwd(), 'src/services/platformService.js'), 'utf8');
    assert.equal(prodServiceSource.includes('platformPreviewMock'), false);
    assert.equal(prodServiceSource.includes('preview-platform-admin'), false);
  });

  it('7. Preview DEV menyediakan data paket dan pengguna, dengan perubahan publikasi lokal saja', async () => {
    const svc = createPlatformPreviewService();
    const published = await svc.getAllPackages({ isPublished: true });
    assert.equal(published.length, 1);
    await svc.updatePackagePublication(published[0].id, false);
    assert.equal((await svc.getAllPackages({ isPublished: true })).length, 0);
    assert.equal((await createPlatformPreviewService().getAllPackages({ isPublished: true })).length, 1);
    assert.equal((await svc.getUsers({ role: 'travel' })).length, 2);
  });

  it('8. Route paket dan pengguna tersedia pada portal produksi dan preview platform', () => {
    const appSource = fs.readFileSync(path.resolve(process.cwd(), 'src/App.jsx'), 'utf8');
    assert.match(appSource, /<Route path="paket" element=\{<PlatformPackageList \/>}/);
    assert.match(appSource, /<Route path="pengguna" element=\{<PlatformUserList \/>}/);
    assert.match(appSource, /path="paket"[\s\S]*PlatformPackageList service=\{previewPlatformService\}/);
    assert.match(appSource, /path="pengguna"[\s\S]*PlatformUserList service=\{previewPlatformService\}/);
  });
});
