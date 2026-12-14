import { supabase } from './supabase.js';
import { documentService } from './documentService.js';

// Helper sanitasi allowlist untuk pembaruan profil mandiri jamaah
export function sanitizeProfilePayload(input = {}) {
  const profileData = {};
  const jamaahData = {};

  // 1. Nama lengkap -> profiles.full_name
  const fullName = (input.nama_lengkap ?? input.full_name ?? '').trim();
  if (fullName) {
    profileData.full_name = fullName;
  }

  // 2. Nomor telepon -> profiles.phone & jamaah.phone
  const phone = (input.no_telepon ?? input.phone ?? '').trim();
  if (phone) {
    profileData.phone = phone;
    jamaahData.phone = phone;
  }

  // 3. Alamat domisili -> jamaah.address
  if (input.alamat !== undefined || input.address !== undefined) {
    jamaahData.address = (input.alamat ?? input.address ?? '').trim();
  }

  // 4. Nomor paspor -> jamaah.passport_number (opsional / nullable)
  if (input.nomor_paspor !== undefined || input.passport_number !== undefined) {
    const pass = (input.nomor_paspor ?? input.passport_number ?? '').trim();
    jamaahData.passport_number = pass || null;
  }

  // 5. Jenis kelamin -> jamaah.gender
  const gender = input.jenis_kelamin ?? input.gender;
  if (gender && (gender === 'Laki-laki' || gender === 'Perempuan')) {
    jamaahData.gender = gender;
  }

  // 6. Tanggal lahir -> jamaah.birth_date
  const birthDate = (input.tanggal_lahir ?? input.birth_date ?? '').trim();
  if (birthDate) {
    jamaahData.birth_date = birthDate;
  }

  // STRICT BLOCKLIST / SENSITIVE FIELDS:
  // Pastikan field-field berikut TIDAK PERNAH masuk ke data pembaruan
  const sensitiveKeys = ['role', 'status', 'package_id', 'paket_id', 'profile_id', 'id', 'nik'];
  for (const key of sensitiveKeys) {
    delete profileData[key];
    delete jamaahData[key];
  }

  return { profileData, jamaahData };
}

export function mapJamaah(j, docs = null) {
  if (!j) return null;
  
  let docPercent = 0;
  let dokLengkap = 0;

  if (Array.isArray(docs) && docs.length > 0) {
    const progress = documentService.calculateProgress(docs);
    dokLengkap = progress.lengkap;
    docPercent = progress.persentase;
  } else if (j.dokumen_lengkap !== undefined && j.dokumen_lengkap !== null) {
    dokLengkap = Number(j.dokumen_lengkap);
    docPercent = Math.min(100, Math.round((dokLengkap / 6) * 100));
  } else if (j.persentase_dokumen !== undefined && j.persentase_dokumen !== null) {
    docPercent = Math.min(100, Math.round(Number(j.persentase_dokumen)));
    dokLengkap = Math.round((docPercent / 100) * 6);
  } else if (j.dokumen_persentase !== undefined && j.dokumen_persentase !== null) {
    docPercent = Math.min(100, Math.round(Number(j.dokumen_persentase)));
    dokLengkap = Math.round((docPercent / 100) * 6);
  }

  const sisa = Number(j.sisa_tagihan || 0);
  const total = Number(j.total_terbayar || 0);
  const pending = Number(j.pending_verifikasi || 0);
  
  // Hitung status verifikasi dokumen berdasarkan data aktual berkas yang tersimpan
  let calculatedDocStatus = 'Pendaftaran';

  if (Array.isArray(docs) && docs.length > 0) {
    calculatedDocStatus = documentService.determineVerificationStatus(docs);
  } else if (j.status_dokumen) {
    calculatedDocStatus = j.status_dokumen;
  } else if (Number(j.dokumen_ditolak || 0) > 0) {
    calculatedDocStatus = 'Perlu Perbaikan';
  } else if (Number(j.dokumen_menunggu || 0) > 0) {
    calculatedDocStatus = 'Dokumen Diproses';
  } else if (dokLengkap >= 6 || docPercent === 100) {
    calculatedDocStatus = 'Dokumen Terverifikasi';
  } else if (dokLengkap > 0 || docPercent > 0) {
    calculatedDocStatus = 'Dokumen Diproses';
  } else {
    calculatedDocStatus = 'Pendaftaran';
  }

  // Jika status siklus keberangkatan lanjut sudah aktif di database (e.g. 'Sudah Berangkat' atau 'Selesai'), pertahankan
  const isPostDeparture = (j.status === 'Sudah Berangkat' || j.status === 'Selesai' || j.status_keberangkatan === 'Sudah Berangkat' || j.status_keberangkatan === 'Selesai');
  const preservedStatus = isPostDeparture ? (j.status || j.status_keberangkatan) : null;

  // Status jamaah prioritas: status pasca-berangkat jika ada, jika tidak gunakan status verifikasi dokumen riil
  const finalStatus = preservedStatus || calculatedDocStatus;

  const statusBayar = j.status_pembayaran || (
    sisa === 0 && total > 0
      ? 'Lunas'
      : total > 0
      ? 'Cicilan'
      : 'Belum Bayar'
  );

  return {
    id: j.jamaah_id,
    jamaah_id: j.jamaah_id,
    profile_id: j.profile_id,
    nik: j.nik || '',
    nama_lengkap: j.full_name || 'Jamaah',
    full_name: j.full_name || 'Jamaah',
    no_telepon: j.phone || '-',
    phone: j.phone || '-',
    paket_id: j.package_id,
    package_id: j.package_id,
    package_name: j.package_name || '-',
    package_price: Number(j.package_price || 0),
    status: finalStatus,
    status_keberangkatan: finalStatus,
    status_pembayaran: statusBayar,
    status_pelunasan: statusBayar,
    total_terbayar: total,
    pending_verifikasi: pending,
    sisa_tagihan: sisa,
    dokumen_lengkap: dokLengkap,
    dokumen_persentase: docPercent,
    persentase_dokumen: docPercent,
  };
}

