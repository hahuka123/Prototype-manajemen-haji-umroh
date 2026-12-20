import React from 'react';
import { Link } from 'react-router-dom';
import { useAuth } from '../hooks/useAuth';
import { LogOut, User, ShieldCheck, Menu } from 'lucide-react';
import NotificationBell from './NotificationBell';

export default function Navbar({ onMenuClick, mobileMenuOpen = false }) {
  const { profile, travelProfile, role, logout, isConfigured, isDemo } = useAuth();

  const displayName = profile?.full_name || 'Pengguna';
  const displayRole = role === 'platform_admin'
    ? 'Platform Admin'
    : role === 'travel'
      ? 'Admin Travel'
      : role === 'kemenhaj_verifier'
        ? 'Verifikator Kemenhaj/Kemenag'
        : role === 'jamaah'
          ? 'Jamaah'
          : 'Pengguna';
  const subtitle = role === 'travel' && travelProfile?.name
    ? travelProfile.name
    : role === 'kemenhaj_verifier' && profile?.institution_name
      ? profile.institution_name
      : 'Platform Manajemen Haji & Umrah SAFAR';

  const profilePath = role === 'travel'
    ? '/travel/profil-verifikasi'
    : role === 'platform_admin'
      ? '/platform/pengguna'
      : role === 'kemenhaj_verifier'
        ? '/verifier/dashboard'
        : '/jamaah/profil';

  return (
    <header className="top-navbar">
      <button
        type="button"
        className="navbar-menu-button"
        onClick={onMenuClick}
        aria-label={mobileMenuOpen ? 'Tutup navigasi' : 'Buka navigasi'}
        aria-expanded={mobileMenuOpen}
        aria-controls="safar-sidebar"
      >
        <Menu size={20} />
      </button>
      <div className="navbar-greeting">
        <h3>
          SAFAR — Haji & Umrah
          {(isDemo || !isConfigured) && (
            <span style={{
              fontSize: '0.68rem',
              background: '#fef3c7',
              color: '#92400e',
              border: '1px solid #fcd34d',
              padding: '2px 8px',
              borderRadius: '9999px',
              fontWeight: 600
            }}>
              Mode Demo
            </span>
          )}
        </h3>
        <p>{subtitle}</p>
      </div>

      <div className="navbar-user-menu" style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
        <NotificationBell />

        <Link
          to={profilePath}
          className="user-badge"
          title="Buka profil akun"
          aria-label="Buka profil akun"
          style={{ textDecoration: 'none', color: 'inherit', cursor: 'pointer' }}
        >
          <div className="user-avatar">
            {(role === 'platform_admin' || role === 'travel' || role === 'kemenhaj_verifier') ? <ShieldCheck size={18} /> : <User size={18} />}
          </div>
          <div className="user-details">
            <div className="user-name">{displayName}</div>
            <div className="user-role-tag">{displayRole}</div>
          </div>
        </Link>

        <button 
          onClick={logout} 
          className="btn btn-secondary btn-sm navbar-logout"
          title="Keluar dari akun"
          aria-label="Keluar dari akun"
          style={{ display: 'flex', alignItems: 'center', gap: '6px' }}
        >
          <LogOut size={16} />
          <span>Keluar</span>
        </button>
      </div>
    </header>
  );
}
