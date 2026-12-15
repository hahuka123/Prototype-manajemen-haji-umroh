import React, { useState, useEffect, useCallback } from 'react';
import { Link } from 'react-router-dom';
import StatCard from '../../components/StatCard';
import { platformService } from '../../services/platformService';
import {
  AlertCircle,
  AlertTriangle,
  ArrowRight,
  Building2,
  CheckCircle2,
  Clock3,
  FileEdit,
  Package,
  RefreshCw,
  UserCheck,
  Users,
  XCircle
} from 'lucide-react';

export default function PlatformDashboard({ service = platformService, basePath = '/platform' }) {
  const [stats, setStats] = useState(null);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  const loadStats = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');
      setStats(await service.getPlatformStats());
    } catch (err) {
      setStats(null);
      setLoadError(err.message || 'Gagal memuat statistik platform SAFAR.');
    } finally {
      setLoading(false);
    }
  }, [service]);

  useEffect(() => {
    loadStats();
  }, [loadStats]);

  if (loading && !stats) {
    return (
      <div className="card" role="status" style={{ padding: '40px', textAlign: 'center', color: 'var(--text-muted)' }}>
        Memuat ringkasan platform SAFAR...
      </div>
    );
  }

  if (loadError && !stats) {
    return (
      <div className="card" role="alert" style={{ padding: '28px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: '10px', color: '#b91c1c', marginBottom: '16px' }}>
          <AlertCircle size={20} />
          <span>{loadError}</span>
        </div>
        <button type="button" onClick={loadStats} className="btn btn-secondary btn-sm">
          <RefreshCw size={16} />
          <span>Coba Lagi</span>
        </button>
      </div>
    );
  }

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '24px' }}>
      <div className="page-header">
        <div className="page-header-title">
          <p style={{ color: 'var(--role-accent)', fontWeight: 700, fontSize: '0.78rem', letterSpacing: '0.08em', textTransform: 'uppercase' }}>
            Monitoring Platform
          </p>
          <h1>Ringkasan SAFAR</h1>
          <p>Pantau operasional Travel, pengguna, paket, dan tindak lanjut verifikasi.</p>
        </div>
        <div style={{ display: 'flex', gap: '10px', flexWrap: 'wrap' }}>
          <Link to={`${basePath}/travel?status=pending`} className="btn btn-primary btn-sm">
            <Clock3 size={16} />
            <span>Antrean Verifikasi ({stats?.pendingTravels ?? 0})</span>
          </Link>
          <button type="button" onClick={loadStats} disabled={loading} className="btn btn-secondary btn-sm">
            <RefreshCw size={16} />
            <span>{loading ? 'Memuat...' : 'Muat Ulang'}</span>
          </button>
        </div>
      </div>

      {loadError && (
        <div role="alert" style={{
          padding: '12px 16px',
          borderRadius: 'var(--radius-md)',
          background: '#fef2f2',
          border: '1px solid #fecaca',
          color: '#b91c1c',
          display: 'flex',
          alignItems: 'center',
          gap: '8px',
          fontSize: '0.9rem'
        }}>
          <AlertCircle size={18} />
          <span>{loadError}</span>
        </div>
      )}

      <section aria-label="Statistik utama" style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 210px), 1fr))', gap: '16px' }}>
        <StatCard title="Total Travel" value={stats?.totalTravels ?? 0} subtext="Biro terdaftar" icon={Building2} variant="primary" />
        <StatCard title="Menunggu Verifikasi" value={stats?.pendingTravels ?? 0} subtext="Perlu ditinjau Kemenhaj" icon={Clock3} variant="warning" />
        <StatCard title="Total Jamaah" value={stats?.totalJamaah ?? 0} subtext="Terdaftar di seluruh Travel" icon={UserCheck} variant="accent" />
        <StatCard title="Total Pengguna" value={stats?.totalUsers ?? 0} subtext="Profil platform" icon={Users} variant="accent" />
        <StatCard title="Total Paket" value={stats?.totalPackages ?? 0} subtext="Paket tercatat" icon={Package} variant="success" />
      </section>

      <section>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'end', gap: '12px', flexWrap: 'wrap', marginBottom: '14px' }}>
          <div>
            <h2 style={{ fontSize: '1.1rem' }}>Status verifikasi Travel</h2>
            <p style={{ color: 'var(--text-muted)', fontSize: '0.86rem', marginTop: '3px' }}>
              Ringkasan status terkini dari data Travel yang tersedia.
            </p>
          </div>
          <Link to={`${basePath}/travel`} className="btn btn-secondary btn-sm">
            <span>Lihat seluruh Travel</span>
            <ArrowRight size={15} />
          </Link>
        </div>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 190px), 1fr))', gap: '14px' }}>
          <StatCard title="Terverifikasi" value={stats?.verifiedTravels ?? 0} icon={CheckCircle2} variant="success" />
          <StatCard title="Draft" value={stats?.draftTravels ?? 0} icon={FileEdit} variant="primary" />
          <StatCard title="Ditolak" value={stats?.rejectedTravels ?? 0} icon={XCircle} variant="danger" />
          <StatCard title="Ditangguhkan" value={stats?.suspendedTravels ?? 0} icon={AlertTriangle} variant="danger" />
        </div>
      </section>

      <section style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 280px), 1fr))', gap: '16px' }}>
        <div className="card" style={{ padding: '22px' }}>
          <div style={{ display: 'flex', alignItems: 'flex-start', gap: '14px' }}>
            <div style={{ padding: '10px', borderRadius: 'var(--radius-md)', background: 'var(--accent-50)', color: 'var(--accent-700)' }}>
              <Clock3 size={20} />
            </div>
            <div style={{ flex: 1 }}>
              <h3 style={{ fontSize: '1rem', marginBottom: '5px' }}>Tindak lanjut verifikasi</h3>
              <p style={{ color: 'var(--text-muted)', fontSize: '0.86rem', marginBottom: '14px' }}>
                {stats?.pendingTravels
                  ? `${stats.pendingTravels} Travel menunggu pemeriksaan dokumen legalitas.`
                  : 'Tidak ada Travel yang sedang menunggu verifikasi.'}
              </p>
              <Link to={`${basePath}/travel?status=pending`} className="btn btn-primary btn-sm">
                <span>Buka antrean</span>
                <ArrowRight size={15} />
              </Link>
            </div>
          </div>
        </div>

        <div className="card" style={{ padding: '22px' }}>
          <div style={{ display: 'flex', alignItems: 'flex-start', gap: '14px' }}>
            <div style={{ padding: '10px', borderRadius: 'var(--radius-md)', background: 'var(--bg-subtle)', color: 'var(--text-secondary)' }}>
              <AlertCircle size={20} />
            </div>
            <div>
              <h3 style={{ fontSize: '1rem', marginBottom: '5px' }}>Aktivitas sistem</h3>
              <p style={{ color: 'var(--text-muted)', fontSize: '0.86rem' }}>
                Feed aktivitas belum disediakan oleh service platform. Ringkasan di halaman ini hanya menampilkan statistik aktual yang tersedia.
              </p>
            </div>
          </div>
        </div>
      </section>
    </div>
  );
}
