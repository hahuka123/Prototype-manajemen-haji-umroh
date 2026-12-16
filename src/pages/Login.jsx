import React, { useState } from 'react';
import { useNavigate, useLocation, Link } from 'react-router-dom';
import { useAuth } from '../hooks/useAuth';
import { getProfileRecoveryState } from '../hooks/authProfileResolver';
import { Lock, Mail, ShieldCheck, UserCheck, AlertCircle, Loader2, RefreshCw, LogOut, Download, Eye, EyeOff } from 'lucide-react';

function GoogleIcon() {
  return (
    <svg width="18" height="18" viewBox="0 0 48 48" aria-hidden="true">
      <path fill="#FFC107" d="M43.6 20.5H42V20H24v8h11.3C33.7 32.7 29.3 36 24 36c-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.9 1.2 8 3.1l5.7-5.7C34.1 6.1 29.3 4 24 4 12.9 4 4 12.9 4 24s8.9 20 20 20 20-8.9 20-20c0-1.3-.1-2.3-.4-3.5z" />
      <path fill="#FF3D00" d="M6.3 14.7l6.6 4.8C14.7 15.1 19 12 24 12c3.1 0 5.9 1.2 8 3.1l5.7-5.7C34.1 6.1 29.3 4 24 4 16.3 4 9.7 8.3 6.3 14.7z" />
      <path fill="#4CAF50" d="M24 44c5.2 0 9.9-2 13.4-5.2l-6.2-5.2C29.2 35.1 26.7 36 24 36c-5.3 0-9.7-3.3-11.3-8l-6.5 5C9.5 39.6 16.2 44 24 44z" />
      <path fill="#1976D2" d="M43.6 20.5H42V20H24v8h11.3c-.8 2.2-2.2 4.1-4.1 5.5l6.2 5.2C36.9 39.2 44 34 44 24c0-1.3-.1-2.3-.4-3.5z" />
    </svg>
  );
}

