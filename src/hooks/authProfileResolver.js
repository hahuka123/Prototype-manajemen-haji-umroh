export const VALID_ROLES = ['platform_admin', 'travel', 'jamaah', 'kemenhaj_verifier'];

export const PROFILE_STATUS = {
  IDLE: 'idle',
  LOADING: 'loading',
  READY: 'ready',
  NOT_FOUND: 'not_found',
  INVALID_ROLE: 'invalid_role',
  QUERY_ERROR: 'query_error'
};

export function getProfileRecoveryState({ user, role, profileStatus, profileError }) {
  if (!user || role) {
    return null;
  }

  const copy = {
    [PROFILE_STATUS.LOADING]: {
      title: 'Memeriksa profil akun',
      message: 'Profil akun sedang diverifikasi. Mohon tunggu.'
    },
    [PROFILE_STATUS.NOT_FOUND]: {
      title: 'Profil belum ditemukan',
      message: 'Profil akun belum terhubung. Coba lagi setelah profil dibuat atau hubungi administrator.'
    },
    [PROFILE_STATUS.INVALID_ROLE]: {
      title: 'Role akun tidak valid',
      message: 'Role pada profil akun tidak dikenali. Hubungi administrator untuk pemeriksaan.'
    },
    [PROFILE_STATUS.QUERY_ERROR]: {
      title: 'Profil gagal dimuat',
      message: 'Terjadi gangguan sementara saat memuat profil. Periksa koneksi lalu coba lagi.'
    }
  }[profileStatus] || {
    title: 'Akses akun belum tervalidasi',
    message: 'Profil akun belum dapat diverifikasi. Coba lagi atau keluar dari akun.'
  };

  return {
    ...copy,
    message: profileStatus === PROFILE_STATUS.QUERY_ERROR
      ? copy.message
      : profileError || copy.message,
    isLoading: profileStatus === PROFILE_STATUS.LOADING
  };
}

function getErrorMessage(error, fallback) {
  return typeof error?.message === 'string' && error.message
    ? error.message
    : fallback;
}

export async function resolveAuthProfile(client, userId) {
  const emptyResult = {
    profile: null,
    travelProfile: null,
    error: null,
    status: PROFILE_STATUS.IDLE
  };

  if (!userId) {
    return emptyResult;
  }

  if (!client) {
    return {
      ...emptyResult,
      error: new Error('Supabase client belum dikonfigurasi di .env'),
      status: PROFILE_STATUS.QUERY_ERROR
    };
  }

  try {
    const { data, error } = await client
      .from('profiles')
      .select('*')
      .eq('id', userId)
      .maybeSingle();

    if (error) {
      const message = `Gagal memuat data profil dari database: ${error.message || 'Kesalahan query.'}`;
      return {
        ...emptyResult,
        error: new Error(message),
        status: PROFILE_STATUS.QUERY_ERROR
      };
    }

    if (!data) {
      return {
        ...emptyResult,
        error: new Error('Profil akun belum terhubung di database (tabel profiles). Hubungi administrator untuk memastikan profil akun Anda telah dibuat.'),
        status: PROFILE_STATUS.NOT_FOUND
      };
    }

    if (!VALID_ROLES.includes(data.role)) {
      const role = data.role || 'kosong';
      return {
        ...emptyResult,
        error: new Error(`Role akun "${role}" tidak dikenali oleh sistem SAFAR. Hanya role "platform_admin", "travel", "jamaah", dan "kemenhaj_verifier" yang diizinkan.`),
        status: PROFILE_STATUS.INVALID_ROLE
      };
    }

    let travelProfile = null;
    if (data.role === 'travel') {
      const { data: travelData, error: travelError } = await client
        .from('travels')
        .select('*')
        .eq('owner_profile_id', userId)
        .maybeSingle();

      if (travelError) {
        console.warn('[useAuth] Gagal memuat profil Travel:', travelError.message);
      } else {
        travelProfile = travelData || null;
      }
    }

    return {
      profile: data,
      travelProfile,
      error: null,
      status: PROFILE_STATUS.READY
    };
  } catch (error) {
    const message = getErrorMessage(error, 'Terjadi kesalahan jaringan saat memeriksa profil pengguna.');
    console.error('[useAuth] Exception fetchUserProfile:', message);
    return {
      ...emptyResult,
      error: new Error(message),
      status: PROFILE_STATUS.QUERY_ERROR
    };
  }
}

export function createAuthRequestTracker() {
  let activeUserId = null;
  let sessionVersion = 0;
  let requestVersion = 0;

  return {
    snapshotSession() {
      return sessionVersion;
    },
    isSessionCurrent(version) {
      return sessionVersion === version;
    },
    isActiveUser(userId) {
      return activeUserId === userId;
    },
    setUser(userId) {
      if (activeUserId === userId) {
        return false;
      }
      activeUserId = userId;
      sessionVersion += 1;
      requestVersion += 1;
      return true;
    },
    clear() {
      activeUserId = null;
      sessionVersion += 1;
      requestVersion += 1;
    },
    beginRequest(userId) {
      return {
        userId,
        sessionVersion,
        requestVersion: ++requestVersion
      };
    },
    isCurrentRequest(request) {
      return request.userId === activeUserId
        && request.sessionVersion === sessionVersion
        && request.requestVersion === requestVersion;
    }
  };
}
