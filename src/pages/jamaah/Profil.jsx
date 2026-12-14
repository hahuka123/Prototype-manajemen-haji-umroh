import React, { useState, useEffect } from 'react';
import { Link } from 'react-router-dom';
import { useAuth } from '../../hooks/useAuth';
import { 
  User, 
  Phone, 
  MapPin, 
  CreditCard, 
  ShieldCheck, 
  Edit3, 
  Save, 
  X, 
  AlertCircle, 
  CheckCircle2, 
  Calendar, 
  FileText,
  Lock,
  ShoppingBag
} from 'lucide-react';
import { jamaahService } from '../../services/jamaahService';
import { packageService } from '../../services/packageService';

export default function JamaahProfil() {
  const { user, profile, refreshProfile } = useAuth();
  const [jamaah, setJamaah] = useState(null);
  const [paket, setPaket] = useState(null);
  const [loading, setLoading] = useState(true);

  // State mode edit & feedback
  const [isEditing, setIsEditing] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [errorMsg, setErrorMsg] = useState('');
  const [successMsg, setSuccessMsg] = useState('');

  // Form states untuk field yang diizinkan diedit
  const [fullName, setFullName] = useState('');
  const [phone, setPhone] = useState('');
  const [address, setAddress] = useState('');
  const [passportNumber, setPassportNumber] = useState('');
  const [gender, setGender] = useState('Laki-laki');
  const [birthDate, setBirthDate] = useState('');

  const fetchData = async () => {
    try {
      setLoading(true);
      if (!profile?.id) return;
      const j = await jamaahService.getMyJamaah(profile.id);
      setJamaah(j);
      if (j && j.paket_id) {
        const pkgs = await packageService.getPackages();
        setPaket((pkgs || []).find(p => p.id === j.paket_id));
      }
    } catch (err) {
      console.error(err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    if (profile?.id) {
      fetchData();
    }
  }, [profile?.id]);

  // Masuk ke mode edit dan isi form dengan data aktual
  const enterEditMode = () => {
    setErrorMsg('');
    setSuccessMsg('');
    setFullName(jamaah?.nama_lengkap || profile?.full_name || '');
    setPhone(jamaah?.no_telepon || jamaah?.phone || profile?.phone || '');
    setAddress(jamaah?.alamat || jamaah?.address || '');
    setPassportNumber(jamaah?.nomor_paspor || jamaah?.passport_number || '');
    setGender(jamaah?.jenis_kelamin || jamaah?.gender || 'Laki-laki');
    setBirthDate(jamaah?.tanggal_lahir || jamaah?.birth_date || '');
    setIsEditing(true);
  };

  // Batalkan pengeditan dan kembalikan state form
  const handleCancel = () => {
    setErrorMsg('');
    setIsEditing(false);
  };

  // Simpan perubahan profil
  const handleSave = async (e) => {
    e.preventDefault();
    setErrorMsg('');
    setSuccessMsg('');

    // Validasi lokal
    const cleanName = fullName.trim();
    if (!cleanName || cleanName.length < 2) {
      setErrorMsg('Nama lengkap wajib diisi minimal 2 karakter.');
      return;
    }

    const cleanPhone = phone.trim();
    if (!cleanPhone) {
      setErrorMsg('Nomor telepon / WhatsApp wajib diisi.');
      return;
    }
    const phoneDigits = cleanPhone.replace(/[\s-]/g, '');
    if (!/^[0-9+]{9,16}$/.test(phoneDigits)) {
      setErrorMsg('Nomor telepon harus terdiri dari 9 hingga 16 digit angka.');
      return;
    }

    if (birthDate) {
      const bDate = new Date(birthDate);
      if (isNaN(bDate.getTime()) || bDate > new Date()) {
        setErrorMsg('Tanggal lahir tidak valid atau berada di masa depan.');
        return;
      }
    }

    try {
      setSubmitting(true);
      const payload = {
        profile_id: profile?.id,
        nama_lengkap: cleanName,
        no_telepon: cleanPhone,
        alamat: address.trim(),
        nomor_paspor: passportNumber.trim() || null,
        jenis_kelamin: gender,
        tanggal_lahir: birthDate || null,
      };

      await jamaahService.updateMyProfile(payload);

      if (refreshProfile) {
        try {
          await refreshProfile();
        } catch (e) {
          console.warn('Gagal refresh profile auth:', e);
        }
      }

      await fetchData();
      setSuccessMsg('Profil data jamaah berhasil diperbarui!');
      setIsEditing(false);
    } catch (err) {
      console.error(err);
      setErrorMsg(err.message || 'Gagal menyimpan perubahan profil data jamaah.');
    } finally {
      setSubmitting(false);
    }
  };

  const handleSaveAccount = async (e) => {
    e.preventDefault();
    setErrorMsg('');
    setSuccessMsg('');

    const cleanName = fullName.trim();
    if (!cleanName || cleanName.length < 2) {
      setErrorMsg('Nama lengkap wajib diisi minimal 2 karakter.');
      return;
    }

    const cleanPhone = phone.trim();
    if (!cleanPhone) {
      setErrorMsg('Nomor telepon / WhatsApp wajib diisi.');
      return;
    }
    const phoneDigits = cleanPhone.replace(/[\s-]/g, '');
    if (!/^[0-9+]{9,16}$/.test(phoneDigits)) {
      setErrorMsg('Nomor telepon harus terdiri dari 9 hingga 16 digit angka.');
      return;
    }

    try {
      setSubmitting(true);
      const res = await jamaahService.updateMyProfile({
        profile_id: profile?.id,
        nama_lengkap: cleanName,
        no_telepon: cleanPhone,
      });

      if (refreshProfile) {
        try {
          await refreshProfile();
        } catch (refreshErr) {
          console.warn('Gagal refresh profile auth:', refreshErr);
        }
      }

      await fetchData();
      setSuccessMsg(res?.message || 'Profil akun berhasil diperbarui.');
      setIsEditing(false);
    } catch (err) {
      console.error(err);
      setErrorMsg(err.message || 'Gagal menyimpan profil akun.');
    } finally {
      setSubmitting(false);
    }
  };

  if (loading) return <div className="p-8 text-center">Loading...</div>;

  if (!jamaah) {
    return (
      <div style={{ maxWidth: '780px', margin: '0 auto', paddingBottom: '40px' }}>
        <div className="page-header" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', flexWrap: 'wrap', gap: '12px' }}>
          <div className="page-header-title">
            <h1>Profil Saya</h1>
            <p>Kelola informasi akun Anda. Data kependudukan diminta saat memesan paket.</p>
          </div>

          {!isEditing ? (
            <button
              type="button"
              onClick={enterEditMode}
              className="btn btn-primary btn-sm"
              style={{ display: 'inline-flex', alignItems: 'center', gap: '8px' }}
            >
              <Edit3 size={16} />
              <span>Edit Profil</span>
            </button>
          ) : (
            <button
              type="button"
              onClick={handleCancel}
              className="btn btn-secondary btn-sm"
              style={{ display: 'inline-flex', alignItems: 'center', gap: '8px' }}
            >
              <X size={16} />
              <span>Batal</span>
            </button>
          )}
        </div>

        {successMsg && (
          <div style={{
            display: 'flex',
            alignItems: 'center',
            gap: '10px',
            padding: '14px 18px',
            background: '#ecfdf5',
            border: '1px solid #a7f3d0',
            borderRadius: 'var(--radius-lg)',
            color: '#065f46',
            fontSize: '0.92rem',
            marginBottom: '20px'
          }}>
            <CheckCircle2 size={20} style={{ flexShrink: 0 }} />
            <span>{successMsg}</span>
          </div>
        )}

        {errorMsg && (
          <div style={{
            display: 'flex',
            alignItems: 'center',
            gap: '10px',
            padding: '14px 18px',
            background: '#fef2f2',
            border: '1px solid #fecaca',
            borderRadius: 'var(--radius-lg)',
            color: '#b91c1c',
            fontSize: '0.92rem',
            marginBottom: '20px'
          }}>
            <AlertCircle size={20} style={{ flexShrink: 0 }} />
            <span>{errorMsg}</span>
          </div>
        )}

        <div className="card" style={{ padding: '28px' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '16px', paddingBottom: '20px', borderBottom: '1px solid var(--border-color)', flexWrap: 'wrap' }}>
            <div style={{
              width: '64px',
              height: '64px',
              borderRadius: '50%',
              background: 'linear-gradient(135deg, var(--primary-700), var(--primary-500))',
              color: '#fff',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              boxShadow: '0 4px 6px -1px rgba(0,0,0,0.1)'
            }}>
              <User size={32} />
            </div>
            <div>
              <h2 style={{ fontSize: '1.35rem', marginBottom: '4px' }}>
                {isEditing ? (fullName || 'Edit Profil') : (profile?.full_name || 'Jamaah')}
              </h2>
              <span className="status-badge pending">Akun Jamaah</span>
            </div>
          </div>

          {isEditing ? (
            <form onSubmit={handleSaveAccount} style={{ paddingTop: '22px' }}>
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(260px, 1fr))', gap: '20px' }}>
                <div className="form-group">
                  <label className="form-label" htmlFor="accountFullName">
                    Nama Lengkap <span style={{ color: '#ef4444' }}>*</span>
                  </label>
                  <input
                    id="accountFullName"
                    type="text"
                    required
                    value={fullName}
                    onChange={(e) => setFullName(e.target.value)}
                    className="form-input"
                    placeholder="Nama lengkap Anda"
                    disabled={submitting}
                  />
                </div>

                <div className="form-group">
                  <label className="form-label" htmlFor="accountPhone">
                    Nomor Telepon / WhatsApp <span style={{ color: '#ef4444' }}>*</span>
                  </label>
                  <input
                    id="accountPhone"
                    type="tel"
                    required
                    value={phone}
                    onChange={(e) => setPhone(e.target.value)}
                    className="form-input"
                    placeholder="Contoh: 081234567890"
                    disabled={submitting}
                  />
                </div>

                <div className="form-group">
                  <label className="form-label" htmlFor="accountEmail">
                    Email Akun
                  </label>
                  <input
                    id="accountEmail"
                    type="email"
                    value={user?.email || '-'}
                    className="form-input"
                    disabled
                    readOnly
                    style={{ background: '#f8fafc', cursor: 'not-allowed', color: 'var(--text-muted)' }}
                  />
                  <span className="form-helper" style={{ fontSize: '0.78rem', color: 'var(--text-muted)' }}>
                    Email mengikuti akun Google yang digunakan untuk login.
                  </span>
                </div>
              </div>

              <div style={{
                display: 'flex',
                alignItems: 'center',
                gap: '12px',
                padding: '16px 18px',
                background: '#eff6ff',
                border: '1px solid #bfdbfe',
                borderRadius: 'var(--radius-lg)',
                color: '#1e40af',
                fontSize: '0.88rem',
                margin: '20px 0'
              }}>
                <AlertCircle size={20} style={{ flexShrink: 0 }} />
                <div>
                  NIK, paspor, alamat, jenis kelamin, dan tanggal lahir tidak perlu diisi
                  sekarang. Data itu diminta saat Anda membuat pesanan paket.
                </div>
              </div>

              <div style={{ display: 'flex', gap: '12px', flexWrap: 'wrap' }}>
                <button
                  type="submit"
                  disabled={submitting}
                  className="btn btn-primary"
                  style={{ display: 'inline-flex', alignItems: 'center', gap: '8px' }}
                >
                  <Save size={18} />
                  <span>{submitting ? 'Menyimpan...' : 'Simpan Perubahan'}</span>
                </button>
                <button
                  type="button"
                  onClick={handleCancel}
                  disabled={submitting}
                  className="btn btn-secondary"
                >
                  Batal
                </button>
              </div>
            </form>
          ) : (
            <>
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(240px, 1fr))', gap: '20px', padding: '22px 0' }}>
                <div>
                  <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)', marginBottom: '4px' }}>Nama Akun</div>
                  <div style={{ fontWeight: 600 }}>{profile?.full_name || '-'}</div>
                </div>
                <div>
                  <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)', marginBottom: '4px' }}>Nomor Telepon</div>
                  <div style={{ fontWeight: 600 }}>{profile?.phone || 'Belum diisi'}</div>
                </div>
                <div>
                  <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)', marginBottom: '4px' }}>Email Akun</div>
                  <div style={{ fontWeight: 600, wordBreak: 'break-word' }}>{user?.email || '-'}</div>
                </div>
                <div>
                  <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)', marginBottom: '4px' }}>NIK</div>
                  <div style={{ fontWeight: 600 }}>Diminta saat memesan paket</div>
                </div>
                <div>
                  <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)', marginBottom: '4px' }}>Paket</div>
                  <div style={{ fontWeight: 600 }}>Belum dipilih</div>
                </div>
              </div>

              <div style={{
                display: 'flex',
                alignItems: 'center',
                gap: '12px',
                padding: '16px 18px',
                background: '#eff6ff',
                border: '1px solid #bfdbfe',
                borderRadius: 'var(--radius-lg)',
                color: '#1e40af',
                fontSize: '0.88rem',
                marginBottom: '20px'
              }}>
                <AlertCircle size={20} style={{ flexShrink: 0 }} />
                <div>
                  Data kependudukan (NIK), paspor, dan alamat akan diminta saat Anda membuat
                  pesanan paket. Login tidak memerlukan data tersebut.
                </div>
              </div>

              <Link
                to="/jamaah/marketplace"
                className="btn btn-primary"
                style={{ display: 'inline-flex', alignItems: 'center', gap: '8px' }}
              >
                <ShoppingBag size={18} />
                <span>Cari Paket Haji & Umrah</span>
              </Link>
            </>
          )}
        </div>
      </div>
    );
  }

  return (
    <div style={{ maxWidth: '780px', margin: '0 auto', paddingBottom: '40px' }}>
      <div className="page-header" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', flexWrap: 'wrap', gap: '12px' }}>
        <div className="page-header-title">
          <h1>Profil Data Jamaah</h1>
          <p>Informasi identitas pribadi Anda yang terdaftar pada sistem biro perjalanan.</p>
        </div>

        {!isEditing && (
          <button 
            type="button"
            onClick={enterEditMode} 
            className="btn btn-primary btn-sm"
            style={{ display: 'inline-flex', alignItems: 'center', gap: '8px' }}
          >
            <Edit3 size={16} />
            <span>Edit Profil</span>
          </button>
        )}
      </div>

      {/* Notifikasi Feedback */}
      {successMsg && (
        <div style={{
          display: 'flex',
          alignItems: 'center',
          gap: '10px',
          padding: '14px 18px',
          background: '#ecfdf5',
          border: '1px solid #a7f3d0',
          borderRadius: 'var(--radius-lg)',
          color: '#065f46',
          fontSize: '0.92rem',
          marginBottom: '20px'
        }}>
          <CheckCircle2 size={20} style={{ flexShrink: 0 }} />
          <span>{successMsg}</span>
        </div>
      )}

      {errorMsg && (
        <div style={{
          display: 'flex',
          alignItems: 'center',
          gap: '10px',
          padding: '14px 18px',
          background: '#fef2f2',
          border: '1px solid #fecaca',
          borderRadius: 'var(--radius-lg)',
          color: '#b91c1c',
          fontSize: '0.92rem',
          marginBottom: '20px'
        }}>
          <AlertCircle size={20} style={{ flexShrink: 0 }} />
          <span>{errorMsg}</span>
        </div>
      )}

      {/* Card Utama */}
      <div className="card">
        {/* Header Profil (Avatar + Nama & Status) */}
        <div style={{ 
          display: 'flex', 
          alignItems: 'center', 
          justifyContent: 'space-between',
          gap: '16px', 
          marginBottom: '24px', 
          paddingBottom: '20px', 
          borderBottom: '1px solid var(--border-color)',
          flexWrap: 'wrap'
        }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '16px' }}>
            <div style={{
              width: '64px',
              height: '64px',
              borderRadius: '50%',
              background: 'linear-gradient(135deg, var(--primary-700), var(--primary-500))',
              color: '#fff',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              fontSize: '1.6rem',
              boxShadow: '0 4px 6px -1px rgba(0,0,0,0.1)'
            }}>
              <User size={32} />
            </div>
            <div>
              <h2 style={{ fontSize: '1.35rem', marginBottom: '4px' }}>
                {isEditing ? (fullName || 'Edit Profil') : jamaah.nama_lengkap}
              </h2>
              <div style={{ display: 'flex', gap: '8px', alignItems: 'center' }}>
                <span className={`status-badge ${jamaah.status_pembayaran === 'Lunas' ? 'verified' : 'pending'}`}>
                  {jamaah.status_pembayaran}
                </span>
                <span style={{ fontSize: '0.82rem', color: 'var(--text-muted)' }}>
                  • Paket {paket ? paket.nama : (jamaah.package_name || '-')}
                </span>
              </div>
            </div>
          </div>

          {isEditing && (
            <span style={{
              fontSize: '0.82rem',
              padding: '6px 12px',
              background: '#f0fdf4',
              border: '1px solid #bbf7d0',
              borderRadius: '20px',
              color: 'var(--primary-800)',
              fontWeight: 600
            }}>
              Mode Pengeditan Aktif
            </span>
          )}
        </div>

        {/* Form Mode Edit vs Tampilan Mode Baca */}
        {isEditing ? (
          <form onSubmit={handleSave}>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(280px, 1fr))', gap: '20px' }}>
              {/* NIK (Read-Only) */}
              <div className="form-group">
                <label className="form-label" style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
                  <span>Nomor Induk Kependudukan (NIK)</span>
                  <Lock size={14} style={{ color: 'var(--text-muted)' }} />
                </label>
                <input
                  type="text"
                  value={jamaah.nik}
                  disabled
                  readOnly
                  className="form-input"
                  style={{ background: '#f8fafc', cursor: 'not-allowed', color: 'var(--text-muted)' }}
                />
                <span className="form-helper" style={{ fontSize: '0.78rem', color: 'var(--text-muted)' }}>
                  NIK permanen dan terhubung dengan dokumen resmi.
                </span>
              </div>

              {/* Nama Lengkap */}
              <div className="form-group">
                <label className="form-label" htmlFor="fullName">
                  Nama Lengkap (Sesuai KTP) <span style={{ color: '#ef4444' }}>*</span>
                </label>
                <input
                  id="fullName"
                  type="text"
                  required
                  value={fullName}
                  onChange={(e) => setFullName(e.target.value)}
                  className="form-input"
                  placeholder="Nama lengkap Anda"
                  disabled={submitting}
                />
              </div>

              {/* Nomor Telepon / WA */}
              <div className="form-group">
                <label className="form-label" htmlFor="phone">
                  Nomor Telepon / WhatsApp <span style={{ color: '#ef4444' }}>*</span>
                </label>
                <input
                  id="phone"
                  type="tel"
                  required
                  value={phone}
                  onChange={(e) => setPhone(e.target.value)}
                  className="form-input"
                  placeholder="Contoh: 081234567890"
                  disabled={submitting}
                />
              </div>

              {/* Nomor Paspor */}
              <div className="form-group">
                <label className="form-label" htmlFor="passportNumber">
                  Nomor Paspor (Opsional)
                </label>
                <input
                  id="passportNumber"
                  type="text"
                  value={passportNumber}
                  onChange={(e) => setPassportNumber(e.target.value.toUpperCase())}
                  className="form-input"
                  placeholder="Contoh: B1234567"
                  disabled={submitting}
                />
              </div>

              {/* Jenis Kelamin */}
              <div className="form-group">
                <label className="form-label" htmlFor="gender">
                  Jenis Kelamin <span style={{ color: '#ef4444' }}>*</span>
                </label>
                <select
                  id="gender"
                  value={gender}
                  onChange={(e) => setGender(e.target.value)}
                  className="form-select"
                  disabled={submitting}
                >
                  <option value="Laki-laki">Laki-laki</option>
                  <option value="Perempuan">Perempuan</option>
                </select>
              </div>

              {/* Tanggal Lahir */}
              <div className="form-group">
                <label className="form-label" htmlFor="birthDate">
                  Tanggal Lahir
                </label>
                <input
                  id="birthDate"
                  type="date"
                  value={birthDate}
                  onChange={(e) => setBirthDate(e.target.value)}
                  className="form-input"
                  disabled={submitting}
                />
              </div>
            </div>

            {/* Alamat Domisili */}
            <div className="form-group" style={{ marginTop: '20px' }}>
              <label className="form-label" htmlFor="address">
                Alamat Lengkap Domisili <span style={{ color: '#ef4444' }}>*</span>
              </label>
              <textarea
                id="address"
                rows={3}
                required
                value={address}
                onChange={(e) => setAddress(e.target.value)}
                className="form-textarea"
                placeholder="Alamat tempat tinggal lengkap Anda"
                disabled={submitting}
              />
            </div>

            {/* Action Buttons */}
            <div style={{
              display: 'flex',
              justifyContent: 'flex-end',
              gap: '12px',
              marginTop: '28px',
              paddingTop: '20px',
              borderTop: '1px solid var(--border-color)'
            }}>
              <button
                type="button"
                onClick={handleCancel}
                disabled={submitting}
                className="btn btn-secondary"
                style={{ display: 'inline-flex', alignItems: 'center', gap: '6px' }}
              >
                <X size={16} />
                <span>Batal</span>
              </button>

              <button
                type="submit"
                disabled={submitting}
                className="btn btn-primary"
                style={{ display: 'inline-flex', alignItems: 'center', gap: '6px' }}
              >
                <Save size={16} />
                <span>{submitting ? 'Menyimpan...' : 'Simpan Perubahan'}</span>
              </button>
            </div>
          </form>
        ) : (
          /* Tampilan Mode Baca (Read-Only View) */
          <>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(260px, 1fr))', gap: '22px' }}>
              <div>
                <span className="stat-label">Nomor Induk Kependudukan (NIK)</span>
                <div style={{ fontWeight: 600, fontSize: '0.98rem', marginTop: '4px' }}>{jamaah.nik}</div>
              </div>

              <div>
                <span className="stat-label">Jenis Kelamin</span>
                <div style={{ fontWeight: 600, fontSize: '0.98rem', marginTop: '4px' }}>
                  {jamaah.jenis_kelamin === 'L' || jamaah.jenis_kelamin === 'Laki-laki' 
                    ? 'Laki-laki' 
                    : (jamaah.jenis_kelamin === 'P' || jamaah.jenis_kelamin === 'Perempuan' 
                        ? 'Perempuan' 
                        : (jamaah.jenis_kelamin || '-'))}
                </div>
              </div>

              <div>
                <span className="stat-label">Nomor Telepon / WhatsApp</span>
                <div style={{ fontWeight: 600, fontSize: '0.98rem', marginTop: '4px' }}>
                  {jamaah.no_telepon || jamaah.phone || '-'}
                </div>
              </div>

              <div>
                <span className="stat-label">Tanggal Lahir</span>
                <div style={{ fontWeight: 600, fontSize: '0.98rem', marginTop: '4px' }}>
                  {jamaah.tanggal_lahir || jamaah.birth_date || '-'}
                </div>
              </div>

              <div>
                <span className="stat-label">Nomor Paspor</span>
                <div style={{ fontWeight: 600, fontSize: '0.98rem', marginTop: '4px' }}>
                  {jamaah.nomor_paspor || jamaah.passport_number || '-'}
                </div>
              </div>

              <div>
                <span className="stat-label">Status Keberangkatan</span>
                <div style={{ marginTop: '6px' }}>
                  <span className={`status-badge ${
                    jamaah.status_keberangkatan === 'Dokumen Terverifikasi' || jamaah.status_keberangkatan === 'Siap Berangkat' || jamaah.status_keberangkatan === 'Sudah Berangkat' || jamaah.status_keberangkatan === 'Selesai'
                      ? 'verified'
                      : jamaah.status_keberangkatan === 'Perlu Perbaikan'
                      ? 'rejected'
                      : 'pending'
                  }`}>
                    {jamaah.status_keberangkatan || 'Pendaftaran'}
                  </span>
                </div>
              </div>
            </div>

            <div style={{ marginTop: '24px', paddingTop: '18px', borderTop: '1px solid var(--border-color)' }}>
              <span className="stat-label">Alamat Domisili</span>
              <div style={{ fontWeight: 500, fontSize: '0.95rem', marginTop: '4px', lineHeight: 1.5 }}>
                {jamaah.alamat || jamaah.address || '-'}
              </div>
            </div>
          </>
        )}
      </div>
    </div>
  );
}
