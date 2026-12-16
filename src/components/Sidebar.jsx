import React from 'react';
import { NavLink } from 'react-router-dom';
import { useAuth } from '../hooks/useAuth';
import { X } from 'lucide-react';
import { 
  LayoutDashboard, 
  Users, 
  FileCheck2, 
  CreditCard, 
  CheckSquare, 
  Banknote, 
  Package, 
  CalendarDays, 
  UserCircle2, 
  Send,
  Building2,
  ShieldCheck,
  ShoppingBag
} from 'lucide-react';

export default function Sidebar({ mobileOpen = false, onClose }) {
  const { role } = useAuth();
  const isPlatformAdmin = role === 'platform_admin';
  const isTravel = role === 'travel';
  const isVerifier = role === 'kemenhaj_verifier';

  const subtitle = isPlatformAdmin
    ? 'Portal Platform Admin'
    : isVerifier
      ? 'Portal Verifikator Kemenhaj/Kemenag'
      : isTravel
        ? 'Portal Travel'
        : 'Portal Jamaah';

  return (
    <aside
      id="safar-sidebar"
      className={`sidebar ${mobileOpen ? 'open' : ''}`}
      aria-label={`Navigasi ${subtitle}`}
    >
      {/* Brand Header */}
      <div className="sidebar-brand">
        <div className="sidebar-logo">🕋</div>
        <div className="sidebar-brand-copy">
          <div className="sidebar-title">SAFAR</div>
          <div className="sidebar-subtitle">{subtitle}</div>
        </div>
        <button
          type="button"
          className="sidebar-close"
          onClick={onClose}
          aria-label="Tutup menu navigasi"
        >
          <X size={20} />
        </button>
      </div>

      {/* Navigation List */}
      <nav
        className="sidebar-nav"
        onClick={(event) => {
          if (event.target.closest('a')) onClose?.();
        }}
      >
        {isPlatformAdmin ? (
          <>
            <div className="sidebar-section-title">Platform SAFAR</div>
            <NavLink 
              to="/platform/dashboard" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <LayoutDashboard size={19} />
              <span>Dashboard Platform</span>
            </NavLink>

            <NavLink 
              to="/platform/travel" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <Building2 size={19} />
              <span>Manajemen Travel</span>
            </NavLink>

            <NavLink 
              to="/platform/paket" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <Package size={19} />
              <span>Pengawasan Paket</span>
            </NavLink>

            <NavLink 
              to="/platform/pengguna" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <Users size={19} />
              <span>Akun Travel</span>
            </NavLink>
          </>
        ) : isVerifier ? (
          <>
            <div className="sidebar-section-title">Verifikasi Izin</div>
            <NavLink
              to="/verifier/dashboard"
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <LayoutDashboard size={19} />
              <span>Dashboard Verifikator</span>
            </NavLink>

            <NavLink
              to="/verifier/antrean"
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <FileCheck2 size={19} />
              <span>Antrean Izin Travel</span>
            </NavLink>

            <div className="sidebar-section-title">Informasi</div>
            <div style={{
              padding: '10px 14px',
              fontSize: '0.78rem',
              lineHeight: 1.5,
              color: 'rgba(255,255,255,0.6)'
            }}>
              Verifikator hanya melihat legalitas Travel. Data jamaah, order, dan pembayaran tidak
              dapat diakses.
            </div>
          </>
        ) : isTravel ? (
          <>
            <div className="sidebar-section-title">Menu Utama</div>
            <NavLink 
              to="/travel/dashboard" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <LayoutDashboard size={19} />
              <span>Dashboard Travel</span>
            </NavLink>

            <NavLink 
              to="/travel/jamaah" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <Users size={19} />
              <span>Data Jamaah</span>
            </NavLink>

            <NavLink 
              to="/travel/dokumen" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <FileCheck2 size={19} />
              <span>Verifikasi Dokumen</span>
            </NavLink>

            <div className="sidebar-section-title">Keuangan</div>
            <NavLink 
              to="/travel/pembayaran" 
              end
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <CreditCard size={19} />
              <span>Semua Transaksi</span>
            </NavLink>

            <NavLink 
              to="/travel/pembayaran/verifikasi" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <CheckSquare size={19} />
              <span>Verifikasi Transfer</span>
            </NavLink>

            <NavLink 
              to="/travel/pembayaran/catat-cash" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <Banknote size={19} />
              <span>Catat Bayar Cash</span>
            </NavLink>

            <div className="sidebar-section-title">Operasional</div>
            <NavLink 
              to="/travel/paket" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <Package size={19} />
              <span>Paket Perjalanan</span>
            </NavLink>

            <NavLink 
              to="/travel/jadwal" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <CalendarDays size={19} />
              <span>Jadwal Keberangkatan</span>
            </NavLink>

            <NavLink 
              to="/travel/profil-verifikasi" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <ShieldCheck size={19} />
              <span>Profil & Verifikasi</span>
            </NavLink>
          </>
        ) : (
          <>
            <div className="sidebar-section-title">Marketplace</div>
            <NavLink
              to="/jamaah/marketplace"
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <ShoppingBag size={19} />
              <span>Cari Travel & Paket</span>
            </NavLink>

            <NavLink 
              to="/jamaah/dashboard" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <LayoutDashboard size={19} />
              <span>Dashboard Saya</span>
            </NavLink>

            <div className="sidebar-section-title">Akun & Pesanan</div>
            <NavLink 
              to="/jamaah/profil" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <UserCircle2 size={19} />
              <span>Profil Pribadi</span>
            </NavLink>

            <NavLink 
              to="/jamaah/dokumen" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <FileCheck2 size={19} />
              <span>Dokumen Persyaratan</span>
            </NavLink>

            <div className="sidebar-section-title">Pembayaran</div>
            <NavLink 
              to="/jamaah/pembayaran" 
              end
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <CreditCard size={19} />
              <span>Rincian Tagihan</span>
            </NavLink>

            <NavLink 
              to="/jamaah/pembayaran/ajukan" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <Send size={19} />
              <span>Ajukan Transfer Bank</span>
            </NavLink>

            <div className="sidebar-section-title">Perjalanan</div>
            <NavLink 
              to="/jamaah/jadwal" 
              className={({ isActive }) => `sidebar-link ${isActive ? 'active' : ''}`}
            >
              <CalendarDays size={19} />
              <span>Jadwal Agenda Ibadah</span>
            </NavLink>
          </>
        )}
      </nav>

      {/* Footer Info */}
      <div className="sidebar-footer">
        <div style={{ fontSize: '0.75rem', color: 'rgba(255,255,255,0.5)', textAlign: 'center' }}>
          Prototipe v2.0 • Supabase RLS
        </div>
      </div>
    </aside>
  );
}
