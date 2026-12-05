import React, { createContext, useContext, useState, useEffect, useCallback } from 'react';
import { supabase, isConfigured } from '../services/supabase';

const AuthContext = createContext(null);

// Konfigurasi apakah mode demo diizinkan (default: false untuk keamanan data produksi; aktif hanya jika VITE_ALLOW_DEMO_MODE='true')
const isDemoAllowed = import.meta.env.VITE_ALLOW_DEMO_MODE === 'true';

const VALID_ROLES = ['platform_admin', 'travel', 'jamaah'];

export function AuthProvider({ children }) {
  const [user, setUser] = useState(null);
  const [profile, setProfile] = useState(null);
  const [travelProfile, setTravelProfile] = useState(null);
  const [loading, setLoading] = useState(true);
  const [profileError, setProfileError] = useState(null);
  const [isDemo, setIsDemo] = useState(false);

  // Ambil profil detail resmi dari tabel public.profiles berdasarkan user ID Supabase Auth
  const fetchUserProfile = useCallback(async (userId) => {
    if (!userId) {
      setProfile(null);
      setTravelProfile(null);
      setProfileError(null);
      return { profile: null, travelProfile: null, error: null };
    }

    if (!isConfigured) {
      const err = new Error('Supabase client belum dikonfigurasi di .env');
      setProfileError(err.message);
      return { profile: null, travelProfile: null, error: err, isQueryError: true };
    }

    try {
      const { data, error } = await supabase
        .from('profiles')
        .select('*')
        .eq('id', userId)
        .maybeSingle();

      if (error) {
        console.error('[useAuth] Error fetching profile:', error.message);
        setProfile(null);
        setTravelProfile(null);
        const errMsg = `Gagal memuat data profil dari database: ${error.message}`;
        setProfileError(errMsg);
        return { profile: null, travelProfile: null, error: new Error(errMsg), isQueryError: true };
      }

      if (!data) {
        console.warn(`[useAuth] Profil dengan ID ${userId} tidak ditemukan di tabel profiles.`);
        setProfile(null);
        setTravelProfile(null);
        const errMsg = 'Profil akun belum terhubung di database (tabel profiles). Hubungi administrator untuk memastikan profil akun Anda telah dibuat.';
        setProfileError(errMsg);
        return { profile: null, travelProfile: null, error: new Error(errMsg), isNotFound: true };
      }

      // Validasi role resmi SAFAR: 'platform_admin', 'travel', dan 'jamaah'
      if (!VALID_ROLES.includes(data.role)) {
        console.warn(`[useAuth] Role pengguna tidak valid: "${data.role}"`);
        setProfile(null);
        setTravelProfile(null);
        const errMsg = `Role akun "${data.role || 'kosong'}" tidak dikenali oleh sistem SAFAR. Hanya role "platform_admin", "travel", dan "jamaah" yang diizinkan.`;
        setProfileError(errMsg);
        return { profile: null, travelProfile: null, error: new Error(errMsg), isInvalidRole: true };
      }

      // Untuk role 'travel', muat data Travel yang dimiliki oleh owner_profile_id
      let loadedTravel = null;
      if (data.role === 'travel') {
        const { data: travelData, error: travelErr } = await supabase
          .from('travels')
          .select('*')
          .eq('owner_profile_id', userId)
          .maybeSingle();

        if (travelErr) {
          console.warn('[useAuth] Gagal memuat profil Travel:', travelErr.message);
        } else {
          loadedTravel = travelData || null;
        }
      }

      setProfile(data);
      setTravelProfile(loadedTravel);
      setProfileError(null);
      return { profile: data, travelProfile: loadedTravel, error: null };
    } catch (err) {
      console.error('[useAuth] Exception fetchUserProfile:', err);
      setProfile(null);
      setTravelProfile(null);
      const errMsg = err.message || 'Terjadi kesalahan jaringan saat memeriksa profil pengguna.';
      setProfileError(errMsg);
      return { profile: null, travelProfile: null, error: err, isQueryError: true };
    }
  }, []);

  // Inisialisasi sesi saat aplikasi dimuat atau di-refresh
  useEffect(() => {
    let mounted = true;

    async function initAuth() {
      // 1. Cek sesi demo dari localStorage HANYA jika demo mode diizinkan secara eksplisit
      const savedDemo = localStorage.getItem('demo_auth_user');
      if (savedDemo && isDemoAllowed) {
        try {
          const parsed = JSON.parse(savedDemo);
          if (parsed?.user && parsed?.profile) {
            if (mounted) {
              setUser(parsed.user);
              setProfile(parsed.profile);
              setIsDemo(true);
              setProfileError(null);
              setLoading(false);
            }
            return;
          }
        } catch (e) {
          localStorage.removeItem('demo_auth_user');
        }
      } else if (savedDemo && !isDemoAllowed) {
        localStorage.removeItem('demo_auth_user');
      }

      // 2. Jika Supabase belum dikonfigurasi
      if (!isConfigured) {
        if (mounted) {
          setUser(null);
          setProfile(null);
          setIsDemo(false);
          setLoading(false);
        }
        return;
      }

      // 3. Ambil sesi Supabase Auth yang aktif (menjaga sesi valid saat refresh)
      try {
        const { data: { session }, error: sessionError } = await supabase.auth.getSession();
        if (sessionError) {
          console.error('[useAuth] getSession error:', sessionError.message);
        }

        if (session?.user && mounted) {
          setUser(session.user);
          setIsDemo(false);
          await fetchUserProfile(session.user.id);
        } else if (mounted) {
          setUser(null);
          setProfile(null);
          setIsDemo(false);
        }
      } catch (err) {
        console.error('[useAuth] initAuth error:', err);
      } finally {
        if (mounted) {
          setLoading(false);
        }
      }
    }

    initAuth();

    // 4. Pasang listener perubahan autentikasi Supabase
    if (isConfigured) {
      const { data: { subscription } } = supabase.auth.onAuthStateChange(
        async (event, session) => {
          if (!mounted) return;

          // Jika sedang dalam Demo Mode, abaikan event auth Supabase
          if (localStorage.getItem('demo_auth_user')) {
            return;
          }

          if (event === 'SIGNED_OUT') {
            setUser(null);
            setProfile(null);
            setTravelProfile(null);
            setIsDemo(false);
            setProfileError(null);
            setLoading(false);
            return;
          }

          if (session?.user) {
            setUser(session.user);
            setIsDemo(false);
            // Jika bukan INITIAL_SESSION (yang sudah diproses oleh getSession di initAuth), muat ulang profil
            if (event !== 'INITIAL_SESSION') {
              await fetchUserProfile(session.user.id);
            }
          } else {
            setUser(null);
            setProfile(null);
            setIsDemo(false);
            setProfileError(null);
          }
          setLoading(false);
        }
      );

      return () => {
        mounted = false;
        subscription?.unsubscribe();
      };
    } else {
      return () => {
        mounted = false;
      };
    }
  }, [fetchUserProfile]);

  // Login riil via Supabase Auth
  async function login(email, password) {
    if (!isConfigured) {
      throw new Error('Konfigurasi Supabase belum lengkap di .env. Harap periksa VITE_SUPABASE_URL dan VITE_SUPABASE_ANON_KEY.');
    }

    const cleanEmail = (email || '').trim().toLowerCase();
    if (!cleanEmail) {
      throw new Error('Alamat email wajib diisi.');
    }
    if (!password) {
      throw new Error('Kata sandi wajib diisi.');
    }

    // Bersihkan sesi demo jika pengguna beralih ke login riil
    localStorage.removeItem('demo_auth_user');
    setIsDemo(false);

    const { data, error } = await supabase.auth.signInWithPassword({
      email: cleanEmail,
      password,
    });

    if (error) {
      if (error.message.includes('Invalid login credentials')) {
        throw new Error('Email atau kata sandi salah. Silakan periksa kembali.');
      } else if (error.message.includes('Email not confirmed')) {
        throw new Error('Email belum dikonfirmasi. Silakan periksa kotak masuk email Anda.');
      }
      throw new Error(error.message || 'Gagal masuk akun. Silakan periksa koneksi atau coba lagi.');
    }

    if (!data?.user) {
      throw new Error('Gagal mendapatkan sesi pengguna dari Supabase.');
    }

    // Ambil dan validasi profil resmi dari tabel profiles
    const { profile: userProfile, travelProfile: userTravelProfile, error: profileErr } = await fetchUserProfile(data.user.id);
    
    // Tangani kegagalan mengambil profil dengan aman tanpa menganggap sebagai Jamaah otomatis:
    // Jika profil tidak ditemukan, error query, atau role tidak sah, batalkan sesi Supabase agar tidak meninggalkan sesi aktif yang invalid
    if (profileErr || !userProfile || !VALID_ROLES.includes(userProfile.role)) {
      try {
        await supabase.auth.signOut();
      } catch (signOutErr) {
        console.warn('[useAuth] Error signOut saat verifikasi profil gagal:', signOutErr);
      }
      setUser(null);
      setProfile(null);
      setTravelProfile(null);

      if (profileErr) {
        throw profileErr;
      }
      if (!userProfile) {
        throw new Error('Autentikasi berhasil, namun profil akun Anda belum terhubung di tabel profiles database.');
      }
      throw new Error(`Role akun "${userProfile.role || 'kosong'}" tidak sah. Hanya role "platform_admin", "travel", dan "jamaah" yang diizinkan.`);
    }

    setUser(data.user);
    setProfile(userProfile);
    setTravelProfile(userTravelProfile || null);
    setProfileError(null);

    return {
      user: data.user,
      profile: userProfile,
      travelProfile: userTravelProfile || null,
      role: userProfile.role
    };
  }

  // Register riil via Supabase Auth
  async function register(email, password, fullName, phone) {
    if (!isConfigured) {
      throw new Error('Konfigurasi Supabase belum lengkap di .env.');
    }

    const cleanEmail = (email || '').trim().toLowerCase();
    localStorage.removeItem('demo_auth_user');
    setIsDemo(false);

    // Pendaftaran publik selalu menetapkan role: 'jamaah'
    const { data, error } = await supabase.auth.signUp({
      email: cleanEmail,
      password,
      options: {
        data: {
          full_name: fullName,
          phone: phone,
          role: 'jamaah'
        }
      }
    });

    if (error) throw error;
    return data;
  }

  // Demo Login eksplisit HANYA jika mode demo diizinkan
  function demoLogin(role = 'travel') {
    if (!isDemoAllowed) {
      throw new Error('Mode demo dinonaktifkan di environment ini.');
    }

    const normalizedRole = VALID_ROLES.includes(role) ? role : 'jamaah';
    const mockUser = {
      id: `demo-${normalizedRole}-id-123`,
      email: normalizedRole === 'platform_admin'
        ? 'platform@safar.id'
        : normalizedRole === 'travel'
          ? 'travel@safar.id'
          : 'jamaah@gmail.com',
      user_metadata: { role: normalizedRole }
    };

    const mockProfile = {
      id: mockUser.id,
      full_name: normalizedRole === 'platform_admin'
        ? 'Platform Admin SAFAR'
        : normalizedRole === 'travel'
          ? 'Ustadz Ahmad Rasyid (Admin Travel)'
          : 'H. Muhammad Fauzan',
      role: normalizedRole,
      phone: normalizedRole === 'jamaah' ? '081234567890' : '08119876543'
    };

    localStorage.setItem('demo_auth_user', JSON.stringify({ user: mockUser, profile: mockProfile }));
    setUser(mockUser);
    setProfile(mockProfile);
    setTravelProfile(normalizedRole === 'travel' ? { id: 'demo-travel-1', name: 'SAFAR Travel Demo', verification_status: 'verified' } : null);
    setIsDemo(true);
    setProfileError(null);
  }

  // Logout resmi
  async function logout() {
    localStorage.removeItem('demo_auth_user');
    setIsDemo(false);
    if (isConfigured) {
      try {
        await supabase.auth.signOut();
      } catch (e) {
        console.warn('Sign out error:', e);
      }
    }
    setUser(null);
    setProfile(null);
    setTravelProfile(null);
    setProfileError(null);
  }

  // Role resmi HANYA diambil dari profile.role yang sah ('platform_admin', 'travel', atau 'jamaah')
  const validRole = VALID_ROLES.includes(profile?.role) ? profile.role : null;

  const value = {
    user,
    profile,
    travelProfile,
    travelId: travelProfile?.id || null,
    role: validRole,
    isPlatformAdmin: validRole === 'platform_admin',
    isTravel: validRole === 'travel',
    isJamaah: validRole === 'jamaah',
    loading,
    profileError,
    isDemo,
    isDemoAllowed,
    login,
    register,
    logout,
    demoLogin,
    refreshProfile: () => user ? fetchUserProfile(user.id) : Promise.resolve({ profile: null, travelProfile: null }),
    isConfigured
  };

  return (
    <AuthContext.Provider value={value}>
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  const context = useContext(AuthContext);
  if (!context) {
    throw new Error('useAuth must be used within an AuthProvider');
  }
  return context;
}
