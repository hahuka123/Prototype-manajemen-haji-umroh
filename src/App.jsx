import React from 'react';
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom';
import { AuthProvider, useAuth } from './hooks/useAuth';

// Layout & Proteksi
import Layout from './components/Layout';
import ProtectedRoute from './components/ProtectedRoute';

// Halaman Publik
import Login from './pages/Login';
import Register from './pages/Register';

// Halaman Platform Admin
import PlatformDashboard from './pages/platform/Dashboard';
import PlatformTravelList from './pages/platform/TravelList';
import PlatformTravelDetail from './pages/platform/TravelDetail';
import PlatformTravelJamaah from './pages/platform/TravelJamaah';
import PlatformPackageList from './pages/platform/PackageList';
import PlatformUserList from './pages/platform/UserList';
import PlatformPreviewShell from './pages/platform/PlatformPreviewShell';
import { createPlatformPreviewService } from './preview/platformPreviewMock';

const previewPlatformService = import.meta.env.DEV ? createPlatformPreviewService() : null;

// Halaman Travel (ex-Admin)
import AdminDashboard from './pages/admin/Dashboard';
import AdminJamaah from './pages/admin/Jamaah';
import AdminDetailJamaah from './pages/admin/DetailJamaah';
import AdminDokumen from './pages/admin/Dokumen';
import AdminPembayaran from './pages/admin/Pembayaran';
import AdminVerifikasiPembayaran from './pages/admin/VerifikasiPembayaran';
import AdminCatatPembayaranCash from './pages/admin/CatatPembayaranCash';
import AdminPaket from './pages/admin/Paket';
import AdminJadwal from './pages/admin/Jadwal';
import TravelProfilVerifikasi from './pages/travel/ProfilVerifikasi';

// Halaman Jamaah
import JamaahDashboard from './pages/jamaah/Dashboard';
import JamaahLengkapiData from './pages/jamaah/LengkapiData';
import JamaahProfil from './pages/jamaah/Profil';
import JamaahDokumen from './pages/jamaah/Dokumen';
import JamaahPembayaran from './pages/jamaah/Pembayaran';
import JamaahAjukanPembayaran from './pages/jamaah/AjukanPembayaran';
import JamaahJadwal from './pages/jamaah/Jadwal';
import JamaahMarketplace from './pages/jamaah/Marketplace';
import JamaahTravelStorefront from './pages/jamaah/TravelStorefront';
import JamaahPaketDetail from './pages/jamaah/PaketDetail';

// Halaman Verifikator Kemenhaj/Kemenag
import VerifierDashboard from './pages/verifier/Dashboard';
import VerifierQueue from './pages/verifier/Queue';
import VerifierTravelDetail from './pages/verifier/TravelDetail';

// Komponen penentu redirect awal berdasarkan role.
// Jamaah langsung diarahkan ke marketplace. Data NIK, paspor, dan alamat
// baru diminta saat membuat pesanan, bukan saat login.
function RootRedirect() {
  const { user, role, loading } = useAuth();

  if (loading) {
    return (
      <div style={{
        display: 'flex',
        minHeight: '100vh',
        alignItems: 'center',
        justifyContent: 'center',
        flexDirection: 'column',
        gap: '12px',
        background: 'var(--bg-app)'
      }}>
        <div style={{
          width: '36px',
          height: '36px',
          border: '3px solid #e2e8f0',
          borderTopColor: 'var(--primary-600, #059669)',
          borderRadius: '50%',
          animation: 'spin 0.8s linear infinite'
        }} />
        <p style={{ color: 'var(--text-muted, #64748b)', fontSize: '0.9rem' }}>Memverifikasi sesi & status akun...</p>
        <style>{`@keyframes spin { to { transform: rotate(360deg); } }`}</style>
      </div>
    );
  }

  if (!user) {
    return <Navigate to="/login" replace />;
  }

  if (role === 'platform_admin') {
    return <Navigate to="/platform/dashboard" replace />;
  }

  if (role === 'travel') {
    return <Navigate to="/travel/dashboard" replace />;
  }

  if (role === 'kemenhaj_verifier') {
    return <Navigate to="/verifier/dashboard" replace />;
  }

  if (role === 'jamaah') {
    return <Navigate to="/jamaah/marketplace" replace />;
  }

  return <Navigate to="/login" replace />;
}

