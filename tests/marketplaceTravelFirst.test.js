import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  filterPublicTravels,
  packagesForTravel
} from '../src/services/marketplaceDirectory.js';

const TRAVEL_A = {
  id: 'travel-a',
  slug: 'travel-a',
  name: 'Travel Amanah',
  description: 'Umrah dan haji khusus',
  address: 'Jakarta',
  ppiu_number: 'PPIU-001',
  pihk_number: null
};
const TRAVEL_B = {
  id: 'travel-b',
  slug: 'travel-b',
  name: 'Travel Barokah',
  description: 'Haji khusus',
  address: 'Surabaya',
  ppiu_number: null,
  pihk_number: 'PIHK-002'
};

describe('SAFAR Marketplace Travel-First', () => {
  it('1. Mencari Travel berdasarkan nama, alamat, dan nomor izin', () => {
    assert.equal(filterPublicTravels([TRAVEL_A, TRAVEL_B], 'amanah').length, 1);
    assert.equal(filterPublicTravels([TRAVEL_A, TRAVEL_B], 'surabaya')[0].id, 'travel-b');
    assert.equal(filterPublicTravels([TRAVEL_A, TRAVEL_B], 'pihk-002')[0].id, 'travel-b');
    assert.equal(filterPublicTravels([TRAVEL_A, TRAVEL_B], '   ').length, 2);
  });

  it('2. Hanya menampilkan paket milik Travel yang dipilih', () => {
    const packages = [
      { id: 'pkg-1', travel_id: 'travel-a' },
      { id: 'pkg-2', travel_id: 'travel-b' },
      { id: 'pkg-3', travel_id: 'travel-a' }
    ];
    assert.deepEqual(packagesForTravel(packages, 'travel-a').map(p => p.id), ['pkg-1', 'pkg-3']);
    assert.deepEqual(packagesForTravel(packages, null), []);
  });

  it('3. Marketplace jamaah menampilkan Travel lebih dulu, lalu paket di halaman Travel', () => {
    const marketplace = fs.readFileSync(
      path.resolve(process.cwd(), 'src/pages/jamaah/Marketplace.jsx'),
      'utf8'
    );
    const storefront = fs.readFileSync(
      path.resolve(process.cwd(), 'src/pages/jamaah/TravelStorefront.jsx'),
      'utf8'
    );

    assert.match(marketplace, /getPublicTravels\(\)/);
    assert.match(marketplace, /\/jamaah\/marketplace\/travel\//);
    assert.doesNotMatch(marketplace, /getPublicPackages\(\)/);
    assert.match(storefront, /getPublicPackages\(\)/);
    assert.match(storefront, /packagesForTravel/);
    assert.match(storefront, /\/jamaah\/marketplace\/paket\//);
  });

  it('4. Rute direktori Travel dan halaman paket Travel tersedia', () => {
    const appSource = fs.readFileSync(path.resolve(process.cwd(), 'src/App.jsx'), 'utf8');
    assert.match(appSource, /marketplace\/travel\/:slug/);
    assert.match(appSource, /JamaahTravelStorefront/);
    assert.match(appSource, /travel\/:id\/jamaah/);
    assert.match(appSource, /PlatformTravelJamaah/);
  });
});
