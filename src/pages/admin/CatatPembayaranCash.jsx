import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { Banknote, CheckCircle, Info } from 'lucide-react';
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

  const [selectedJamaahId, setSelectedJamaahId] = useState('');
  const [terms, setTerms] = useState([]);
  const [selectedTermId, setSelectedTermId] = useState('');
  const [loadingTerms, setLoadingTerms] = useState(false);

  const [paymentType, setPaymentType] = useState('installment'); // full | installment
  const [nominal, setNominal] = useState('');
  const [paymentDate, setPaymentDate] = useState(new Date().toISOString().split('T')[0]);
  const [notes, setNotes] = useState('Pembayaran tunai di kantor biro');
  const [isSuccess, setIsSuccess] = useState(false);

  useEffect(() => {
      const fetchData = async () => {
          try {
              setLoading(true);
              const [jData, pData] = await Promise.all([
                  jamaahService.getJamaah(),
                  packageService.getPackages({ travelId, requireTravelId: true })
              ]);
              setJamaahList(jData);
              setPackages(pData);
              if (jData.length > 0) {
                  setSelectedJamaahId(String(jData[0].id));
              }
          } catch (err) {
              console.error(err);
          } finally {
              setLoading(false);
          }
      };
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
        const tData = await installmentService.getTermsByJamaah(selectedJamaahId);
        if (isMounted) {
          setTerms(tData || []);
          setSelectedTermId('');
        }
      } catch (err) {
        console.warn('Gagal memuat termin jamaah:', err);
        if (isMounted) setTerms([]);
      } finally {
        if (isMounted) setLoadingTerms(false);
      }
    };
    fetchTerms();
    return () => { isMounted = false; };
  }, [selectedJamaahId]);

  const selectedJamaah = jamaahList.find(j => String(j.id) === selectedJamaahId);
  const sisaTagihan = selectedJamaah ? selectedJamaah.sisa_tagihan : 0;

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

    if (num <= 0 || num > sisaTagihan) {
      alert(`Nominal harus lebih besar dari 0 dan maksimal Rp ${sisaTagihan.toLocaleString('id-ID')}`);
      return;
    }

    try {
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
        alert(err.message);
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
          <p>Khusus dicatat oleh Admin/Petugas saat jamaah menyerahkan uang fisik di kantor biro travel.</p>
        </div>
      </div>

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
            <div className="text-center p-8">Loading...</div>
        ) : isSuccess ? (
          <div style={{ textAlign: 'center', padding: '30px 10px' }}>
            <CheckCircle size={54} color="#10b981" style={{ margin: '0 auto 16px' }} />
            <h3 style={{ marginBottom: '8px' }}>Pembayaran Cash Berhasil Dicatat!</h3>
            <p style={{ color: 'var(--text-muted)', fontSize: '0.9rem' }}>
              Status: <strong>Terverifikasi (Verified)</strong>. Mengalihkan ke riwayat transaksi...
            </p>
          </div>
        ) : (
          <form onSubmit={handleSubmit}>
            <div className="form-group">
              <label className="form-label">Pilih Jamaah</label>
              <select 
                className="form-select"
                value={selectedJamaahId}
                onChange={(e) => setSelectedJamaahId(e.target.value)}
              >
                {jamaahList.map(j => (
                    <option key={j.id} value={j.id}>
                        {j.nama_lengkap} ({getPackageName(j.paket_id)} • Sisa: Rp {j.sisa_tagihan.toLocaleString('id-ID')})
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
              <label className="form-label">
                Nominal Pembayaran (Rp)
                {paymentType === 'full' && <span style={{ color: 'var(--primary-600)', fontSize: '0.78rem', marginLeft: '6px' }}>(Otomatis Sisa Tagihan)</span>}
              </label>
              <input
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
              <label className="form-label">Tanggal Transaksi Tunai</label>
              <input
                type="date"
                required
                className="form-input"
                value={paymentDate}
                onChange={(e) => setPaymentDate(e.target.value)}
              />
            </div>

            <div className="form-group">
              <label className="form-label">Catatan Kwitansi / Keterangan</label>
              <textarea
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
                disabled={sisaTagihan === 0}
              >
                <Banknote size={18} />
                <span>Simpan Transaksi Cash (Verified)</span>
              </button>
            </div>
          </form>
        )}
      </div>
    </div>
  );
}
