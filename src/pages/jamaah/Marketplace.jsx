import React, { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { AlertCircle, CalendarDays, Clock3, Search, ShoppingBag, Users } from 'lucide-react';
import { useAuth } from '../../hooks/useAuth';
import { DEMO_PACKAGE, packageService } from '../../services/packageService';

export function filterMarketplacePackages(packages = [], filters = {}) {
  const search = String(filters.search || '').trim().toLowerCase();
  const maxPrice = Number(filters.maxPrice || 0);
  const maxDuration = Number(filters.maxDuration || 0);

  return (packages || []).filter(pkg => {
    const matchesSearch = !search || [
      pkg.name,
      pkg.nama,
      pkg.type,
      pkg.tipe,
      pkg.travel_name
    ].some(value => String(value || '').toLowerCase().includes(search));
    const matchesType = !filters.type || (pkg.type || pkg.tipe) === filters.type;
    const matchesPrice = !maxPrice || Number(pkg.price || pkg.harga || 0) <= maxPrice;
    const matchesDuration = !maxDuration || Number(pkg.duration || pkg.durasi_hari || 0) <= maxDuration;
    const departure = pkg.departure_date || pkg.tanggal_keberangkatan;
    const matchesDate = !filters.departureMonth || (String(departure).slice(0, 7) === filters.departureMonth);
    return matchesSearch && matchesType && matchesPrice && matchesDuration && matchesDate;
  });
}

export default function JamaahMarketplace() {
  const { profile, user } = useAuth();
  const [packages, setPackages] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [search, setSearch] = useState('');
  const [type, setType] = useState('');
  const [maxPrice, setMaxPrice] = useState('');
  const [maxDuration, setMaxDuration] = useState('');
  const [departureMonth, setDepartureMonth] = useState('');

  async function loadPackages() {
    setLoading(true);
    setLoadError('');
    try {
      const isDemo = (profile?.id && String(profile.id).startsWith('demo-'))
        || (user?.id && String(user.id).startsWith('demo-'));
      const data = isDemo ? [DEMO_PACKAGE] : await packageService.getPublicPackages();
      setPackages((data || []).filter(pkg => pkg.is_published !== false));
    } catch (error) {
      setLoadError(error.message || 'Gagal memuat paket perjalanan.');
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    loadPackages();
  }, [profile?.id, user?.id]);

  const types = useMemo(() =>
    [...new Set(packages.map(pkg => pkg.type || pkg.tipe).filter(Boolean))].sort(),
  [packages]);

  const filtered = useMemo(() => filterMarketplacePackages(packages, {
    search,
    type,
    maxPrice,
    maxDuration,
    departureMonth
  }), [packages, search, type, maxPrice, maxDuration, departureMonth]);

  return (
    <div>
      <div className="page-header">
        <div className="page-header-title">
          <h1>Marketplace Paket Haji & Umrah</h1>
          <p>Temukan paket yang dipublikasikan Travel terverifikasi SAFAR.</p>
        </div>
      </div>

      {loadError && (
        <div className="alert alert-error" role="alert">
          <AlertCircle size={18} />
          <span>{loadError}</span>
          <button type="button" className="btn btn-secondary btn-sm" onClick={loadPackages}>Coba lagi</button>
        </div>
      )}

      <div className="card marketplace-filter-card">
        <div className="marketplace-search">
          <Search size={18} />
          <input
            type="search"
            className="form-input"
            placeholder="Cari paket atau Travel..."
            aria-label="Cari paket perjalanan"
            value={search}
            onChange={event => setSearch(event.target.value)}
          />
        </div>
        <select className="form-select" value={type} onChange={event => setType(event.target.value)} aria-label="Filter kategori paket">
          <option value="">Semua kategori</option>
          {types.map(item => <option key={item} value={item}>{item}</option>)}
        </select>
        <select className="form-select" value={maxPrice} onChange={event => setMaxPrice(event.target.value)} aria-label="Filter harga maksimum">
          <option value="">Semua harga</option>
          <option value="30000000">Hingga Rp30 juta</option>
          <option value="50000000">Hingga Rp50 juta</option>
          <option value="100000000">Hingga Rp100 juta</option>
        </select>
        <select className="form-select" value={maxDuration} onChange={event => setMaxDuration(event.target.value)} aria-label="Filter durasi maksimum">
          <option value="">Semua durasi</option>
          <option value="12">Hingga 12 hari</option>
          <option value="21">Hingga 21 hari</option>
          <option value="30">Hingga 30 hari</option>
        </select>
        <input
          type="month"
          className="form-input"
          value={departureMonth}
          onChange={event => setDepartureMonth(event.target.value)}
          aria-label="Filter bulan keberangkatan"
        />
      </div>

      {loading ? (
        <div className="card marketplace-empty">Memuat paket perjalanan...</div>
      ) : !loadError && filtered.length === 0 ? (
        <div className="card marketplace-empty">
          <ShoppingBag size={40} />
          <h3>{packages.length === 0 ? 'Belum Ada Paket Terverifikasi' : 'Tidak Ada Paket yang Cocok'}</h3>
          <p>
            {packages.length === 0
              ? 'Paket akan muncul di sini setelah travel terverifikasi menerbitkan paket yang disetujui Kemenhaj.'
              : 'Ubah pencarian atau filter untuk melihat paket lainnya.'}
          </p>
        </div>
      ) : (
        <div className="marketplace-grid">
          {filtered.map(pkg => {
            const name = pkg.name || pkg.nama;
            const price = Number(pkg.price || pkg.harga || 0);
            const duration = pkg.duration || pkg.durasi_hari;
            const departure = pkg.departure_date || pkg.tanggal_keberangkatan;
            const quota = pkg.quota ?? pkg.kuota;
            const remaining = pkg.sisa_kuota ?? (quota !== null ? Math.max(0, quota - (pkg.terisi || 0)) : null);
            return (
              <article className="card marketplace-card" key={pkg.id}>
                <div className="marketplace-photo" aria-label="Foto paket belum tersedia">
                  <ShoppingBag size={34} />
                  <span>Foto belum tersedia</span>
                </div>
                <div className="marketplace-card-body">
                  <div className="marketplace-badges">
                    <span className="status-badge verified">{pkg.type || pkg.tipe || 'Kategori belum tersedia'}</span>
                    {pkg.is_penuh ? <span className="status-badge rejected">Kuota penuh</span> : <span className="status-badge pending">Publikasi Travel</span>}
                  </div>
                  <h2>{name}</h2>
                  <p className="marketplace-travel">Diselenggarakan oleh <strong>{pkg.travel_name || 'Nama Travel belum tersedia'}</strong></p>
                  <div className="marketplace-price">Rp {price.toLocaleString('id-ID')}</div>
                  <div className="marketplace-meta">
                    <span><Clock3 size={16} /> {duration ? `${duration} hari` : 'Durasi belum tersedia'}</span>
                    <span><CalendarDays size={16} /> {departure ? new Date(departure).toLocaleDateString('id-ID', { day: 'numeric', month: 'long', year: 'numeric' }) : 'Tanggal belum tersedia'}</span>
                    <span><Users size={16} /> {remaining === null ? 'Kuota belum tersedia' : `Sisa ${remaining} kursi`}</span>
                  </div>
                  <Link
                    to={`/jamaah/marketplace/paket/${pkg.id}`}
                    className="btn btn-primary marketplace-detail-button"
                  >
                    Lihat Detail Paket
                  </Link>
                </div>
              </article>
            );
          })}
        </div>
      )}
    </div>
  );
}