export default function App() {
  return (
    <AuthProvider>
      <BrowserRouter>
        <Routes>
          {/* Public Route */}
          <Route path="/login" element={<Login />} />
          <Route path="/register" element={<Register />} />

          {/* Root Redirect */}
          <Route path="/" element={<RootRedirect />} />

          {/* Development-Only Platform Preview Route (dihapus otomatis di production build) */}
          {import.meta.env.DEV && previewPlatformService && (
            <Route path="/platform-preview" element={<PlatformPreviewShell />}>
              <Route index element={<Navigate to="/platform-preview/dashboard" replace />} />
              <Route
                path="dashboard"
                element={<PlatformDashboard service={previewPlatformService} basePath="/platform-preview" />}
              />
              <Route
                path="travel"
                element={<PlatformTravelList service={previewPlatformService} basePath="/platform-preview" />}
              />
              <Route
                path="travel/:id"
                element={<PlatformTravelDetail service={previewPlatformService} basePath="/platform-preview" />}
              />
              <Route
                path="travel/:id/jamaah"
                element={<PlatformTravelJamaah service={previewPlatformService} basePath="/platform-preview" />}
              />
              <Route
                path="paket"
                element={<PlatformPackageList service={previewPlatformService} />}
              />
              <Route
                path="pengguna"
                element={<PlatformUserList service={previewPlatformService} basePath="/platform-preview" />}
              />
            </Route>
          )}

          {/* Platform Admin Routes */}
          <Route
            path="/platform"
            element={
              <ProtectedRoute allowedRoles={['platform_admin']}>
                <Layout />
              </ProtectedRoute>
            }
          >
            <Route index element={<Navigate to="/platform/dashboard" replace />} />
            <Route path="dashboard" element={<PlatformDashboard />} />
            <Route path="travel" element={<PlatformTravelList />} />
            <Route path="travel/:id" element={<PlatformTravelDetail />} />
            <Route path="travel/:id/jamaah" element={<PlatformTravelJamaah />} />
            <Route path="paket" element={<PlatformPackageList />} />
            <Route path="pengguna" element={<PlatformUserList />} />
          </Route>

          {/* Travel Routes (Adaptasi Portal Operasional Biro) */}
          <Route
            path="/travel"
            element={
              <ProtectedRoute allowedRoles={['travel']}>
                <Layout />
              </ProtectedRoute>
            }
          >
            <Route index element={<Navigate to="/travel/dashboard" replace />} />
            <Route path="dashboard" element={<AdminDashboard />} />
            <Route path="jamaah" element={<AdminJamaah />} />
            <Route path="jamaah/:id" element={<AdminDetailJamaah />} />
            <Route path="dokumen" element={<AdminDokumen />} />
            <Route path="pembayaran" element={<AdminPembayaran />} />
            <Route path="pembayaran/verifikasi" element={<AdminVerifikasiPembayaran />} />
            <Route path="pembayaran/catat-cash" element={<AdminCatatPembayaranCash />} />
            <Route path="paket" element={<AdminPaket />} />
            <Route path="jadwal" element={<AdminJadwal />} />
            <Route path="profil-verifikasi" element={<TravelProfilVerifikasi />} />
          </Route>

          {/* Verifikator Kemenhaj/Kemenag Routes */}
          <Route
            path="/verifier"
            element={
              <ProtectedRoute allowedRoles={['kemenhaj_verifier']}>
                <Layout />
              </ProtectedRoute>
            }
          >
            <Route index element={<Navigate to="/verifier/dashboard" replace />} />
            <Route path="dashboard" element={<VerifierDashboard />} />
            <Route path="antrean" element={<VerifierQueue />} />
            <Route path="travel/:id" element={<VerifierTravelDetail />} />
          </Route>

          {/* Jamaah Routes */}
          <Route
            path="/jamaah"
            element={
              <ProtectedRoute allowedRoles={['jamaah']}>
                <Layout />
              </ProtectedRoute>
            }
          >
            <Route index element={<Navigate to="/jamaah/marketplace" replace />} />
            <Route path="dashboard" element={<JamaahDashboard />} />
            <Route path="lengkapi-data" element={<JamaahLengkapiData />} />
            <Route path="profil" element={<JamaahProfil />} />
            <Route path="dokumen" element={<JamaahDokumen />} />
            <Route path="pembayaran" element={<JamaahPembayaran />} />
            <Route path="pembayaran/ajukan" element={<JamaahAjukanPembayaran />} />
            <Route path="jadwal" element={<JamaahJadwal />} />
            <Route path="marketplace" element={<JamaahMarketplace />} />
            <Route path="marketplace/travel/:slug" element={<JamaahTravelStorefront />} />
            <Route path="marketplace/paket/:id" element={<JamaahPaketDetail />} />
          </Route>

          {/* Fallback Catch-all (termasuk rute /admin lama) */}
          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </BrowserRouter>
    </AuthProvider>
  );
}
