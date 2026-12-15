import React, { useCallback, useEffect, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import { AlertCircle, ArrowLeft, Eye, RefreshCw, Users } from 'lucide-react';
import { platformService } from '../../services/platformService';

function formatDate(value) {
  if (!value) return '-';
  return new Date(value).toLocaleDateString('id-ID', {
    day: 'numeric',
    month: 'short',
    year: 'numeric'
  });
}

function statusClass(status) {
  const clean = String(status || '').toLowerCase();
  if (clean.includes('perbaikan') || clean.includes('tolak')) return 'rejected';
  if (clean.includes('aktif') || clean.includes('selesai') || clean.includes('berangkat')) return 'verified';
  if (clean.includes('daftar') || clean.includes('menunggu') || clean.includes('verifikasi')) return 'pending';
  return 'neutral';
}

export default function PlatformTravelJamaah({ service = platformService, basePath = '/platform' }) {
  const { id } = useParams();
  const navigate = useNavigate();

  const [travel, setTravel] = useState(null);
  const [jamaah, setJamaah] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  const loadData = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');

      const [travelData, jamaahRows] = await Promise.all([
        service.getTravelById(id),
        service.getTravelJamaah(id)
      ]);

      if (!travelData) {
        setTravel(null);
        setJamaah([]);
        setLoadError('Data Travel tidak ditemukan.');
        return;
      }

      setTravel(travelData);
      setJamaah(jamaahRows || []);
    } catch (err) {
      setTravel(null);
      setJamaah([]);
      setLoadError(err.message || 'Gagal memuat daftar jamaah Travel.');
    } finally {
      setLoading(false);
    }
  }, [id, service]);

  useEffect(() => {
    loadData();
  }, [loadData]);

  if (loading && !travel) {
    return (
      <div className="card" role="status" style={{ padding: '40px', textAlign: 'center', color: 'var(--text-muted)' }}>
        Memuat daftar jamaah Travel...
      </div>
    );
  }

  if (loadError && !travel) {
    return (
      <div className="card" style={{ padding: '32px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: '8px', color: '#b91c1c', marginBottom: '16px' }}>
          <AlertCircle size={20} />
          <span>{loadError}</span>
        </div>
        <button type="button" onClick={() => navigate(`${basePath}/travel`)} className="btn btn-secondary btn-sm">
          <ArrowLeft size={16} />
          <span>Kembali ke Daftar Travel</span>
        </button>
      </div>
    );
  }

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      <div className="page-header">
        <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
          <button
            type="button"
            onClick={() => navigate(`${basePath}/travel/${travel.id}`)}
            className="btn btn-secondary btn-sm"
          >
            <ArrowLeft size={16} />
            <span>Kembali</span>
          </button>
          <div>
            <h1 style={{ fontSize: '1.35rem', marginBottom: '2px' }}>Jamaah {travel.name}</h1>
            <p style={{ fontSize: '0.84rem', color: 'var(--text-muted)' }}>
              Daftar jamaah terdaftar pada Travel ini.
            </p>
          </div>
        </div>

        <div style={{ display: 'flex', gap: '10px', flexWrap: 'wrap', alignItems: 'center' }}>
          <span className="status-badge neutral" style={{ display: 'inline-flex', alignItems: 'center', gap: '6px' }}>
            <Eye size={14} />
            <span>Hanya baca</span>
          </span>
          <button type="button" onClick={loadData} disabled={loading} className="btn btn-secondary btn-sm">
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

      <div className="card" style={{ padding: '14px 16px', color: 'var(--text-secondary)', fontSize: '0.86rem' }}>
        Platform Admin hanya memantau daftar ini. Pendaftaran, perubahan data, dan verifikasi
        dokumen jamaah dilakukan oleh Travel pemilik melalui portal Travel.
      </div>

      <div className="card" style={{ padding: 0, overflow: 'hidden' }}>
        {jamaah.length === 0 ? (
          <div style={{ padding: '40px 24px', textAlign: 'center', color: 'var(--text-muted)' }}>
            <Users size={34} aria-hidden="true" style={{ margin: '0 auto 10px', opacity: 0.45 }} />
            <p style={{ fontWeight: 600, color: 'var(--text-main)' }}>Belum ada jamaah terdaftar</p>
            <p style={{ fontSize: '0.86rem', marginTop: '4px' }}>
              Jamaah yang didaftarkan Travel akan tampil di sini.
            </p>
          </div>
        ) : (
          <>
            <div style={{
              padding: '14px 18px',
              borderBottom: '1px solid var(--border-color)',
              color: 'var(--text-muted)',
              fontSize: '0.84rem'
            }}>
              Menampilkan <strong style={{ color: 'var(--text-main)' }}>{jamaah.length}</strong> jamaah
              <span style={{ display: 'block', marginTop: '3px', fontSize: '0.75rem' }}>
                NIK, paspor, kontak, dokumen, dan pembayaran tidak ditampilkan di halaman ini.
              </span>
            </div>
            <div className="table-container" style={{ border: 0, borderRadius: 0 }}>
              <table className="data-table">
                <thead>
                  <tr>
                    <th>Nama Jamaah</th>
                    <th>Paket</th>
                    <th>Status</th>
                    <th>Tanggal Daftar</th>
                  </tr>
                </thead>
                <tbody>
                  {jamaah.map((row) => (
                    <tr key={row.jamaah_id}>
                      <td style={{ fontWeight: 600 }}>{row.full_name || 'Jamaah'}</td>
                      <td>{row.package_name || 'Belum memilih paket'}</td>
                      <td>
                        <span className={`status-badge ${statusClass(row.jamaah_status)}`}>
                          {row.jamaah_status || 'Belum tersedia'}
                        </span>
                      </td>
                      <td style={{ whiteSpace: 'nowrap', color: 'var(--text-muted)', fontSize: '0.84rem' }}>
                        {formatDate(row.registered_at)}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </>
        )}
      </div>
    </div>
  );
}
