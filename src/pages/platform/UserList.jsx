import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { AlertCircle, Building2, Eye, RefreshCw, Search, Users } from 'lucide-react';
import { platformService, TRAVEL_VERIFICATION_STATUSES } from '../../services/platformService';

const STATUS_LABEL = {
  draft: 'Draft',
  pending: 'Menunggu Verifikasi',
  verified: 'Terverifikasi',
  rejected: 'Ditolak',
  suspended: 'Ditangguhkan'
};

const STATUS_CLASS = {
  draft: 'neutral',
  pending: 'pending',
  verified: 'verified',
  rejected: 'rejected',
  suspended: 'rejected'
};

const DEFAULT_STATUS_FILTER = 'all';

function formatDate(value) {
  if (!value) return '-';
  return new Date(value).toLocaleDateString('id-ID', {
    day: 'numeric',
    month: 'short',
    year: 'numeric'
  });
}

export default function PlatformUserList({ service = platformService, basePath = '/platform' }) {
  const navigate = useNavigate();
  const [travels, setTravels] = useState([]);
  const [statusFilter, setStatusFilter] = useState(DEFAULT_STATUS_FILTER);
  const [search, setSearch] = useState('');
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  const loadTravels = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');
      setTravels(await service.getTravels());
    } catch (err) {
      setTravels([]);
      setLoadError(err.message || 'Gagal memuat akun Travel.');
    } finally {
      setLoading(false);
    }
  }, [service]);

  useEffect(() => {
    loadTravels();
  }, [loadTravels]);

  const filteredTravels = useMemo(() => {
    const query = search.trim().toLocaleLowerCase('id-ID');

    return travels.filter(travel => {
      const matchesStatus = statusFilter === DEFAULT_STATUS_FILTER
        || travel.verification_status === statusFilter;

      if (!matchesStatus) return false;
      if (!query) return true;

      return [
        travel.name,
        travel.owner?.full_name,
        travel.email,
        travel.phone,
        travel.slug
      ].some(value => String(value || '').toLocaleLowerCase('id-ID').includes(query));
    });
  }, [travels, search, statusFilter]);

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      <div className="page-header">
        <div className="page-header-title">
          <p style={{ color: 'var(--role-accent)', fontWeight: 700, fontSize: '0.78rem', letterSpacing: '0.08em', textTransform: 'uppercase' }}>
            Direktori Akun
          </p>
          <h1>Akun Travel</h1>
          <p>
            Kelola akun biro perjalanan. Untuk melihat jamaah, buka detail Travel
            dalam mode hanya baca.
          </p>
        </div>
        <button type="button" onClick={loadTravels} disabled={loading} className="btn btn-secondary btn-sm">
          <RefreshCw size={16} />
          <span>{loading ? 'Memuat...' : 'Muat Ulang'}</span>
        </button>
      </div>

      <div role="note" className="card" style={{ padding: '14px 16px', color: 'var(--text-secondary)', fontSize: '0.86rem' }}>
        Halaman ini hanya menampilkan akun Travel. Platform Admin tidak mengelola data pribadi
        jamaah; pendaftaran dan pengelolaannya dilakukan oleh masing-masing Travel. Gunakan
        tombol <strong>Jamaah</strong> untuk melihat daftar jamaah secara hanya-baca.
      </div>

      <section className="card" aria-label="Pencarian dan filter akun Travel" style={{ padding: '16px' }}>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 240px), 1fr))', gap: '12px' }}>
          <label style={{ position: 'relative', display: 'block' }}>
            <Search size={17} aria-hidden="true" style={{ position: 'absolute', left: '12px', top: '50%', transform: 'translateY(-50%)', color: 'var(--text-muted)' }} />
            <input
              type="search"
              className="form-input"
              value={search}
              onChange={(event) => setSearch(event.target.value)}
              placeholder="Cari nama Travel, pemilik, atau kontak"
              aria-label="Cari akun Travel"
              style={{ width: '100%', paddingLeft: '38px' }}
            />
          </label>
          <label style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Building2 size={17} aria-hidden="true" style={{ color: 'var(--text-muted)', flexShrink: 0 }} />
            <select
              className="form-input"
              value={statusFilter}
              onChange={(event) => setStatusFilter(event.target.value)}
              aria-label="Filter status Travel"
              style={{ width: '100%' }}
            >
              <option value="all">Semua Status</option>
              {TRAVEL_VERIFICATION_STATUSES.map(status => (
                <option key={status} value={status}>{STATUS_LABEL[status] || status}</option>
              ))}
            </select>
          </label>
        </div>
      </section>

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
          <button type="button" onClick={loadTravels} className="btn btn-secondary btn-sm">Coba Lagi</button>
        </div>
      )}

      <div className="card" style={{ padding: 0, overflow: 'hidden' }}>
        {!loadError && loading ? (
          <div role="status" style={{ padding: '36px', textAlign: 'center', color: 'var(--text-muted)' }}>
            Memuat akun Travel...
          </div>
        ) : !loadError && filteredTravels.length === 0 ? (
          <div style={{ padding: '40px 24px', textAlign: 'center', color: 'var(--text-muted)' }}>
            <Building2 size={34} aria-hidden="true" style={{ margin: '0 auto 10px', opacity: 0.45 }} />
            <p style={{ fontWeight: 600, color: 'var(--text-main)' }}>
              {travels.length === 0 ? 'Belum ada akun Travel' : 'Tidak ada Travel yang cocok'}
            </p>
            <p style={{ fontSize: '0.86rem', marginTop: '4px' }}>
              {travels.length === 0
                ? 'Akun Travel yang terdaftar akan tampil di sini.'
                : 'Ubah kata kunci pencarian atau filter status.'}
            </p>
          </div>
        ) : !loadError && (
          <>
            <div style={{ padding: '14px 18px', borderBottom: '1px solid var(--border-color)', color: 'var(--text-muted)', fontSize: '0.84rem' }}>
              Menampilkan <strong style={{ color: 'var(--text-main)' }}>{filteredTravels.length}</strong> dari {travels.length} akun Travel
              <span style={{ display: 'block', marginTop: '3px', fontSize: '0.75rem' }}>
                Platform Admin hanya melihat jumlah jamaah. Data pribadi jamaah tidak ditampilkan di sini.
              </span>
            </div>
            <div className="table-container" style={{ border: 0, borderRadius: 0 }}>
              <table className="data-table">
                <thead>
                  <tr>
                    <th>Nama Travel</th>
                    <th>Pemilik</th>
                    <th>Jamaah</th>
                    <th>Paket</th>
                    <th>Status</th>
                    <th>Tanggal Daftar</th>
                    <th style={{ textAlign: 'right' }}>Aksi</th>
                  </tr>
                </thead>
                <tbody>
                  {filteredTravels.map((travel) => (
                    <tr key={travel.id}>
                      <td>
                        <div style={{ fontWeight: 650 }}>{travel.name || '-'}</div>
                        <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)' }}>
                          {travel.email || travel.phone || 'Kontak belum tersedia'}
                        </div>
                      </td>
                      <td>{travel.owner?.full_name || '-'}</td>
                      <td style={{ fontWeight: 650 }}>{travel.jamaah_count ?? 0}</td>
                      <td>{travel.package_count ?? 0}</td>
                      <td>
                        <span className={`status-badge ${STATUS_CLASS[travel.verification_status] || 'neutral'}`}>
                          {STATUS_LABEL[travel.verification_status] || travel.verification_status || '-'}
                        </span>
                      </td>
                      <td style={{ whiteSpace: 'nowrap', color: 'var(--text-muted)', fontSize: '0.84rem' }}>
                        {formatDate(travel.created_at)}
                      </td>
                      <td>
                        <div style={{ display: 'flex', gap: '6px', justifyContent: 'flex-end', flexWrap: 'wrap' }}>
                          <button
                            type="button"
                            onClick={() => navigate(`${basePath}/travel/${travel.id}`)}
                            className="btn btn-secondary btn-sm"
                          >
                            <Eye size={15} />
                            <span>Detail</span>
                          </button>
                          <button
                            type="button"
                            onClick={() => navigate(`${basePath}/travel/${travel.id}/jamaah`)}
                            className="btn btn-secondary btn-sm"
                          >
                            <Users size={15} />
                            <span>Jamaah</span>
                          </button>
                        </div>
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
