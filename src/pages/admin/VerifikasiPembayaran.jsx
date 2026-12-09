import React, { useState, useEffect } from 'react';
import Modal from '../../components/Modal';
import { Check, X, Eye, AlertCircle, RefreshCw } from 'lucide-react';
import { paymentService } from '../../services/paymentService';
import { useAuth } from '../../hooks/useAuth';

export default function AdminVerifikasiPembayaran() {
  const { user } = useAuth();
  const [selectedTrx, setSelectedTrx] = useState(null);
  const [rejectModalOpen, setRejectModalOpen] = useState(false);
  const [rejectionReason, setRejectionReason] = useState('');
  const [proofUrl, setProofUrl] = useState(null);
  const [proofLoading, setProofLoading] = useState(false);
  const [proofError, setProofError] = useState('');
  
  const [pendingList, setPendingList] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [actionError, setActionError] = useState('');
  const [actionSuccess, setActionSuccess] = useState('');
  const [processingId, setProcessingId] = useState(null);

  useEffect(() => {
      fetchData();
  }, []);

  const fetchData = async () => {
      try {
          setLoading(true);
          setLoadError('');
          const payments = await paymentService.getPendingTransfers();
          setPendingList(payments || []);
      } catch (err) {
          console.error(err);
          setLoadError(err.message || 'Gagal memuat antrean pembayaran.');
      } finally {
          setLoading(false);
      }
  };

  const handleOpenPreview = async (trx) => {
    setSelectedTrx(trx);
    setProofUrl(null);
    setProofError('');
    setProofLoading(Boolean(trx.bukti_url));
    try {
      if (trx.bukti_url) {
        const url = await paymentService.getPaymentProofUrl(trx.bukti_url);
        if (!url) throw new Error('Tautan bukti pembayaran tidak tersedia.');
        setProofUrl(url);
      } else {
        setProofError('Berkas bukti transfer belum tersedia.');
      }
    } catch (err) {
      console.error(err);
      setProofError(err.message || 'Bukti transfer tidak dapat dimuat.');
    } finally {
      setProofLoading(false);
    }
  };

  async function handleVerify(trx) {
    if (!window.confirm(`Verifikasi pembayaran dari ${trx.jamaah_name} sebesar Rp ${Number(trx.nominal || 0).toLocaleString('id-ID')}?`)) return;
    setProcessingId(trx.id);
    setActionError('');
    setActionSuccess('');
    try {
      await paymentService.verifyTransfer(trx.id, user?.id || null, 'verified', '');
      setActionSuccess('Pembayaran terverifikasi dan telah diakui sebagai pembayaran sah.');
      await fetchData();
      setSelectedTrx(null);
      setProofUrl(null);
    } catch (err) {
      console.error(err);
      setActionError(err.message || 'Gagal memverifikasi pembayaran.');
    } finally {
      setProcessingId(null);
    }
  }

  async function handleRejectSubmit() {
    if (!rejectionReason.trim()) {
      setActionError('Alasan penolakan wajib diisi.');
      return;
    }
    if (!selectedTrx) return;

    setProcessingId(selectedTrx.id);
    setActionError('');
    setActionSuccess('');
    try {
      await paymentService.verifyTransfer(selectedTrx.id, user?.id || null, 'rejected', rejectionReason.trim());
      setActionSuccess('Pembayaran ditolak. Status penolakan dan alasan akan ditampilkan kepada jamaah.');
      await fetchData();
      setRejectModalOpen(false);
      setRejectionReason('');
      setSelectedTrx(null);
      setProofUrl(null);
    } catch (err) {
      console.error(err);
      setActionError(err.message || 'Gagal menolak pembayaran.');
    } finally {
      setProcessingId(null);
    }
  }

  return (
    <div>
      <div className="page-header">
        <div className="page-header-title">
          <h1>Verifikasi Pembayaran Transfer Bank</h1>
          <p>Tinjau bukti struk transfer yang diajukan oleh jamaah sebelum diakui sebagai pembayaran sah.</p>
        </div>
        <button type="button" className="btn btn-secondary btn-sm" onClick={fetchData} disabled={loading}>
          <RefreshCw size={16} className={loading ? 'spin' : ''} />
          {loading ? 'Memuat...' : 'Muat Ulang'}
        </button>
      </div>

      {loadError && (
        <div className="alert alert-error" role="alert">
          <AlertCircle size={18} />
          <span>{loadError}</span>
          <button type="button" className="btn btn-secondary btn-sm" onClick={fetchData} disabled={loading}>Coba lagi</button>
        </div>
      )}
      {actionError && <div className="alert alert-error" role="alert">{actionError}</div>}
      {actionSuccess && <div className="alert alert-success" role="status">{actionSuccess}</div>}

      <div className="card">
        <div className="table-container">
          <table className="data-table">
            <thead>
              <tr>
                <th>Nama Jamaah</th>
                <th>Paket</th>
                <th>Jenis</th>
                <th>Nominal</th>
                <th>Bank & No. Ref</th>
                <th>Tanggal</th>
                <th>Bukti Transfer</th>
                <th>Aksi Verifikasi</th>
              </tr>
            </thead>
            <tbody>
              {loading ? (
                  <tr><td colSpan="8" style={{ textAlign: 'center', padding: '30px' }}>Memuat antrean verifikasi...</td></tr>
              ) : loadError ? (
                  <tr><td colSpan="8" style={{ textAlign: 'center', padding: '30px' }}>Antrean tidak dapat ditampilkan sampai pemuatan berhasil.</td></tr>
              ) : pendingList.length === 0 ? (
                  <tr><td colSpan="8" style={{ textAlign: 'center', padding: '30px' }}>Tidak ada transaksi transfer yang menunggu verifikasi.</td></tr>
              ) : (
                  pendingList.map((trx) => (
                    <tr key={trx.id}>
                      <td style={{ fontWeight: 600 }}>{trx.jamaah_name}</td>
                      <td>{trx.package_name}</td>
                      <td style={{ textTransform: 'capitalize' }}>{trx.jenis}</td>
                      <td style={{ fontWeight: 700, color: 'var(--primary-800)' }}>
                        Rp {trx.nominal.toLocaleString('id-ID')}
                      </td>
                      <td>
                        <div>{trx.bank_asal}</div>
                        <code style={{ fontSize: '0.75rem' }}>{trx.no_referensi}</code>
                      </td>
                      <td>{new Date(trx.tanggal).toLocaleDateString('id-ID')}</td>
                      <td>
                        <button 
                          className="btn btn-secondary btn-sm"
                          onClick={() => handleOpenPreview(trx)}
                          disabled={processingId === trx.id}
                        >
                          <Eye size={14} /> Lihat Struk
                        </button>
                      </td>
                      <td>
                        <div style={{ display: 'flex', gap: '8px' }}>
                          <button 
                            className="btn btn-primary btn-sm"
                            onClick={() => handleVerify(trx)}
                            disabled={processingId === trx.id}
                          >
                            <Check size={14} /> {processingId === trx.id ? 'Memproses...' : 'Verifikasi'}
                          </button>
                          <button 
                            className="btn btn-danger btn-sm"
                            onClick={() => {
                              setSelectedTrx(trx);
                              setActionError('');
                              setActionSuccess('');
                              setRejectModalOpen(true);
                            }}
                            disabled={processingId === trx.id}
                          >
                            <X size={14} /> Tolak
                          </button>
                        </div>
                      </td>
                    </tr>
                  ))
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* Modal Preview Bukti Transfer */}
      <Modal
        isOpen={Boolean(selectedTrx && !rejectModalOpen)}
        onClose={() => {
          setSelectedTrx(null);
          setProofUrl(null);
        }}
        title="Pratinjau Bukti Struk Transfer"
        footer={(
          <>
            <button className="btn btn-secondary" onClick={() => { setSelectedTrx(null); setProofUrl(null); }} disabled={Boolean(processingId)}>Tutup</button>
            <button 
              className="btn btn-danger" 
              onClick={() => { setActionError(''); setActionSuccess(''); setRejectModalOpen(true); }}
              disabled={Boolean(processingId)}
            >
              Tolak Pembayaran
            </button>
            <button 
              className="btn btn-primary" 
              onClick={() => handleVerify(selectedTrx)}
              disabled={Boolean(processingId)}
            >
              {processingId ? 'Memproses...' : 'Verifikasi Sekarang'}
            </button>
          </>
        )}
      >
        {selectedTrx && (
          <div>
            <div style={{ marginBottom: '14px', fontSize: '0.88rem' }}>
              <div><strong>Jamaah:</strong> {selectedTrx.jamaah_name}</div>
              <div><strong>Nominal:</strong> Rp {Number(selectedTrx.nominal || 0).toLocaleString('id-ID')}</div>
              <div><strong>Bank Tujuan:</strong> {selectedTrx.bank_asal}</div>
              <div><strong>No. Referensi:</strong> {selectedTrx.no_referensi}</div>
            </div>
            <div style={{ textAlign: 'center', background: '#000', borderRadius: 'var(--radius-md)', padding: '10px' }}>
              {proofLoading ? (
                <div role="status" style={{ color: '#fff', padding: '50px' }}>Memuat bukti transfer...</div>
              ) : proofError ? (
                <div role="alert" style={{ color: '#fff', padding: '50px' }}>{proofError}</div>
              ) : proofUrl ? (
                <img 
                  src={proofUrl} 
                  alt="Bukti Transfer" 
                  style={{ maxWidth: '100%', maxHeight: '350px', borderRadius: '4px', objectFit: 'contain' }} 
                />
              ) : <div role="alert" style={{ color: '#fff', padding: '50px' }}>Berkas bukti transfer belum tersedia.</div>}
            </div>
          </div>
        )}
      </Modal>

      {/* Modal Input Alasan Penolakan */}
      <Modal
        isOpen={rejectModalOpen}
        onClose={() => !processingId && setRejectModalOpen(false)}
        title="Tolak Pembayaran Transfer"
        footer={(
          <>
            <button className="btn btn-secondary" onClick={() => setRejectModalOpen(false)} disabled={Boolean(processingId)}>Batal</button>
            <button className="btn btn-danger" onClick={handleRejectSubmit} disabled={Boolean(processingId)}>
              {processingId ? 'Memproses...' : 'Konfirmasi Penolakan'}
            </button>
          </>
        )}
      >
        <div>
          <p style={{ fontSize: '0.88rem', color: 'var(--text-secondary)', marginBottom: '16px' }}>
            Harap berikan alasan penolakan yang jelas agar jamaah dapat memperbaiki atau mengajukan transfer ulang.
          </p>
          <div className="form-group">
            <label className="form-label">Alasan Penolakan (Wajib)</label>
            <textarea
              className="form-textarea"
              rows={4}
              placeholder="Contoh: Bukti transfer buram / nominal yang masuk ke rekening biro tidak sesuai / rekening tujuan salah."
              aria-label="Alasan penolakan pembayaran"
              value={rejectionReason}
              onChange={(e) => setRejectionReason(e.target.value)}
            />
          </div>
        </div>
      </Modal>
    </div>
  );
}
