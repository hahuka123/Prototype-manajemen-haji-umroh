import { validateTravelStatusTransition } from '../services/platformService.js';

export function isPreviewModeEnabled(isDev = (typeof import.meta !== 'undefined' && Boolean(import.meta.env?.DEV))) {
  return Boolean(isDev);
}

const SIMULATED_LOGO_SVG =
  'data:image/svg+xml;utf8,' +
  encodeURIComponent(
    '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 96 96">' +
    '<rect width="96" height="96" rx="16" fill="#064e3b"/>' +
    '<text x="48" y="58" font-size="34" text-anchor="middle" fill="#a7f3d0" font-family="sans-serif">SF</text>' +
    '</svg>'
  );

const SIMULATED_LEGAL_DOC_URL =
  'data:text/html;charset=utf-8,' +
  encodeURIComponent(
    '<html><body style="font-family:sans-serif;padding:32px;background:#f8fafc;">' +
    '<h2>Dokumen Legalitas Simulasi (Preview Mode)</h2>' +
    '<p>Ini adalah dokumen simulasi lokal untuk pengujian UI Platform Admin SAFAR. Tidak berasal dari Supabase Storage.</p>' +
    '</body></html>'
  );

export function createInitialPreviewTravels() {
  return [
    {
      id: '10000000-0000-4000-8000-000000000001',
      owner_profile_id: '20000000-0000-4000-8000-000000000001',
      name: 'PT Cahaya Haramain Simulasi',
      slug: 'cahaya-haramain-simulasi',
      ppiu_number: 'U.101 Tahun 2026',
      pihk_number: 'HK.201 Tahun 2026',
      description: 'Biro perjalanan simulasi berstatus pending untuk uji alur persetujuan dan penolakan.',
      address: 'Jl. Simulasi Raya No. 12, Jakarta Selatan',
      phone: '081100000001',
      email: 'simulasi1@safar-preview.local',
      logo_path: null,
      logo_url: SIMULATED_LOGO_SVG,
      legal_doc_path: '10000000-0000-4000-8000-000000000001/legal_simulasi.pdf',
      verification_status: 'pending',
      rejection_reason: null,
      verified_by: null,
      verified_at: null,
      created_at: '2026-12-01T08:00:00Z',
      owner: { id: '20000000-0000-4000-8000-000000000001', full_name: 'Ahmad Simulasi', phone: '081100000001', role: 'travel' }
    },
    {
      id: '10000000-0000-4000-8000-000000000002',
      owner_profile_id: '20000000-0000-4000-8000-000000000002',
      name: 'PT Nurul Madinah Tour (Preview)',
      slug: 'nurul-madinah-preview',
      ppiu_number: 'U.102 Tahun 2025',
      pihk_number: null,
      description: 'Biro perjalanan simulasi yang telah terverifikasi resmi.',
      address: 'Jl. Contoh Barat No. 45, Bandung',
      phone: '081100000002',
      email: 'simulasi2@safar-preview.local',
      logo_path: null,
      logo_url: SIMULATED_LOGO_SVG,
      legal_doc_path: '10000000-0000-4000-8000-000000000002/legal_simulasi.pdf',
      verification_status: 'verified',
      rejection_reason: null,
      verified_by: 'preview-platform-admin',
      verified_at: '2026-11-20T10:30:00Z',
      created_at: '2026-11-15T09:00:00Z',
      owner: { id: '20000000-0000-4000-8000-000000000002', full_name: 'Siti Simulasi', phone: '081100000002', role: 'travel' }
    },
    {
      id: '10000000-0000-4000-8000-000000000003',
      owner_profile_id: '20000000-0000-4000-8000-000000000003',
      name: 'PT Al-Fajr Wisata (Preview)',
      slug: 'al-fajr-preview',
      ppiu_number: 'U.103 Tahun 2026',
      pihk_number: null,
      description: 'Biro perjalanan simulasi berstatus draft (belum diajukan).',
      address: 'Jl. Merpati No. 8, Surabaya',
      phone: '081100000003',
      email: 'simulasi3@safar-preview.local',
      logo_path: null,
      logo_url: SIMULATED_LOGO_SVG,
      legal_doc_path: null,
      verification_status: 'draft',
      rejection_reason: null,
      verified_by: null,
      verified_at: null,
      created_at: '2026-12-03T11:00:00Z',
      owner: { id: '20000000-0000-4000-8000-000000000003', full_name: 'Budi Simulasi', phone: '081100000003', role: 'travel' }
    },
    {
      id: '10000000-0000-4000-8000-000000000004',
      owner_profile_id: '20000000-0000-4000-8000-000000000004',
      name: 'PT Barokah Travelindo (Preview)',
      slug: 'barokah-travelindo-preview',
      ppiu_number: 'U.104 Tahun 2024',
      pihk_number: null,
      description: 'Biro perjalanan simulasi berstatus ditolak karena dokumen kurang jelas.',
      address: 'Jl. Kenanga No. 21, Yogyakarta',
      phone: '081100000004',
      email: 'simulasi4@safar-preview.local',
      logo_path: null,
      logo_url: SIMULATED_LOGO_SVG,
      legal_doc_path: '10000000-0000-4000-8000-000000000004/legal_simulasi.pdf',
      verification_status: 'rejected',
      rejection_reason: 'Scan SK PPIU terpotong pada bagian nomor pengesahan.',
      verified_by: null,
      verified_at: null,
      created_at: '2026-11-28T14:00:00Z',
      owner: { id: '20000000-0000-4000-8000-000000000004', full_name: 'Dewi Simulasi', phone: '081100000004', role: 'travel' }
    },
    {
      id: '10000000-0000-4000-8000-000000000005',
      owner_profile_id: '20000000-0000-4000-8000-000000000005',
      name: 'PT Zamzam Express (Preview)',
      slug: 'zamzam-express-preview',
      ppiu_number: 'U.105 Tahun 2024',
      pihk_number: 'HK.205 Tahun 2024',
      description: 'Biro perjalanan simulasi yang sedang ditangguhkan.',
      address: 'Jl. Diponegoro No. 99, Semarang',
      phone: '081100000005',
      email: 'simulasi5@safar-preview.local',
      logo_path: null,
      logo_url: SIMULATED_LOGO_SVG,
      legal_doc_path: '10000000-0000-4000-8000-000000000005/legal_simulasi.pdf',
      verification_status: 'suspended',
      rejection_reason: null,
      verified_by: 'preview-platform-admin',
      verified_at: '2026-10-10T09:00:00Z',
      created_at: '2026-10-01T08:00:00Z',
      owner: { id: '20000000-0000-4000-8000-000000000005', full_name: 'Hendra Simulasi', phone: '081100000005', role: 'travel' }
    }
  ];
}

