import React, { useState, useEffect } from 'react';
import { Search, Filter, Eye, AlertCircle, RefreshCw } from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import { jamaahService } from '../../services/jamaahService';
import { packageService } from '../../services/packageService';
import { useAuth } from '../../hooks/useAuth';

export default function AdminJamaah() {
  const { travelId } = useAuth();
  const [jamaahList, setJamaahList] = useState([]);
  const [packages, setPackages] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [searchTerm, setSearchTerm] = useState('');
  const [selectedPackage, setSelectedPackage] = useState('');
  const [selectedStatus, setSelectedStatus] = useState('');
  const navigate = useNavigate();

  const fetchData = async () => {
    try {
      setLoading(true);
      setLoadError('');
      const [jData, pData] = await Promise.all([
        jamaahService.getJamaah(),
        packageService.getPackages({ travelId, requireTravelId: true })
      ]);
      setJamaahList(jData || []);
      setPackages(pData || []);
    } catch (err) {
      console.error(err);
      setLoadError(err.message || 'Gagal memuat data jamaah.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchData();
  }, [travelId]);

  const getPackageName = (id) => {
    const p = packages.find(pkg => pkg.id === id);
    return p ? (p.name || p.nama) : '-';
  };

  const getStatusBadgeClass = (status) => {
    switch (status) {
      case 'Siap Berangkat': return 'verified';
      case 'Dokumen Terverifikasi': return 'verified';
      case 'Lunas': return 'verified';
      case 'Selesai': return 'verified';
      case 'Dokumen Diproses': return 'pending';
      case 'Belum Lunas': return 'pending';
      case 'Pendaftaran': return 'pending';
      case 'Perlu Perbaikan': return 'rejected';
      case 'Ditolak': return 'rejected';
      default: return '';
    }
  };

  const filteredJamaah = (jamaahList || []).filter(j => {
    const matchesSearch = 
      (j.nama_lengkap || '').toLowerCase().includes((searchTerm || '').toLowerCase()) || 
      (j.nik || '').includes(searchTerm || '');
    const matchesPackage = !selectedPackage || (j.paket_id || j.package_id) === selectedPackage;
    const matchesStatus = !selectedStatus || (j.status_keberangkatan || j.status) === selectedStatus;
    return matchesSearch && matchesPackage && matchesStatus;
  });

  return (
    <div>
      <div className="page-header">
        <div className="page-header-title">
          <h1>Manajemen Data Jamaah</h1>
          <p>Kelola jamaah Travel ini, tinjau dokumen terverifikasi, dan pantau kesiapan keberangkatan.</p>
        </div>
        <button type="button" className="btn btn-secondary btn-sm" onClick={fetchData} disabled={loading}>
          <RefreshCw size={16} className={loading ? 'spin' : ''} />
          {loading ? 'Memuat...' : 'Muat Ulang'}
        </button>
      </div>

      {loadError && (
        <div style={{
          display: 'flex',
          alignItems: 'center',
          gap: '8px',
          padding: '12px 16px',
          background: '#fef2f2',
          border: '1px solid #fecaca',
          borderRadius: 'var(--radius-md)',
          color: '#b91c1c',
          fontSize: '0.9rem',
          marginBottom: '20px'
        }} role="alert">
          <AlertCircle size={18} />
          <span>{loadError}</span>
          <button type="button" className="btn btn-secondary btn-sm" onClick={fetchData} disabled={loading}>
            Coba lagi
          </button>
        </div>
      )}

      <div className="card">
        <div style={{ display: 'flex', alignItems: 'center', gap: '12px', marginBottom: '16px', flexWrap: 'wrap' }}>
          <div style={{ display: 'inline-flex', alignItems: 'center', gap: '7px', color: 'var(--text-secondary)', fontWeight: 600 }}>
            <Filter size={16} /> Filter jamaah
          </div>
          <div style={{ position: 'relative', flex: '1', minWidth: '220px' }}>
            <input 
              type="text" 
              placeholder="Cari nama atau NIK..." 
              className="form-input" 
              style={{ paddingLeft: '38px' }}
              aria-label="Cari jamaah berdasarkan nama atau NIK"
              value={searchTerm}
              onChange={(e) => setSearchTerm(e.target.value)}
            />
            <Search size={18} style={{ position: 'absolute', left: '12px', top: '50%', transform: 'translateY(-50%)', color: 'var(--text-muted)' }} />
          </div>
          <select 
            className="form-select" 
            style={{ width: 'auto' }}
            aria-label="Filter berdasarkan paket"
            value={selectedPackage}
            onChange={(e) => setSelectedPackage(e.target.value)}
          >
            <option value="">Semua Paket</option>
            {packages.map(p => <option key={p.id} value={p.id}>{p.name || p.nama}</option>)}
          </select>
          <select 
            className="form-select" 
            style={{ width: 'auto' }}
            aria-label="Filter berdasarkan status jamaah"
            value={selectedStatus}
            onChange={(e) => setSelectedStatus(e.target.value)}
          >
            <option value="">Semua Status</option>
            <option value="Pendaftaran">Pendaftaran</option>
            <option value="Dokumen Diproses">Dokumen Diproses</option>
            <option value="Perlu Perbaikan">Perlu Perbaikan</option>
            <option value="Dokumen Terverifikasi">Dokumen Terverifikasi</option>
            <option value="Belum Lunas">Belum Lunas</option>
            <option value="Siap Berangkat">Siap Berangkat</option>
            <option value="Sudah Berangkat">Sudah Berangkat</option>
            <option value="Selesai">Selesai</option>
          </select>
        </div>
        <p style={{ margin: '0 0 14px', color: 'var(--text-muted)', fontSize: '0.82rem' }}>
          {loading ? 'Memuat jumlah jamaah...' : `${filteredJamaah.length} dari ${jamaahList.length} jamaah`}
          {' · '}Persentase dokumen dihitung dari dokumen yang telah terverifikasi.
        </p>

        <div className="table-container">
          <table className="data-table">
            <thead>
              <tr>
                <th>Nama Lengkap</th>
                <th>NIK</th>
                <th>Paket</th>
                <th>Status Jamaah</th>
                <th>Dokumen</th>
                <th>Aksi</th>
              </tr>
            </thead>
            <tbody>
              {loading ? (
                <tr><td colSpan="6" style={{ textAlign: 'center', padding: '30px' }}>Memuat data jamaah...</td></tr>
              ) : loadError ? (
                <tr><td colSpan="6" style={{ textAlign: 'center', padding: '30px', color: 'var(--text-muted)' }}>Data tidak dapat ditampilkan sampai pemuatan berhasil.</td></tr>
              ) : filteredJamaah.length === 0 ? (
                <tr><td colSpan="6" style={{ textAlign: 'center', padding: '30px', color: 'var(--text-muted)' }}>{jamaahList.length === 0 ? 'Belum ada data jamaah.' : 'Tidak ada jamaah yang sesuai dengan pencarian atau filter.'}</td></tr>
              ) : (
                filteredJamaah.map(j => (
                  <tr key={j.id}>
                    <td style={{ fontWeight: 600 }}>{j.nama_lengkap}</td>
                    <td>{j.nik}</td>
                    <td>{getPackageName(j.paket_id || j.package_id)}</td>
                    <td><span className={`status-badge ${getStatusBadgeClass(j.status_keberangkatan || j.status)}`}>{j.status_keberangkatan || j.status || 'Status belum tersedia'}</span></td>
                    <td>
                      <strong style={{ color: Number(j.dokumen_persentase || 0) === 100 ? 'var(--success-color)' : 'inherit' }}>
                        {Number(j.dokumen_persentase || 0)}%
                      </strong>
                    </td>
                    <td>
                      <button 
                        className="btn btn-secondary btn-sm" 
                        onClick={() => navigate(`/travel/jamaah/${j.id}`)}
                        style={{ display: 'flex', alignItems: 'center', gap: '4px' }}
                      >
                        <Eye size={14} /> Detail
                      </button>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}
