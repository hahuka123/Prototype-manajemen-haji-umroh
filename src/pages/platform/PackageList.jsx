import React, { useState, useEffect, useCallback, useMemo } from 'react';
import { AlertCircle, CalendarDays, Package, RefreshCw, Search } from 'lucide-react';
import { platformService } from '../../services/platformService';

function packageTravel(item) {
  return Array.isArray(item.travel) ? item.travel[0] : item.travel;
}

function formatPrice(value) {
  const amount = Number(value);
  if (!Number.isFinite(amount)) return '-';
  return new Intl.NumberFormat('id-ID', {
    style: 'currency',
    currency: 'IDR',
    maximumFractionDigits: 0
  }).format(amount);
}

function formatDate(value) {
  if (!value) return '-';
  const [year, month, day] = String(value).slice(0, 10).split('-');
  return year && month && day ? `${day}/${month}/${year}` : String(value);
}

export default function PlatformPackageList({ service = platformService }) {
  const [packages, setPackages] = useState([]);
  const [publicationFilter, setPublicationFilter] = useState('all');
  const [search, setSearch] = useState('');
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [actionError, setActionError] = useState('');
  const [actionSuccess, setActionSuccess] = useState('');
  const [processingId, setProcessingId] = useState('');

  const loadPackages = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');
      setActionError('');
      setPackages(await service.getAllPackages({
        isPublished: publicationFilter === 'all' ? 'all' : publicationFilter === 'published'
      }));
    } catch (err) {
      setPackages([]);
      setLoadError(err.message || 'Gagal memuat daftar paket platform.');
    } finally {
      setLoading(false);
    }
  }, [service, publicationFilter]);

  useEffect(() => {
    loadPackages();
  }, [loadPackages]);

  const filteredPackages = useMemo(() => {
    const query = search.trim().toLocaleLowerCase('id-ID');
    if (!query) return packages;
    return packages.filter((item) => {
      const travel = packageTravel(item);
      return [item.name, item.type, travel?.name, travel?.slug]
        .some(value => String(value || '').toLocaleLowerCase('id-ID').includes(query));
    });
  }, [packages, search]);

  async function handlePublicationChange(item) {
    const nextPublished = !item.is_published;
    const verb = nextPublished ? 'mempublikasikan' : 'menyembunyikan';
    if (!window.confirm(`Apakah Anda yakin ingin ${verb} paket "${item.name}"?`)) return;

    try {
      setProcessingId(item.id);
      setActionError('');
      setActionSuccess('');
      const updatedPackage = await service.updatePackagePublication(item.id, nextPublished);
      setPackages(current => {
        const updatedItems = current.map(currentItem => (
        currentItem.id === item.id ? updatedPackage : currentItem
        ));
        return publicationFilter === 'all'
          ? updatedItems
          : updatedItems.filter(currentItem => currentItem.is_published === (publicationFilter === 'published'));
      });
      setActionSuccess(`Status publikasi paket "${item.name}" berhasil diperbarui.`);
    } catch (err) {
      setActionError(err.message || 'Gagal memperbarui status publikasi paket.');
    } finally {
      setProcessingId('');
    }
  }

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      <div className="page-header">
        <div className="page-header-title">
          <p style={{ color: 'var(--role-accent)', fontWeight: 700, fontSize: '0.78rem', letterSpacing: '0.08em', textTransform: 'uppercase' }}>
            Katalog lintas Travel
          </p>
          <h1>Pengawasan Paket</h1>
          <p>Pantau informasi paket dan status publikasi yang tersimpan di platform.</p>
        </div>
        <button type="button" onClick={loadPackages} disabled={loading} className="btn btn-secondary btn-sm">
          <RefreshCw size={16} />
          <span>{loading ? 'Memuat...' : 'Muat Ulang'}</span>
        </button>
      </div>

      <section className="card" aria-label="Pencarian dan filter paket" style={{ padding: '16px' }}>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 240px), 1fr))', gap: '12px' }}>
          <label style={{ position: 'relative', display: 'block' }}>
            <Search size={17} aria-hidden="true" style={{ position: 'absolute', left: '12px', top: '50%', transform: 'translateY(-50%)', color: 'var(--text-muted)' }} />
            <input
              type="search"
              className="form-input"
              value={search}
              onChange={(event) => setSearch(event.target.value)}
              placeholder="Cari nama paket atau Travel"
              aria-label="Cari paket"
              style={{ width: '100%', paddingLeft: '38px' }}
            />
          </label>
          <label style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Package size={17} aria-hidden="true" style={{ color: 'var(--text-muted)', flexShrink: 0 }} />
            <select
              className="form-input"
              value={publicationFilter}
              onChange={(event) => setPublicationFilter(event.target.value)}
              aria-label="Filter status publikasi"
              style={{ width: '100%' }}
            >
              <option value="all">Semua Status Publikasi</option>
              <option value="published">Dipublikasikan</option>
              <option value="unpublished">Belum Dipublikasikan</option>
            </select>
          </label>
        </div>
      </section>

      {actionError && (
        <div role="alert" style={{ padding: '12px 16px', background: '#fef2f2', border: '1px solid #fecaca', borderRadius: 'var(--radius-md)', color: '#b91c1c', fontSize: '0.88rem' }}>
          {actionError}
        </div>
      )}
      {actionSuccess && (
        <div role="status" style={{ padding: '12px 16px', background: '#ecfdf5', border: '1px solid #a7f3d0', borderRadius: 'var(--radius-md)', color: '#065f46', fontSize: '0.88rem' }}>
          {actionSuccess}
        </div>
      )}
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
          <button type="button" onClick={loadPackages} className="btn btn-secondary btn-sm">Coba Lagi</button>
        </div>
      )}

      <div className="card" style={{ padding: 0, overflow: 'hidden' }}>
        {!loadError && loading ? (
          <div role="status" style={{ padding: '36px', textAlign: 'center', color: 'var(--text-muted)' }}>
            Memuat daftar paket...
          </div>
        ) : !loadError && filteredPackages.length === 0 ? (
          <div style={{ padding: '40px 24px', textAlign: 'center', color: 'var(--text-muted)' }}>
            <Package size={34} aria-hidden="true" style={{ margin: '0 auto 10px', opacity: 0.45 }} />
            <p style={{ fontWeight: 600, color: 'var(--text-main)' }}>
              {packages.length === 0 && publicationFilter === 'all' ? 'Belum ada data paket' : 'Tidak ada paket yang cocok'}
            </p>
            <p style={{ fontSize: '0.86rem', marginTop: '4px' }}>
              {packages.length === 0 && publicationFilter === 'all'
                ? 'Paket yang tersedia akan tampil di sini.'
                : 'Ubah kata kunci pencarian atau filter publikasi.'}
            </p>
          </div>
        ) : !loadError && (
          <>
            <div style={{ padding: '14px 18px', borderBottom: '1px solid var(--border-color)', color: 'var(--text-muted)', fontSize: '0.84rem' }}>
              Menampilkan <strong style={{ color: 'var(--text-main)' }}>{filteredPackages.length}</strong> dari {packages.length} paket
              <span style={{ display: 'block', marginTop: '3px', fontSize: '0.75rem' }}>Geser tabel secara horizontal pada layar kecil untuk melihat seluruh kolom.</span>
            </div>
            <div className="table-container" style={{ border: 0, borderRadius: 0 }}>
              <table className="data-table">
                <thead>
                  <tr>
                    <th>Paket</th>
                    <th>Travel</th>
                    <th>Harga</th>
                    <th>Keberangkatan</th>
                    <th>Durasi / Kuota</th>
                    <th>Status &amp; Aksi</th>
                  </tr>
                </thead>
                <tbody>
                  {filteredPackages.map((item) => {
                    const travel = packageTravel(item);
                    return (
                      <tr key={item.id}>
                        <td>
                          <div style={{ fontWeight: 650 }}>{item.name || '-'}</div>
                          <div style={{ color: 'var(--text-muted)', fontSize: '0.78rem' }}>{item.type || 'Jenis tidak tersedia'}</div>
                        </td>
                        <td>
                          <div style={{ fontWeight: 550 }}>{travel?.name || 'Travel tidak tersedia'}</div>
                          {travel?.verification_status && (
                            <div style={{ color: 'var(--text-muted)', fontSize: '0.78rem' }}>
                              Verifikasi: {travel.verification_status}
                            </div>
                          )}
                        </td>
                        <td style={{ whiteSpace: 'nowrap', fontWeight: 600 }}>{formatPrice(item.price)}</td>
                        <td style={{ whiteSpace: 'nowrap', fontSize: '0.84rem' }}>
                          <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
                            <CalendarDays size={14} aria-hidden="true" style={{ color: 'var(--text-muted)' }} />
                            {formatDate(item.departure_date)}
                          </div>
                          <div style={{ color: 'var(--text-muted)', paddingLeft: '20px', fontSize: '0.78rem' }}>
                            s.d. {formatDate(item.return_date)}
                          </div>
                        </td>
                        <td style={{ fontSize: '0.84rem', whiteSpace: 'nowrap' }}>
                          <div>{item.duration ? `${item.duration} hari` : '-'}</div>
                          <div style={{ color: 'var(--text-muted)', fontSize: '0.78rem' }}>Kuota: {item.quota ?? '-'}</div>
                        </td>
                        <td>
                          <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-start', gap: '8px' }}>
                            <span className={`status-badge ${item.is_published ? 'verified' : 'neutral'}`}>
                              {item.is_published ? 'Dipublikasikan' : 'Belum dipublikasikan'}
                            </span>
                            <button
                              type="button"
                              className={`btn btn-sm ${item.is_published ? 'btn-secondary' : 'btn-primary'}`}
                              onClick={() => handlePublicationChange(item)}
                              disabled={Boolean(processingId)}
                              aria-label={`${item.is_published ? 'Sembunyikan' : 'Publikasikan'} paket ${item.name || ''}`}
                            >
                              {processingId === item.id
                                ? 'Memproses...'
                                : item.is_published ? 'Sembunyikan' : 'Publikasikan'}
                            </button>
                          </div>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          </>
        )}
      </div>
    </div>
  );
}
