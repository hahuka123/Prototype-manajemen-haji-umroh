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

    const suspended = await svc.suspendTravel(pendingId);
    assert.equal(suspended.verification_status, 'suspended');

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
});
