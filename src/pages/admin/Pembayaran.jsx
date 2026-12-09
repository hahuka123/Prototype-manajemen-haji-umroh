import React, { useState, useEffect } from 'react';
import PaymentStatusBadge from '../../components/PaymentStatusBadge';
import { Plus, AlertCircle, RefreshCw, Search, Filter } from 'lucide-react';
import { Link } from 'react-router-dom';
import { paymentService } from '../../services/paymentService';

export default function AdminPembayaran() {
  const [payments, setPayments] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [searchTerm, setSearchTerm] = useState('');
  const [statusFilter, setStatusFilter] = useState('');

  useEffect(() => {
    fetchData();
  }, []);

  const fetchData = async () => {
    try {
      setLoading(true);
      setLoadError('');
      const allPayments = await paymentService.getAllPayments();
      setPayments(allPayments || []);
    } catch (err) {
      console.error(err);
      setLoadError(err.message || 'Gagal memuat riwayat transaksi pembayaran.');
    } finally {
      setLoading(false);
    }
  };

  const normalizedSearch = searchTerm.trim().toLowerCase();
  const filteredPayments = payments.filter((trx) => {
    const matchesSearch = !normalizedSearch || [
      trx.jamaah_name,
      trx.reference_number,
      trx.no_referensi,
      trx.bank_name,
      trx.bank_asal
    ].some(value => String(value || '').toLowerCase().includes(normalizedSearch));
    const matchesStatus = !statusFilter || String(trx.status || '').toLowerCase() === statusFilter;
    return matchesSearch && matchesStatus;
  });
  const pendingCount = payments.filter(trx => trx.status === 'pending').length;
  const verifiedCount = payments.filter(trx => trx.status === 'verified').length;

  return (
    <div>
      <div className="page-header">
        <div className="page-header-title">
          <h1>Riwayat Transaksi Keuangan</h1>
          <p>Catatan seluruh pembayaran paket haji dan umroh baik melalui transfer bank maupun tunai (cash).</p>
        </div>
        <div>
          <button type="button" className="btn btn-secondary" style={{ marginRight: '8px' }} onClick={fetchData} disabled={loading}>
            <RefreshCw size={16} className={loading ? 'spin' : ''} />
            {loading ? 'Memuat...' : 'Muat Ulang'}
          </button>
          <Link to="/travel/pembayaran/catat-cash" className="btn btn-primary">
            <Plus size={18} />
            <span>Catat Pembayaran Cash</span>
          </Link>
        </div>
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
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap', marginBottom: '16px' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '8px', color: 'var(--text-secondary)', fontSize: '0.88rem' }}>
            <Filter size={16} />
            <span>{pendingCount} menunggu verifikasi · {verifiedCount} terverifikasi/lunas</span>
          </div>
          <div style={{ display: 'flex', gap: '10px', flex: '1 1 420px', justifyContent: 'flex-end', flexWrap: 'wrap' }}>
            <input
              type="search"
              className="form-input"
              style={{ flex: '1 1 220px' }}
              placeholder="Cari nama, bank, atau referensi..."
              aria-label="Cari transaksi pembayaran"
              value={searchTerm}
              onChange={event => setSearchTerm(event.target.value)}
            />
            <select
              className="form-select"
              style={{ width: 'auto', minWidth: '170px' }}
              aria-label="Filter status pembayaran"
              value={statusFilter}
              onChange={event => setStatusFilter(event.target.value)}
            >
              <option value="">Semua status</option>
              <option value="pending">Menunggu verifikasi</option>
              <option value="verified">Terverifikasi</option>
              <option value="rejected">Ditolak</option>
            </select>
          </div>
        </div>
        <p style={{ margin: '0 0 14px', color: 'var(--text-muted)', fontSize: '0.82rem' }}>
          {loading ? 'Memuat transaksi...' : `Menampilkan ${filteredPayments.length} dari ${payments.length} transaksi.`}
          {' '}Pembayaran berstatus menunggu belum dihitung sebagai pembayaran terverifikasi.
        </p>
        <div className="table-container">
          <table className="data-table">
            <thead>
              <tr>
                <th>Tanggal</th>
                <th>Nama Jamaah</th>
                <th>Jenis</th>
                <th>Metode</th>
                <th>Nominal</th>
                <th>Status</th>
                <th>Catatan / Pemeriksa</th>
              </tr>
            </thead>
            <tbody>
              {loading ? (
                <tr><td colSpan="7" style={{ textAlign: 'center', padding: '30px' }}>Memuat riwayat transaksi...</td></tr>
              ) : loadError ? (
                <tr><td colSpan="7" style={{ textAlign: 'center', padding: '30px', color: 'var(--text-muted)' }}>Transaksi tidak dapat ditampilkan sampai pemuatan berhasil.</td></tr>
              ) : filteredPayments.length === 0 ? (
                <tr><td colSpan="7" style={{ textAlign: 'center', padding: '30px', color: 'var(--text-muted)' }}>{payments.length === 0 ? 'Belum ada data transaksi.' : 'Tidak ada transaksi yang sesuai dengan pencarian atau filter.'}</td></tr>
              ) : (
                filteredPayments.map(trx => (
                  <tr key={trx.id}>
                    <td>{(trx.payment_date || trx.tanggal) && !Number.isNaN(new Date(trx.payment_date || trx.tanggal).getTime()) ? new Date(trx.payment_date || trx.tanggal).toLocaleDateString('id-ID') : '-'}</td>
                    <td style={{ fontWeight: 600 }}>{trx.jamaah_name || '-'}</td>
                    <td style={{ textTransform: 'capitalize' }}>{trx.payment_type || trx.jenis}</td>
                    <td style={{ textTransform: 'capitalize' }}>
                      {trx.payment_method || trx.metode} {(trx.bank_name || trx.bank_asal) ? `(${trx.bank_name || trx.bank_asal})` : ''}
                    </td>
                    <td style={{ fontWeight: 700 }}>Rp {Number(trx.amount || trx.nominal || 0).toLocaleString('id-ID')}</td>
                    <td><PaymentStatusBadge status={trx.status} /></td>
                    <td style={{ fontSize: '0.85rem', color: 'var(--text-muted)' }}>
                      {trx.admin_notes || trx.catatan_admin || (trx.status === 'pending' ? '-' : 'Sistem/Admin')}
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
