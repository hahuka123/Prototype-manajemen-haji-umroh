import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  AlertCircle,
  ArrowRight,
  CheckCircle2,
  Clock3,
  FileCheck2,
  RefreshCw,
  ShieldCheck,
  Timer,
  XCircle
} from 'lucide-react';
import StatCard from '../../components/StatCard';
import { useAuth } from '../../hooks/useAuth';
import { verifierService } from '../../services/verifierService';
import { formatDate, licenseStatusMeta, waitingLabel } from './verifierUi';

export default function VerifierDashboard({ service = verifierService, basePath = '/verifier' }) {
  const { profile } = useAuth();
  const [queue, setQueue] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  const loadQueue = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');
      setQueue(await service.getQueue());
    } catch (err) {
      setQueue([]);
      setLoadError(err.message || 'Gagal memuat antrean izin Travel.');
    } finally {
      setLoading(false);
    }
  }, [service]);

  useEffect(() => {
    loadQueue();
  }, [loadQueue]);

  const stats = useMemo(() => {
    const pending = queue.length;
    const expired = queue.filter(item => item.is_expired).length;
    const ppiu = queue.filter(item => item.license_type === 'PPIU').length;
    const pihk = queue.filter(item => item.license_type === 'PIHK').length;
    const oldest = queue.reduce(
      (max, item) => Math.max(max, Number(item.waiting_days || 0)),
      0
    );
    return { pending, expired, ppiu, pihk, oldest };
  }, [queue]);

  const preview = queue.slice(0, 5);

  if (loading && queue.length === 0 && !loadError) {
    return (
      <div className="card" role="status" style={{ padding: '40px', textAlign: 'center', color: 'var(--text-muted)' }}>
        Memuat ringkasan verifikasi izin...
      </div>
    );
  }

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '24px' }}>
      <div className="page-header">
        <div className="page-header-title">
          <p style={{ color: 'var(--role-accent)', fontWeight: 700, fontSize: '0.78rem', letterSpacing: '0.08em', textTransform: 'uppercase' }}>
            Verifikator Kemenhaj/Kemenag
          </p>
          <h1>Ringkasan Verifikasi Izin</h1>
          <p>
            {profile?.institution_name
              ? `${profile.institution_name} — tinjau izin PPIU/PIHK Travel yang menunggu keputusan.`
              : 'Tinjau izin PPIU/PIHK Travel yang menunggu keputusan.'}
          </p>
        </div>
        <div style={{ display: 'flex', gap: '10px', flexWrap: 'wrap' }}>
          <Link to={`${basePath}/antrean`} className="btn btn-primary btn-sm">
            <FileCheck2 size={16} />
            <span>Buka Antrean ({stats.pending})</span>
          </Link>
          <button type="button" onClick={loadQueue} disabled={loading} className="btn btn-secondary btn-sm">
            <RefreshCw size={16} />
            <span>{loading ? 'Memuat...' : 'Muat Ulang'}</span>
          </button>
        </div>
      </div>

      {loadError && (
        <div role="alert" style={{
          padding: '14px 16px',
          borderRadius: 'var(--radius-md)',
          background: '#fef2f2',
          border: '1px solid #fecaca',
          color: '#b91c1c',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          gap: '12px',
          flexWrap: 'wrap'
        }}>
          <span style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <AlertCircle size={18} />
            {loadError}
          </span>
          <button type="button" onClick={loadQueue} className="btn btn-secondary btn-sm">Coba Lagi</button>
        </div>
      )}

      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 210px), 1fr))', gap: '16px' }}>
        <StatCard
          title="Menunggu Keputusan"
          value={stats.pending}
          subtext="Izin PPIU/PIHK pending"
          icon={<Clock3 size={22} />}
        />
        <StatCard
          title="PPIU (Umrah)"
          value={stats.ppiu}
          subtext="Izin umrah pending"
          icon={<ShieldCheck size={22} />}
          variant="secondary"
        />
        <StatCard
          title="PIHK (Haji Khusus)"
          value={stats.pihk}
          subtext="Izin haji khusus pending"
          icon={<FileCheck2 size={22} />}
          variant="secondary"
        />
        <StatCard
          title="Menunggu Terlama"
          value={waitingLabel(stats.oldest)}
          subtext={stats.expired > 0 ? `${stats.expired} izin sudah kedaluwarsa` : 'Tidak ada izin kedaluwarsa'}
          icon={<Timer size={22} />}
          variant={stats.expired > 0 ? 'warning' : 'primary'}
        />
      </div>

      <div className="card" style={{ padding: 0, overflow: 'hidden' }}>
        <div style={{
          padding: '16px 18px',
          borderBottom: '1px solid var(--border-color)',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          gap: '12px',
          flexWrap: 'wrap'
        }}>
          <div>
            <h2 style={{ fontSize: '1.05rem' }}>Antrean Terbaru</h2>
            <p style={{ fontSize: '0.82rem', color: 'var(--text-muted)', marginTop: '2px' }}>
              Hanya data legal Travel. Tidak ada data jamaah, order, atau pembayaran.
            </p>
          </div>
          <Link to={`${basePath}/antrean`} className="btn btn-secondary btn-sm">
            <span>Lihat Semua</span>
            <ArrowRight size={15} />
          </Link>
        </div>

        {preview.length === 0 ? (
          <div style={{ padding: '40px 24px', textAlign: 'center', color: 'var(--text-muted)' }}>
            <CheckCircle2 size={36} aria-hidden="true" style={{ margin: '0 auto 10px', color: 'var(--role-accent)' }} />
            <p style={{ fontWeight: 600, color: 'var(--text-main)' }}>Tidak ada izin yang menunggu</p>
            <p style={{ fontSize: '0.86rem', marginTop: '4px' }}>
              Antrean akan terisi saat Travel mengajukan izin PPIU/PIHK baru.
            </p>
          </div>
        ) : (
          <div className="table-container" style={{ border: 0, borderRadius: 0 }}>
            <table className="data-table">
              <thead>
                <tr>
                  <th>Travel</th>
                  <th>Izin</th>
                  <th>Berlaku Sampai</th>
                  <th>Menunggu</th>
                  <th>Status</th>
                </tr>
              </thead>
              <tbody>
                {preview.map(item => {
                  const meta = licenseStatusMeta('pending');
                  return (
                    <tr key={item.license_id}>
                      <td>
                        <Link to={`${basePath}/travel/${item.travel_id}`} style={{ fontWeight: 650, color: 'var(--role-accent)' }}>
                          {item.travel_name}
                        </Link>
                        <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)' }}>{item.travel_address || '-'}</div>
                      </td>
                      <td>
                        <div style={{ fontWeight: 600 }}>{item.license_type}</div>
                        <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)' }}>{item.license_number}</div>
                      </td>
                      <td style={{ whiteSpace: 'nowrap' }}>{formatDate(item.expires_at)}</td>
                      <td style={{ whiteSpace: 'nowrap' }}>{waitingLabel(item.waiting_days)}</td>
                      <td>
                        {item.is_expired ? (
                          <span className="status-badge rejected" style={{ display: 'inline-flex', alignItems: 'center', gap: '4px' }}>
                            <XCircle size={13} />
                            <span>Kedaluwarsa</span>
                          </span>
                        ) : (
                          <span className={`status-badge ${meta.className}`}>{meta.label}</span>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>

      <div className="card" style={{ padding: '16px 18px', fontSize: '0.86rem', color: 'var(--text-secondary)' }}>
        <strong>Akses terbatas:</strong> verifikator hanya dapat melihat legalitas Travel dan riwayat
        keputusan izin. Data jamaah, order, dokumen jamaah, dan pembayaran tidak ditampilkan.
      </div>
    </div>
  );
}
