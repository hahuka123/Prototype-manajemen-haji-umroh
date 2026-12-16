import { supabase } from './supabase.js';

const LEGAL_BUCKET = 'travel-assets';
const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function validateVerifierUuid(id, label = 'ID') {
  const clean = typeof id === 'string' ? id.trim() : '';
  if (!clean || !UUID_REGEX.test(clean)) {
    throw new Error(`${label} tidak valid.`);
  }
  return clean;
}

export function createVerifierService(client = supabase) {
  async function callRpc(fnName, params, context) {
    const { data, error } = await client.rpc(fnName, params);
    if (error) {
      throw new Error(`${context}: ${error.message}`);
    }
    return data;
  }

  return {
    // Antrean izin pending (hanya legal data Travel, tanpa PII jamaah/order).
    async getQueue() {
      const data = await callRpc(
        'get_verifier_queue',
        {},
        'Gagal memuat antrean izin Travel'
      );
      return Array.isArray(data) ? data : [];
    },

    // Riwayat izin dan keputusan satu Travel.
    async getTravelHistory(travelId) {
      const cleanId = validateVerifierUuid(travelId, 'ID Travel');
      const data = await callRpc(
        'get_travel_verification_history',
        { target_travel_id: cleanId },
        'Gagal memuat riwayat verifikasi Travel'
      );
      if (!data || typeof data !== 'object') {
        throw new Error('Riwayat verifikasi Travel tidak tersedia.');
      }
      return data;
    },

    // Keputusan atas izin pending: approved atau rejected (alasan wajib).
    async reviewLicense(licenseId, decision, notes) {
      const cleanId = validateVerifierUuid(licenseId, 'ID Izin');
      if (!['approved', 'rejected'].includes(decision)) {
        throw new Error('Keputusan verifikasi izin tidak valid.');
      }

      const cleanNotes = typeof notes === 'string' ? notes.trim() : '';
      if (decision === 'rejected' && !cleanNotes) {
        throw new Error('Alasan penolakan izin wajib diisi.');
      }

      return callRpc(
        'review_travel_license',
        {
          target_license_id: cleanId,
          decision_value: decision,
          review_notes: cleanNotes || null
        },
        'Gagal menyimpan keputusan verifikasi izin'
      );
    },

    // Menangguhkan seluruh izin verified milik Travel.
    async suspendTravel(travelId, reason) {
      const cleanId = validateVerifierUuid(travelId, 'ID Travel');
      const cleanReason = typeof reason === 'string' ? reason.trim() : '';
      if (!cleanReason) {
        throw new Error('Alasan penangguhan wajib diisi.');
      }

      return callRpc(
        'suspend_travel',
        {
          target_travel_id: cleanId,
          suspension_reason: cleanReason
        },
        'Gagal menangguhkan Travel'
      );
    },

    // Signed URL dokumen izin pada bucket privat travel-assets.
    async getLicenseDocumentUrl(documentPath, travelId) {
      if (typeof documentPath !== 'string' || !documentPath.trim()) {
        throw new Error('Dokumen izin tidak tersedia.');
      }

      const cleanPath = documentPath.trim();
      if (cleanPath.includes('..') || cleanPath.startsWith('http://') || cleanPath.startsWith('https://')) {
        throw new Error('Path dokumen izin tidak diizinkan.');
      }

      if (travelId) {
        const cleanTravelId = validateVerifierUuid(travelId, 'ID Travel');
        if (!cleanPath.startsWith(`${cleanTravelId}/`)) {
          throw new Error('Path dokumen izin tidak sesuai dengan Travel terkait.');
        }
      }

      const { data, error } = await client.storage
        .from(LEGAL_BUCKET)
        .createSignedUrl(cleanPath, 300);

      if (error || !data?.signedUrl) {
        throw new Error(`Gagal membuka dokumen izin: ${error?.message || 'URL tidak tersedia'}`);
      }

      return data.signedUrl;
    }
  };
}

export const verifierService = createVerifierService();
