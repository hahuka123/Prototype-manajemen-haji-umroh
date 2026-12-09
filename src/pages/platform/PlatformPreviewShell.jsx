import React, { useEffect, useState } from 'react';
import { NavLink, Outlet, Navigate, useNavigate } from 'react-router-dom';
import { isPreviewModeEnabled } from '../../preview/platformPreviewMock';
import { LayoutDashboard, Building2, ShieldAlert, ArrowLeft, Package, Users, Menu, X } from 'lucide-react';

export default function PlatformPreviewShell() {
  const navigate = useNavigate();
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);

  useEffect(() => {
    if (!mobileMenuOpen) return undefined;
    function handleKeyDown(event) {
      if (event.key === 'Escape') setMobileMenuOpen(false);
    }
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [mobileMenuOpen]);

  // Tolak keras jika bukan development mode
  if (!isPreviewModeEnabled()) {
    return <Navigate to="/" replace />;
  }

  return (
    <div className="app-layout">
      <aside id="preview-sidebar" className={`sidebar ${mobileMenuOpen ? 'open' : ''}`}>
        <div className="sidebar-brand">
          <div className="sidebar-logo">🕋</div>
          <div>
            <div className="sidebar-title">SAFAR</div>
            <div className="sidebar-subtitle">Preview Platform Admin</div>
          </div>
          <button
            type="button"
            className="sidebar-close"
            onClick={() => setMobileMenuOpen(false)}
            aria-label="Tutup menu navigasi"
          >
            <X size={20} />
          </button>
        </div>

        <nav
          className="sidebar-nav"
          onClick={(event) => {
            if (event.target.closest('a')) setMobileMenuOpen(false);
          }}
        >
          <div className="sidebar-section-title">Preview UI (Mock)</div>
          <NavLink
            to="/platform-preview/dashboard"
            className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
          >
            <LayoutDashboard size={19} />
            <span>Dashboard Platform</span>
          </NavLink>
          <NavLink
            to="/platform-preview/travel"
            className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
          >
            <Building2 size={19} />
            <span>Verifikasi Travel</span>
          </NavLink>
          <NavLink
            to="/platform-preview/paket"
            className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
          >
            <Package size={19} />
            <span>Pengawasan Paket</span>
          </NavLink>
          <NavLink
            to="/platform-preview/pengguna"
            className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
          >
            <Users size={19} />
            <span>Manajemen Pengguna</span>
          </NavLink>
        </nav>

        <div className="sidebar-footer">
          <div style={{ fontSize: '0.75rem', color: 'rgba(255,255,255,0.65)', textAlign: 'center' }}>
            Development Preview Only
          </div>
        </div>
      </aside>

      {mobileMenuOpen && (
        <button
          type="button"
          className="sidebar-backdrop"
          onClick={() => setMobileMenuOpen(false)}
          aria-label="Tutup menu navigasi"
        />
      )}

      <div className="main-wrapper">
        <header className="top-navbar">
          <button
            type="button"
            className="navbar-menu-button"
            onClick={() => setMobileMenuOpen(open => !open)}
            aria-label={mobileMenuOpen ? 'Tutup menu navigasi' : 'Buka menu navigasi'}
            aria-expanded={mobileMenuOpen}
            aria-controls="preview-sidebar"
          >
            {mobileMenuOpen ? <X size={19} /> : <Menu size={19} />}
          </button>
          <div className="navbar-greeting">
            <h3 style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
              <span>SAFAR — Mode Preview Platform Admin</span>
              <span style={{
                fontSize: '0.7rem',
                background: '#fef3c7',
                color: '#92400e',
                border: '1px solid #fcd34d',
                padding: '2px 8px',
                borderRadius: '9999px',
                fontWeight: 700
              }}>
                DEV MOCK (Tanpa Supabase)
              </span>
            </h3>
            <p>Mock role: platform_admin • Perubahan hanya tersimpan di memori lokal browser</p>
          </div>

          <div className="navbar-user-menu">
            <button
              type="button"
              onClick={() => navigate('/login')}
              className="btn btn-secondary btn-sm"
              style={{ display: 'inline-flex', alignItems: 'center', gap: '6px' }}
            >
              <ArrowLeft size={16} />
              <span>Kembali ke Aplikasi Normal</span>
            </button>
          </div>
        </header>

        <div style={{
          margin: '16px 24px 0',
          padding: '10px 14px',
          borderRadius: 'var(--radius-md)',
          background: '#fffbeb',
          border: '1px solid #fde68a',
          color: '#92400e',
          fontSize: '0.84rem',
          display: 'flex',
          alignItems: 'center',
          gap: '8px'
        }}>
          <ShieldAlert size={16} style={{ flexShrink: 0 }} />
          <span>
            Anda sedang berada di <strong>Preview Mode Khusus Development</strong>. Tidak ada akun Supabase yang dibuat dan tidak ada data remote yang diubah.
          </span>
        </div>

        <main className="page-content">
          <Outlet />
        </main>
      </div>
    </div>
  );
}
