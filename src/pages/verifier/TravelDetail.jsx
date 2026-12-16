import React, { useCallback, useEffect, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import {
  AlertCircle,
  AlertTriangle,
  ArrowLeft,
  CheckCircle2,
  ExternalLink,
  FileCheck2,
  FileText,
  Mail,
  MapPin,
  Phone,
  RefreshCw,
  ShieldCheck,
  XCircle
} from 'lucide-react';
import Modal from '../../components/Modal';
import { verifierService } from '../../services/verifierService';
import {
  decisionMeta,
  formatDate,
  formatDateTime,
  licenseStatusMeta,
  travelStatusMeta
} from './verifierUi';

export default function VerifierTravelDetail({ service = verifierService, basePath = '/verifier' }) {
  const { id } = useParams();
  const navigate = useNavigate();

  const [history, setHistory] = useState(null);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [successMsg, setSuccessMsg] = useState('');
  const [actionError, setActionError] = useState('');
  const [documentLoadingId, setDocumentLoadingId] = useState('');

  const [reviewState, setReviewState] = useState(null);
  const [notes, setNotes] = useState('');
  const [processing, setProcessing] = useState(false);

  const [suspendOpen, setSuspendOpen] = useState(false);
  const [suspendReason, setSuspendReason] = useState('');

  const loadHistory = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');
      const data = await service.getTravelHistory(id);
      setHistory(data);
    } catch (err) {
      setHistory(null);
      setLoadError(err.message || 'Gagal memuat riwayat verifikasi Travel.');
    } finally {
      setLoading(false);
    }
  }, [id, service]);

  useEffect(() => {
    loadHistory();
  }, [loadHistory]);

  function openReview(license, decision) {
    setActionError('');
    setSuccessMsg('');
    setNotes('');
    setReviewState({ license, decision });
  }

  async function handleReviewSubmit(event) {
    event.preventDefault();
    if (!reviewState) return;

    const { license, decision } = reviewState;
    const cleanNotes = notes.trim();

    if (decision === 'rejected' && !cleanNotes) {
      setActionError('Alasan penolakan wajib diisi.');
      return;
    }

    try {
      setProcessing(true);
      setActionError('');
      await service.reviewLicense(license.id, decision, cleanNotes);
      setReviewState(null);
      setNotes('');
      await loadHistory();
      setSuccessMsg(
        decision === 'approved'
          ? `Izin ${license.license_type} berhasil disetujui.`
          : `Izin ${license.license_type} ditolak.`
      );
    } catch (err) {
      setActionError(err.message || 'Gagal menyimpan keputusan verifikasi.');
    } finally {
      setProcessing(false);
    }
  }

  async function handleSuspendSubmit(event) {
    event.preventDefault();
    const cleanReason = suspendReason.trim();
    if (!cleanReason) {
      setActionError('Alasan penangguhan wajib diisi.');
      return;
    }

    try {
      setProcessing(true);
      setActionError('');
      await service.suspendTravel(id, cleanReason);
      setSuspendOpen(false);
      setSuspendReason('');
      await loadHistory();
      setSuccessMsg('Travel berhasil ditangguhkan. Seluruh izin aktif dinonaktifkan.');
    } catch (err) {
      setActionError(err.message || 'Gagal menangguhkan Travel.');
    } finally {
      setProcessing(false);
    }
  }

  async function handleOpenDocument(license) {
    setActionError('');
    setDocumentLoadingId(license.id);
    const previewWindow = window.open('', '_blank');
    try {
      const url = await service.getLicenseDocumentUrl(license.document_path, history?.travel?.id);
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

  if (loading && !history) {
    return (
      <div className="card" role="status" style={{ padding: '40px', textAlign: 'center', color: 'var(--text-muted)' }}>
        Memuat riwayat verifikasi Travel...
      </div>
    );
  }

  if (loadError || !history?.travel) {
    return (
      <div className="card" style={{ padding: '32px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: '8px', color: '#b91c1c', marginBottom: '16px' }}>
          <AlertCircle size={20} />
          <span>{loadError || 'Data Travel tidak ditemukan.'}</span>
        </div>
        <button type="button" onClick={() => navigate(`${basePath}/antrean`)} className="btn btn-secondary btn-sm">
          <ArrowLeft size={16} />
          <span>Kembali ke Antrean</span>
        </button>
      </div>
    );
  }

  const { travel, licenses = [], reviews = [], summary = {} } = history;
  const travelMeta = travelStatusMeta(travel.verification_status);
  const canSuspend = travel.verification_status === 'verified';

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      <div className="page-header">
        <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
          <button
            type="button"
            onClick={() => navigate(`${basePath}/antrean`)}
            className="btn btn-secondary btn-sm"
          >
            <ArrowLeft size={16} />
            <span>Kembali</span>
          </button>
          <div>
            <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flexWrap: 'wrap' }}>
              <h1 style={{ fontSize: '1.35rem', marginBottom: '2px' }}>{travel.name}</h1>
              <span className={`status-badge ${travelMeta.className}`}>{travelMeta.label}</span>
            </div>
            <p style={{ fontSize: '0.84rem', color: 'var(--text-muted)' }}>
              Riwayat izin PPIU/PIHK dan keputusan verifikasi.
            </p>
          </div>
        </div>

        <div style={{ display: 'flex', gap: '10px', flexWrap: 'wrap' }}>
          {canSuspend && (
            <button
              type="button"
              onClick={() => {
                setActionError('');
                setSuccessMsg('');
                setSuspendReason('');
                setSuspendOpen(true);
              }}
              disabled={processing}
              className="btn btn-secondary btn-sm"
              style={{ color: '#991b1b', borderColor: '#fca5a5' }}
            >
              <AlertTriangle size={16} />
              <span>Tangguhkan Travel</span>
            </button>
          )}
          <button type="button" onClick={loadHistory} disabled={loading} className="btn btn-secondary btn-sm">
            <RefreshCw size={16} />
            <span>{loading ? 'Memuat...' : 'Muat Ulang'}</span>
          </button>
        </div>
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

      {actionError && (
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

      <div className="card" style={{ padding: '20px 24px' }}>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 220px), 1fr))', gap: '14px', fontSize: '0.88rem' }}>
          <div style={{ display: 'flex', alignItems: 'flex-start', gap: '8px' }}>
            <MapPin size={17} style={{ color: 'var(--text-muted)', flexShrink: 0, marginTop: '2px' }} />
            <span>{travel.address || 'Alamat belum tersedia'}</span>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Phone size={17} style={{ color: 'var(--text-muted)', flexShrink: 0 }} />
            <span>{travel.phone || 'Telepon belum tersedia'}</span>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Mail size={17} style={{ color: 'var(--text-muted)', flexShrink: 0 }} />
            <span>{travel.email || 'Email belum tersedia'}</span>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <ShieldCheck size={17} style={{ color: 'var(--text-muted)', flexShrink: 0 }} />
            <span>Terverifikasi: {formatDateTime(travel.verified_at)}</span>
          </div>
        </div>
        {travel.rejection_reason && (
          <div style={{
            marginTop: '14px',
            padding: '12px 14px',
            borderRadius: 'var(--radius-md)',
            background: '#fef2f2',
            border: '1px solid #fecaca',
            color: '#991b1b',
            fontSize: '0.86rem'
          }}>
            <strong>Catatan terakhir:</strong> {travel.rejection_reason}
          </div>
        )}
      </div>

      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 180px), 1fr))', gap: '14px' }}>
        {[
          { label: 'Izin Menunggu', value: summary.pending_licenses ?? 0, tone: '#92400e' },
          { label: 'Izin Terverifikasi', value: summary.verified_licenses ?? 0, tone: '#065f46' },
          { label: 'Izin Ditolak', value: summary.rejected_licenses ?? 0, tone: '#b91c1c' },
          { label: 'Total Keputusan', value: summary.total_reviews ?? 0, tone: 'var(--text-main)' }
        ].map(card => (
          <div key={card.label} className="card" style={{ padding: '16px 18px' }}>
            <div style={{ fontSize: '0.8rem', color: 'var(--text-muted)' }}>{card.label}</div>
            <div style={{ fontSize: '1.6rem', fontWeight: 800, color: card.tone, lineHeight: 1.2 }}>
              {card.value}
            </div>
          </div>
        ))}
      </div>

      <div className="card" style={{ padding: 0, overflow: 'hidden' }}>
        <div style={{ padding: '16px 18px', borderBottom: '1px solid var(--border-color)' }}>
          <h2 style={{ fontSize: '1.05rem' }}>Daftar Izin</h2>
          <p style={{ fontSize: '0.82rem', color: 'var(--text-muted)', marginTop: '2px' }}>
            PPIU untuk paket umrah, PIHK untuk haji khusus.
          </p>
        </div>

        {licenses.length === 0 ? (
          <div style={{ padding: '36px 24px', textAlign: 'center', color: 'var(--text-muted)' }}>
            <FileText size={34} aria-hidden="true" style={{ margin: '0 auto 10px', opacity: 0.45 }} />
            <p style={{ fontWeight: 600, color: 'var(--text-main)' }}>Belum ada izin diajukan</p>
          </div>
        ) : (
          <div className="table-container" style={{ border: 0, borderRadius: 0 }}>
            <table className="data-table">
              <thead>
                <tr>
                  <th>Jenis</th>
                  <th>Nomor Izin</th>
                  <th>Masa Berlaku</th>
                  <th>Status</th>
                  <th>Dokumen</th>
                  <th style={{ textAlign: 'right' }}>Aksi</th>
                </tr>
              </thead>
              <tbody>
                {licenses.map(license => {
                  const meta = licenseStatusMeta(license.status);
                  const isPending = license.status === 'pending';

                  return (
                    <tr key={license.id}>
                      <td style={{ fontWeight: 650 }}>{license.license_type}</td>
                      <td>{license.license_number}</td>
                      <td style={{ whiteSpace: 'nowrap' }}>
                        <div>{formatDate(license.issued_at)}</div>
                        <div style={{ fontSize: '0.78rem', color: license.is_expired ? '#b91c1c' : 'var(--text-muted)' }}>
                          s.d. {formatDate(license.expires_at)}
                        </div>
                      </td>
                      <td>
                        <span className={`status-badge ${meta.className}`}>{meta.label}</span>
                        {license.rejection_reason && (
                          <div style={{ fontSize: '0.75rem', color: '#b91c1c', marginTop: '4px', maxWidth: '220px' }}>
                            {license.rejection_reason}
                          </div>
                        )}
                      </td>
                      <td>
                        <button
                          type="button"
                          onClick={() => handleOpenDocument(license)}
                          disabled={documentLoadingId === license.id}
                          className="btn btn-secondary btn-sm"
                        >
                          <ExternalLink size={14} />
                          <span>{documentLoadingId === license.id ? 'Membuka...' : 'Lihat'}</span>
                        </button>
                      </td>
                      <td>
                        <div style={{ display: 'flex', gap: '6px', justifyContent: 'flex-end', flexWrap: 'wrap' }}>
                          {isPending ? (
                            <>
                              <button
                                type="button"
                                onClick={() => openReview(license, 'approved')}
                                disabled={license.is_expired}
                                className="btn btn-primary btn-sm"
                                title={license.is_expired ? 'Izin kedaluwarsa tidak dapat disetujui' : 'Setujui izin'}
                              >
                                <CheckCircle2 size={15} />
                                <span>Setujui</span>
                              </button>
                              <button
                                type="button"
                                onClick={() => openReview(license, 'rejected')}
                                className="btn btn-secondary btn-sm"
                                style={{ color: '#b91c1c', borderColor: '#fecaca' }}
                              >
                                <XCircle size={15} />
                                <span>Tolak</span>
                              </button>
                            </>
                          ) : (
                            <span style={{ fontSize: '0.78rem', color: 'var(--text-muted)' }}>Tidak ada aksi</span>
                          )}
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>

      <div className="card" style={{ padding: '20px 24px' }}>
        <h2 style={{ fontSize: '1.05rem', marginBottom: '12px' }}>Riwayat Keputusan</h2>
        {reviews.length === 0 ? (
          <p style={{ fontSize: '0.86rem', color: 'var(--text-muted)' }}>Belum ada keputusan tercatat.</p>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
            {reviews.map(review => {
              const meta = decisionMeta(review.decision);
              return (
                <div key={review.id} style={{
                  display: 'flex',
                  alignItems: 'flex-start',
                  justifyContent: 'space-between',
                  gap: '12px',
                  padding: '12px 14px',
                  borderRadius: 'var(--radius-md)',
                  background: 'var(--bg-subtle)',
                  border: '1px solid var(--border-color)',
                  flexWrap: 'wrap'
                }}>
                  <div style={{ minWidth: '200px', flex: 1 }}>
                    <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flexWrap: 'wrap' }}>
                      <span className={`status-badge ${meta.className}`}>{meta.label}</span>
                      <span style={{ fontSize: '0.84rem', fontWeight: 600 }}>
                        {review.license_type} — {review.license_number}
                      </span>
                    </div>
                    {review.notes && (
                      <p style={{ fontSize: '0.84rem', color: 'var(--text-secondary)', marginTop: '6px' }}>
                        {review.notes}
                      </p>
                    )}
                  </div>
                  <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)', textAlign: 'right' }}>
                    <div>{review.verifier_name || 'Verifikator'}</div>
                    <div>{review.verifier_institution || 'Kemenhaj/Kemenag'}</div>
                    <div>{formatDateTime(review.created_at)}</div>
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      <div className="card" style={{ padding: '16px 18px', fontSize: '0.86rem', color: 'var(--text-secondary)' }}>
        Halaman ini hanya menampilkan legalitas Travel. Verifikator tidak menerima data jamaah,
        order, dokumen jamaah, atau pembayaran.
      </div>

      <Modal
        isOpen={Boolean(reviewState)}
        onClose={() => !processing && setReviewState(null)}
        title={reviewState?.decision === 'approved' ? 'Setujui Izin Travel' : 'Tolak Izin Travel'}
      >
        {reviewState && (
          <form onSubmit={handleReviewSubmit}>
            <div style={{ fontSize: '0.9rem', color: 'var(--text-secondary)', marginBottom: '14px', lineHeight: 1.5 }}>
              <div><strong>Izin:</strong> {reviewState.license.license_type} — {reviewState.license.license_number}</div>
              <div><strong>Berlaku sampai:</strong> {formatDate(reviewState.license.expires_at)}</div>
            </div>

            <div className="form-group">
              <label className="form-label" htmlFor="detail-review-notes">
                Catatan Verifikasi {reviewState.decision === 'rejected' && <span style={{ color: '#ef4444' }}>*</span>}
              </label>
              <textarea
                id="detail-review-notes"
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
              <button type="button" onClick={() => setReviewState(null)} disabled={processing} className="btn btn-secondary">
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

      <Modal
        isOpen={suspendOpen}
        onClose={() => !processing && setSuspendOpen(false)}
        title="Tangguhkan Travel"
      >
        <form onSubmit={handleSuspendSubmit}>
          <p style={{ fontSize: '0.86rem', color: 'var(--text-secondary)', marginBottom: '12px', lineHeight: 1.5 }}>
            Penangguhan menonaktifkan seluruh izin aktif dan mencabut publikasi paket Travel.
            Tindakan ini tercatat pada riwayat verifikasi.
          </p>
          <div className="form-group">
            <label className="form-label" htmlFor="verifier-suspend-reason">
              Alasan Penangguhan <span style={{ color: '#ef4444' }}>*</span>
            </label>
            <textarea
              id="verifier-suspend-reason"
              rows={4}
              required
              className="form-input"
              placeholder="Jelaskan alasan penangguhan Travel..."
              value={suspendReason}
              onChange={event => setSuspendReason(event.target.value)}
            />
          </div>

          {actionError && (
            <div role="alert" style={{ color: '#b91c1c', fontSize: '0.85rem', marginTop: '8px' }}>
              {actionError}
            </div>
          )}

          <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px', marginTop: '16px' }}>
            <button type="button" onClick={() => setSuspendOpen(false)} disabled={processing} className="btn btn-secondary">
              Batal
            </button>
            <button
              type="submit"
              disabled={processing || !suspendReason.trim()}
              className="btn btn-primary"
              style={{ background: '#dc2626', borderColor: '#dc2626' }}
            >
              {processing ? 'Memproses...' : 'Tangguhkan Travel'}
            </button>
          </div>
        </form>
      </Modal>
    </div>
  );
}