const DEMO_JAMAAH = {
  id: 'demo-jamaah-uuid-001',
  jamaah_id: 'demo-jamaah-uuid-001',
  profile_id: 'demo-jamaah-id-456',
  nik: '3201123456780001',
  nama_lengkap: 'H. Muhammad Fauzan',
  full_name: 'H. Muhammad Fauzan',
  no_telepon: '081234567890',
  phone: '081234567890',
  passport_number: 'B1234567',
  nomor_paspor: 'B1234567',
  gender: 'Laki-laki',
  jenis_kelamin: 'Laki-laki',
  address: 'Jl. Merdeka No. 45, Jakarta Selatan',
  alamat: 'Jl. Merdeka No. 45, Jakarta Selatan',
  birth_date: '1985-06-15',
  tanggal_lahir: '1985-06-15',
  paket_id: 'demo-pkg-1',
  package_id: 'demo-pkg-1',
  package_name: 'Umrah Reguler Awal Tahun 2027',
  package_price: 35000000,
  status: 'Dokumen Diproses',
  status_keberangkatan: 'Dokumen Diproses',
  status_pembayaran: 'Cicilan',
  status_pelunasan: 'Cicilan',
  total_terbayar: 15000000,
  pending_verifikasi: 5000000,
  sisa_tagihan: 20000000,
  dokumen_lengkap: 4,
  dokumen_persentase: 67,
  persentase_dokumen: 67,
};

