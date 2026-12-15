import React, { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { AlertCircle, CalendarDays, Clock3, MapPin, ShoppingBag, Users, Building2, Plane } from 'lucide-react';
import { useAuth } from '../../hooks/useAuth';
import { DEMO_PACKAGE, formatIndoDate, packageService } from '../../services/packageService';
import { scheduleService } from '../../services/scheduleService';

export default function JamaahPaketDetail() {
  const { id } = useParams();
  const { profile, user } = useAuth();
  const [pkg, setPkg] = useState(null);
  const [travel, setTravel] = useState(null);
  const [schedules, setSchedules] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  useEffect(() => {
    async function load() {
      setLoading(true);
      setLoadError('');
      try {
        const isDemo = String(profile?.id || user?.id || '').startsWith('demo-');
        const packageData = isDemo && id === DEMO_PACKAGE.id
          ? DEMO_PACKAGE
          : (await packageService.getPublicPackages()).find(item => item.id === id);

        if (!packageData) {
          setLoadError('Paket tidak tersedia, belum dipublikasikan, atau tidak diselenggarakan oleh Travel terverifikasi.');
          return;
        }

        setPkg(packageData);
        if (!isDemo) {
          const travels = await packageService.getPublicTravels();
          setTravel((travels || []).find(item => item.id === packageData.travel_id) || null);
          setSchedules(await packageService.getPublicPackageSchedules(id));
        } else {
          setSchedules(await scheduleService.getByPackage(id));
        }
      } catch (error) {
        setLoadError(error.message || 'Gagal memuat detail paket.');
      } finally {
        setLoading(false);
      }
    }
    load();
  }, [id, profile?.id, user?.id]);

  if (loading) return <div className="card marketplace-empty">Memuat detail paket...</div>;

  if (loadError) {
    return (
      <div className="card marketplace-empty">
        <AlertCircle size={40} />
        <h3>Detail Paket Tidak Tersedia</h3>
        <p>{loadError}</p>
        <Link to="/jamaah/marketplace" className="btn btn-secondary">Kembali ke Daftar Travel</Link>
      </div>
    );
  }

  const name = pkg.name || pkg.nama;
  const price = Number(pkg.price || pkg.harga || 0);
  const duration = pkg.duration || pkg.durasi_hari;
  const departure = pkg.departure_date || pkg.tanggal_keberangkatan;
  const returnDate = pkg.return_date || pkg.tanggal_kepulangan;
  const quota = pkg.quota ?? pkg.kuota;
  const remaining = pkg.sisa_kuota ?? (quota !== null ? Math.max(0, quota - (pkg.terisi || 0)) : null);

  return (
    <div>
      <div className="page-header">
        <div className="page-header-title">
          <h1>{name}</h1>
          <p>{pkg.type || pkg.tipe || 'Kategori belum tersedia'} • {travel?.name || pkg.travel_name || 'Nama Travel belum tersedia'}</p>
        </div>
      </div>

      <div className="marketplace-detail-grid">
        <div className="card marketplace-detail-main">
          <div className="marketplace-detail-photo">
            <ShoppingBag size={48} />
            <span>Foto paket belum tersedia</span>
          </div>
          <h2>Deskripsi Paket</h2>
          <p>{pkg.description || pkg.deskripsi || 'Deskripsi paket belum tersedia.'}</p>

          <h2>Fasilitas</h2>
          <div className="marketplace-info-grid">
            <div><Building2 size={18} /><span>Hotel: belum tersedia pada data paket</span></div>
            <div><Plane size={18} /><span>Maskapai: belum tersedia pada data paket</span></div>
            <div><Building2 size={18} /><span>Fasilitas tambahan: belum tersedia pada data paket</span></div>
          </div>
        </div>

        <aside className="card marketplace-detail-side">
          <div className="marketplace-price">{`Rp ${price.toLocaleString('id-ID')}`}</div>
          <div className="marketplace-meta detail">
            <span><Clock3 size={16} /> {duration ? `${duration} hari` : 'Durasi belum tersedia'}</span>
            <span><CalendarDays size={16} /> Keberangkatan: {departure ? formatIndoDate(departure) : 'Belum tersedia'}</span>
            <span><CalendarDays size={16} /> Kepulangan: {returnDate ? formatIndoDate(returnDate) : 'Belum tersedia'}</span>
            <span><Users size={16} /> {remaining === null ? 'Kuota belum tersedia' : `Sisa ${remaining} dari ${quota} kursi`}</span>
          </div>

          {remaining !== null && remaining <= 0 ? (
            <button type="button" className="btn btn-secondary marketplace-detail-button" disabled>Kuota Penuh</button>
          ) : (
            <>
              <Link
                to={`/jamaah/lengkapi-data?packageId=${encodeURIComponent(pkg.id)}`}
                className="btn btn-primary marketplace-detail-button"
              >
                Pesan Paket Ini
              </Link>
              <p style={{ fontSize: '0.78rem', color: 'var(--text-muted)', marginTop: '10px', textAlign: 'center' }}>
                NIK, paspor, dan data jamaah diminta pada langkah pemesanan.
              </p>
            </>
          )}
        </aside>
      </div>

      <div className="card marketplace-travel-card">
        <h2>Travel Penyelenggara</h2>
        {travel ? (
          <div>
            <strong>{travel.name}</strong>
            {travel.description && <p>{travel.description}</p>}
            {travel.address && <p><MapPin size={15} /> {travel.address}</p>}
            {!travel.description && !travel.address && <p>Informasi kontak dan deskripsi Travel belum tersedia.</p>}
            <Link
              to={`/jamaah/marketplace/travel/${travel.slug || travel.id}`}
              className="btn btn-secondary btn-sm"
              style={{ marginTop: '10px' }}
            >
              Lihat Semua Paket Travel Ini
            </Link>
          </div>
        ) : (
          <p>{pkg.travel_name ? `${pkg.travel_name} terverifikasi sebagai penyelenggara paket ini.` : 'Informasi Travel belum tersedia.'}</p>
        )}
      </div>

      <div className="card marketplace-schedule-card">
        <h2>Jadwal & Agenda Publik</h2>
        {schedules.length === 0 ? (
          <p>Jadwal agenda publik belum tersedia untuk paket ini.</p>
        ) : (
          <div className="marketplace-timeline">
            {schedules.map(item => (
              <div className="marketplace-timeline-item" key={item.id}>
                <div>
                  <strong>{formatIndoDate(item.date || item.tanggal)}</strong>
                  <span>{item.time || item.waktu || 'Waktu belum tersedia'}</span>
                </div>
                <div>
                  <h3>{item.activity || item.kegiatan}</h3>
                  {item.location || item.lokasi ? <p><MapPin size={14} /> {item.location || item.lokasi}</p> : null}
                  {(item.description || item.deskripsi) && <p>{item.description || item.deskripsi}</p>}
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
