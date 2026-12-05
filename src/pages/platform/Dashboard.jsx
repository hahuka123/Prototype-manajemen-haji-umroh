import React, { useState, useEffect, useCallback } from 'react';
import { Link } from 'react-router-dom';
import StatCard from '../../components/StatCard';
import { platformService } from '../../services/platformService';
import {
  Building2,
  Clock,
  CheckCircle2,
  XCircle,
  AlertTriangle,
  FileEdit,
  Users,
  Package,
  AlertCircle,
  RefreshCw,
  ArrowRight
} from 'lucide-react';

export default function PlatformDashboard({ service = platformService, basePath = '/platform' }) {
  const [stats, setStats] = useState(null);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  const loadStats = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');
      const data = await service.getPlatformStats();
      setStats(data);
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

  if (loading) {
    return (
      <div className="card" style={{ padding: '40px', textAlign: 'center', color: 'var(--text-muted)' }}>
        Memuat statistik platform SAFAR...
      </div>
    );
  }

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      <div className="page-header">
        <div className="page-header-title">
          <h1>Dashboard Platform Admin SAFAR</h1>
          <p>Pusat pengawasan biro perjalanan, verifikasi legalitas Travel, paket, dan pengguna platform.</p>
        </div>
        <div style={{ display: 'flex', gap: '10px', flexWrap: 'wrap' }}>
          <Link to={`${basePath}/travel?status=pending`} className="btn btn-primary btn-sm">
            <Clock size={16} />
            <span>Antrean Verifikasi ({stats?.pendingTravels ?? 0})</span>
          </Link>
          <button type="button" onClick={loadStats} className="btn btn-secondary btn-sm">
            <RefreshCw size={16} />
            <span>Muat Ulang</span>
          </button>
        </div>
      </div>

      {loadError && (
        <div style={{
          padding: '14px 16px',
          borderRadius: 'var(--radius-md)',
          background: '#fef2f2',
          border: '1px solid #fecaca',
          color: '#b91c1c',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          gap: '12px',
          fontSize: '0.9rem'
        }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <AlertCircle size={18} />
            <span>{loadError}</span>
          </div>
          <button type="button" onClick={loadStats} className="btn btn-secondary btn-sm">
            Coba Lagi
          </button>
        </div>
      )}

      {!loadError && stats && (
        <>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(210px, 1fr))', gap: '16px' }}>
            <StatCard title="Total Travel" value={stats.totalTravels} icon={Building2} color="primary" />
            <StatCard title="Menunggu Verifikasi" value={stats.pendingTravels} icon={Clock} color="warning" />
            <StatCard title="Travel Terverifikasi" value={stats.verifiedTravels} icon={CheckCircle2} color="success" />
            <StatCard title="Total Pengguna" value={stats.totalUsers} icon={Users} color="info" />
          </div>

          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(210px, 1fr))', gap: '16px' }}>
            <StatCard title="Travel Draft" value={stats.draftTravels} icon={FileEdit} color="info" />
            <StatCard title="Travel Ditolak" value={stats.rejectedTravels} icon={XCircle} color="danger" />
            <StatCard title="Travel Ditangguhkan" value={stats.suspendedTravels} icon={AlertTriangle} color="danger" />
            <StatCard title="Total Paket" value={stats.totalPackages} icon={Package} color="primary" />
          </div>

          {stats.totalTravels === 0 && (
            <div className="card" style={{ padding: '28px', textAlign: 'center', color: 'var(--text-muted)' }}>
              Belum ada biro perjalanan (Travel) yang terdaftar di platform SAFAR.
            </div>
          )}

          <div className="card" style={{ padding: '20px', display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '12px' }}>
            <div>
              <h3 style={{ fontSize: '1rem', marginBottom: '4px' }}>Kelola & Verifikasi Biro Perjalanan</h3>
              <p style={{ fontSize: '0.85rem', color: 'var(--text-muted)' }}>
                Tinjau dokumen legalitas PPIU/PIHK dan kelola status verifikasi Travel.
              </p>
            </div>
            <Link to={`${basePath}/travel`} className="btn btn-primary btn-sm">
              <span>Buka Daftar Travel</span>
              <ArrowRight size={16} />
            </Link>
          </div>
        </>
      )}
    </div>
  );
}
