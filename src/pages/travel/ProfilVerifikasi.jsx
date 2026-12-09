import React, { useState, useEffect, useCallback } from 'react';
import { useAuth } from '../../hooks/useAuth';
import { travelService } from '../../services/travelService';
import {
  Building2,
  ShieldCheck,
  Clock,
  AlertCircle,
  CheckCircle2,
  XCircle,
  Upload,
  FileText,
  ExternalLink,
  Save,
  Send,
  RefreshCw
} from 'lucide-react';

const STATUS_META = {
  draft: {
    label: 'Draft (Belum Diajukan)',
    bg: '#f1f5f9',
    color: '#475569',
    border: '#cbd5e1',
    icon: Building2
  },
  pending: {
    label: 'Menunggu Verifikasi Platform Admin',
    bg: '#fef3c7',
    color: '#92400e',
    border: '#fcd34d',
    icon: Clock
  },
  verified: {
    label: 'Terverifikasi Resmi',
    bg: '#ecfdf5',
    color: '#065f46',
    border: '#6ee7b7',
    icon: CheckCircle2
  },
  rejected: {
    label: 'Pengajuan Ditolak — Perlu Perbaikan',
    bg: '#fef2f2',
    color: '#b91c1c',
    border: '#fecaca',
    icon: XCircle
  },
  suspended: {
    label: 'Dinonaktifkan (Suspended)',
    bg: '#fef2f2',
    color: '#991b1b',
    border: '#fca5a5',
    icon: AlertCircle
  }
};