export const jamaahService = {
  // Mengambil seluruh data jamaah untuk Admin
  getJamaah: async () => {
    try {
      const [summaryRes, docsRes] = await Promise.all([
        supabase
          .from('v_jamaah_billing_summary')
          .select('*'),
        supabase
          .from('documents')
          .select('id, jamaah_id, document_type, status')
      ]);

      if (summaryRes.error) {
        console.error('[jamaahService] getJamaah error:', summaryRes.error.message);
        throw summaryRes.error;
      }
      
      const allDocs = (!docsRes.error && Array.isArray(docsRes.data)) ? docsRes.data : [];
      const docsByJamaah = {};
      allDocs.forEach(d => {
        if (!docsByJamaah[d.jamaah_id]) docsByJamaah[d.jamaah_id] = [];
        docsByJamaah[d.jamaah_id].push(d);
      });

      return (summaryRes.data || []).map(j => mapJamaah(j, docsByJamaah[j.jamaah_id]));
    } catch (e) {
      console.error('[jamaahService] Gagal memuat data jamaah:', e);
      throw e;
    }
  },

  // Mengambil data jamaah milik akun yang sedang login
  getMyJamaah: async (profileId) => {
    if (!profileId) return null;

    if (typeof profileId === 'string' && profileId.startsWith('demo-')) {
      return { ...DEMO_JAMAAH, profile_id: profileId };
    }

    try {
      const [summaryRes, detailRes] = await Promise.all([
        supabase
          .from('v_jamaah_billing_summary')
          .select('*')
          .eq('profile_id', profileId)
          .maybeSingle(),
        supabase
          .from('jamaah')
          .select('*, profiles(full_name, phone)')
          .eq('profile_id', profileId)
          .maybeSingle()
      ]);

      if (summaryRes.error) {
        console.warn('[jamaahService] Gagal getMyJamaah view:', summaryRes.error.message);
      }

      if (!summaryRes.data && !detailRes.data) {
        return null;
      }

      const summary = summaryRes.data || {};
      const detail = detailRes.data || {};
      const jamaahId = detail.id || summary.jamaah_id;

      let docs = [];
      if (jamaahId) {
        try {
          const { data: userDocs } = await supabase
            .from('documents')
            .select('id, jamaah_id, document_type, status')
            .eq('jamaah_id', jamaahId);
          if (Array.isArray(userDocs)) docs = userDocs;
        } catch (e) {
          // ignore
        }
      }

      const base = mapJamaah(summary, docs);

      return {
        ...base,
        id: jamaahId,
        jamaah_id: jamaahId,
        passport_number: detail.passport_number || '',
        nomor_paspor: detail.passport_number || '',
        gender: detail.gender || 'Laki-laki',
        jenis_kelamin: detail.gender || 'Laki-laki',
        address: detail.address || '',
        alamat: detail.address || '',
        birth_date: detail.birth_date || '',
        tanggal_lahir: detail.birth_date || '',
        paket_id: detail.package_id || base.paket_id,
        package_id: detail.package_id || base.package_id,
      };
    } catch (err) {
      console.error('[jamaahService] Exception getMyJamaah:', err);
      throw err;
    }
  },

  // Mengambil detail 1 jamaah berdasarkan ID
  getJamaahById: async (id) => {
    if (typeof id === 'string' && id.startsWith('demo-')) {
      return DEMO_JAMAAH;
    }

    try {
      const [summaryRes, detailRes, docsRes] = await Promise.all([
        supabase
          .from('v_jamaah_billing_summary')
          .select('*')
          .eq('jamaah_id', id)
          .maybeSingle(),
        supabase
          .from('jamaah')
          .select('*, profiles(full_name, phone)')
          .eq('id', id)
          .maybeSingle(),
        supabase
          .from('documents')
          .select('id, jamaah_id, document_type, status')
          .eq('jamaah_id', id)
      ]);

      if (summaryRes.error && detailRes.error) {
        throw summaryRes.error || detailRes.error;
      }

      const summary = summaryRes.data || {};
      const detail = detailRes.data || {};
      const docs = (!docsRes.error && Array.isArray(docsRes.data)) ? docsRes.data : [];
      const base = mapJamaah(summary, docs);
      const jamaahId = detail.id || summary.jamaah_id || id;

      const fullName = summary.full_name || detail.profiles?.full_name || 'Jamaah';
      const phone = summary.phone || detail.phone || detail.profiles?.phone || '-';

      return {
        ...base,
        id: jamaahId,
        jamaah_id: jamaahId,
        profile_id: detail.profile_id || summary.profile_id,
        nik: detail.nik || summary.nik || '',
        nama_lengkap: fullName,
        full_name: fullName,
        no_telepon: phone,
        phone: phone,
        passport_number: detail.passport_number || '',
        nomor_paspor: detail.passport_number || '',
        birth_date: detail.birth_date || '',
        tanggal_lahir: detail.birth_date || '',
        gender: detail.gender || 'Laki-laki',
        jenis_kelamin: detail.gender || 'Laki-laki',
        address: detail.address || '',
        alamat: detail.address || '',
        package_id: detail.package_id || summary.package_id,
        paket_id: detail.package_id || summary.package_id,
        status: base.status,
        status_keberangkatan: base.status_keberangkatan,
        dokumen_lengkap: base.dokumen_lengkap,
        dokumen_persentase: base.dokumen_persentase,
        persentase_dokumen: base.persentase_dokumen,
      };
    } catch (err) {
      console.error('[jamaahService] getJamaahById error:', err);
      throw err;
    }
  },

  // Mendaftarkan jamaah baru
  addJamaah: async (payload) => {
    const { data, error } = await supabase
      .from('jamaah')
      .insert([{
        profile_id: payload.profile_id,
        nik: (payload.nik || '').trim(),
        passport_number: payload.nomor_paspor || payload.passport_number || null,
        gender: payload.jenis_kelamin || payload.gender,
        phone: payload.no_telepon || payload.phone,
        address: payload.alamat || payload.address,
        package_id: payload.paket_id || payload.package_id || null,
        birth_date: payload.tanggal_lahir || payload.birth_date,
      }])
      .select()
      .single();
    if (error) throw error;
    return data;
  },

  // Update data jamaah
  updateJamaah: async (id, payload) => {
    const updateData = {};
    if (payload.nik !== undefined) updateData.nik = String(payload.nik).trim();
    if (payload.passport_number !== undefined || payload.nomor_paspor !== undefined) {
      updateData.passport_number = payload.passport_number ?? payload.nomor_paspor;
    }
    if (payload.gender !== undefined || payload.jenis_kelamin !== undefined) {
      updateData.gender = payload.gender ?? payload.jenis_kelamin;
    }
    if (payload.phone !== undefined || payload.no_telepon !== undefined) {
      updateData.phone = payload.phone ?? payload.no_telepon;
    }
    if (payload.address !== undefined || payload.alamat !== undefined) {
      updateData.address = payload.address ?? payload.alamat;
    }
    if (payload.package_id !== undefined || payload.paket_id !== undefined) {
      updateData.package_id = payload.package_id ?? payload.paket_id;
    }
    if (payload.birth_date !== undefined || payload.tanggal_lahir !== undefined) {
      updateData.birth_date = payload.birth_date ?? payload.tanggal_lahir;
    }
    if (payload.status !== undefined) updateData.status = payload.status;

    const { data, error } = await supabase
      .from('jamaah')
      .update(updateData)
      .eq('id', id)
      .select()
      .single();
    if (error) throw error;
    return data;
  },

  // Update data profil mandiri milik jamaah yang sedang login (RLS-safe, allowlist ketat)
  updateMyProfile: async (payload) => {
    if (!payload || typeof payload !== 'object') {
      throw new Error('Data pembaharuan profil tidak valid.');
    }

    // 1. Validasi input wajib & format data
    const fullName = (payload.nama_lengkap ?? payload.full_name ?? '').trim();
    if (!fullName) {
      throw new Error('Nama lengkap wajib diisi.');
    }
    if (fullName.length < 2) {
      throw new Error('Nama lengkap minimal 2 karakter.');
    }

    const phoneRaw = (payload.no_telepon ?? payload.phone ?? '').trim();
    if (!phoneRaw) {
      throw new Error('Nomor telepon / WhatsApp wajib diisi.');
    }
    const cleanPhone = phoneRaw.replace(/[\s-]/g, '');
    if (!/^[0-9+]{9,16}$/.test(cleanPhone)) {
      throw new Error('Format nomor telepon tidak valid. Masukkan 9 hingga 16 digit angka.');
    }

    const birthDate = (payload.tanggal_lahir ?? payload.birth_date ?? '').trim();
    if (birthDate) {
      const bDate = new Date(birthDate);
      if (isNaN(bDate.getTime())) {
        throw new Error('Format tanggal lahir tidak valid.');
      }
      if (bDate > new Date()) {
        throw new Error('Tanggal lahir tidak boleh di masa depan.');
      }
    }

    const gender = payload.jenis_kelamin ?? payload.gender;
    if (gender && gender !== 'Laki-laki' && gender !== 'Perempuan') {
      throw new Error('Jenis kelamin harus dipilih antara "Laki-laki" atau "Perempuan".');
    }

    // 2. Identifikasi pengguna dari sesi Supabase yang aktif
    let authUid = null;
    try {
      const { data: { user }, error: authErr } = await supabase.auth.getUser();
      if (!authErr && user?.id) {
        authUid = user.id;
      }
    } catch (e) {
      // ignore
    }

    // Dukungan mode demo jika aktif
    const isDemoAccount = (payload.profile_id && typeof payload.profile_id === 'string' && payload.profile_id.startsWith('demo-')) ||
                          (authUid && typeof authUid === 'string' && authUid.startsWith('demo-'));

    if (!authUid && isDemoAccount) {
      authUid = payload.profile_id;
    }

    if (!authUid) {
      throw new Error('Sesi autentikasi tidak ditemukan atau telah berakhir. Silakan login kembali.');
    }

    // 3. Sanitasi dengan allowlist ketat
    const { profileData, jamaahData } = sanitizeProfilePayload(payload);

    if (isDemoAccount) {
      // Mock update untuk mode demo
      if (profileData.full_name) {
        DEMO_JAMAAH.nama_lengkap = profileData.full_name;
        DEMO_JAMAAH.full_name = profileData.full_name;
      }
      if (profileData.phone) {
        DEMO_JAMAAH.no_telepon = profileData.phone;
        DEMO_JAMAAH.phone = profileData.phone;
      }
      if (jamaahData.address !== undefined) {
        DEMO_JAMAAH.alamat = jamaahData.address;
        DEMO_JAMAAH.address = jamaahData.address;
      }
      if (jamaahData.passport_number !== undefined) {
        DEMO_JAMAAH.nomor_paspor = jamaahData.passport_number;
        DEMO_JAMAAH.passport_number = jamaahData.passport_number;
      }
      if (jamaahData.gender) {
        DEMO_JAMAAH.jenis_kelamin = jamaahData.gender;
        DEMO_JAMAAH.gender = jamaahData.gender;
      }
      if (jamaahData.birth_date) {
        DEMO_JAMAAH.tanggal_lahir = jamaahData.birth_date;
        DEMO_JAMAAH.birth_date = jamaahData.birth_date;
      }
      return { success: true, message: 'Profil berhasil diperbarui (Mode Demo).' };
    }

    // 4. Cari baris jamaah yang mengikat pada profile_id = authUid.
    //    Baris ini opsional: akun baru boleh mengubah profil akun (nama & telepon)
    //    sebelum memesan paket. Data kependudukan menyusul saat booking.
    const { data: existingJamaah, error: findErr } = await supabase
      .from('jamaah')
      .select('id, profile_id')
      .eq('profile_id', authUid)
      .maybeSingle();

    if (findErr) {
      throw new Error(`Gagal memverifikasi data jamaah: ${findErr.message}`);
    }

    // 5. Langkah 1: Update tabel public.profiles (full_name, phone)
    const { error: profileErr } = await supabase
      .from('profiles')
      .update(profileData)
      .eq('id', authUid);

    if (profileErr) {
      throw new Error(`Gagal memperbarui profil pengguna: ${profileErr.message}`);
    }

    // 6. Langkah 2: Jika baris jamaah sudah ada, update data administratifnya.
    if (existingJamaah?.id && Object.keys(jamaahData).length > 0) {
      const { data: updatedJamaah, error: jamaahErr } = await supabase
        .from('jamaah')
        .update(jamaahData)
        .eq('id', existingJamaah.id)
        .eq('profile_id', authUid)
        .select()
        .single();

      if (jamaahErr) {
        // Penanganan kegagalan parsial jika profiles berhasil tetapi jamaah gagal
        console.error('[jamaahService] Kegagalan parsial update profil jamaah:', jamaahErr.message);
        throw new Error(
          `Peringatan: Nama profil akun berhasil disimpan, namun data administratif jamaah gagal diperbarui: ${jamaahErr.message}`
        );
      }

      return {
        success: true,
        data: updatedJamaah,
        administrativeSaved: true,
        message: 'Profil data jamaah berhasil diperbarui.'
      };
    }

    // 7. Akun belum punya baris jamaah (belum pernah memesan).
    //    Profil akun tetap tersimpan; data NIK/paspor/alamat diminta saat booking.
    return {
      success: true,
      data: null,
      administrativeSaved: false,
      message: 'Profil akun berhasil diperbarui. Data NIK, paspor, dan alamat akan dilengkapi saat Anda memesan paket.'
    };
  },

  // Hapus data jamaah
  deleteJamaah: async (id) => {
    const { error } = await supabase
      .from('jamaah')
      .delete()
      .eq('id', id);
    if (error) throw error;
    return true;
  },
  
  updateDokumenPersentase: async (id, percent) => {
    // Pada arsitektur dengan SQL View, persentase dihitung otomatis real-time
  },

  // Cek apakah data onboarding jamaah sudah selesai diisi
  checkOnboardingStatus: async (profileId) => {
    if (!profileId) {
      return { completed: false, data: null };
    }
    if (typeof profileId === 'string' && profileId.startsWith('demo-')) {
      return { completed: true, data: DEMO_JAMAAH };
    }

    try {
      const { data: jamaahData, error } = await supabase
        .from('jamaah')
        .select('*')
        .eq('profile_id', profileId)
        .maybeSingle();

      if (error) {
        console.warn('[jamaahService] Gagal cek status onboarding:', error.message);
        return { completed: false, data: null, error };
      }

      const nik = jamaahData?.nik;
      const packageId = jamaahData?.package_id;
      if (!jamaahData || !packageId || !nik) {
        return { completed: false, data: jamaahData };
      }

      return { completed: true, data: jamaahData };
    } catch (e) {
      console.warn('[jamaahService] Error checkOnboardingStatus:', e);
      return { completed: false, data: null };
    }
  },

  // Simpan atau update data pendaftaran onboarding jamaah
  saveOnboardingData: async (payload) => {
    const pkgId = payload.paket_id || payload.package_id || null;

    // Validasi ketersediaan kuota paket perjalanan
    if (pkgId) {
      try {
        const { data: pkg, error: pkgErr } = await supabase
          .from('packages')
          .select('id, name, quota')
          .eq('id', pkgId)
          .maybeSingle();

        if (!pkgErr && pkg && pkg.quota) {
          let count = 0;
          let countObtained = false;

          try {
            const { data: rpcCount, error: rpcErr } = await supabase
              .rpc('get_package_registered_count', { target_package_id: pkgId });
            if (!rpcErr && typeof rpcCount === 'number') {
              count = rpcCount;
              countObtained = true;
            }
          } catch (rErr) {
            // fallback jika RPC belum tersedia
          }

          if (!countObtained) {
            let countQuery = supabase
              .from('jamaah')
              .select('id', { count: 'exact', head: true })
              .eq('package_id', pkgId);

            if (payload.profile_id) {
              countQuery = countQuery.neq('profile_id', payload.profile_id);
            }

            const { count: queryCount, error: countErr } = await countQuery;
            if (!countErr && typeof queryCount === 'number') {
              count = queryCount;
            }
          }

          if (count >= pkg.quota) {
            throw new Error(`Pendaftaran tidak dapat dilanjutkan: Kuota untuk paket "${pkg.name}" sudah penuh (${count}/${pkg.quota} jamaah terisi). Silakan pilih paket perjalanan lain.`);
          }
        }
      } catch (quotaErr) {
        if (quotaErr.message && quotaErr.message.includes('Kuota untuk paket')) {
          throw quotaErr;
        }
        console.warn('[jamaahService] Gagal memeriksa kuota paket saat pendaftaran:', quotaErr);
      }
    }

    const { data: existing, error: checkError } = await supabase
      .from('jamaah')
      .select('id')
      .eq('profile_id', payload.profile_id)
      .maybeSingle();

    if (checkError) {
      console.warn('[jamaahService] Error saat memeriksa data jamaah existing:', checkError.message);
    }

    const payloadData = {
      profile_id: payload.profile_id,
      nik: payload.nik,
      passport_number: payload.passport_number || null,
      gender: payload.jenis_kelamin || payload.gender,
      phone: payload.no_telepon || payload.phone,
      address: payload.alamat || payload.address,
      package_id: pkgId,
      birth_date: payload.tanggal_lahir || payload.birth_date,
    };

    if (existing?.id) {
      const { data, error } = await supabase
        .from('jamaah')
        .update(payloadData)
        .eq('id', existing.id)
        .select()
        .single();

      if (error) throw error;
      return data;
    } else {
      const { data, error } = await supabase
        .from('jamaah')
        .insert([payloadData])
        .select()
        .single();

      if (error) throw error;
      return data;
    }
  }
};
