import React, { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import {
  AlertCircle,
  ArrowLeft,
  Building2,
  CalendarDays,
  Clock3,
  MapPin,
  ShieldCheck,
  ShoppingBag,
  Star,
  Users
} from 'lucide-react';
import { useAuth } from '../../hooks/useAuth';
import {
  DEMO_PACKAGE,
  DEMO_TRAVEL,
  formatIndoDate,
  packageService
} from '../../services/packageService';
import { packagesForTravel } from '../../services/marketplaceDirectory';

export default function JamaahTravelStorefront() {
  const { slug } = useParams();
  const { profile, user } = useAuth();
  const [travel, setTravel] = useState(null);
  const [packages, setPackages] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  useEffect(() => {
    async function load() {
      setLoading(true);
      setLoadError('');
      try {
        const isDemo = String(profile?.id || user?.id || '').startsWith('demo-');

        if (isDemo) {
          if (slug !== DEMO_TRAVEL.slug && slug !== DEMO_TRAVEL.id) {
            setLoadError('Travel demo tidak ditemukan.');
            return;
          }
          setTravel(DEMO_TRAVEL);
          setPackages([DEMO_PACKAGE]);
          return;
        }

        const [travelRows, packageRows] = await Promise.all([
          packageService.getPublicTravels(),
          packageService.getPublicPackages()
        ]);

        const found = (travelRows || []).find(item => item.slug === slug || item.id === slug);
        if (!found) {
          setLoadError('Travel tidak ditemukan, belum terverifikasi, atau izinnya sudah kedaluwarsa.');
          return;
        }

        setTravel(found);
        setPackages(packagesForTravel(packageRows, found.id));
      } catch (error) {
        setLoadError(error.message || 'Gagal memuat halaman Travel.');
      } finally {
        setLoading(false);
      }
    }

    load();
  }, [slug, profile?.id, user?.id]);

  if (loading) {
    return <div className="card marketplace-empty">Memuat Travel dan paket...</div>;
  }

  if (loadError || !travel) {
    return (
      <div className="card marketplace-empty">
        <AlertCircle size={40} />
        <h3>Travel Tidak Tersedia</h3>
        <p>{loadError || 'Travel tidak ditemukan.'}</p>
        <Link to="/jamaah/marketplace" className="btn btn-secondary">
          <ArrowLeft size={16} />
          <span>Kembali ke Daftar Travel</span>
        </Link>
      </div>
    );
  }

  const rating = Number(travel.average_rating || 0);

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      <div>
        <Link to="/jamaah/marketplace" className="btn btn-secondary btn-sm" style={{ marginBottom: '14px' }}>
          <ArrowLeft size={16} />
          <span>Kembali ke Daftar Travel</span>
        </Link>

        <div className="card" style={{ padding: '24px' }}>
          <div style={{ display: 'flex', alignItems: 'flex-start', gap: '16px', flexWrap: 'wrap' }}>
            <div style={{
              width: '64px',
              height: '64px',
              borderRadius: 'var(--radius-lg)',
              background: 'var(--accent-50)',
              color: 'var(--accent-700)',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              flexShrink: 0
            }}>
              <Building2 size={30} />
            </div>
            <div style={{ flex: 1, minWidth: '220px' }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flexWrap: 'wrap', marginBottom: '4px' }}>
                <h1 style={{ fontSize: '1.5rem' }}>{travel.name}</h1>
                <span className="status-badge verified" style={{ display: 'inline-flex', alignItems: 'center', gap: '5px' }}>
                  <ShieldCheck size={13} />
                  <span>Terverifikasi</span>
                </span>
              </div>
              <p style={{ color: 'var(--text-secondary)', fontSize: '0.9rem', marginBottom: '10px' }}>
                {travel.description || 'Deskripsi Travel belum tersedia.'}
              </p>
              <div className="marketplace-meta">
                <span><MapPin size={16} /> {travel.address || 'Alamat belum tersedia'}</span>
                {travel.ppiu_number && <span><ShieldCheck size={16} /> PPIU: {travel.ppiu_number}</span>}
                {travel.pihk_number && <span><ShieldCheck size={16} /> PIHK: {travel.pihk_number}</span>}
                <span><ShoppingBag size={16} /> {packages.length} paket tersedia</span>
                {rating > 0 && <span><Star size={16} /> {rating.toFixed(1)} ({travel.review_count || 0} ulasan)</span>}
              </div>
            </div>
          </div>
        </div>
      </div>

      <div>
        <div className="page-header">
          <div className="page-header-title">
            <h2 style={{ fontSize: '1.2rem' }}>Paket dari {travel.name}</h2>
            <p>Pilih paket untuk melihat detail, jadwal, dan melanjutkan pemesanan.</p>
          </div>
        </div>

        {packages.length === 0 ? (
          <div className="card marketplace-empty">
            <ShoppingBag size={40} />
            <h3>Belum Ada Paket Tersedia</h3>
            <p>Travel ini belum menerbitkan paket yang disetujui dan dipublikasikan.</p>
          </div>
        ) : (
          <div className="marketplace-grid">
            {packages.map(pkg => {
              const name = pkg.name || pkg.nama;
              const price = Number(pkg.price || pkg.harga || 0);
              const duration = pkg.duration || pkg.durasi_hari;
              const departure = pkg.departure_date || pkg.tanggal_keberangkatan;
              const quota = pkg.quota ?? pkg.kuota;
              const remaining = pkg.sisa_kuota
                ?? (quota !== null && quota !== undefined
                  ? Math.max(0, quota - Number(pkg.terisi || 0))
                  : null);

              return (
                <article className="card marketplace-card" key={pkg.id}>
                  <div className="marketplace-photo" aria-label="Foto paket belum tersedia">
                    <ShoppingBag size={34} />
                    <span>Foto belum tersedia</span>
                  </div>
                  <div className="marketplace-card-body">
                    <div className="marketplace-badges">
                      <span className="status-badge verified">{pkg.type || pkg.tipe || 'Kategori belum tersedia'}</span>
                      {remaining !== null && remaining <= 0
                        ? <span className="status-badge rejected">Kuota penuh</span>
                        : <span className="status-badge pending">Paket Travel</span>}
                    </div>
                    <h2>{name}</h2>
                    <div className="marketplace-price">Rp {price.toLocaleString('id-ID')}</div>
                    <div className="marketplace-meta">
                      <span><Clock3 size={16} /> {duration ? `${duration} hari` : 'Durasi belum tersedia'}</span>
                      <span><CalendarDays size={16} /> {departure ? formatIndoDate(departure) : 'Tanggal belum tersedia'}</span>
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
    </div>
  );
}