export function createPlatformPreviewService() {
  let mockTravels = createInitialPreviewTravels();
  let mockPackages = [
    {
      id: '30000000-0000-4000-8000-000000000001',
      travel_id: '10000000-0000-4000-8000-000000000002',
      name: 'Umrah Reguler 12 Hari (Preview)',
      type: 'Umrah Reguler',
      price: 32500000,
      departure_date: '2027-02-10',
      return_date: '2027-02-22',
      duration: 12,
      quota: 40,
      is_published: true,
      travel: { id: '10000000-0000-4000-8000-000000000002', name: 'PT Nurul Madinah Tour (Preview)', slug: 'nurul-madinah-preview', verification_status: 'verified' }
    },
    {
      id: '30000000-0000-4000-8000-000000000002',
      travel_id: '10000000-0000-4000-8000-000000000001',
      name: 'Haji Khusus (Preview)',
      type: 'Haji Plus',
      price: 185000000,
      departure_date: '2027-06-05',
      return_date: '2027-06-25',
      duration: 20,
      quota: 24,
      is_published: false,
      travel: { id: '10000000-0000-4000-8000-000000000001', name: 'PT Cahaya Haramain Simulasi', slug: 'cahaya-haramain-simulasi', verification_status: 'pending' }
    }
  ];
  const mockUsers = [
    { id: '20000000-0000-4000-8000-000000000001', full_name: 'Ahmad Simulasi', role: 'travel', phone: '081100000001', created_at: '2026-11-18T08:00:00Z' },
    { id: '20000000-0000-4000-8000-000000000002', full_name: 'Siti Simulasi', role: 'travel', phone: '081100000002', created_at: '2026-11-20T08:00:00Z' },
    { id: '20000000-0000-4000-8000-000000000003', full_name: 'Budi Simulasi', role: 'jamaah', phone: '081100000003', created_at: '2026-11-22T08:00:00Z' },
    { id: '20000000-0000-4000-8000-000000000004', full_name: 'Dewi Simulasi', role: 'platform_admin', phone: '081100000004', created_at: '2026-11-25T08:00:00Z' }
  ];
  const mockJamaah = [
    {
      jamaah_id: '40000000-0000-4000-8000-000000000001',
      travel_id: '10000000-0000-4000-8000-000000000002',
      full_name: 'Budi Simulasi',
      package_name: 'Umrah Reguler 12 Hari (Preview)',
      jamaah_status: 'Pendaftaran',
      registered_at: '2026-12-05T09:00:00Z'
    },
    {
      jamaah_id: '40000000-0000-4000-8000-000000000002',
      travel_id: '10000000-0000-4000-8000-000000000002',
      full_name: 'Rina Simulasi',
      package_name: 'Umrah Reguler 12 Hari (Preview)',
      jamaah_status: 'Perlu Perbaikan',
      registered_at: '2026-12-07T10:30:00Z'
    }
  ];

  function withCounts(travel) {
    return {
      ...travel,
      jamaah_count: mockJamaah.filter(row => row.travel_id === travel.id).length,
      package_count: mockPackages.filter(pkg => pkg.travel_id === travel.id).length
    };
  }

  return {
    async getPlatformStats() {
      return {
        totalTravels: mockTravels.length,
        pendingTravels: mockTravels.filter(t => t.verification_status === 'pending').length,
        verifiedTravels: mockTravels.filter(t => t.verification_status === 'verified').length,
        rejectedTravels: mockTravels.filter(t => t.verification_status === 'rejected').length,
        suspendedTravels: mockTravels.filter(t => t.verification_status === 'suspended').length,
        draftTravels: mockTravels.filter(t => t.verification_status === 'draft').length,
        totalUsers: mockUsers.length,
        totalJamaah: mockJamaah.length,
        totalPackages: mockPackages.length
      };
    },

    async getTravels(filters = {}) {
      if (filters?.status && filters.status !== 'all') {
        return mockTravels
          .filter(t => t.verification_status === filters.status)
          .map(t => withCounts(t));
      }
      return mockTravels.map(t => withCounts(t));
    },

    async getAllPackages(filters = {}) {
      let rows = mockPackages;
      if (filters?.isPublished !== undefined && filters.isPublished !== 'all') {
        rows = rows.filter(item => item.is_published === Boolean(filters.isPublished));
      }
      return rows.map(item => ({ ...item, travel: item.travel ? { ...item.travel } : null }));
    },

    async updatePackagePublication(packageId, isPublished) {
      const idx = mockPackages.findIndex(item => item.id === packageId);
      if (idx < 0) throw new Error('Data paket simulasi tidak ditemukan.');
      if (typeof isPublished !== 'boolean') throw new Error('Status publikasi paket harus berupa boolean.');
      mockPackages[idx] = { ...mockPackages[idx], is_published: isPublished };
      return { ...mockPackages[idx], travel: { ...mockPackages[idx].travel } };
    },

    async getUsers(filters = {}) {
      const rows = filters?.role && filters.role !== 'all'
        ? mockUsers.filter(user => user.role === filters.role)
        : mockUsers;
      return rows.map(user => ({ ...user }));
    },

    async getTravelById(travelId) {
      const found = mockTravels.find(t => t.id === travelId);
      return found ? withCounts(found) : null;
    },

    async getTravelJamaah(travelId) {
      return mockJamaah
        .filter(row => row.travel_id === travelId)
        .map(row => ({ ...row }));
    },

    async getLegalDocumentUrl() {
      return SIMULATED_LEGAL_DOC_URL;
    },

    async approveTravel(travelId) {
      const idx = mockTravels.findIndex(t => t.id === travelId);
      if (idx < 0) throw new Error('Data Travel simulasi tidak ditemukan.');
      validateTravelStatusTransition(mockTravels[idx].verification_status, 'verified');

      mockTravels[idx] = {
        ...mockTravels[idx],
        verification_status: 'verified',
        verified_by: 'preview-platform-admin',
        verified_at: new Date().toISOString(),
        rejection_reason: null
      };
      return { ...mockTravels[idx] };
    },

    async rejectTravel(travelId, reason) {
      const cleanReason = typeof reason === 'string' ? reason.trim() : '';
      if (!cleanReason) throw new Error('Alasan penolakan wajib diisi.');

      const idx = mockTravels.findIndex(t => t.id === travelId);
      if (idx < 0) throw new Error('Data Travel simulasi tidak ditemukan.');
      validateTravelStatusTransition(mockTravels[idx].verification_status, 'rejected');

      mockTravels[idx] = {
        ...mockTravels[idx],
        verification_status: 'rejected',
        rejection_reason: cleanReason,
        verified_by: null,
        verified_at: null
      };
      return { ...mockTravels[idx] };
    },

    async suspendTravel(travelId, reason) {
      const cleanReason = typeof reason === 'string' ? reason.trim() : '';
      if (!cleanReason) throw new Error('Alasan penangguhan wajib diisi.');

      const idx = mockTravels.findIndex(t => t.id === travelId);
      if (idx < 0) throw new Error('Data Travel simulasi tidak ditemukan.');
      validateTravelStatusTransition(mockTravels[idx].verification_status, 'suspended');

      mockTravels[idx] = {
        ...mockTravels[idx],
        verification_status: 'suspended',
        rejection_reason: cleanReason
      };
      return { ...mockTravels[idx] };
    }
  };
}
