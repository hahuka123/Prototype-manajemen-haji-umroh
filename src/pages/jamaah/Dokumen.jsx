import React, { useState, useEffect, useRef } from 'react';
import { Link } from 'react-router-dom';
import { Upload, CheckCircle2, Clock, XCircle, AlertCircle, FileText, Eye, Loader2, ShoppingBag } from 'lucide-react';
import { documentService } from '../../services/documentService';
import { jamaahService } from '../../services/jamaahService';
import { useAuth } from '../../hooks/useAuth';

export default function JamaahDokumen() {
  const { profile } = useAuth();
  const [jamaah, setJamaah] = useState(null);
  const [documents, setDocuments] = useState([]);
  const [loading, setLoading] = useState(true);
  const [uploadingTipe, setUploadingTipe] = useState(null);
  const [activeTipe, setActiveTipe] = useState(null);
  const fileInputRef = useRef(null);

  useEffect(() => {
    if (profile?.id) {
      fetchData();
    }
  }, [profile?.id]);

  const fetchData = async () => {
    try {
      setLoading(true);
      if (!profile?.id) return;
      const jData = await jamaahService.getMyJamaah(profile.id);
      setJamaah(jData);
      if (jData?.id) {
        const docs = await documentService.getDocumentsByJamaah(jData.id);
        setDocuments(docs || []);
      } else {
        setDocuments([]);
      }
    } catch (err) {
      console.error(err);
    } finally {
      setLoading(false);
    }
  };

  const handleTriggerUpload = (tipe) => {
    if (!jamaah?.id) {
      alert('Data jamaah belum terhubung dengan akun login Anda.');
      return;
    }
    setActiveTipe(tipe);
    if (fileInputRef.current) {
      fileInputRef.current.value = '';
      fileInputRef.current.click();
    }
  };

  const handleFileChange = async (e) => {
    const file = e.target.files?.[0];
    if (!file || !activeTipe || !jamaah?.id) return;

    // Validasi tipe file
    const allowedTypes = ['image/jpeg', 'image/png', 'application/pdf'];
    if (!allowedTypes.includes(file.type)) {
      alert('Format file tidak didukung. Harap unggah berkas PDF, JPG, atau PNG.');
      return;
    }

    // Validasi ukuran file (maksimal 5MB)
    if (file.size > 5 * 1024 * 1024) {
      alert('Ukuran berkas melebihi batas 5MB. Silakan kompres atau pilih berkas lain.');
      return;
    }

    try {
      setUploadingTipe(activeTipe);
      await documentService.uploadDocument(jamaah.id, activeTipe, file);
      alert(`Berkas ${activeTipe.replace('-', ' ')} berhasil diunggah dan masuk antrean verifikasi.`);
      await fetchData();
    } catch (err) {
      console.error(err);
      alert('Gagal mengunggah berkas: ' + (err.message || 'Terjadi kesalahan sistem'));
    } finally {
      setUploadingTipe(null);
      setActiveTipe(null);
    }
  };

  // Hitung progres langsung dari data dokumen yang ditampilkan pada tabel (single source of truth)
  const { total: totalWajib, lengkap: totalLengkap, persentase, statusLabel } = documentService.calculateProgress(documents);

  if (loading) return <div className="p-8 text-center">Loading dokumen...</div>;
  if (!jamaah) return (
    <div>
      <div className="page-header">
        <div className="page-header-title">
          <h1>Dokumen Persyaratan Ibadah</h1>
          <p>Kelengkapan berkas muncul setelah Anda memilih paket perjalanan.</p>
        </div>
      </div>
      <div className="card" style={{ padding: '36px', textAlign: 'center' }}>
        <FileText size={46} color="var(--primary-600)" style={{ margin: '0 auto 14px' }} />
        <h3 style={{ fontSize: '1.25rem', marginBottom: '8px' }}>Status: Paket Belum Dipilih</h3>
        <p style={{ color: 'var(--text-muted)', maxWidth: '580px', margin: '0 auto 22px', lineHeight: 1.6 }}>
          Dokumen seperti KTP, KK, paspor, dan surat kesehatan baru dapat diunggah setelah
          Anda memesan paket. Pilih paket terlebih dahulu untuk membuka daftar berkas.
        </p>
        <Link to="/jamaah/marketplace" className="btn btn-primary" style={{ display: 'inline-flex', alignItems: 'center', gap: '8px' }}>
          <ShoppingBag size={18} />
          <span>Cari Paket Haji & Umrah</span>
        </Link>
      </div>
    </div>
  );

  return (
    <div>
      <div className="page-header">
        <div className="page-header-title">
          <h1>Dokumen Persyaratan Ibadah</h1>
          <p>Pantau kelengkapan berkas fisik dan digital persyaratan pendaftaran haji/umroh Anda.</p>
        </div>
      </div>

      {!jamaah.paket_id && (
        <div style={{
          display: 'flex',
          alignItems: 'center',
          gap: '12px',
          padding: '14px 18px',
          background: '#eff6ff',
          border: '1px solid #bfdbfe',
          borderRadius: 'var(--radius-lg)',
          marginBottom: '16px',
          color: '#1e40af',
          fontSize: '0.88rem'
        }}>
          <ShoppingBag size={20} style={{ flexShrink: 0 }} />
          <div>
            Paket belum dipilih. Anda tetap bisa melengkapi dokumen, tetapi statusnya
            akan tampil sebagai <strong>Paket Belum Dipilih</strong>.{' '}
            <Link to="/jamaah/marketplace" style={{ fontWeight: 700, color: 'inherit', textDecoration: 'underline' }}>
              Pilih paket
            </Link>
          </div>
        </div>
      )}

      {/* Hidden File Input */}
      <input 
        type="file" 
        ref={fileInputRef} 
        onChange={handleFileChange} 
        accept="image/jpeg,image/png,application/pdf"
        style={{ display: 'none' }} 
      />

      {/* Progress Card Persentase Kelengkapan */}
      <div className="card" style={{ marginBottom: '24px' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '12px' }}>
          <div>
            <span style={{ fontSize: '0.85rem', color: 'var(--text-muted)' }}>Progres Kelengkapan Berkas</span>
            <h2 style={{ fontSize: '1.5rem', color: 'var(--primary-800)', marginTop: '2px' }}>
              {persentase}% • {statusLabel}
            </h2>
          </div>
          <span style={{ fontSize: '0.9rem', fontWeight: 600 }}>
            {totalLengkap} dari {totalWajib} Dokumen Lengkap
          </span>
        </div>

        {/* Progress Bar */}
        <div style={{ width: '100%', height: '10px', background: 'var(--border-color)', borderRadius: '9999px', overflow: 'hidden' }}>
          <div style={{
            width: `${persentase}%`,
            height: '100%',
            background: persentase === 100 ? '#10b981' : 'linear-gradient(90deg, var(--accent-500), var(--primary-600))',
            borderRadius: '9999px',
            transition: 'width 0.4s ease'
          }} />
        </div>
      </div>

      {/* Tabel Dokumen */}
      <div className="card">
        <div className="table-container">
          <table className="data-table">
            <thead>
              <tr>
                <th>No</th>
                <th>Jenis Dokumen</th>
                <th>Status Berkas</th>
                <th>Tanggal Upload</th>
                <th>Catatan Verifikator</th>
                <th>Aksi</th>
              </tr>
            </thead>
            <tbody>
              {documents.length === 0 ? (
                  <tr><td colSpan="6" style={{ textAlign: 'center' }}>Tidak ada dokumen.</td></tr>
              ) : (
                  documents.map((doc, idx) => (
                      <tr key={doc.id}>
                        <td>{idx + 1}</td>
                        <td style={{ fontWeight: 600, textTransform: 'capitalize' }}>{doc.tipe.replace('-', ' ')}</td>
                        <td>
                          {doc.status === 'Lengkap' && <span className="status-badge verified">Lengkap</span>}
                          {doc.status === 'Menunggu Verifikasi' && <span className="status-badge pending">Menunggu Verifikasi</span>}
                          {doc.status === 'Ditolak' && <span className="status-badge rejected">Ditolak</span>}
                          {doc.status === 'Belum Ada' && <span className="status-badge" style={{ backgroundColor: '#e2e8f0', color: '#475569' }}>Belum Ada</span>}
                        </td>
                        <td>{doc.updated_at ? new Date(doc.updated_at).toLocaleDateString('id-ID') : '-'}</td>
                        <td style={{ fontSize: '0.82rem', color: 'var(--text-muted)' }}>{doc.catatan || '-'}</td>
                        <td>
                          <div style={{ display: 'flex', gap: '8px', alignItems: 'center' }}>
                            {doc.url && (
                              <a 
                                href={doc.url} 
                                target="_blank" 
                                rel="noopener noreferrer" 
                                className="btn btn-secondary btn-sm"
                                style={{ display: 'inline-flex', gap: '4px', alignItems: 'center' }}
                                title="Lihat Berkas"
                              >
                                <Eye size={14} />
                                <span>Lihat</span>
                              </a>
                            )}
                            <button 
                              className="btn btn-primary btn-sm" 
                              style={{ display: 'inline-flex', gap: '6px', alignItems: 'center' }}
                              onClick={() => handleTriggerUpload(doc.tipe)}
                              disabled={uploadingTipe === doc.tipe}
                            >
                              {uploadingTipe === doc.tipe ? (
                                <>
                                  <Loader2 size={14} className="animate-spin" />
                                  <span>Mengunggah...</span>
                                </>
                              ) : (
                                <>
                                  <Upload size={14} />
                                  <span>{doc.status === 'Belum Ada' ? 'Upload Berkas' : 'Ganti File'}</span>
                                </>
                              )}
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
    </div>
  );
}
