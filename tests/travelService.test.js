import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  sanitizeTravelProfilePayload,
  validateTravelFile
} from '../src/services/travelService.js';

describe('SAFAR Travel Service (Tahap C2)', () => {
  it('sanitizeTravelProfilePayload membuang kolom terproteksi dan menormalkan field sah', () => {
    const clean = sanitizeTravelProfilePayload({
      id: 'hacked-id',
      owner_profile_id: 'hacked-owner',
      verification_status: 'verified',
      verified_by: 'hacked-admin',
      verified_at: '2026-01-01T00:00:00Z',
      rejection_reason: 'hacked-reason',
      logo_path: 'hacked/logo.png',
      legal_doc_path: 'hacked/legal.pdf',
      name: '  PT Safar Amanah  ',
      slug: ' PT Safar Amanah!! ',
      email: ' ADMIN@SAFAR.ID ',
      phone: ' 08123456789 '
    });

    assert.equal(clean.name, 'PT Safar Amanah');
    assert.equal(clean.slug, 'pt-safar-amanah');
    assert.equal(clean.email, 'admin@safar.id');
    assert.equal(clean.phone, '08123456789');

    for (const key of [
      'id',
      'owner_profile_id',
      'verification_status',
      'verified_by',
      'verified_at',
      'rejection_reason',
      'logo_path',
      'legal_doc_path'
    ]) {
      assert.equal(key in clean, false);
    }
  });

  it('validateTravelFile memvalidasi tipe dan ukuran file logo dan legalitas sesuai migration', () => {
    assert.equal(validateTravelFile({ type: 'image/png', size: 1024 * 1024 }, 'logo'), true);
    assert.throws(() => validateTravelFile({ type: 'application/pdf', size: 1024 }, 'logo'));
    assert.throws(() => validateTravelFile({ type: 'image/png', size: 3 * 1024 * 1024 }, 'logo'));

    assert.equal(validateTravelFile({ type: 'application/pdf', size: 2 * 1024 * 1024 }, 'legal'), true);
    assert.throws(() => validateTravelFile({ type: 'image/webp', size: 1024 }, 'legal'));
    assert.throws(() => validateTravelFile({ type: 'application/pdf', size: 6 * 1024 * 1024 }, 'legal'));
  });
});
