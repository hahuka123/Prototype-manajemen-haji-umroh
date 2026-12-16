import { supabase } from './supabase.js';

const LOGO_BUCKET = 'travel-logos';
const LEGAL_BUCKET = 'travel-assets';
const MAX_LOGO_SIZE = 2 * 1024 * 1024; // 2 MB sesuai migration 20261205120200
const MAX_LEGAL_SIZE = 5 * 1024 * 1024; // 5 MB sesuai migration 20261205120200

const ALLOWED_LOGO_TYPES = ['image/jpeg', 'image/png', 'image/webp'];
const ALLOWED_LEGAL_TYPES = ['image/jpeg', 'image/png', 'application/pdf'];

export function sanitizeTravelProfilePayload(input = {}) {
  const clean = {};

  if (input.name !== undefined) {
    clean.name = String(input.name || '').trim();
  }
  if (input.slug !== undefined) {
    const rawSlug = String(input.slug || '')
      .trim()
      .toLowerCase()
      .replace(/[^a-z0-9-]+/g, '-')
      .replace(/^-+|-+$/g, '');
    clean.slug = rawSlug || null;
  }
  if (input.ppiu_number !== undefined) {
    clean.ppiu_number = String(input.ppiu_number || '').trim() || null;
  }
  if (input.pihk_number !== undefined) {
    clean.pihk_number = String(input.pihk_number || '').trim() || null;
  }
  if (input.description !== undefined) {
    clean.description = String(input.description || '').trim() || null;
  }
  if (input.address !== undefined) {
    clean.address = String(input.address || '').trim() || null;
  }
  if (input.phone !== undefined) {
    clean.phone = String(input.phone || '').trim() || null;
  }
  if (input.email !== undefined) {
    clean.email = String(input.email || '').trim().toLowerCase() || null;
  }

  // Strictly block protected ownership, verification, and storage path fields
  const blockedKeys = [
    'id',
    'owner_profile_id',
    'verification_status',
    'verified_by',
    'verified_at',
    'rejection_reason',
    'logo_path',
    'legal_doc_path',
    'created_at',
    'updated_at'
  ];
  for (const key of blockedKeys) {
    delete clean[key];
  }

  return clean;
}

export function validateTravelFile(file, kind = 'logo') {
  if (!file) {
    throw new Error('Berkas wajib dipilih sebelum mengunggah.');
  }

  if (kind === 'logo') {
    if (!ALLOWED_LOGO_TYPES.includes(file.type)) {
      throw new Error('Logo harus berformat JPG, PNG, atau WebP.');
    }
    if (file.size > MAX_LOGO_SIZE) {
      throw new Error('Ukuran logo maksimal 2 MB.');
    }
    return true;
  }

  if (kind === 'legal') {
    if (!ALLOWED_LEGAL_TYPES.includes(file.type)) {
      throw new Error('Dokumen legalitas harus berformat JPG, PNG, atau PDF.');
    }
    if (file.size > MAX_LEGAL_SIZE) {
      throw new Error('Ukuran dokumen legalitas maksimal 5 MB.');
    }
    return true;
  }

  throw new Error('Jenis berkas Travel tidak dikenali.');
}

async function getAuthenticatedTravelUser() {
  const { data: { user }, error } = await supabase.auth.getUser();
  if (error || !user) {
    throw new Error('Sesi pengguna tidak valid. Silakan login ulang.');
  }
  return user;
}