export default function TravelProfilVerifikasi() {
  const { user, isDemo, refreshProfile } = useAuth();

  const [travel, setTravel] = useState(null);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [uploadingLogo, setUploadingLogo] = useState(false);
  const [uploadingLegal, setUploadingLegal] = useState(false);
  const [submittingVerify, setSubmittingVerify] = useState(false);

  const [loadError, setLoadError] = useState('');
  const [errorMsg, setErrorMsg] = useState('');
  const [successMsg, setSuccessMsg] = useState('');
  const [legalSignedUrl, setLegalSignedUrl] = useState(null);

  const [formData, setFormData] = useState({
    name: '',
    slug: '',
    ppiu_number: '',
    pihk_number: '',
    description: '',
    address: '',
    phone: '',
    email: ''
  });

  const syncFormFromTravel = useCallback(async (data) => {
    if (!data) {
      setTravel(null);
      setLegalSignedUrl(null);
      return;
    }
    setTravel(data);
    setFormData({
      name: data.name || '',
      slug: data.slug || '',
      ppiu_number: data.ppiu_number || '',
      pihk_number: data.pihk_number || '',
      description: data.description || '',
      address: data.address || '',
      phone: data.phone || '',
      email: data.email || ''
    });

    if (data.legal_doc_path && !isDemo) {
      const signed = await travelService.getLegalDocumentUrl(data.legal_doc_path);
      setLegalSignedUrl(signed);
    } else {
      setLegalSignedUrl(null);
    }
  }, [isDemo]);

  const loadTravel = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');

      if (isDemo || (typeof user?.id === 'string' && user.id.startsWith('demo-'))) {
        await syncFormFromTravel({
          id: 'demo-travel-1',
          name: 'SAFAR Travel Demo',
          slug: 'safar-travel-demo',
          ppiu_number: 'PPIU-DEMO-2026',
          pihk_number: 'PIHK-DEMO-2026',
          description: 'Biro perjalanan Haji & Umrah demo.',
          address: 'Jl. Jenderal Sudirman No. 10, Jakarta',
          phone: '08119876543',
          email: 'travel@safar.id',
          verification_status: 'verified',
          logo_path: null,
          legal_doc_path: null
        });
        return;
      }

      if (loadError) {
        return (
          <div className="card" role="alert" style={{ maxWidth: '680px', margin: '0 auto', padding: '28px' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: '10px', marginBottom: '16px', color: '#b91c1c' }}>
              <AlertCircle size={20} />
              <span>{loadError}</span>
            </div>
            <button type="button" className="btn btn-secondary" onClick={loadTravel} disabled={loading}>
              <RefreshCw size={16} /> Coba lagi
            </button>
          </div>
        );
      }

      const data = await travelService.getMyTravel();
      await syncFormFromTravel(data);
    } catch (err) {
      setLoadError(err.message || 'Gagal memuat profil Travel.');
    } finally {
      setLoading(false);
    }
  }, [isDemo, user?.id, syncFormFromTravel]);

  useEffect(() => {
    loadTravel();
  }, [loadTravel]);

  async function handleSaveProfile(e) {
    e.preventDefault();
    setErrorMsg('');
    setSuccessMsg('');

    if (isDemo) {
      setSuccessMsg('Mode Demo: Perubahan profil disimulasikan secara lokal.');
      return;
    }

    try {
      setSaving(true);
      const saved = travel
        ? await travelService.updateMyTravel(formData)
        : await travelService.createMyTravel(formData);

      await syncFormFromTravel(saved);
      await refreshProfile();
      setSuccessMsg(travel ? 'Profil Travel berhasil diperbarui.' : 'Profil Travel berhasil dibuat.');
    } catch (err) {
      setErrorMsg(err.message || 'Gagal menyimpan profil Travel.');
    } finally {
      setSaving(false);
    }
  }

  async function handleLogoChange(e) {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    setErrorMsg('');
    setSuccessMsg('');

    if (isDemo) {
      setErrorMsg('Mode Demo tidak mengunggah berkas ke Supabase Storage.');
      return;
    }
    if (!travel?.id) {
      setErrorMsg('Simpan profil Travel terlebih dahulu sebelum mengunggah logo.');
      return;
    }

    try {
      setUploadingLogo(true);
      const updated = await travelService.uploadLogo(file, travel.id);
      await syncFormFromTravel(updated);
      await refreshProfile();
      setSuccessMsg('Logo Travel berhasil diunggah.');
    } catch (err) {
      setErrorMsg(err.message || 'Gagal mengunggah logo.');
    } finally {
      setUploadingLogo(false);
    }
  }

  async function handleLegalUpload(e) {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    setErrorMsg('');
    setSuccessMsg('');

    if (isDemo) {
      setErrorMsg('Mode Demo tidak mengunggah berkas ke Supabase Storage.');
      return;
    }
    if (!travel?.id) {
      setErrorMsg('Simpan profil Travel terlebih dahulu sebelum mengunggah dokumen legalitas.');
      return;
    }

    try {
      setUploadingLegal(true);
      const updated = await travelService.uploadLegalDocument(file, travel.id);
      await syncFormFromTravel(updated);
      await refreshProfile();
      setSuccessMsg('Dokumen legalitas berhasil diunggah ke penyimpanan privat.');
    } catch (err) {
      setErrorMsg(err.message || 'Gagal mengunggah dokumen legalitas.');
    } finally {
      setUploadingLegal(false);
    }
  }

  async function handleSubmitVerification() {
    setErrorMsg('');
    setSuccessMsg('');

    if (isDemo) {
      setErrorMsg('Mode Demo tidak mengirim pengajuan verifikasi.');
      return;
    }

    try {
      setSubmittingVerify(true);
      const updated = await travelService.submitForVerification();
      await syncFormFromTravel(updated);
      await refreshProfile();
      setSuccessMsg('Pengajuan verifikasi berhasil dikirim ke Platform Admin.');
    } catch (err) {
      setErrorMsg(err.message || 'Gagal mengajukan verifikasi.');
    } finally {
      setSubmittingVerify(false);
    }
  }

  if (loading) {
    return (
      <div className="card" style={{ padding: '40px', textAlign: 'center', color: 'var(--text-muted)' }}>
        Memuat profil & status verifikasi Travel...
      </div>
    );
  }

  const statusKey = travel?.verification_status || 'draft';
  const statusInfo = STATUS_META[statusKey] || STATUS_META.draft;
  const StatusIcon = statusInfo.icon;
  const logoPreviewUrl = travel?.logo_path ? travelService.getLogoUrl(travel.logo_path) : null;
  const canSubmitVerification = Boolean(travel?.id && ['draft', 'rejected'].includes(statusKey));

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      {/* Header & Status Banner */}
      <div className="card" style={{ padding: '24px' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', flexWrap: 'wrap', gap: '16px' }}>
          <div>
            <h1 style={{ fontSize: '1.4rem', marginBottom: '6px', display: 'flex', alignItems: 'center', gap: '10px' }}>
                <ShieldCheck size={24} style={{ color: 'var(--role-accent)' }} />
              <span>Profil & Verifikasi Travel</span>
            </h1>
            <p style={{ color: 'var(--text-muted)', fontSize: '0.9rem' }}>
              Kelola informasi biro perjalanan, unggah logo serta dokumen legalitas (PPIU/PIHK), dan ajukan verifikasi ke Platform Admin SAFAR.
            </p>
          </div>

          <div style={{
            display: 'inline-flex',
            alignItems: 'center',
            gap: '8px',
            padding: '8px 14px',
            borderRadius: '9999px',
            background: statusInfo.bg,
            color: statusInfo.color,
            border: `1px solid ${statusInfo.border}`,
            fontSize: '0.85rem',
            fontWeight: 600
          }} role="alert">
            <StatusIcon size={16} />
            <span>{statusInfo.label}</span>
          </div>
        </div>

        {!travel && (
          <div style={{
            marginTop: '16px',
            padding: '12px 16px',
            borderRadius: 'var(--radius-md)',
            background: '#eff6ff',
            border: '1px solid #bfdbfe',
            color: '#1e40af',
            fontSize: '0.88rem'
          }} role="status">
            Profil biro perjalanan Anda belum dibuat. Lengkapi formulir di bawah ini lalu klik <strong>Simpan Profil</strong> untuk memulai.
          </div>
        )}

        {statusKey === 'rejected' && travel?.rejection_reason && (
          <div style={{
            marginTop: '16px',
            padding: '14px 16px',
            borderRadius: 'var(--radius-md)',
            background: '#fef2f2',
            border: '1px solid #fecaca',
            color: '#991b1b',
            fontSize: '0.88rem'
          }}>
            <strong>Alasan Penolakan dari Platform Admin:</strong>
            <p style={{ marginTop: '4px', lineHeight: 1.5 }}>{travel.rejection_reason}</p>
          </div>
        )}

        {statusKey === 'suspended' && (
          <div style={{
            marginTop: '16px',
            padding: '14px 16px',
            borderRadius: 'var(--radius-md)',
            background: '#fef2f2',
            border: '1px solid #fca5a5',
            color: '#991b1b',
            fontSize: '0.88rem'
          }}>
            Akun Travel Anda sedang dalam status <strong>Suspended</strong>. Hubungi Platform Admin SAFAR untuk informasi pemulihan.
          </div>
        )}
      </div>

      {errorMsg && (
        <div style={{
          padding: '12px 16px',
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
          <span>{errorMsg}</span>
        </div>
      )}

      {successMsg && (
        <div style={{
          padding: '12px 16px',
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

      {/* Main Profile Form */}
      <form onSubmit={handleSaveProfile} className="card" style={{ padding: '24px' }}>
        <h2 style={{ fontSize: '1.1rem', marginBottom: '16px' }}>Informasi Biro Perjalanan</h2>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 260px), 1fr))', gap: '16px' }}>
          <div className="form-group">
            <label className="form-label" htmlFor="travel-name">Nama Biro Perjalanan *</label>
            <input
              id="travel-name"
              type="text"
              required
              className="form-input"
              placeholder="Contoh: PT Safar Berkah Wisata"
              value={formData.name}
              onChange={(e) => setFormData(prev => ({ ...prev, name: e.target.value }))}
            />
          </div>

          <div className="form-group">
            <label className="form-label" htmlFor="travel-slug">Slug URL Publik</label>
            <input
              id="travel-slug"
              type="text"
              className="form-input"
              placeholder="contoh: safar-berkah-wisata"
              value={formData.slug}
              onChange={(e) => setFormData(prev => ({ ...prev, slug: e.target.value }))}
            />
          </div>

          <div className="form-group">
            <label className="form-label" htmlFor="travel-ppiu">Nomor Izin PPIU</label>
            <input
              id="travel-ppiu"
              type="text"
              className="form-input"
              placeholder="Contoh: U.123 Tahun 2025"
              value={formData.ppiu_number}
              onChange={(e) => setFormData(prev => ({ ...prev, ppiu_number: e.target.value }))}
            />
          </div>

          <div className="form-group">
            <label className="form-label" htmlFor="travel-pihk">Nomor Izin PIHK (Opsional)</label>
            <input
              id="travel-pihk"
              type="text"
              className="form-input"
              placeholder="Contoh: HK.456 Tahun 2025"
              value={formData.pihk_number}
              onChange={(e) => setFormData(prev => ({ ...prev, pihk_number: e.target.value }))}
            />
          </div>

          <div className="form-group">
            <label className="form-label" htmlFor="travel-phone">Nomor Telepon / WhatsApp *</label>
            <input
              id="travel-phone"
              type="text"
              className="form-input"
              placeholder="0812xxxxxxxx"
              value={formData.phone}
              onChange={(e) => setFormData(prev => ({ ...prev, phone: e.target.value }))}
            />
          </div>

          <div className="form-group">
            <label className="form-label" htmlFor="travel-email">Email Resmi Biro</label>
            <input
              id="travel-email"
              type="email"
              className="form-input"
              placeholder="info@birotravel.id"
              value={formData.email}
              onChange={(e) => setFormData(prev => ({ ...prev, email: e.target.value }))}
            />
          </div>
        </div>

        <div className="form-group" style={{ marginTop: '8px' }}>
          <label className="form-label" htmlFor="travel-address">Alamat Kantor Pusat *</label>
          <textarea
            id="travel-address"
            rows={2}
            className="form-input"
            placeholder="Alamat lengkap kantor operasional biro perjalanan"
            value={formData.address}
            onChange={(e) => setFormData(prev => ({ ...prev, address: e.target.value }))}
          />
        </div>

        <div className="form-group">
          <label className="form-label" htmlFor="travel-desc">Deskripsi Biro Perjalanan</label>
          <textarea
            id="travel-desc"
            rows={3}
            className="form-input"
            placeholder="Profil singkat, keunggulan layanan, dan pengalaman bimbingan ibadah..."
            value={formData.description}
            onChange={(e) => setFormData(prev => ({ ...prev, description: e.target.value }))}
          />
        </div>

        <div style={{ display: 'flex', gap: '12px', flexWrap: 'wrap', marginTop: '16px' }}>
          <button type="submit" className="btn btn-primary" disabled={saving}>
            <Save size={16} />
            <span>{saving ? 'Menyimpan...' : 'Simpan Profil'}</span>
          </button>

          {canSubmitVerification && (
            <button
              type="button"
              onClick={handleSubmitVerification}
              className="btn btn-secondary"
              disabled={submittingVerify || saving}
            >
              <Send size={16} />
              <span>{submittingVerify ? 'Mengajukan...' : 'Ajukan Verifikasi'}</span>
            </button>
          )}
        </div>
      </form>

      {/* Logo & Legalitas Upload */}
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 300px), 1fr))', gap: '20px' }}>
        <div className="card" style={{ padding: '24px' }}>
          <h3 style={{ fontSize: '1rem', marginBottom: '8px' }}>Logo Biro Perjalanan</h3>
          <p style={{ fontSize: '0.84rem', color: 'var(--text-muted)', marginBottom: '16px' }}>
            Format JPG, PNG, atau WebP (maks. 2 MB). Ditampilkan pada direktori publik Travel SAFAR.
          </p>

          {logoPreviewUrl && (
            <div style={{ marginBottom: '16px' }}>
              <img
                src={logoPreviewUrl}
                alt="Logo Travel"
                style={{
                  width: '96px',
                  height: '96px',
                  objectFit: 'cover',
                  borderRadius: '12px',
                  border: '1px solid var(--border-color)'
                }}
              />
            </div>
          )}

          <label className="btn btn-secondary" style={{ cursor: travel?.id ? 'pointer' : 'not-allowed', opacity: travel?.id ? 1 : 0.6 }}>
            <Upload size={16} />
            <span>{uploadingLogo ? 'Mengunggah...' : 'Unggah Logo'}</span>
            <input
              type="file"
              accept="image/jpeg,image/png,image/webp"
              disabled={!travel?.id || uploadingLogo}
              onChange={handleLogoChange}
              style={{ display: 'none' }}
            />
          </label>
        </div>

        <div className="card" style={{ padding: '24px' }}>
          <h3 style={{ fontSize: '1rem', marginBottom: '8px' }}>Dokumen Legalitas (PPIU/PIHK)</h3>
          <p style={{ fontSize: '0.84rem', color: 'var(--text-muted)', marginBottom: '16px' }}>
            Format JPG, PNG, atau PDF (maks. 5 MB). Disimpan privat dan hanya dapat ditinjau oleh Anda serta Platform Admin.
          </p>

          {travel?.legal_doc_path && (
            <div style={{
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              padding: '10px 12px',
              borderRadius: 'var(--radius-md)',
              background: '#f8fafc',
              border: '1px solid var(--border-color)',
              marginBottom: '14px',
              fontSize: '0.85rem'
            }}>
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: '8px' }}>
                <FileText size={16} style={{ color: 'var(--primary-600)' }} />
                <span>Dokumen Legalitas Terunggah</span>
              </span>
              {legalSignedUrl && (
                <a
                  href={legalSignedUrl}
                  target="_blank"
                  rel="noreferrer"
                  style={{ display: 'inline-flex', alignItems: 'center', gap: '4px', color: 'var(--primary-600)', fontWeight: 600 }}
                >
                  <span>Lihat</span>
                  <ExternalLink size={14} />
                </a>
              )}
            </div>
          )}

          <label className="btn btn-secondary" style={{ cursor: travel?.id ? 'pointer' : 'not-allowed', opacity: travel?.id ? 1 : 0.6 }}>
            <Upload size={16} />
            <span>{uploadingLegal ? 'Mengunggah...' : 'Unggah Dokumen Legalitas'}</span>
            <input
              type="file"
              accept="image/jpeg,image/png,application/pdf"
              disabled={!travel?.id || uploadingLegal}
              onChange={handleLegalUpload}
              style={{ display: 'none' }}
            />
          </label>
        </div>
      </div>
    </div>
  );
}
