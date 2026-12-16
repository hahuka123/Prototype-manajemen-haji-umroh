import React, { createContext, useContext, useState, useEffect, useCallback, useRef } from 'react';
import { supabase, isConfigured } from '../services/supabase';
import {
  createAuthRequestTracker,
  PROFILE_STATUS,
  resolveAuthProfile,
  VALID_ROLES
} from './authProfileResolver';

const AuthContext = createContext(null);

// Konfigurasi apakah mode demo diizinkan (default: false untuk keamanan data produksi; aktif hanya jika VITE_ALLOW_DEMO_MODE='true')
const isDemoAllowed = import.meta.env.VITE_ALLOW_DEMO_MODE === 'true';

export function AuthProvider({ children }) {
  const [user, setUser] = useState(null);
  const [profile, setProfile] = useState(null);
  const [travelProfile, setTravelProfile] = useState(null);
  const [loading, setLoading] = useState(true);
  const [profileError, setProfileError] = useState(null);
  const [profileStatus, setProfileStatus] = useState(PROFILE_STATUS.LOADING);
  const [isDemo, setIsDemo] = useState(false);
  const requestTrackerRef = useRef(createAuthRequestTracker());
  const inflightProfileRequestsRef = useRef(new Map());
  const passwordLoginInProgressRef = useRef(false);

  // Ambil profil detail resmi dari tabel public.profiles berdasarkan user ID Supabase Auth
  const fetchUserProfile = useCallback(async (userId) => {
    if (!userId) {
      setProfile(null);
      setTravelProfile(null);
      setProfileError(null);
      setProfileStatus(PROFILE_STATUS.IDLE);
      return { profile: null, travelProfile: null, error: null, status: PROFILE_STATUS.IDLE };
    }

    const tracker = requestTrackerRef.current;
    const inflight = inflightProfileRequestsRef.current;
    const pending = inflight.get(userId);
    if (pending && tracker.isCurrentRequest(pending.request)) {
      return pending.promise;
    }

    const request = tracker.beginRequest(userId);
    setProfileStatus(PROFILE_STATUS.LOADING);
    setProfileError(null);

    const promise = (async () => {
      const result = await resolveAuthProfile(isConfigured ? supabase : null, userId);
      if (!tracker.isCurrentRequest(request)) {
        return { ...result, isStale: true };
      }

      setProfile(result.profile);
      setTravelProfile(result.travelProfile);
      setProfileError(result.error?.message || null);
      setProfileStatus(result.status);
      setLoading(false);
      return result;
    })();

    inflight.set(userId, { request, promise });
    try {
      return await promise;
    } finally {
      if (inflight.get(userId)?.promise === promise) {
        inflight.delete(userId);
      }
    }
  }, []);

  const clearAuthState = useCallback(() => {
    requestTrackerRef.current.clear();
    setUser(null);
    setProfile(null);
    setTravelProfile(null);
    setIsDemo(false);
    setProfileError(null);
    setProfileStatus(PROFILE_STATUS.IDLE);
    setLoading(false);
  }, []);

  const activateAuthUser = useCallback((authUser) => {
    const changed = requestTrackerRef.current.setUser(authUser.id);
    setUser(authUser);
    setIsDemo(false);
    if (changed) {
      setProfile(null);
      setTravelProfile(null);
      setProfileError(null);
      setProfileStatus(PROFILE_STATUS.LOADING);
      setLoading(true);
    }
    return changed;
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
              requestTrackerRef.current.setUser(parsed.user.id);
              setUser(parsed.user);
              setProfile(parsed.profile);
              setTravelProfile(null);
              setIsDemo(true);
              setProfileError(null);
              setProfileStatus(PROFILE_STATUS.READY);
              setLoading(false);
            }
            return;
          }
        } catch {
          localStorage.removeItem('demo_auth_user');
        }
      } else if (savedDemo && !isDemoAllowed) {
        localStorage.removeItem('demo_auth_user');
      }

      // 2. Jika Supabase belum dikonfigurasi
      if (!isConfigured) {
        if (mounted) {
          clearAuthState();
        }
        return;
      }

      // 3. Ambil sesi Supabase Auth yang aktif (menjaga sesi valid saat refresh)
      const sessionVersion = requestTrackerRef.current.snapshotSession();
      try {
        const { data: { session }, error: sessionError } = await supabase.auth.getSession();
        if (sessionError) {
          console.error('[useAuth] getSession error:', sessionError.message);
        }

        if (!mounted || !requestTrackerRef.current.isSessionCurrent(sessionVersion)) {
          return;
        }

        if (session?.user) {
          activateAuthUser(session.user);
          await fetchUserProfile(session.user.id);
        } else {
          clearAuthState();
        }
      } catch (err) {
        console.error('[useAuth] initAuth error:', err);
        if (mounted && requestTrackerRef.current.isSessionCurrent(sessionVersion)) {
          clearAuthState();
        }
      } finally {
        if (mounted && requestTrackerRef.current.isSessionCurrent(sessionVersion)) {
          setLoading(false);
        }
      }
    }

    initAuth();

    // 4. Pasang listener perubahan autentikasi Supabase
    if (isConfigured) {
      const { data: { subscription } } = supabase.auth.onAuthStateChange(
        (event, session) => {
          if (!mounted) return;

          // Jika sedang dalam Demo Mode, abaikan event auth Supabase
          if (localStorage.getItem('demo_auth_user')) {
            return;
          }

          if (event === 'SIGNED_OUT') {
            clearAuthState();
            return;
          }

          if (session?.user) {
            const changed = activateAuthUser(session.user);
            if (event === 'INITIAL_SESSION' && !changed) {
              return;
            }
            if (event === 'SIGNED_IN' && passwordLoginInProgressRef.current) {
              return;
            }
            const userId = session.user.id;
            setTimeout(() => {
              if (mounted && requestTrackerRef.current.isActiveUser(userId)) {
                fetchUserProfile(userId);
              }
            }, 0);
          } else {
            clearAuthState();
          }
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
  }, [activateAuthUser, clearAuthState, fetchUserProfile]);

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
    if (localStorage.getItem('demo_auth_user')) {
      localStorage.removeItem('demo_auth_user');
      clearAuthState();
    } else {
      setIsDemo(false);
    }

    let signInResult;
    passwordLoginInProgressRef.current = true;
    try {
      signInResult = await supabase.auth.signInWithPassword({
        email: cleanEmail,
        password,
      });
    } finally {
      passwordLoginInProgressRef.current = false;
    }
    const { data, error } = signInResult;

    if (error) {
      if (error.message.includes('Invalid login credentials')) {
        throw new Error('Email atau kata sandi salah. Jika akun Anda terdaftar lewat Google, gunakan tombol "Masuk dengan Google".');
      } else if (error.message.includes('Email not confirmed')) {
        throw new Error('Email belum dikonfirmasi. Silakan periksa kotak masuk email Anda.');
      }
      throw new Error(error.message || 'Gagal masuk akun. Silakan periksa koneksi atau coba lagi.');
    }

    if (!data?.user) {
      throw new Error('Gagal mendapatkan sesi pengguna dari Supabase.');
    }

    activateAuthUser(data.user);
    const profileResult = await fetchUserProfile(data.user.id);
    if (profileResult.isStale) {
      throw new Error('Sesi pengguna berubah saat profil sedang diverifikasi. Silakan coba kembali.');
    }
    if (profileResult.status !== PROFILE_STATUS.READY) {
      throw profileResult.error || new Error('Profil akun belum dapat diverifikasi.');
    }

    return {
      user: data.user,
      profile: profileResult.profile,
      travelProfile: profileResult.travelProfile || null,
      role: profileResult.profile.role
    };
  }

  // Login via Google OAuth. Role tetap diambil dari public.profiles,
  // bukan dari metadata Google. Pengguna baru otomatis menjadi Jamaah.
  async function loginWithGoogle(redirectPath = '/login') {
    if (!isConfigured) {
      throw new Error('Konfigurasi Supabase belum lengkap di .env. Harap periksa VITE_SUPABASE_URL dan VITE_SUPABASE_ANON_KEY.');
    }

    if (localStorage.getItem('demo_auth_user')) {
      localStorage.removeItem('demo_auth_user');
      clearAuthState();
    }

    const safeRedirectPath =
      typeof redirectPath === 'string' &&
      redirectPath.startsWith('/') &&
      !redirectPath.startsWith('//')
        ? redirectPath
        : '/login';

    const { error } = await supabase.auth.signInWithOAuth({
      provider: 'google',
      options: {
        redirectTo: `${window.location.origin}${safeRedirectPath}`,
        queryParams: {
          prompt: 'select_account'
        }
      }
    });

    if (error) {
      throw new Error(error.message || 'Gagal memulai login dengan Google.');
    }
  }

  // Register riil via Supabase Auth
  async function register(email, password, fullName, phone) {
    if (!isConfigured) {
      throw new Error('Konfigurasi Supabase belum lengkap di .env.');
    }

    const cleanEmail = (email || '').trim().toLowerCase();
    if (localStorage.getItem('demo_auth_user')) {
      localStorage.removeItem('demo_auth_user');
      clearAuthState();
    } else {
      setIsDemo(false);
    }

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
          : normalizedRole === 'kemenhaj_verifier'
            ? 'verifikator@safar.id'
            : 'jamaah@gmail.com',
      user_metadata: { role: normalizedRole }
    };

    const mockProfile = {
      id: mockUser.id,
      full_name: normalizedRole === 'platform_admin'
        ? 'Platform Admin SAFAR'
        : normalizedRole === 'travel'
          ? 'Ustadz Ahmad Rasyid (Admin Travel)'
          : normalizedRole === 'kemenhaj_verifier'
            ? 'Verifikator Kemenag (Demo)'
            : 'H. Muhammad Fauzan',
      role: normalizedRole,
      institution_name: normalizedRole === 'kemenhaj_verifier' ? 'Kemenag RI (Demo)' : null,
      phone: normalizedRole === 'jamaah' ? '081234567890' : '08119876543'
    };

    requestTrackerRef.current.setUser(mockUser.id);
    localStorage.setItem('demo_auth_user', JSON.stringify({ user: mockUser, profile: mockProfile }));
    setUser(mockUser);
    setProfile(mockProfile);
    setTravelProfile(normalizedRole === 'travel' ? { id: 'demo-travel-1', name: 'SAFAR Travel Demo', verification_status: 'verified' } : null);
    setIsDemo(true);
    setProfileError(null);
    setProfileStatus(PROFILE_STATUS.READY);
    setLoading(false);
  }

  // Logout resmi. `local` hanya mengakhiri sesi di perangkat ini agar logout
  // di web tidak ikut mencabut sesi HP/tablet pengguna yang sama.
  async function logout() {
    localStorage.removeItem('demo_auth_user');
    clearAuthState();
    if (isConfigured) {
      try {
        await supabase.auth.signOut({ scope: 'local' });
      } catch (e) {
        console.warn('Sign out error:', e);
      }
    }
  }

  // Role resmi HANYA diambil dari profile.role yang sah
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
    isVerifier: validRole === 'kemenhaj_verifier',
    loading,
    profileError,
    profileStatus,
    isDemo,
    isDemoAllowed,
    login,
    loginWithGoogle,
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
