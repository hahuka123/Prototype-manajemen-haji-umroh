import React from 'react';
import { NavLink, Outlet, Navigate, useNavigate } from 'react-router-dom';
import { isPreviewModeEnabled } from '../../preview/platformPreviewMock';
import { LayoutDashboard, Building2, ShieldAlert, ArrowLeft } from 'lucide-react';

export default function PlatformPreviewShell() {
  const navigate = useNavigate();

  // Tolak keras jika bukan development mode
  if (!isPreviewModeEnabled()) {
    return <Navigate to="/" replace />;
  }

  return (
    <div className="app-layout">
      <aside className="sidebar">
        <div className="sidebar-brand">
          <div className="sidebar-logo">🕋</div>
          <div>
            <div className="sidebar-title">SAFAR</div>
            <div className="sidebar-subtitle">Preview Platform Admin</div>
          </div>
        </div>

        <nav className="sidebar-nav">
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
        </nav>

        <div className="sidebar-footer">
          <div style={{ fontSize: '0.75rem', color: 'rgba(255,255,255,0.65)', textAlign: 'center' }}>
            Development Preview Only
          </div>
        </div>
      </aside>

      <div className="main-wrapper">
        <header className="top-navbar">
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
