import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  resolveNotificationTargetRoute,
  verifyNotifyAdminsAuthorizationContext,
  verifyReminderAuthorizationContext
} from '../src/services/notificationService.js';
import { packageService, sanitizePackageUpdatePayload } from '../src/services/packageService.js';
import { scheduleService, filterSchedulesByPackageIds } from '../src/services/scheduleService.js';
import {
  mlService,
  extractPredictionJamaahName,
  extractPredictionPackageId
} from '../src/services/mlService.js';

describe('SAFAR Service Layer Compatibility (Tahap B)', () => {
  it('resolveNotificationTargetRoute memetakan rute untuk 3 role SAFAR', () => {
    assert.equal(resolveNotificationTargetRoute({ type: 'general' }, 'platform_admin'), '/platform/dashboard');
    assert.equal(resolveNotificationTargetRoute({ type: 'admin_new_payment' }, 'travel'), '/travel/pembayaran/verifikasi');
    assert.equal(resolveNotificationTargetRoute({ type: 'admin_new_document' }, 'travel'), '/travel/dokumen');
    assert.equal(resolveNotificationTargetRoute({ type: 'payment_verified' }, 'jamaah'), '/jamaah/pembayaran');
    assert.equal(resolveNotificationTargetRoute({ type: 'document_rejected' }, 'jamaah'), '/jamaah/dokumen');
    assert.equal(resolveNotificationTargetRoute({ type: 'general' }, 'unknown'), null);
  });

  it('verifyNotifyAdminsAuthorizationContext & verifyReminderAuthorizationContext mendukung userRole travel dan platform_admin', () => {
    assert.equal(verifyNotifyAdminsAuthorizationContext({ role: 'authenticated', userRole: 'travel' }), true);
    assert.equal(verifyNotifyAdminsAuthorizationContext({ role: 'authenticated', userRole: 'platform_admin' }), true);
    assert.throws(() => verifyNotifyAdminsAuthorizationContext({ role: 'authenticated', userRole: 'jamaah' }));

    assert.equal(verifyReminderAuthorizationContext({ role: 'authenticated', userRole: 'travel' }), true);
    assert.equal(verifyReminderAuthorizationContext({ role: 'authenticated', userRole: 'platform_admin' }), true);
    assert.throws(() => verifyReminderAuthorizationContext({ role: 'authenticated', userRole: 'jamaah' }));
  });

  it('packageService menyediakan method RPC katalog publik SAFAR', () => {
    assert.equal(typeof packageService.getPublicTravels, 'function');
    assert.equal(typeof packageService.getPublicPackages, 'function');
    assert.equal(typeof packageService.getPublicPackageSchedules, 'function');
    assert.equal(typeof packageService.getPublicRegisteredCounts, 'function');
  });

  it('sanitizePackageUpdatePayload membuang travel_id, id, dan created_at dari input client', () => {
    const sanitized = sanitizePackageUpdatePayload({
      name: '  Umrah Plus  ',
      travel_id: 'travel-b-hack',
      id: 'pkg-hack',
      created_at: '2020-01-01',
      is_published: 1
    });

    assert.equal(sanitized.name, 'Umrah Plus');
    assert.equal(sanitized.is_published, true);
    assert.equal('travel_id' in sanitized, false);
    assert.equal('id' in sanitized, false);
    assert.equal('created_at' in sanitized, false);
  });

  it('mlService menyediakan getModelStatus dan getRiskPredictions', () => {
    assert.equal(typeof mlService.getModelStatus, 'function');
    assert.equal(typeof mlService.getRiskPredictions, 'function');
  });

  it('packageService.getAll & scheduleService.getAll mengembalikan [] saat requireTravelId aktif dan travelId null', async () => {
    const pkgs = await packageService.getAll({ travelId: null, requireTravelId: true });
    const schs = await scheduleService.getAll({ travelId: null, requireTravelId: true });
    assert.deepEqual(pkgs, []);
    assert.deepEqual(schs, []);
  });

  it('packageService.getAll & scheduleService.getAll tetap mendukung Demo Mode (demo-travel-1)', async () => {
    const pkgs = await packageService.getAll({ travelId: 'demo-travel-1', requireTravelId: true });
    const schs = await scheduleService.getAll({ travelId: 'demo-travel-1', requireTravelId: true });
    assert.equal(pkgs.length, 1);
    assert.equal(pkgs[0].id, 'demo-pkg-1');
    assert.equal(schs.length, 3);
  });

  it('filterSchedulesByPackageIds hanya menyisakan jadwal milik paket Travel aktif', () => {
    const filtered = filterSchedulesByPackageIds(
      [
        { id: 's1', package_id: 'pkg-a1' },
        { id: 's2', package_id: 'pkg-b1' },
        { id: 's3', package_id: 'pkg-a2' }
      ],
      ['pkg-a1', 'pkg-a2']
    );
    assert.deepEqual(filtered.map(s => s.id), ['s1', 's3']);
  });

  it('extractPredictionJamaahName & extractPredictionPackageId membaca relasi SAFAR dan menangani nilai null/kosong', () => {
    const safarPred = {
      id: 'pred-1',
      jamaah: {
        id: 'j-1',
        package_id: 'pkg-1',
        profile: { full_name: 'H. Ahmad Fauzi' }
      }
    };
    assert.equal(extractPredictionJamaahName(safarPred), 'H. Ahmad Fauzi');
    assert.equal(extractPredictionPackageId(safarPred), 'pkg-1');

    assert.equal(extractPredictionJamaahName(null), 'Jamaah');
    assert.equal(extractPredictionJamaahName({ jamaah: { profile: null } }), 'Jamaah');
    assert.equal(extractPredictionPackageId({ jamaah: null }), null);
  });
});
