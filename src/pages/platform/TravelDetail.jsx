import React, { useState, useEffect, useCallback } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import Modal from '../../components/Modal';
import { platformService } from '../../services/platformService';
import { travelService } from '../../services/travelService';
import {
  ArrowLeft,
  Building2,
  CheckCircle2,
  XCircle,
  AlertTriangle,
  FileText,
  ExternalLink,
  AlertCircle,
  User,
  Users,
  Phone,
  Mail,
  MapPin
} from 'lucide-react';

export function getAvailableVerificationActions(status) {
  return {
    canApprove: status === 'pending',
    canReject: status === 'pending',
    canSuspend: status === 'verified'
  };
}

export default function PlatformTravelDetail({ service = platformService, basePath = '/platform' }) {
  const { id } = useParams();
  const navigate = useNavigate();

  const [travel, setTravel] = useState(null);
  const [legalSignedUrl, setLegalSignedUrl] = useState(null);
  const [legalUrlError, setLegalUrlError] = useState('');
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [actionError, setActionError] = useState('');
  const [actionSuccess, setActionSuccess] = useState('');
  const [processing, setProcessing] = useState(false);

  const [rejectModalOpen, setRejectModalOpen] = useState(false);
  const [rejectionReason, setRejectionReason] = useState('');

  const loadDetail = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');
      setLegalSignedUrl(null);
      setLegalUrlError('');

      const data = await service.getTravelById(id);
      if (!data) {
        setTravel(null);
        setLoadError('Data Travel tidak ditemukan.');
        return;
      }
      setTravel(data);

      if (data.legal_doc_path) {
        try {
          const signed = await service.getLegalDocumentUrl(data.legal_doc_path, data.id);
          setLegalSignedUrl(signed);
        } catch (docErr) {
          setLegalUrlError(docErr.message || 'Gagal memuat signed URL dokumen legalitas.');
        }
      }
    } catch (err) {
      setTravel(null);
      setLoadError(err.message || 'Gagal memuat detail Travel.');
    } finally {
      setLoading(false);
    }
  }, [id, service]);

  useEffect(() => {
    loadDetail();
  }, [loadDetail]);

  async function handleApprove() {
    if (!travel) return;
    if (!window.confirm(`Apakah Anda yakin menyetujui verifikasi Travel "${travel.name}"?`)) {
      return;
    }
    try {
      setProcessing(true);
      setActionError('');
      setActionSuccess('');
      await service.approveTravel(travel.id);
      await loadDetail();
      setActionSuccess('Travel berhasil diverifikasi dan disetujui.');
    } catch (err) {
      setActionError(err.message || 'Gagal menyetujui Travel.');
    } finally {
      setProcessing(false);
    }
  }

  async function handleRejectSubmit(e) {
    e.preventDefault();
    if (!travel) return;
    const cleanReason = rejectionReason.trim();
    if (!cleanReason) {
      setActionError('Alasan penolakan wajib diisi.');
      return;
    }
    if (!window.confirm(`Tolak pengajuan Travel "${travel.name}"?`)) {
      return;
    }
    try {
      setProcessing(true);
      setActionError('');
      setActionSuccess('');
      await service.rejectTravel(travel.id, cleanReason);
      setRejectModalOpen(false);
      setRejectionReason('');
      await loadDetail();
      setActionSuccess('Pengajuan Travel telah ditolak.');
    } catch (err) {
      setActionError(err.message || 'Gagal menolak Travel.');
    } finally {
      setProcessing(false);
    }
  }

  async function handleSuspend() {
    if (!travel) return;
    if (!window.confirm(`Tangguhkan (suspend) Travel "${travel.name}"? Paket mereka tidak akan tampil di katalog publik.`)) {
      return;
    }
    try {
      setProcessing(true);
      setActionError('');
      setActionSuccess('');
      await service.suspendTravel(travel.id);
      await loadDetail();
      setActionSuccess('Travel berhasil ditangguhkan.');
    } catch (err) {
      setActionError(err.message || 'Gagal menangguhkan Travel.');
    } finally {
      setProcessing(false);
    }
  }

  if (loading) {
    return (
      <div className="card" style={{ padding: '40px', textAlign: 'center', color: 'var(--text-muted)' }}>
        Memuat detail Travel...
      </div>
    );
  }

  if (loadError || !travel) {
    return (
      <div className="card" style={{ padding: '32px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: '8px', color: '#b91c1c', marginBottom: '16px' }}>
          <AlertCircle size={20} />
          <span>{loadError || 'Data Travel tidak ditemukan.'}</span>
        </div>
        <button type="button" onClick={() => navigate(`${basePath}/travel`)} className="btn btn-secondary btn-sm">
          <ArrowLeft size={16} />
          <span>Kembali ke Daftar Travel</span>
        </button>
      </div>
    );
  }

  const actions = getAvailableVerificationActions(travel.verification_status);
  const logoUrl = travel.logo_url || (travel.logo_path ? travelService.getLogoUrl(travel.logo_path) : null);

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      <div className="page-header">
        <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
          <button type="button" onClick={() => navigate(`${basePath}/travel`)} className="btn btn-secondary btn-sm">
            <ArrowLeft size={16} />
            <span>Kembali</span>
          </button>
          <div>
            <h1 style={{ fontSize: '1.35rem', marginBottom: '2px' }}>{travel.name}</h1>
            <p style={{ fontSize: '0.84rem', color: 'var(--text-muted)' }}>Detail Profil & Verifikasi Legalitas Travel</p>
          </div>
        </div>

        <div style={{ display: 'flex', gap: '10px', flexWrap: 'wrap' }}>
          {actions.canApprove && (
            <button type="button" onClick={handleApprove} disabled={processing} className="btn btn-primary btn-sm">
              <CheckCircle2 size={16} />
              <span>Setujui (Approve)</span>
            </button>
          )}
          {actions.canReject && (
            <button
              type="button"
              onClick={() => {
                setActionError('');
                setRejectModalOpen(true);
              }}
              disabled={processing}
              className="btn btn-secondary btn-sm"
              style={{ color: '#b91c1c', borderColor: '#fecaca' }}
            >
              <XCircle size={16} />
              <span>Tolak (Reject)</span>
            </button>
          )}
          {actions.canSuspend && (
            <button
              type="button"
              onClick={handleSuspend}
              disabled={processing}
              className="btn btn-secondary btn-sm"
              style={{ color: '#991b1b', borderColor: '#fca5a5' }}
            >
              <AlertTriangle size={16} />
              <span>Tangguhkan (Suspend)</span>
            </button>
          )}
        </div>
      </div>

      {actionError && (
        <div style={{ padding: '12px 16px', background: '#fef2f2', border: '1px solid #fecaca', borderRadius: 'var(--radius-md)', color: '#b91c1c', fontSize: '0.88rem' }}>
          {actionError}
        </div>
      )}
      {actionSuccess && (
        <div style={{ padding: '12px 16px', background: '#ecfdf5', border: '1px solid #a7f3d0', borderRadius: 'var(--radius-md)', color: '#065f46', fontSize: '0.88rem' }}>
          {actionSuccess}
        </div>
      )}

      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 300px), 1fr))', gap: '20px' }}>
        <div className="card" style={{ padding: '24px' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '16px', marginBottom: '18px' }}>
            {logoUrl ? (
              <img src={logoUrl} alt={travel.name} style={{ width: '64px', height: '64px', borderRadius: '12px', objectFit: 'cover', border: '1px solid var(--border-color)' }} />
            ) : (
              <div style={{ width: '64px', height: '64px', borderRadius: '12px', background: 'var(--bg-app)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                <Building2 size={28} style={{ color: 'var(--text-muted)' }} />
              </div>
            )}
            <div>
              <div style={{ fontWeight: 700, fontSize: '1.1rem' }}>{travel.name}</div>
              <div style={{ fontSize: '0.82rem', color: 'var(--text-muted)' }}>Slug: {travel.slug || '-'}</div>
              <div style={{ marginTop: '6px' }}>
                <span className={`status-badge ${travel.verification_status === 'verified' ? 'verified' : travel.verification_status === 'pending' || travel.verification_status === 'draft' ? 'pending' : 'rejected'}`}>
                  Status: {travel.verification_status}
                </span>
              </div>
            </div>
          </div>

          <div style={{ display: 'flex', flexDirection: 'column', gap: '10px', fontSize: '0.88rem' }}>
            <div><strong>Nomor PPIU:</strong> {travel.ppiu_number || '-'}</div>
            <div><strong>Nomor PIHK:</strong> {travel.pihk_number || '-'}</div>
            <div style={{ display: 'flex', gap: '8px', alignItems: 'flex-start' }}>
              <MapPin size={16} style={{ flexShrink: 0, marginTop: '2px', color: 'var(--text-muted)' }} />
              <span>{travel.address || '-'}</span>
            </div>
            <div style={{ display: 'flex', gap: '8px', alignItems: 'center' }}>
              <Phone size={16} style={{ color: 'var(--text-muted)' }} />
              <span>{travel.phone || '-'}</span>
            </div>
            <div style={{ display: 'flex', gap: '8px', alignItems: 'center' }}>
              <Mail size={16} style={{ color: 'var(--text-muted)' }} />
              <span>{travel.email || '-'}</span>
            </div>
            {travel.description && (
              <div style={{ marginTop: '6px', paddingTop: '10px', borderTop: '1px solid var(--border-color)', color: 'var(--text-muted)', lineHeight: 1.5 }}>
                {travel.description}
              </div>
            )}
          </div>
        </div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
          <div className="card" style={{ padding: '24px' }}>
            <h3 style={{ fontSize: '1rem', marginBottom: '12px', display: 'flex', alignItems: 'center', gap: '8px' }}>
              <Users size={18} />
              <span>Monitoring Jamaah</span>
            </h3>
            <div style={{ display: 'flex', alignItems: 'baseline', gap: '8px' }}>
              <span style={{ fontSize: '2rem', fontWeight: 800, lineHeight: 1 }}>{travel.jamaah_count ?? 0}</span>
              <span style={{ color: 'var(--text-muted)', fontSize: '0.86rem' }}>jamaah terdaftar</span>
            </div>
            <div style={{ marginTop: '8px', fontSize: '0.84rem', color: 'var(--text-muted)' }}>
              {travel.package_count ?? 0} paket tercatat
            </div>
            <p style={{ marginTop: '12px', fontSize: '0.8rem', color: 'var(--text-muted)', lineHeight: 1.5 }}>
              Platform Admin hanya memantau agregat. Pendaftaran dan pengelolaan data jamaah dilakukan oleh Travel.
            </p>
          </div>

          <div className="card" style={{ padding: '24px' }}>
            <h3 style={{ fontSize: '1rem', marginBottom: '12px', display: 'flex', alignItems: 'center', gap: '8px' }}>
              <User size={18} />
              <span>Informasi Pemilik Travel</span>
            </h3>
            <div style={{ display: 'flex', flexDirection: 'column', gap: '8px', fontSize: '0.88rem' }}>
              <div><strong>Nama Lengkap:</strong> {travel.owner?.full_name || '-'}</div>
              <div><strong>Telepon Pemilik:</strong> {travel.owner?.phone || '-'}</div>
              <div><strong>Role Akun:</strong> <code>{travel.owner?.role || '-'}</code></div>
              <div><strong>Terverifikasi Pada:</strong> {travel.verified_at ? new Date(travel.verified_at).toLocaleString('id-ID') : '-'}</div>
            </div>
            {travel.rejection_reason && (
              <div style={{ marginTop: '14px', padding: '12px', background: '#fef2f2', border: '1px solid #fecaca', borderRadius: 'var(--radius-md)', color: '#991b1b', fontSize: '0.85rem' }}>
                <strong>Alasan Penolakan Terakhir:</strong>
                <div style={{ marginTop: '4px' }}>{travel.rejection_reason}</div>
              </div>
            )}
          </div>

          <div className="card" style={{ padding: '24px' }}>
            <h3 style={{ fontSize: '1rem', marginBottom: '12px', display: 'flex', alignItems: 'center', gap: '8px' }}>
              <FileText size={18} />
              <span>Dokumen Legalitas (Privat)</span>
            </h3>
            {!travel.legal_doc_path ? (
              <p style={{ color: 'var(--text-muted)', fontSize: '0.86rem' }}>
                Travel belum mengunggah dokumen legalitas.
              </p>
            ) : legalUrlError ? (
              <div style={{ color: '#b91c1c', fontSize: '0.86rem' }}>{legalUrlError}</div>
            ) : legalSignedUrl ? (
              <a
                href={legalSignedUrl}
                target="_blank"
                rel="noreferrer"
                className="btn btn-secondary btn-sm"
                style={{ display: 'inline-flex', alignItems: 'center', gap: '6px' }}
              >
                <span>Buka Dokumen Legalitas (Signed URL)</span>
                <ExternalLink size={15} />
              </a>
            ) : (
              <p style={{ color: 'var(--text-muted)', fontSize: '0.86rem' }}>Signed URL tidak tersedia.</p>
            )}
          </div>
        </div>
      </div>

      <Modal
        isOpen={rejectModalOpen}
        onClose={() => !processing && setRejectModalOpen(false)}
        title="Tolak Pengajuan Verifikasi Travel"
      >
        <form onSubmit={handleRejectSubmit}>
          <div className="form-group">
            <label className="form-label" htmlFor="reject-reason">
              Alasan Penolakan <span style={{ color: '#ef4444' }}>*</span>
            </label>
            <textarea
              id="reject-reason"
              rows={4}
              required
              className="form-input"
              placeholder="Jelaskan kekurangan dokumen atau data yang harus diperbaiki oleh Travel..."
              value={rejectionReason}
              onChange={(e) => setRejectionReason(e.target.value)}
            />
          </div>
          <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px', marginTop: '16px' }}>
            <button type="button" onClick={() => setRejectModalOpen(false)} disabled={processing} className="btn btn-secondary">
              Batal
            </button>
            <button
              type="submit"
              disabled={processing || !rejectionReason.trim()}
              className="btn btn-primary"
              style={{ background: '#dc2626', borderColor: '#dc2626' }}
            >
              {processing ? 'Memproses...' : 'Kirim Penolakan'}
            </button>
          </div>
        </form>
      </Modal>
    </div>
  );
}
