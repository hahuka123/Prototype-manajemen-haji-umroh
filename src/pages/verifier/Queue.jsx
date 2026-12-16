import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  AlertCircle,
  CheckCircle2,
  Clock3,
  ExternalLink,
  FileCheck2,
  RefreshCw,
  Search,
  ShieldCheck,
  XCircle
} from 'lucide-react';
import Modal from '../../components/Modal';
import { verifierService } from '../../services/verifierService';
import { formatDate, licenseStatusMeta, waitingLabel } from './verifierUi';

const TYPE_FILTERS = [
  { value: 'all', label: 'Semua Izin' },
  { value: 'PPIU', label: 'PPIU (Umrah)' },
  { value: 'PIHK', label: 'PIHK (Haji Khusus)' }
];

export default function VerifierQueue({ service = verifierService, basePath = '/verifier' }) {
  const [queue, setQueue] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [typeFilter, setTypeFilter] = useState('all');
  const [search, setSearch] = useState('');

  const [reviewState, setReviewState] = useState(null);
  const [notes, setNotes] = useState('');
  const [processing, setProcessing] = useState(false);
  const [actionError, setActionError] = useState('');
  const [successMsg, setSuccessMsg] = useState('');
  const [documentLoadingId, setDocumentLoadingId] = useState('');

  const loadQueue = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');
      setQueue(await service.getQueue());
    } catch (err) {
      setQueue([]);
      setLoadError(err.message || 'Gagal memuat antrean izin Travel.');
    } finally {
      setLoading(false);
    }
  }, [service]);

  useEffect(() => {
    loadQueue();
  }, [loadQueue]);

  const filtered = useMemo(() => {
    const query = search.trim().toLowerCase();

    return queue.filter(item => {
      const matchesType = typeFilter === 'all' || item.license_type === typeFilter;
      if (!matchesType) return false;
      if (!query) return true;

      return [
        item.travel_name,
        item.travel_address,
        item.license_number,
        item.license_type
      ].some(value => String(value || '').toLowerCase().includes(query));
    });
  }, [queue, typeFilter, search]);

  function openReview(item, decision) {
    setActionError('');
    setSuccessMsg('');
    setNotes('');
    setReviewState({ item, decision });
  }

  async function handleReviewSubmit(event) {
    event.preventDefault();
    if (!reviewState) return;

    const { item, decision } = reviewState;
    const cleanNotes = notes.trim();

    if (decision === 'rejected' && !cleanNotes) {
      setActionError('Alasan penolakan wajib diisi.');
      return;
    }

    try {
      setProcessing(true);
      setActionError('');
      const result = await service.reviewLicense(item.license_id, decision, cleanNotes);
      setReviewState(null);
      setNotes('');
      await loadQueue();

      const travelStatus = result?.travel_verification_status;
      setSuccessMsg(
        decision === 'approved'
          ? `Izin ${item.license_type} ${item.travel_name} disetujui.${travelStatus ? ` Status Travel: ${travelStatus}.` : ''}`
          : `Izin ${item.license_type} ${item.travel_name} ditolak.`
      );
    } catch (err) {
      setActionError(err.message || 'Gagal menyimpan keputusan verifikasi.');
    } finally {
      setProcessing(false);
    }
  }

  async function handleOpenDocument(item) {
    setActionError('');
    setDocumentLoadingId(item.license_id);
    const previewWindow = window.open('', '_blank');
    try {
      const url = await service.getLicenseDocumentUrl(item.document_path, item.travel_id);
      if (previewWindow) {
        previewWindow.location.href = url;
      } else {
        window.open(url, '_blank', 'noopener,noreferrer');
      }
    } catch (err) {
      previewWindow?.close();
      setActionError(err.message || 'Gagal membuka dokumen izin.');
    } finally {
      setDocumentLoadingId('');
    }
  }

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      <div className="page-header">
        <div className="page-header-title">
          <p style={{ color: 'var(--role-accent)', fontWeight: 700, fontSize: '0.78rem', letterSpacing: '0.08em', textTransform: 'uppercase' }}>
            Antrean Izin
          </p>
          <h1>Verifikasi Izin Travel</h1>
          <p>Tinjau izin PPIU (umrah) dan PIHK (haji khusus) yang diajukan Travel.</p>
        </div>
        <button type="button" onClick={loadQueue} disabled={loading} className="btn btn-secondary btn-sm">
          <RefreshCw size={16} />
          <span>{loading ? 'Memuat...' : 'Muat Ulang'}</span>
        </button>
      </div>

      {successMsg && (
        <div role="status" style={{
          padding: '14px 16px',
          borderRadius: 'var(--radius-md)',
          background: '#ecfdf5',
          border: '1px solid #a7f3d0',
          color: '#065f46',
          display: 'flex',
          alignItems: 'center',
          gap: '8px',
          fontSize: '0.88rem'
        }}>
          <CheckCircle2 size={18} />
          <span>{successMsg}</span>
        </div>
      )}

      {actionError && !reviewState && (
        <div role="alert" style={{
          padding: '14px 16px',
          borderRadius: 'var(--radius-md)',
          background: '#fef2f2',
          border: '1px solid #fecaca',
          color: '#b91c1c',
          display: 'flex',
          alignItems: 'center',
          gap: '8px',
          fontSize: '0.88rem'
        }}>
          <AlertCircle size={18} />
          <span>{actionError}</span>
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
          <button type="button" onClick={loadQueue} className="btn btn-secondary btn-sm">Coba Lagi</button>
        </div>
      )}

      <section className="card" aria-label="Pencarian dan filter antrean izin" style={{ padding: '16px' }}>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 240px), 1fr))', gap: '12px' }}>
          <label style={{ position: 'relative', display: 'block' }}>
            <Search size={17} aria-hidden="true" style={{ position: 'absolute', left: '12px', top: '50%', transform: 'translateY(-50%)', color: 'var(--text-muted)' }} />
            <input
              type="search"
              className="form-input"
              value={search}
              onChange={event => setSearch(event.target.value)}
              placeholder="Cari nama Travel atau nomor izin"
              aria-label="Cari antrean izin"
              style={{ width: '100%', paddingLeft: '38px' }}
            />
          </label>
          <label style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <ShieldCheck size={17} aria-hidden="true" style={{ color: 'var(--text-muted)', flexShrink: 0 }} />
            <select
              className="form-input"
              value={typeFilter}
              onChange={event => setTypeFilter(event.target.value)}
              aria-label="Filter jenis izin"
              style={{ width: '100%' }}
            >
              {TYPE_FILTERS.map(option => (
                <option key={option.value} value={option.value}>{option.label}</option>
              ))}
            </select>
          </label>
        </div>
      </section>

      <div className="card" style={{ padding: 0, overflow: 'hidden' }}>
        {loading ? (
          <div role="status" style={{ padding: '36px', textAlign: 'center', color: 'var(--text-muted)' }}>
            Memuat antrean izin...
          </div>
        ) : filtered.length === 0 ? (
          <div style={{ padding: '40px 24px', textAlign: 'center', color: 'var(--text-muted)' }}>
            <FileCheck2 size={36} aria-hidden="true" style={{ margin: '0 auto 10px', opacity: 0.5 }} />
            <p style={{ fontWeight: 600, color: 'var(--text-main)' }}>
              {queue.length === 0 ? 'Antrean kosong' : 'Tidak ada izin yang cocok'}
            </p>
            <p style={{ fontSize: '0.86rem', marginTop: '4px' }}>
              {queue.length === 0
                ? 'Izin PPIU/PIHK yang diajukan Travel akan muncul di sini.'
                : 'Ubah kata kunci atau filter jenis izin.'}
            </p>
          </div>
        ) : (
          <>
            <div style={{ padding: '14px 18px', borderBottom: '1px solid var(--border-color)', color: 'var(--text-muted)', fontSize: '0.84rem' }}>
              Menampilkan <strong style={{ color: 'var(--text-main)' }}>{filtered.length}</strong> dari {queue.length} izin menunggu
            </div>
            <div className="table-container" style={{ border: 0, borderRadius: 0 }}>
              <table className="data-table">
                <thead>
                  <tr>
                    <th>Travel</th>
                    <th>Izin</th>
                    <th>Masa Berlaku</th>
                    <th>Diajukan</th>
                    <th>Dokumen</th>
                    <th style={{ textAlign: 'right' }}>Keputusan</th>
                  </tr>
                </thead>
                <tbody>
                  {filtered.map(item => {
                    const meta = licenseStatusMeta('pending');
                    return (
                      <tr key={item.license_id}>
                        <td>
                          <Link
                            to={`${basePath}/travel/${item.travel_id}`}
                            style={{ fontWeight: 650, color: 'var(--role-accent)' }}
                          >
                            {item.travel_name}
                          </Link>
                          <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)' }}>
                            {item.travel_address || '-'}
                          </div>
                          {item.last_decision && (
                            <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', marginTop: '2px' }}>
                              Keputusan sebelumnya: {item.last_decision}
                            </div>
                          )}
                        </td>
                        <td>
                          <div style={{ fontWeight: 600 }}>{item.license_type}</div>
                          <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)' }}>{item.license_number}</div>
                        </td>
                        <td style={{ whiteSpace: 'nowrap' }}>
                          <div>{formatDate(item.issued_at)}</div>
                          <div style={{ fontSize: '0.78rem', color: item.is_expired ? '#b91c1c' : 'var(--text-muted)' }}>
                            s.d. {formatDate(item.expires_at)}
                          </div>
                        </td>
                        <td style={{ whiteSpace: 'nowrap' }}>
                          <span style={{ display: 'inline-flex', alignItems: 'center', gap: '5px' }}>
                            <Clock3 size={14} />
                            <span>{waitingLabel(item.waiting_days)}</span>
                          </span>
                          {item.is_expired && (
                            <div style={{ fontSize: '0.75rem', color: '#b91c1c', marginTop: '2px' }}>Kedaluwarsa</div>
                          )}
                          <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', marginTop: '2px' }}>
                            <span className={`status-badge ${meta.className}`}>{meta.label}</span>
                          </div>
                        </td>
                        <td>
                          <button
                            type="button"
                            onClick={() => handleOpenDocument(item)}
                            disabled={documentLoadingId === item.license_id}
                            className="btn btn-secondary btn-sm"
                          >
                            <ExternalLink size={14} />
                            <span>{documentLoadingId === item.license_id ? 'Membuka...' : 'Lihat Dokumen'}</span>
                          </button>
                        </td>
                        <td>
                          <div style={{ display: 'flex', gap: '6px', justifyContent: 'flex-end', flexWrap: 'wrap' }}>
                            <button
                              type="button"
                              onClick={() => openReview(item, 'approved')}
                              disabled={item.is_expired}
                              className="btn btn-primary btn-sm"
                              title={item.is_expired ? 'Izin kedaluwarsa tidak dapat disetujui' : 'Setujui izin'}
                            >
                              <CheckCircle2 size={15} />
                              <span>Setujui</span>
                            </button>
                            <button
                              type="button"
                              onClick={() => openReview(item, 'rejected')}
                              className="btn btn-secondary btn-sm"
                              style={{ color: '#b91c1c', borderColor: '#fecaca' }}
                            >
                              <XCircle size={15} />
                              <span>Tolak</span>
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

      <div className="card" style={{ padding: '16px 18px', fontSize: '0.86rem', color: 'var(--text-secondary)' }}>
        Verifikator tidak memiliki akses ke data jamaah, order, atau pembayaran. Keputusan tercatat
        permanen pada riwayat verifikasi Travel.
      </div>

      <Modal
        isOpen={Boolean(reviewState)}
        onClose={() => !processing && setReviewState(null)}
        title={reviewState?.decision === 'approved' ? 'Setujui Izin Travel' : 'Tolak Izin Travel'}
      >
        {reviewState && (
          <form onSubmit={handleReviewSubmit}>
            <div style={{ fontSize: '0.9rem', color: 'var(--text-secondary)', marginBottom: '14px', lineHeight: 1.5 }}>
              <div><strong>Travel:</strong> {reviewState.item.travel_name}</div>
              <div><strong>Izin:</strong> {reviewState.item.license_type} — {reviewState.item.license_number}</div>
              <div><strong>Berlaku sampai:</strong> {formatDate(reviewState.item.expires_at)}</div>
            </div>

            <div className="form-group">
              <label className="form-label" htmlFor="review-notes">
                Catatan Verifikasi {reviewState.decision === 'rejected' && <span style={{ color: '#ef4444' }}>*</span>}
              </label>
              <textarea
                id="review-notes"
                rows={4}
                required={reviewState.decision === 'rejected'}
                className="form-input"
                placeholder={reviewState.decision === 'approved'
                  ? 'Catatan opsional untuk keputusan persetujuan...'
                  : 'Jelaskan alasan penolakan agar Travel dapat memperbaiki izin...'}
                value={notes}
                onChange={event => setNotes(event.target.value)}
              />
            </div>

            {actionError && (
              <div role="alert" style={{ color: '#b91c1c', fontSize: '0.85rem', marginTop: '8px' }}>
                {actionError}
              </div>
            )}

            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px', marginTop: '16px' }}>
              <button
                type="button"
                onClick={() => setReviewState(null)}
                disabled={processing}
                className="btn btn-secondary"
              >
                Batal
              </button>
              <button
                type="submit"
                disabled={processing || (reviewState.decision === 'rejected' && !notes.trim())}
                className="btn btn-primary"
                style={reviewState.decision === 'rejected'
                  ? { background: '#dc2626', borderColor: '#dc2626' }
                  : undefined}
              >
                {processing
                  ? 'Memproses...'
                  : reviewState.decision === 'approved' ? 'Setujui Izin' : 'Tolak Izin'}
              </button>
            </div>
          </form>
        )}
      </Modal>
    </div>
  );
}