export const travelService = {
  async getMyTravel() {
    const user = await getAuthenticatedTravelUser();
    const { data, error } = await supabase
      .from('travels')
      .select('*')
      .eq('owner_profile_id', user.id)
      .maybeSingle();

    if (error) {
      throw new Error(`Gagal memuat profil Travel: ${error.message}`);
    }
    return data || null;
  },

  async createMyTravel(payload) {
    const user = await getAuthenticatedTravelUser();

    const existing = await this.getMyTravel();
    if (existing) {
      throw new Error('Akun Anda sudah memiliki profil Travel.');
    }

    const clean = sanitizeTravelProfilePayload(payload);
    if (!clean.name || clean.name.length < 2) {
      throw new Error('Nama biro perjalanan wajib diisi minimal 2 karakter.');
    }

    if (!clean.slug) {
      const baseSlug = clean.name
        .toLowerCase()
        .replace(/[^a-z0-9]+/g, '-')
        .replace(/^-+|-+$/g, '');
      clean.slug = `${baseSlug || 'travel'}-${Date.now().toString(36)}`;
    }

    const { data, error } = await supabase
      .from('travels')
      .insert([{
        ...clean,
        owner_profile_id: user.id,
        verification_status: 'draft'
      }])
      .select()
      .single();

    if (error) {
      throw new Error(`Gagal membuat profil Travel: ${error.message}`);
    }
    return data;
  },

  async updateMyTravel(payload) {
    const user = await getAuthenticatedTravelUser();
    const existing = await this.getMyTravel();
    if (!existing) {
      throw new Error('Profil Travel belum dibuat.');
    }

    const clean = sanitizeTravelProfilePayload(payload);
    if (clean.name !== undefined && clean.name.length < 2) {
      throw new Error('Nama biro perjalanan wajib diisi minimal 2 karakter.');
    }

    const { data, error } = await supabase
      .from('travels')
      .update(clean)
      .eq('id', existing.id)
      .eq('owner_profile_id', user.id)
      .select()
      .single();

    if (error) {
      throw new Error(`Gagal memperbarui profil Travel: ${error.message}`);
    }
    return data;
  },

  async uploadLogo(file, travelId) {
    validateTravelFile(file, 'logo');
    const user = await getAuthenticatedTravelUser();
    const existing = await this.getMyTravel();

    if (!existing || (travelId && existing.id !== travelId)) {
      throw new Error('Profil Travel tidak ditemukan atau tidak sesuai kepemilikan.');
    }

    const ext = (file.name.split('.').pop() || 'png').toLowerCase();
    const filePath = `${existing.id}/logo_${Date.now()}.${ext}`;

    const { error: uploadError } = await supabase.storage
      .from(LOGO_BUCKET)
      .upload(filePath, file, {
        cacheControl: '3600',
        upsert: false,
        contentType: file.type
      });

    if (uploadError) {
      throw new Error(`Gagal mengunggah logo: ${uploadError.message}`);
    }

    const { data, error: dbError } = await supabase
      .from('travels')
      .update({ logo_path: filePath })
      .eq('id', existing.id)
      .eq('owner_profile_id', user.id)
      .select()
      .single();

    if (dbError) {
      await supabase.storage.from(LOGO_BUCKET).remove([filePath]).catch(() => {});
      throw new Error(`Gagal menyimpan path logo ke database: ${dbError.message}`);
    }

    return data;
  },

  async uploadLegalDocument(file, travelId) {
    validateTravelFile(file, 'legal');
    const user = await getAuthenticatedTravelUser();
    const existing = await this.getMyTravel();

    if (!existing || (travelId && existing.id !== travelId)) {
      throw new Error('Profil Travel tidak ditemukan atau tidak sesuai kepemilikan.');
    }

    const ext = (file.name.split('.').pop() || 'pdf').toLowerCase();
    const filePath = `${existing.id}/legal_${Date.now()}.${ext}`;

    const { error: uploadError } = await supabase.storage
      .from(LEGAL_BUCKET)
      .upload(filePath, file, {
        cacheControl: '3600',
        upsert: false,
        contentType: file.type
      });

    if (uploadError) {
      throw new Error(`Gagal mengunggah dokumen legalitas: ${uploadError.message}`);
    }

    const { data, error: dbError } = await supabase
      .from('travels')
      .update({ legal_doc_path: filePath })
      .eq('id', existing.id)
      .eq('owner_profile_id', user.id)
      .select()
      .single();

    if (dbError) {
      await supabase.storage.from(LEGAL_BUCKET).remove([filePath]).catch(() => {});
      throw new Error(`Gagal menyimpan dokumen legalitas ke database: ${dbError.message}`);
    }

    return data;
  },

  getLogoUrl(path) {
    if (!path) return null;
    if (path.startsWith('http')) return path;
    const { data } = supabase.storage.from(LOGO_BUCKET).getPublicUrl(path);
    return data?.publicUrl || null;
  },

  async getLegalDocumentUrl(path) {
    if (!path) return null;
    if (path.startsWith('http')) return path;
    const { data, error } = await supabase.storage
      .from(LEGAL_BUCKET)
      .createSignedUrl(path, 300);

    if (error) {
      console.warn('[travelService] Gagal membuat signed URL dokumen legalitas:', error.message);
      return null;
    }
    return data?.signedUrl || null;
  },

  async submitForVerification() {
    const user = await getAuthenticatedTravelUser();
    const existing = await this.getMyTravel();

    if (!existing) {
      throw new Error('Silakan simpan profil Travel terlebih dahulu sebelum mengajukan verifikasi.');
    }

    if (!['draft', 'rejected'].includes(existing.verification_status)) {
      throw new Error(`Pengajuan verifikasi tidak dapat dilakukan saat status "${existing.verification_status}".`);
    }

    if (!existing.name || !existing.phone || !existing.address) {
      throw new Error('Nama biro, nomor telepon, dan alamat wajib dilengkapi sebelum mengajukan verifikasi.');
    }

    if (!existing.legal_doc_path) {
      throw new Error('Dokumen legalitas (PPIU/PIHK) wajib diunggah sebelum mengajukan verifikasi.');
    }

    const { data, error } = await supabase
      .from('travels')
      .update({ verification_status: 'pending' })
      .eq('id', existing.id)
      .eq('owner_profile_id', user.id)
      .select()
      .single();

    if (error) {
      throw new Error(`Gagal mengajukan verifikasi: ${error.message}`);
    }
    return data;
  },

  // Izin PPIU/PIHK milik Travel (tabel travel_licenses)
  async getMyLicenses() {
    const existing = await this.getMyTravel();
    if (!existing) return [];

    const { data, error } = await supabase
      .from('travel_licenses')
      .select('*')
      .eq('travel_id', existing.id)
      .order('submitted_at', { ascending: false });

    if (error) {
      throw new Error(`Gagal memuat izin Travel: ${error.message}`);
    }
    return data || [];
  },

  async submitLicense({ licenseType, licenseNumber, issuedAt, expiresAt, file }) {
    const type = String(licenseType || '').toUpperCase();
    if (!['PPIU', 'PIHK'].includes(type)) {
      throw new Error('Jenis izin harus PPIU atau PIHK.');
    }

    const cleanNumber = String(licenseNumber || '').trim();
    if (!cleanNumber) {
      throw new Error('Nomor izin wajib diisi.');
    }

    if (!expiresAt) {
      throw new Error('Tanggal berlaku sampai wajib diisi.');
    }
    if (issuedAt && new Date(expiresAt) <= new Date(issuedAt)) {
      throw new Error('Tanggal berlaku sampai harus setelah tanggal terbit.');
    }

    validateTravelFile(file, 'legal');

    const existing = await this.getMyTravel();
    if (!existing) {
      throw new Error('Simpan profil Travel terlebih dahulu sebelum mengajukan izin.');
    }

    const ext = (file.name.split('.').pop() || 'pdf').toLowerCase();
    const filePath = `${existing.id}/licenses/${type.toLowerCase()}_${Date.now()}.${ext}`;

    const { error: uploadError } = await supabase.storage
      .from(LEGAL_BUCKET)
      .upload(filePath, file, {
        cacheControl: '3600',
        upsert: false,
        contentType: file.type
      });

    if (uploadError) {
      throw new Error(`Gagal mengunggah dokumen izin: ${uploadError.message}`);
    }

    const { data, error: dbError } = await supabase
      .from('travel_licenses')
      .insert([{
        travel_id: existing.id,
        license_type: type,
        license_number: cleanNumber,
        issued_at: issuedAt || null,
        expires_at: expiresAt,
        document_path: filePath,
        status: 'pending'
      }])
      .select()
      .single();

    if (dbError) {
      await supabase.storage.from(LEGAL_BUCKET).remove([filePath]).catch(() => {});
      throw new Error(`Gagal menyimpan pengajuan izin: ${dbError.message}`);
    }

    return data;
  },

  async deleteLicense(licenseId) {
    const cleanId = String(licenseId || '').trim();
    if (!cleanId) {
      throw new Error('ID izin tidak valid.');
    }

    const { data: row, error: findError } = await supabase
      .from('travel_licenses')
      .select('id, document_path, status')
      .eq('id', cleanId)
      .maybeSingle();

    if (findError || !row) {
      throw new Error('Pengajuan izin tidak ditemukan.');
    }
    if (!['pending', 'rejected', 'expired'].includes(row.status)) {
      throw new Error('Izin yang sudah terverifikasi tidak dapat dihapus.');
    }

    const { error } = await supabase
      .from('travel_licenses')
      .delete()
      .eq('id', cleanId);

    if (error) {
      throw new Error(`Gagal menghapus pengajuan izin: ${error.message}`);
    }

    if (row.document_path) {
      await supabase.storage.from(LEGAL_BUCKET).remove([row.document_path]).catch(() => {});
    }
    return true;
  }
};
