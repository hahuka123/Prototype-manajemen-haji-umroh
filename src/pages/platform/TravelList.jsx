import React, { useState, useEffect, useCallback, useMemo } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { platformService, TRAVEL_VERIFICATION_STATUSES } from '../../services/platformService';
import { AlertCircle, Building2, Eye, Filter, RefreshCw, Search, Users } from 'lucide-react';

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

function formatDate(value) {
  if (!value) return '-';
  return new Date(value).toLocaleDateString('id-ID', {
    day: 'numeric',
    month: 'short',
    year: 'numeric'
  });
}

export default function PlatformTravelList({ service = platformService, basePath = '/platform' }) {
  const navigate = useNavigate();
  const [searchParams, setSearchParams] = useSearchParams();
  const requestedStatus = searchParams.get('status') || 'all';
  const initialStatus = TRAVEL_VERIFICATION_STATUSES.includes(requestedStatus) ? requestedStatus : 'all';

  const [statusFilter, setStatusFilter] = useState(initialStatus);
  const [search, setSearch] = useState('');
  const [travels, setTravels] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  useEffect(() => {
    setStatusFilter(initialStatus);
  }, [initialStatus]);

  const loadTravels = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');
      setTravels(await service.getTravels({ status: statusFilter }));
    } catch (err) {
      setTravels([]);
      setLoadError(err.message || 'Gagal memuat daftar Travel.');
    } finally {
      setLoading(false);
    }
  }, [service, statusFilter]);

  useEffect(() => {
    loadTravels();
  }, [loadTravels]);

  const filteredTravels = useMemo(() => {
    const query = search.trim().toLocaleLowerCase('id-ID');
    if (!query) return travels;
    return travels.filter((travel) => [
      travel.name,
      travel.email,
      travel.phone,
      travel.ppiu_number,
      travel.pihk_number,
      travel.owner?.full_name,
      travel.owner?.phone
    ].some(value => String(value || '').toLocaleLowerCase('id-ID').includes(query)));
  }, [travels, search]);

  function handleFilterChange(nextStatus) {
    setStatusFilter(nextStatus);
    if (nextStatus === 'all') {
      setSearchParams({});
    } else {
      setSearchParams({ status: nextStatus });
    }
  }

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      <div className="page-header">
        <div className="page-header-title">
          <p style={{ color: 'var(--role-accent)', fontWeight: 700, fontSize: '0.78rem', letterSpacing: '0.08em', textTransform: 'uppercase' }}>
            Administrasi Travel
          </p>
          <h1>Manajemen Travel</h1>
          <p>Tinjau data biro perjalanan, pantau jumlah jamaah terdaftar, dan tindak lanjuti status verifikasi.</p>
        </div>
        <button type="button" onClick={loadTravels} disabled={loading} className="btn btn-secondary btn-sm">
          <RefreshCw size={16} />
          <span>{loading ? 'Memuat...' : 'Muat Ulang'}</span>
        </button>
      </div>

      <section className="card" aria-label="Pencarian dan filter Travel" style={{ padding: '16px' }}>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 240px), 1fr))', gap: '12px' }}>
          <label style={{ position: 'relative', display: 'block' }}>
            <Search size={17} aria-hidden="true" style={{ position: 'absolute', left: '12px', top: '50%', transform: 'translateY(-50%)', color: 'var(--text-muted)' }} />
            <input
              type="search"
              className="form-input"
              value={search}
              onChange={(event) => setSearch(event.target.value)}
              placeholder="Cari nama, pemilik, kontak, atau nomor izin"
              aria-label="Cari Travel"
              style={{ width: '100%', paddingLeft: '38px' }}
            />
          </label>
          <label style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Filter size={17} aria-hidden="true" style={{ color: 'var(--text-muted)', flexShrink: 0 }} />
            <select
              className="form-input"
              value={statusFilter}
              onChange={(event) => handleFilterChange(event.target.value)}
              aria-label="Filter status verifikasi Travel"
              style={{ width: '100%' }}
            >
              <option value="all">Semua Status</option>
              {TRAVEL_VERIFICATION_STATUSES.map(status => (
                <option key={status} value={status}>{STATUS_LABEL[status]}</option>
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
          flexWrap: 'wrap',
          fontSize: '0.9rem'
        }}>
          <span style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <AlertCircle size={18} />
            {loadError}
          </span>
          <button type="button" onClick={loadTravels} className="btn btn-secondary btn-sm">Coba Lagi</button>
        </div>
      )}

      <div className="card" style={{ padding: '0', overflow: 'hidden' }}>
        {!loadError && loading ? (
          <div role="status" style={{ padding: '36px', textAlign: 'center', color: 'var(--text-muted)' }}>
            Memuat daftar Travel...
          </div>
        ) : !loadError && filteredTravels.length === 0 ? (
          <div style={{ padding: '40px 24px', textAlign: 'center', color: 'var(--text-muted)' }}>
            <Building2 size={34} aria-hidden="true" style={{ margin: '0 auto 10px', opacity: 0.45 }} />
            <p style={{ fontWeight: 600, color: 'var(--text-main)' }}>
              {travels.length === 0 ? 'Belum ada Travel untuk status ini' : 'Tidak ada hasil yang cocok'}
            </p>
            <p style={{ fontSize: '0.86rem', marginTop: '4px' }}>
              {travels.length === 0 ? 'Data Travel akan tampil di sini setelah tersedia.' : 'Ubah kata kunci pencarian atau filter status.'}
            </p>
          </div>
        ) : !loadError && (
          <>
            <div style={{ padding: '14px 18px', borderBottom: '1px solid var(--border-color)', color: 'var(--text-muted)', fontSize: '0.84rem' }}>
              Menampilkan <strong style={{ color: 'var(--text-main)' }}>{filteredTravels.length}</strong> dari {travels.length} Travel
              <span style={{ display: 'block', marginTop: '3px', fontSize: '0.75rem' }}>
                Data jamaah dikelola oleh masing-masing Travel. Platform Admin memantau jumlahnya tanpa mengubah data jamaah.
              </span>
              <span style={{ display: 'block', marginTop: '3px', fontSize: '0.75rem' }}>Geser tabel secara horizontal pada layar kecil untuk melihat seluruh kolom.</span>
            </div>
            <div className="table-container" style={{ border: 0, borderRadius: 0 }}>
              <table className="data-table">
                <thead>
                  <tr>
                    <th>Nama Travel</th>
                    <th>Pemilik</th>
                    <th>Jamaah</th>
                    <th>Izin PPIU / PIHK</th>
                    <th>Status Verifikasi</th>
                    <th>Tanggal Daftar</th>
                    <th style={{ textAlign: 'right' }}>Aksi</th>
                  </tr>
                </thead>
                <tbody>
                  {filteredTravels.map((travel) => (
                    <tr key={travel.id}>
                      <td>
                        <div style={{ fontWeight: 650 }}>{travel.name || '-'}</div>
                        <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)' }}>{travel.email || travel.phone || '-'}</div>
                      </td>
                      <td>{travel.owner?.full_name || '-'}</td>
                      <td>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '6px', fontWeight: 650 }}>
                          <Users size={15} aria-hidden="true" style={{ color: 'var(--text-muted)' }} />
                          <span>{travel.jamaah_count ?? 0}</span>
                        </div>
                        <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)' }}>jamaah terdaftar</div>
                      </td>
                      <td style={{ fontSize: '0.84rem' }}>
                        <div>PPIU: {travel.ppiu_number || '-'}</div>
                        {travel.pihk_number && <div style={{ color: 'var(--text-muted)' }}>PIHK: {travel.pihk_number}</div>}
                      </td>
                      <td>
                        <span className={`status-badge ${STATUS_CLASS[travel.verification_status] || 'neutral'}`}>
                          {STATUS_LABEL[travel.verification_status] || travel.verification_status || 'Tidak tersedia'}
                        </span>
                      </td>
                      <td style={{ fontSize: '0.84rem', color: 'var(--text-muted)', whiteSpace: 'nowrap' }}>
                        {formatDate(travel.created_at)}
                      </td>
                      <td style={{ textAlign: 'right' }}>
                        <button
                          type="button"
                          onClick={() => navigate(`${basePath}/travel/${travel.id}`)}
                          className="btn btn-secondary btn-sm"
                          aria-label={`Lihat detail ${travel.name || 'Travel'}`}
                        >
                          <Eye size={15} />
                          <span>Detail</span>
                        </button>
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