export default function Login() {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [errorMsg, setErrorMsg] = useState('');
  const [isSubmitting, setIsSubmitting] = useState(false);

  const {
    login,
    loginWithGoogle,
    demoLogin,
    isDemoAllowed,
    user,
    role,
    loading,
    profileError,
    profileStatus,
    refreshProfile,
    logout
  } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();

  const from = location.state?.from?.pathname;
  const profileRecovery = getProfileRecoveryState({ user, role, profileStatus, profileError });

  function getDestinationByRole(userRole, fromPath) {
    if (userRole === 'platform_admin') {
      return fromPath && fromPath.startsWith('/platform') ? fromPath : '/platform';
    }
    if (userRole === 'travel') {
      return fromPath && fromPath.startsWith('/travel') ? fromPath : '/travel';
    }
    if (userRole === 'kemenhaj_verifier') {
      return fromPath && fromPath.startsWith('/verifier') ? fromPath : '/verifier/dashboard';
    }
    if (userRole === 'jamaah') {
      return fromPath && fromPath.startsWith('/jamaah') ? fromPath : '/jamaah/marketplace';
    }
    return null;
  }

  // Jika pengguna sudah terautentikasi dan memiliki role valid, arahkan langsung ke dashboard
  React.useEffect(() => {
    if (!loading && user && role) {
      const dest = getDestinationByRole(role, from);
      if (dest) {
        navigate(dest, { replace: true });
      }
    }
  }, [user, role, loading, from, navigate]);

  async function handleSubmit(e) {
    e.preventDefault();
    setErrorMsg('');

    const cleanEmail = email.trim().toLowerCase();
    if (!cleanEmail) {
      setErrorMsg('Silakan masukkan alamat email Anda.');
      return;
    }

    if (!password) {
      setErrorMsg('Silakan masukkan kata sandi akun Anda.');
      return;
    }

    setIsSubmitting(true);

    try {
      // 1. Panggil login riil Supabase dan validasi role dari tabel profiles
      const authResult = await login(cleanEmail, password);

      // 2. Navigasi hanya setelah identitas dan role tervalidasi
      const userRole = authResult?.role;
      const dest = getDestinationByRole(userRole, from);

      if (dest) {
        navigate(dest, { replace: true });
      } else {
        // Pengguna tanpa role yang valid tidak boleh masuk
        setErrorMsg('Role akun Anda tidak valid atau tidak memiliki hak akses dashboard.');
      }
    } catch (err) {
      console.error('[Login] Error:', err);
      setErrorMsg(err.message || 'Email atau kata sandi tidak valid. Silakan coba lagi.');
    } finally {
      setIsSubmitting(false);
    }
  }

  async function handleGoogleLogin() {
    setErrorMsg('');
    setIsSubmitting(true);

    try {
      await loginWithGoogle(from || '/login');
    } catch (err) {
      console.error('[Login] Google OAuth error:', err);
      setErrorMsg(err.message || 'Gagal memulai login dengan Google.');
      setIsSubmitting(false);
    }
  }

  async function handleProfileRetry() {
    setErrorMsg('');
    try {
      await refreshProfile();
    } catch (err) {
      setErrorMsg(err.message || 'Gagal memuat ulang profil akun.');
    }
  }

  function handleDemoSelect(role) {
    try {
      demoLogin(role);
      const dest = getDestinationByRole(role);
      navigate(dest || '/login', { replace: true });
    } catch (err) {
      setErrorMsg(err.message || 'Gagal mengaktifkan mode demo.');
    }
  }

  return (
    <div style={{
      minHeight: '100vh',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      padding: '24px',
      background: 'linear-gradient(135deg, #022c22 0%, #064e3b 50%, #0f172a 100%)',
      position: 'relative',
      overflow: 'hidden'
    }}>
      {/* Decorative background circle */}
      <div style={{
        position: 'absolute',
        width: '500px',
        height: '500px',
        borderRadius: '50%',
        background: 'radial-gradient(circle, rgba(16, 185, 129, 0.15) 0%, transparent 70%)',
        top: '-10%',
        right: '-10%',
        pointerEvents: 'none'
      }} />

      <div style={{
        maxWidth: '460px',
        width: '100%',
        background: 'rgba(255, 255, 255, 0.98)',
        borderRadius: 'var(--radius-xl)',
        boxShadow: '0 25px 50px -12px rgba(0, 0, 0, 0.35)',
        padding: '36px 32px',
        position: 'relative',
        zIndex: 10,
        border: '1px solid rgba(255, 255, 255, 0.6)'
      }}>
        {/* Brand header */}
        <div style={{ textAlign: 'center', marginBottom: '28px' }}>
          <div style={{
            width: '56px',
            height: '56px',
            margin: '0 auto 16px',
            borderRadius: '16px',
            background: 'linear-gradient(135deg, var(--primary-800), var(--primary-600))',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            fontSize: '28px',
            boxShadow: '0 10px 15px -3px rgba(6, 78, 59, 0.4)'
          }}>
            🕋
          </div>
          <h2 style={{ fontSize: '1.45rem', color: 'var(--text-main)', marginBottom: '6px' }}>
            Masuk ke Sistem
          </h2>
          <p style={{ color: 'var(--text-muted)', fontSize: '0.88rem' }}>
            Portal Manajemen Haji & Umroh Terpadu
          </p>
        </div>

        {profileRecovery && (
          <div
            role="status"
            aria-live="polite"
            style={{
              padding: '16px',
              background: '#fef2f2',
              border: '1px solid #fecaca',
              borderRadius: 'var(--radius-md)',
              color: '#b91c1c',
              marginBottom: '20px'
            }}
          >
            <div style={{ display: 'flex', alignItems: 'flex-start', gap: '10px' }}>
              <AlertCircle size={18} style={{ flexShrink: 0, marginTop: '2px' }} />
              <div>
                <strong>{profileRecovery.title}</strong>
                <p style={{ fontSize: '0.85rem', marginTop: '6px', lineHeight: 1.45 }}>
                  {errorMsg || profileRecovery.message}
                </p>
              </div>
            </div>
            <div style={{ display: 'flex', gap: '10px', marginTop: '16px' }}>
              <button
                type="button"
                onClick={handleProfileRetry}
                className="btn btn-primary"
                disabled={profileRecovery.isLoading}
                style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: '6px' }}
              >
                {profileRecovery.isLoading ? (
                  <>
                    <Loader2 size={16} className="spin-icon" style={{ animation: 'spin 1s linear infinite' }} />
                    <span>Memeriksa profil...</span>
                  </>
                ) : (
                  <>
                    <RefreshCw size={16} />
                    <span>Coba lagi</span>
                  </>
                )}
              </button>
              <button
                type="button"
                onClick={logout}
                className="btn btn-secondary"
                style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: '6px' }}
              >
                <LogOut size={16} />
                <span>Keluar akun</span>
              </button>
            </div>
          </div>
        )}

        {!profileRecovery && errorMsg && (
          <div style={{
            display: 'flex',
            alignItems: 'flex-start',
            gap: '10px',
            padding: '12px 14px',
            background: '#fef2f2',
            border: '1px solid #fecaca',
            borderRadius: 'var(--radius-md)',
            color: '#b91c1c',
            fontSize: '0.85rem',
            marginBottom: '20px',
            lineHeight: 1.45
          }}>
            <AlertCircle size={18} style={{ flexShrink: 0, marginTop: '2px' }} />
            <span>{errorMsg}</span>
          </div>
        )}

        <button
          type="button"
          onClick={handleGoogleLogin}
          className="btn btn-secondary"
          disabled={isSubmitting}
          style={{
            width: '100%',
            padding: '12px',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            gap: '10px',
            background: '#ffffff',
            border: '1px solid var(--border-color)',
            color: 'var(--text-main)',
            fontWeight: 600
          }}
        >
          {isSubmitting ? (
            <Loader2 size={18} className="spin-icon" style={{ animation: 'spin 1s linear infinite' }} />
          ) : (
            <GoogleIcon />
          )}
          <span>Masuk dengan Google</span>
        </button>

        <div style={{
          display: 'flex',
          alignItems: 'center',
          gap: '12px',
          margin: '20px 0',
          color: 'var(--text-muted)',
          fontSize: '0.78rem'
        }}>
          <span style={{ flex: 1, height: '1px', background: 'var(--border-color)' }} />
          <span>atau dengan email</span>
          <span style={{ flex: 1, height: '1px', background: 'var(--border-color)' }} />
        </div>

        <form onSubmit={handleSubmit}>
          <div className="form-group">
            <label className="form-label" htmlFor="login-email">Alamat Email</label>
            <div style={{ position: 'relative' }}>
              <input
                id="login-email"
                type="email"
                required
                className="form-input"
                style={{ paddingLeft: '40px' }}
                placeholder="nama@email.com"
                value={email}
                disabled={isSubmitting}
                onChange={(e) => setEmail(e.target.value)}
              />
              <Mail size={18} style={{
                position: 'absolute',
                left: '12px',
                top: '50%',
                transform: 'translateY(-50%)',
                color: 'var(--text-muted)'
              }} />
            </div>
          </div>

          <div className="form-group">
            <label className="form-label" htmlFor="login-password">Kata Sandi</label>
            <div style={{ position: 'relative' }}>
              <input
                id="login-password"
                type={showPassword ? 'text' : 'password'}
                required
                className="form-input"
                style={{ paddingLeft: '40px', paddingRight: '44px' }}
                placeholder="••••••••"
                autoComplete="current-password"
                value={password}
                disabled={isSubmitting}
                onChange={(e) => setPassword(e.target.value)}
              />
              <Lock size={18} style={{
                position: 'absolute',
                left: '12px',
                top: '50%',
                transform: 'translateY(-50%)',
                color: 'var(--text-muted)'
              }} />
              <button
                type="button"
                onClick={() => setShowPassword((visible) => !visible)}
                aria-label={showPassword ? 'Sembunyikan kata sandi' : 'Tampilkan kata sandi'}
                title={showPassword ? 'Sembunyikan kata sandi' : 'Tampilkan kata sandi'}
                style={{
                  position: 'absolute',
                  right: '8px',
                  top: '50%',
                  transform: 'translateY(-50%)',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  padding: '6px',
                  border: 'none',
                  background: 'transparent',
                  color: 'var(--text-muted)',
                  cursor: 'pointer'
                }}
              >
                {showPassword ? <EyeOff size={18} /> : <Eye size={18} />}
              </button>
            </div>
          </div>

          <button
            type="submit"
            className="btn btn-primary"
            style={{ width: '100%', padding: '12px', marginTop: '10px', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '8px' }}
            disabled={isSubmitting}
          >
            {isSubmitting ? (
              <>
                <Loader2 size={18} className="spin-icon" style={{ animation: 'spin 1s linear infinite' }} />
                <span>Memverifikasi Akun & Role...</span>
              </>
            ) : (
              <span>Masuk Akun</span>
            )}
          </button>
        </form>

        <div style={{ marginTop: '20px', textAlign: 'center', fontSize: '0.88rem' }}>
          <span style={{ color: 'var(--text-muted)' }}>Belum punya akun?</span>{' '}
          <Link to="/register" style={{ color: 'var(--primary-600)', fontWeight: 600, textDecoration: 'none' }}>
            Daftar sekarang
          </Link>
        </div>

        <div style={{
          marginTop: '18px',
          paddingTop: '16px',
          borderTop: '1px dashed var(--border-color)',
          textAlign: 'center'
        }}>
          <a
            href="/downloads/safar-android.apk"
            download="safar-android.apk"
            style={{
              display: 'inline-flex',
              alignItems: 'center',
              justifyContent: 'center',
              gap: '8px',
              color: 'var(--primary-700)',
              fontWeight: 700,
              fontSize: '0.86rem',
              textDecoration: 'none'
            }}
          >
            <Download size={17} />
            Unduh aplikasi Android (APK)
          </a>
          <p style={{ margin: '6px 0 0', fontSize: '0.72rem', color: 'var(--text-muted)', lineHeight: 1.4 }}>
            SAFAR Mobile untuk Jamaah, Travel, dan Platform Admin. Gunakan akun SAFAR
            yang sama dengan versi web.
          </p>
        </div>

        {/* Demo Fast Login Switcher (Hanya jika mode demo diizinkan secara eksplisit) */}
        {isDemoAllowed && (
          <div style={{ marginTop: '28px', paddingTop: '20px', borderTop: '1px solid var(--border-color)' }}>
            <div style={{
              fontSize: '0.75rem',
              fontWeight: 700,
              textTransform: 'uppercase',
              letterSpacing: '0.05em',
              color: 'var(--text-muted)',
              textAlign: 'center',
              marginBottom: '12px'
            }}>
              Akses Cepat Pengujian (Mode Demo Presentasi)
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '10px' }}>
              <button
                type="button"
                onClick={() => handleDemoSelect('travel')}
                className="btn btn-secondary"
                disabled={isSubmitting}
                style={{
                  fontSize: '0.8rem',
                  padding: '8px 10px',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  gap: '6px',
                  border: '1px solid var(--primary-100)',
                  background: 'var(--primary-50)',
                  color: 'var(--primary-800)'
                }}
              >
                <ShieldCheck size={16} />
                <span>Demo Travel</span>
              </button>

              <button
                type="button"
                onClick={() => handleDemoSelect('jamaah')}
                className="btn btn-secondary"
                disabled={isSubmitting}
                style={{
                  fontSize: '0.8rem',
                  padding: '8px 10px',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  gap: '6px',
                  border: '1px solid var(--accent-100)',
                  background: 'var(--accent-50)',
                  color: 'var(--accent-800)'
                }}
              >
                <UserCheck size={16} />
                <span>Demo Jamaah</span>
              </button>
            </div>

            <p style={{
              fontSize: '0.72rem',
              color: 'var(--text-muted)',
              textAlign: 'center',
              marginTop: '10px',
              lineHeight: 1.4
            }}>
              Tombol demo ini hanya untuk simulasi antarmuka dan terpisah dari autentikasi Supabase nyata.
            </p>
          </div>
        )}
      </div>

      <style>{`
        @keyframes spin {
          to { transform: rotate(360deg); }
        }
      `}</style>
    </div>
  );
}
