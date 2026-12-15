import { supabase } from './supabase.js';

export const TRAVEL_VERIFICATION_STATUSES = ['draft', 'pending', 'verified', 'rejected', 'suspended'];
const LEGAL_BUCKET = 'travel-assets';
const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function validateUuid(id, label = 'ID') {
  const clean = typeof id === 'string' ? id.trim() : '';
  if (!clean || !UUID_REGEX.test(clean)) {
    throw new Error(`${label} tidak valid.`);
  }
  return clean;
}

export function validateTravelStatusTransition(currentStatus, targetStatus) {
  if (!TRAVEL_VERIFICATION_STATUSES.includes(currentStatus)) {
    throw new Error(`Status Travel saat ini tidak valid: "${currentStatus || 'kosong'}".`);
  }
  if (!TRAVEL_VERIFICATION_STATUSES.includes(targetStatus)) {
    throw new Error(`Status target Travel tidak valid: "${targetStatus || 'kosong'}".`);
  }

  if (targetStatus === 'verified' && currentStatus !== 'pending') {
    throw new Error(`Persetujuan hanya diizinkan untuk Travel berstatus "pending" (status saat ini: "${currentStatus}").`);
  }
  if (targetStatus === 'rejected' && currentStatus !== 'pending') {
    throw new Error(`Penolakan hanya diizinkan untuk Travel berstatus "pending" (status saat ini: "${currentStatus}").`);
  }
  if (targetStatus === 'suspended' && currentStatus !== 'verified') {
    throw new Error(`Penangguhan hanya diizinkan untuk Travel berstatus "verified" (status saat ini: "${currentStatus}").`);
  }

  return true;
}

