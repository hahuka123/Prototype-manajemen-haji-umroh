import React, { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  AlertCircle,
  Building2,
  MapPin,
  Search,
  ShieldCheck,
  ShoppingBag,
  Star
} from 'lucide-react';
import { useAuth } from '../../hooks/useAuth';
import { DEMO_TRAVEL, packageService } from '../../services/packageService';
import { filterPublicTravels } from '../../services/marketplaceDirectory';

export default function JamaahMarketplace() {
  const { profile, user } = useAuth();
  const [travels, setTravels] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [search, setSearch] = useState('');

  async function loadTravels() {
    setLoading(true);
    setLoadError('');
    try {
      const isDemo = String(profile?.id || user?.id || '').startsWith('demo-');
      const data = isDemo ? [DEMO_TRAVEL] : await packageService.getPublicTravels();
      setTravels(data || []);
    } catch (error) {
      setTravels([]);
      setLoadError(error.message || 'Gagal memuat daftar Travel.');
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    loadTravels();
  }, [profile?.id, user?.id]);

  const filtered = useMemo(() => filterPublicTravels(travels, search), [travels, search]);

  return (
    <div>
      <div className="page-header">
        <div className="page-header-title">
          <h1>Marketplace Travel Haji & Umrah</h1>
          <p>
            Pilih Travel terverifikasi terlebih dahulu, lalu lihat paket yang tersedia
            di halaman Travel tersebut.
          </p>
        </div>
      </div>

      {loadError && (
        <div className="alert alert-error" role="alert">
          <AlertCircle size={18} />
          <span>{loadError}</span>
          <button type="button" className="btn btn-secondary btn-sm" onClick={loadTravels}>
            Coba lagi
          </button>
        </div>
      )}

      <div className="card marketplace-filter-card">
        <div className="marketplace-search">
          <Search size={18} />
          <input
            type="search"
            className="form-input"
            placeholder="Cari nama Travel, alamat, atau nomor izin..."
            aria-label="Cari Travel terverifikasi"
            value={search}
            onChange={event => setSearch(event.target.value)}
          />
        </div>
      </div>

      {loading ? (
        <div className="card marketplace-empty">Memuat daftar Travel...</div>
      ) : !loadError && filtered.length === 0 ? (
        <div className="card marketplace-empty">
          <Building2 size={40} />
          <h3>{travels.length === 0 ? 'Belum Ada Travel Terverifikasi' : 'Tidak Ada Travel yang Cocok'}</h3>
          <p>
            {travels.length === 0
              ? 'Travel akan muncul setelah diverifikasi Kemenhaj/Kemenag dan memiliki izin PPIU/PIHK yang masih berlaku.'
              : 'Ubah kata kunci pencarian untuk melihat Travel lainnya.'}
          </p>
        </div>
      ) : (
        <div className="marketplace-grid">
          {filtered.map(travel => {
            const packageCount = Number(travel.published_package_count || 0);
            const rating = Number(travel.average_rating || 0);
            const licenseNumber = travel.ppiu_number || travel.pihk_number;
            const licenseLabel = travel.ppiu_number ? 'PPIU' : 'PIHK';

            return (
              <article className="card marketplace-card" key={travel.id || travel.slug}>
                <div className="marketplace-photo" aria-label="Logo Travel belum tersedia">
                  <Building2 size={34} />
                  <span>Logo Travel belum tersedia</span>
                </div>
                <div className="marketplace-card-body">
                  <div className="marketplace-badges">
                    <span className="status-badge verified" style={{ display: 'inline-flex', alignItems: 'center', gap: '5px' }}>
                      <ShieldCheck size={13} />
                      <span>Travel Terverifikasi</span>
                    </span>
                    <span className="status-badge pending">
                      {packageCount} paket
                    </span>
                  </div>

                  <h2>{travel.name}</h2>
                  <p className="marketplace-travel">
                    {travel.description || 'Deskripsi Travel belum tersedia.'}
                  </p>

                  <div className="marketplace-meta">
                    <span><MapPin size={16} /> {travel.address || 'Alamat belum tersedia'}</span>
                    <span><ShieldCheck size={16} /> {licenseLabel}: {licenseNumber || 'Belum tersedia'}</span>
                    {rating > 0 && (
                      <span><Star size={16} /> {rating.toFixed(1)} ({travel.review_count || 0} ulasan)</span>
                    )}
                  </div>

                  <Link
                    to={`/jamaah/marketplace/travel/${travel.slug || travel.id}`}
                    className="btn btn-primary marketplace-detail-button"
                  >
                    <ShoppingBag size={16} />
                    <span>Lihat Paket Travel</span>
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
