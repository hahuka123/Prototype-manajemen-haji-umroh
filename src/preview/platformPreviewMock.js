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

  return {
    async getPlatformStats() {
      return {
        totalTravels: mockTravels.length,
        pendingTravels: mockTravels.filter(t => t.verification_status === 'pending').length,
        verifiedTravels: mockTravels.filter(t => t.verification_status === 'verified').length,
        rejectedTravels: mockTravels.filter(t => t.verification_status === 'rejected').length,
        suspendedTravels: mockTravels.filter(t => t.verification_status === 'suspended').length,
        draftTravels: mockTravels.filter(t => t.verification_status === 'draft').length,
        totalUsers: 18,
        totalPackages: 9
      };
    },

    async getTravels(filters = {}) {
      if (filters?.status && filters.status !== 'all') {
        return mockTravels.filter(t => t.verification_status === filters.status).map(t => ({ ...t }));
      }
      return mockTravels.map(t => ({ ...t }));
    },

    async getTravelById(travelId) {
      const found = mockTravels.find(t => t.id === travelId);
      return found ? { ...found } : null;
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

    async suspendTravel(travelId) {
      const idx = mockTravels.findIndex(t => t.id === travelId);
      if (idx < 0) throw new Error('Data Travel simulasi tidak ditemukan.');
      validateTravelStatusTransition(mockTravels[idx].verification_status, 'suspended');

      mockTravels[idx] = {
        ...mockTravels[idx],
        verification_status: 'suspended'
      };
      return { ...mockTravels[idx] };
    }
  };
}