export function createPlatformService(client = supabase) {
  async function getAuthenticatedUserId() {
    const { data, error } = await client.auth.getUser();
    if (error || !data?.user?.id) {
      throw new Error('Sesi Platform Admin tidak valid. Silakan login kembali.');
    }
    return data.user.id;
  }

  /**
   * Agregat jumlah jamaah & paket per travel. Bila RPC belum tersedia,
   * kembalikan peta kosong agar daftar travel tetap tampil dengan angka 0.
   */
  async function fetchTravelCounts() {
    try {
      const { data, error } = await client.rpc('get_travel_jamaah_counts');
      if (error) return new Map();
      return new Map((data || []).map(row => [
        row.travel_id,
        {
          jamaah_count: Number(row.jamaah_count || 0),
          package_count: Number(row.package_count || 0)
        }
      ]));
    } catch (e) {
      return new Map();
    }
  }

  return {
    // 1. STATISTIK PLATFORM
    async getPlatformStats() {
      const [travelsRes, usersRes, packagesRes, jamaahRes] = await Promise.all([
        client.from('travels').select('id, verification_status'),
        client.from('profiles').select('id', { count: 'exact', head: true }),
        client.from('packages').select('id', { count: 'exact', head: true }),
        client.from('jamaah').select('id', { count: 'exact', head: true })
      ]);

      if (travelsRes.error) {
        throw new Error(`Gagal memuat statistik Travel: ${travelsRes.error.message}`);
      }
      if (usersRes.error) {
        throw new Error(`Gagal memuat statistik pengguna: ${usersRes.error.message}`);
      }
      if (packagesRes.error) {
        throw new Error(`Gagal memuat statistik paket: ${packagesRes.error.message}`);
      }
      if (jamaahRes.error) {
        throw new Error(`Gagal memuat statistik jamaah: ${jamaahRes.error.message}`);
      }

      const travelRows = travelsRes.data || [];
      return {
        totalTravels: travelRows.length,
        pendingTravels: travelRows.filter(t => t.verification_status === 'pending').length,
        verifiedTravels: travelRows.filter(t => t.verification_status === 'verified').length,
        rejectedTravels: travelRows.filter(t => t.verification_status === 'rejected').length,
        suspendedTravels: travelRows.filter(t => t.verification_status === 'suspended').length,
        draftTravels: travelRows.filter(t => t.verification_status === 'draft').length,
        totalUsers: usersRes.count ?? 0,
        totalPackages: packagesRes.count ?? 0,
        totalJamaah: jamaahRes.count ?? 0
      };
    },

    // 2. MANAJEMEN TRAVEL
    async getTravels(filters = {}) {
      let query = client
        .from('travels')
        .select('*, owner:owner_profile_id ( id, full_name, phone, role )')
        .order('created_at', { ascending: false });

      if (filters?.status && filters.status !== 'all') {
        if (!TRAVEL_VERIFICATION_STATUSES.includes(filters.status)) {
          throw new Error(`Filter status Travel tidak valid: "${filters.status}".`);
        }
        query = query.eq('verification_status', filters.status);
      }

      const { data, error } = await query;
      if (error) {
        throw new Error(`Gagal memuat daftar Travel: ${error.message}`);
      }

      const counts = await fetchTravelCounts();
      return (data || []).map(travel => ({
        ...travel,
        ...(counts.get(travel.id) || { jamaah_count: 0, package_count: 0 })
      }));
    },

    async getTravelById(travelId) {
      const cleanId = validateUuid(travelId, 'ID Travel');
      const { data, error } = await client
        .from('travels')
        .select('*, owner:owner_profile_id ( id, full_name, phone, role )')
        .eq('id', cleanId)
        .maybeSingle();

      if (error) {
        throw new Error(`Gagal memuat detail Travel: ${error.message}`);
      }
      if (!data) return null;

      const counts = await fetchTravelCounts();
      return {
        ...data,
        ...(counts.get(data.id) || { jamaah_count: 0, package_count: 0 })
      };
    },

    // Daftar jamaah per Travel untuk Platform Admin (hanya baca, tanpa PII sensitif)
    async getTravelJamaah(travelId) {
      const cleanId = validateUuid(travelId, 'ID Travel');
      const { data, error } = await client.rpc('get_platform_travel_jamaah', {
        p_travel_id: cleanId
      });

      if (error) {
        throw new Error(`Gagal memuat daftar jamaah Travel: ${error.message}`);
      }
      return data || [];
    },

    // 3. DOKUMEN LEGALITAS (Bucket privat 'travel-assets' via Signed URL)
    async getLegalDocumentUrl(path, travelId = null) {
      if (typeof path !== 'string' || !path.trim()) {
        throw new Error('Path dokumen legalitas tidak valid.');
      }
      const cleanPath = path.trim();
      if (cleanPath.includes('..') || cleanPath.startsWith('http://') || cleanPath.startsWith('https://')) {
        throw new Error('Path dokumen legalitas tidak diizinkan.');
      }

      if (travelId !== null && travelId !== undefined) {
        const cleanTravelId = validateUuid(travelId, 'ID Travel');
        if (!cleanPath.startsWith(`${cleanTravelId}/`)) {
          throw new Error('Path dokumen legalitas tidak sesuai dengan Travel terkait.');
        }
      }

      const { data, error } = await client.storage
        .from(LEGAL_BUCKET)
        .createSignedUrl(cleanPath, 300);

      if (error || !data?.signedUrl) {
        throw new Error(`Gagal membuat signed URL dokumen legalitas: ${error?.message || 'URL tidak tersedia'}`);
      }

      return data.signedUrl;
    },

    // 4. VERIFIKASI TRAVEL (verified_by & verified_at ditetapkan otoritatif oleh trigger DB)
    async approveTravel(travelId) {
      const cleanId = validateUuid(travelId, 'ID Travel');
      await getAuthenticatedUserId();
      const existing = await this.getTravelById(cleanId);

      if (!existing) {
        throw new Error('Data Travel tidak ditemukan.');
      }
      validateTravelStatusTransition(existing.verification_status, 'verified');

      const { data, error } = await client
        .from('travels')
        .update({
          verification_status: 'verified',
          rejection_reason: null
        })
        .eq('id', cleanId)
        .select('*, owner:owner_profile_id ( id, full_name, phone, role )')
        .single();

      if (error) {
        throw new Error(`Gagal menyetujui Travel: ${error.message}`);
      }
      return data;
    },

    async rejectTravel(travelId, reason) {
      const cleanId = validateUuid(travelId, 'ID Travel');
      const cleanReason = typeof reason === 'string' ? reason.trim() : '';
      if (!cleanReason) {
        throw new Error('Alasan penolakan wajib diisi.');
      }

      await getAuthenticatedUserId();
      const existing = await this.getTravelById(cleanId);

      if (!existing) {
        throw new Error('Data Travel tidak ditemukan.');
      }
      validateTravelStatusTransition(existing.verification_status, 'rejected');

      const { data, error } = await client
        .from('travels')
        .update({
          verification_status: 'rejected',
          rejection_reason: cleanReason
        })
        .eq('id', cleanId)
        .select('*, owner:owner_profile_id ( id, full_name, phone, role )')
        .single();

      if (error) {
        throw new Error(`Gagal menolak Travel: ${error.message}`);
      }
      return data;
    },

    async suspendTravel(travelId, reason) {
      const cleanId = validateUuid(travelId, 'ID Travel');
      const cleanReason = typeof reason === 'string' ? reason.trim() : '';
      if (!cleanReason) {
        throw new Error('Alasan penangguhan wajib diisi.');
      }

      await getAuthenticatedUserId();
      const existing = await this.getTravelById(cleanId);

      if (!existing) {
        throw new Error('Data Travel tidak ditemukan.');
      }
      validateTravelStatusTransition(existing.verification_status, 'suspended');

      // Trigger DB mewajibkan rejection_reason terisi untuk status suspended.
      const { data, error } = await client
        .from('travels')
        .update({
          verification_status: 'suspended',
          rejection_reason: cleanReason
        })
        .eq('id', cleanId)
        .select('*, owner:owner_profile_id ( id, full_name, phone, role )')
        .single();

      if (error) {
        throw new Error(`Gagal menangguhkan Travel: ${error.message}`);
      }
      return data;
    },

    // 5. MODERASI PAKET
    async getAllPackages(filters = {}) {
      let query = client
        .from('packages')
        .select('*, travel:travel_id ( id, name, slug, verification_status )')
        .order('created_at', { ascending: false });

      if (filters?.isPublished !== undefined && filters.isPublished !== 'all') {
        query = query.eq('is_published', Boolean(filters.isPublished));
      }
      if (filters?.travelId) {
        const cleanTravelId = validateUuid(filters.travelId, 'ID Travel');
        query = query.eq('travel_id', cleanTravelId);
      }

      const { data, error } = await query;
      if (error) {
        throw new Error(`Gagal memuat daftar paket platform: ${error.message}`);
      }
      return data || [];
    },

    async updatePackagePublication(packageId, isPublished) {
      const cleanPkgId = validateUuid(packageId, 'ID Paket');
      if (typeof isPublished !== 'boolean') {
        throw new Error('Status publikasi paket harus berupa boolean.');
      }

      const { data, error } = await client
        .from('packages')
        .update({ is_published: isPublished })
        .eq('id', cleanPkgId)
        .select('*, travel:travel_id ( id, name, slug, verification_status )')
        .single();

      if (error) {
        throw new Error(`Gagal memperbarui status publikasi paket: ${error.message}`);
      }
      return data;
    },

    // 6. MANAJEMEN PENGGUNA & PROVISIONING ROLE TRAVEL
    async getUsers(filters = {}) {
      let query = client
        .from('profiles')
        .select('*')
        .order('created_at', { ascending: false });

      if (filters?.role && filters.role !== 'all') {
        if (!['platform_admin', 'travel', 'jamaah'].includes(filters.role)) {
          throw new Error(`Filter role pengguna tidak valid: "${filters.role}".`);
        }
        query = query.eq('role', filters.role);
      }

      const { data, error } = await query;
      if (error) {
        throw new Error(`Gagal memuat daftar pengguna: ${error.message}`);
      }
      return data || [];
    },

    async provisionTravelRole(profileId) {
      const cleanProfileId = validateUuid(profileId, 'ID Profil');
      await getAuthenticatedUserId();

      const { error } = await client.rpc('admin_grant_travel_role', {
        target_user_id: cleanProfileId
      });

      if (error) {
        throw new Error(`Gagal memprovision role Travel: ${error.message}`);
      }
    }
  };
}

export const platformService = createPlatformService(supabase);
