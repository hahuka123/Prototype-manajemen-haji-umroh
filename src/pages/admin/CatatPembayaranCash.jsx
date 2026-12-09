import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { Banknote, CheckCircle, Info, AlertCircle, RefreshCw } from 'lucide-react';
import { paymentService } from '../../services/paymentService';
import { jamaahService } from '../../services/jamaahService';
import { packageService } from '../../services/packageService';
import { installmentService } from '../../services/installmentService';
import { useAuth } from '../../hooks/useAuth';

export default function AdminCatatPembayaranCash() {
  const navigate = useNavigate();
  const { user, travelId } = useAuth();

  // State form
  const [jamaahList, setJamaahList] = useState([]);
  const [packages, setPackages] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');
  const [termsError, setTermsError] = useState('');
  const [formError, setFormError] = useState('');
  const [submitting, setSubmitting] = useState(false);

  const [selectedJamaahId, setSelectedJamaahId] = useState('');
  const [terms, setTerms] = useState([]);
  const [selectedTermId, setSelectedTermId] = useState('');
  const [loadingTerms, setLoadingTerms] = useState(false);

  const [paymentType, setPaymentType] = useState('installment'); // full | installment
  const [nominal, setNominal] = useState('');
  const [paymentDate, setPaymentDate] = useState(new Date().toISOString().split('T')[0]);
  const [notes, setNotes] = useState('Pembayaran tunai di kantor biro');
  const [isSuccess, setIsSuccess] = useState(false);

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
      setSelectedJamaahId(current => (
        jData?.some(j => String(j.id) === current)
          ? current
          : String(jData?.[0]?.id || '')
      ));
    } catch (err) {
      console.error(err);
      setLoadError(err.message || 'Gagal memuat data jamaah dan paket.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchData();
  }, [travelId]);

  useEffect(() => {
    if (!selectedJamaahId) {
      setTerms([]);
      setSelectedTermId('');
      return;
    }
    let isMounted = true;
    const fetchTerms = async () => {
      try {
        setLoadingTerms(true);
        setTermsError('');
        const tData = await installmentService.getTermsByJamaah(selectedJamaahId);
        if (isMounted) {
          setTerms(tData || []);
          setSelectedTermId('');
        }
      } catch (err) {
        console.error('Gagal memuat termin jamaah:', err);
        if (isMounted) {
          setTerms([]);
          setTermsError(err.message || 'Jadwal termin tidak dapat dimuat.');
        }
      } finally {
        if (isMounted) setLoadingTerms(false);
      }
    };
    fetchTerms();
    return () => { isMounted = false; };
  }, [selectedJamaahId]);

  const selectedJamaah = jamaahList.find(j => String(j.id) === selectedJamaahId);
  const sisaTagihan = Number(selectedJamaah?.sisa_tagihan || 0);

  function handleTypeChange(type) {
    setPaymentType(type);
    if (type === 'full') {
      setNominal(String(sisaTagihan));
      setSelectedTermId('');
    } else {
      setNominal('');
    }
  }

  async function handleSubmit(e) {
    e.preventDefault();
    const num = Number(nominal);
    setFormError('');

    if (!selectedJamaahId) {
      setFormError('Pilih jamaah sebelum mencatat pembayaran.');
      return;
    }
    if (!Number.isFinite(num) || num <= 0 || num > sisaTagihan) {
      setFormError(`Nominal harus lebih besar dari 0 dan maksimal Rp ${sisaTagihan.toLocaleString('id-ID')}.`);
      return;
    }

    try {
        setSubmitting(true);
        const adminId = user?.id || null;
        await paymentService.submitCash({
            jamaah_id: selectedJamaahId,
            installment_term_id: paymentType === 'installment' && selectedTermId ? selectedTermId : null,
            jenis: paymentType,
            nominal: num,
            catatan: notes,
            tanggal: paymentDate
        }, adminId);
        
        setIsSuccess(true);
        setTimeout(() => {
          navigate('/travel/pembayaran');
        }, 1500);
    } catch (err) {
        console.error(err);
        setFormError(err.message || 'Gagal menyimpan pembayaran tunai.');
    } finally {
        setSubmitting(false);
    }
  }

  const getPackageName = (id) => {
      const p = packages.find(pkg => pkg.id === id);
      return p ? p.name || p.nama : '-';
  };

  return (
    <div style={{ maxWidth: '650px', margin: '0 auto' }}>
      <div className="page-header">
        <div className="page-header-title">
          <h1>Catat Pembayaran Tunai (Cash)</h1>
          <p>Catat transaksi saat jamaah menyerahkan uang fisik di kantor biro Travel.</p>
        </div>
      </div>

      {loadError && (
        <div className="alert alert-error" role="alert">
          <AlertCircle size={18} />
          <span>{loadError}</span>
          <button type="button" className="btn btn-secondary btn-sm" onClick={fetchData} disabled={loading}>
            <RefreshCw size={14} /> Coba lagi
          </button>
        </div>
      )}

      <div className="card">
        {/* Banner Rule 2 */}
        <div style={{
          display: 'flex',
          gap: '10px',
          padding: '12px 16px',
          background: 'var(--primary-50)',
          border: '1px solid var(--primary-100)',
          borderRadius: 'var(--radius-md)',
          marginBottom: '20px',
          color: 'var(--primary-800)',
          fontSize: '0.85rem'
        }}>
          <Info size={20} style={{ flexShrink: 0, marginTop: '2px' }} />
          <div>
            <strong>Rule Pembayaran Cash:</strong> Transaksi cash yang Anda catat akan <strong>langsung berstatus Terverifikasi (Verified)</strong> dan otomatis mengurangi sisa tagihan jamaah seketika.
          </div>
        </div>

        {loading ? (
            <div className="text-center p-8" role="status">Memuat jamaah dan paket...</div>
        ) : isSuccess ? (
          <div style={{ textAlign: 'center', padding: '30px 10px' }}>
            <CheckCircle size={54} color="#10b981" style={{ margin: '0 auto 16px' }} />
            <h3 style={{ marginBottom: '8px' }}>Pembayaran Cash Berhasil Dicatat!</h3>
            <p style={{ color: 'var(--text-muted)', fontSize: '0.9rem' }}>
              Status: <strong>Terverifikasi (Verified)</strong>. Mengalihkan ke riwayat transaksi...
            </p>
          </div>
        ) : loadError ? (
          <div className="text-center p-8" style={{ color: 'var(--text-muted)' }}>Form pembayaran belum dapat dimuat.</div>
        ) : jamaahList.length === 0 ? (
          <div className="text-center p-8">
            <h3>Belum ada jamaah yang dapat dipilih</h3>
            <p style={{ color: 'var(--text-muted)' }}>Tambahkan jamaah terlebih dahulu sebelum mencatat pembayaran tunai.</p>
            <button type="button" className="btn btn-secondary" onClick={() => navigate('/travel/jamaah')}>Buka Manajemen Jamaah</button>
          </div>
        ) : (
          <form onSubmit={handleSubmit}>
            {formError && <div className="alert alert-error" role="alert">{formError}</div>}
            {termsError && (
              <div className="alert alert-error" role="alert">
                <AlertCircle size={18} />
                <span>{termsError} Pembayaran masih dapat dicatat sebagai cicilan umum tanpa alokasi termin.</span>
              </div>
            )}
            <div className="form-group">
              <label className="form-label" htmlFor="cash-jamaah">Pilih Jamaah</label>
              <select 
                id="cash-jamaah"
                className="form-select"
                value={selectedJamaahId}
                onChange={(e) => setSelectedJamaahId(e.target.value)}
              >
                {jamaahList.map(j => (
                    <option key={j.id} value={j.id}>
                        {j.nama_lengkap} ({getPackageName(j.paket_id)} • Sisa: Rp {Number(j.sisa_tagihan || 0).toLocaleString('id-ID')})
                    </option>
                ))}
              </select>
            </div>
            
            {sisaTagihan === 0 && selectedJamaah && (
                 <div style={{ padding: '12px', background: '#ecfdf5', color: '#047857', border: '1px solid #10b981', borderRadius: '8px', marginBottom: '16px' }}>
                     Jamaah ini sudah Lunas.
                 </div>
            )}

            <div className="form-group">
              <label className="form-label">Jenis Pembayaran</label>
              <div style={{ display: 'flex', gap: '16px', marginTop: '6px' }}>
                <label style={{ display: 'flex', alignItems: 'center', gap: '8px', cursor: 'pointer', fontSize: '0.9rem' }}>
                  <input
                    type="radio"
                    name="cashPaymentType"
                    checked={paymentType === 'installment'}
                    onChange={() => handleTypeChange('installment')}
                    disabled={sisaTagihan === 0}
                  />
                  <span>Cicilan (Sebagian Tagihan)</span>
                </label>
                <label style={{ display: 'flex', alignItems: 'center', gap: '8px', cursor: 'pointer', fontSize: '0.9rem' }}>
                  <input
                    type="radio"
                    name="cashPaymentType"
                    checked={paymentType === 'full'}
                    onChange={() => handleTypeChange('full')}
                    disabled={sisaTagihan === 0}
                  />
                  <span>Bayar Penuh (Pelunasan Otomatis)</span>
                </label>
              </div>
            </div>

            {paymentType === 'installment' && (
              <div className="form-group">
                <label className="form-label">Alokasi Termin Cicilan (Opsional)</label>
                <select
                  className="form-select"
                  value={selectedTermId}
                  onChange={(e) => {
                    const val = e.target.value;
                    setSelectedTermId(val);
                    if (val) {
                      const t = terms.find(item => (item.id === val || item.term_id === val));
                      if (t && Number(t.remaining_amount) > 0) {
                        setNominal(String(Math.min(Number(t.remaining_amount), sisaTagihan)));
                        setNotes(`Pembayaran tunai Termin #${t.term_number}: ${t.title}`);
                      }
                    }
                  }}
                  disabled={loadingTerms || sisaTagihan === 0}
                >
                  <option value="">-- Pembayaran Bebas (Tanpa Alokasi Termin) --</option>
                  {terms.map((t) => (
                    <option key={t.id || t.term_id} value={t.id || t.term_id}>
                      Termin #{t.term_number}: {t.title} (Sisa: Rp {Number(t.remaining_amount || 0).toLocaleString('id-ID')} • Status: {t.status})
                    </option>
                  ))}
                </select>
                {terms.length === 0 && !loadingTerms && (
                  <small style={{ color: 'var(--text-muted)', display: 'block', marginTop: '4px' }}>
                    Jamaah ini belum memiliki jadwal termin cicilan. Pembayaran akan dicatat sebagai cicilan umum.
                  </small>
                )}
              </div>
            )}

            <div className="form-group">
              <label className="form-label" htmlFor="cash-amount">
                Nominal Pembayaran (Rp)
                {paymentType === 'full' && <span style={{ color: 'var(--primary-600)', fontSize: '0.78rem', marginLeft: '6px' }}>(Otomatis Sisa Tagihan)</span>}
              </label>
              <input
                id="cash-amount"
                type="number"
                required
                className="form-input"
                readOnly={paymentType === 'full' || sisaTagihan === 0}
                value={nominal}
                onChange={(e) => setNominal(e.target.value)}
                min="1000"
                max={sisaTagihan}
              />
              <span className="form-helper">
                Maksimal nominal input: Rp {sisaTagihan.toLocaleString('id-ID')}
              </span>
            </div>

            <div className="form-group">
              <label className="form-label" htmlFor="cash-date">Tanggal Transaksi Tunai</label>
              <input
                id="cash-date"
                type="date"
                required
                className="form-input"
                value={paymentDate}
                onChange={(e) => setPaymentDate(e.target.value)}
              />
            </div>

            <div className="form-group">
              <label className="form-label" htmlFor="cash-notes">Catatan Kwitansi / Keterangan</label>
              <textarea
                id="cash-notes"
                className="form-textarea"
                rows={2}
                placeholder="Contoh: Diterima oleh staf kasir kantor pusat"
                value={notes}
                onChange={(e) => setNotes(e.target.value)}
              />
            </div>

            <div style={{ display: 'flex', gap: '12px', marginTop: '24px' }}>
              <button
                type="button"
                className="btn btn-secondary"
                style={{ flex: 1 }}
                onClick={() => navigate('/travel/pembayaran')}
              >
                Batal
              </button>
              <button
                type="submit"
                className="btn btn-primary"
                style={{ flex: 2 }}
                disabled={sisaTagihan === 0 || submitting || loadingTerms}
              >
                <Banknote size={18} />
                <span>{submitting ? 'Menyimpan...' : 'Simpan Transaksi Cash (Verified)'}</span>
              </button>
            </div>
          </form>
        )}
      </div>
    </div>
  );
}
