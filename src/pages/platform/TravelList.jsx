import React, { useState, useEffect, useCallback } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { platformService, TRAVEL_VERIFICATION_STATUSES } from '../../services/platformService';
import { Building2, Eye, AlertCircle, Filter, RefreshCw } from 'lucide-react';

const STATUS_LABEL = {
  draft: 'Draft',
  pending: 'Menunggu Verifikasi',
  verified: 'Terverifikasi',
  rejected: 'Ditolak',
  suspended: 'Ditangguhkan'
};

const STATUS_CLASS = {
  draft: 'pending',
  pending: 'pending',
  verified: 'verified',
  rejected: 'rejected',
  suspended: 'rejected'
};

export default function PlatformTravelList({ service = platformService, basePath = '/platform' }) {
  const navigate = useNavigate();
  const [searchParams, setSearchParams] = useSearchParams();
  const initialStatus = searchParams.get('status') || 'all';

  const [statusFilter, setStatusFilter] = useState(
    TRAVEL_VERIFICATION_STATUSES.includes(initialStatus) ? initialStatus : 'all'
  );
  const [travels, setTravels] = useState([]);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  const loadTravels = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');
      const data = await service.getTravels({ status: statusFilter });
      setTravels(data);
    } catch (err) {
      setTravels([]);
      setLoadError(err.message || 'Gagal memuat daftar Travel.');
    } finally {
      setLoading(false);
    }
  }, [service, statusFilter]);

  useEffect(() => {
    loadTravels();
  }, [loadTravels]);

  function handleFilterChange(nextStatus) {
    setStatusFilter(nextStatus);
    if (nextStatus === 'all') {
      setSearchParams({});
    } else {
      setSearchParams({ status: nextStatus });
    }
  }

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      <div className="page-header">
        <div className="page-header-title">
          <h1>Manajemen & Verifikasi Travel</h1>
          <p>Daftar seluruh biro perjalanan yang terdaftar di platform SAFAR.</p>
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: '10px', flexWrap: 'wrap' }}>
          <div style={{ display: 'inline-flex', alignItems: 'center', gap: '6px' }}>
            <Filter size={16} style={{ color: 'var(--text-muted)' }} />
            <select
              className="form-input"
              value={statusFilter}
              onChange={(e) => handleFilterChange(e.target.value)}
              aria-label="Filter status verifikasi Travel"
              style={{ width: 'auto', minWidth: '180px' }}
            >
              <option value="all">Semua Status</option>
              {TRAVEL_VERIFICATION_STATUSES.map(st => (
                <option key={st} value={st}>{STATUS_LABEL[st] || st}</option>
              ))}
            </select>
          </div>
          <button type="button" onClick={loadTravels} className="btn btn-secondary btn-sm">
            <RefreshCw size={16} />
            <span>Muat Ulang</span>
          </button>
        </div>
      </div>

      {loadError && (
        <div style={{
          padding: '14px 16px',
          borderRadius: 'var(--radius-md)',
          background: '#fef2f2',
          border: '1px solid #fecaca',
          color: '#b91c1c',
          display: 'flex',
          alignItems: 'center',
          gap: '8px',
          fontSize: '0.9rem'
        }}>
          <AlertCircle size={18} />
          <span>{loadError}</span>
        </div>
      )}

      <div className="card">
        {loading ? (
          <div style={{ padding: '36px', textAlign: 'center', color: 'var(--text-muted)' }}>
            Memuat daftar Travel...
          </div>
        ) : travels.length === 0 && !loadError ? (
          <div style={{ padding: '40px', textAlign: 'center', color: 'var(--text-muted)' }}>
            <Building2 size={36} style={{ margin: '0 auto 10px', opacity: 0.4 }} />
            <div>Tidak ada Travel ditemukan untuk filter status saat ini.</div>
          </div>
        ) : (
          <div className="table-container">
            <table className="data-table">
              <thead>
                <tr>
                  <th>Nama Travel</th>
                  <th>Pemilik</th>
                  <th>Izin PPIU / PIHK</th>
                  <th>Status Verifikasi</th>
                  <th>Tanggal Daftar</th>
                  <th style={{ textAlign: 'right' }}>Aksi</th>
                </tr>
              </thead>
              <tbody>
                {travels.map((t) => (
                  <tr key={t.id}>
                    <td>
                      <div style={{ fontWeight: 600 }}>{t.name}</div>
                      <div style={{ fontSize: '0.78rem', color: 'var(--text-muted)' }}>{t.email || t.phone || '-'}</div>
                    </td>
                    <td>{t.owner?.full_name || '-'}</td>
                    <td style={{ fontSize: '0.84rem' }}>
                      <div>PPIU: {t.ppiu_number || '-'}</div>
                      {t.pihk_number && <div style={{ color: 'var(--text-muted)' }}>PIHK: {t.pihk_number}</div>}
                    </td>
                    <td>
                      <span className={`status-badge ${STATUS_CLASS[t.verification_status] || 'pending'}`}>
                        {STATUS_LABEL[t.verification_status] || t.verification_status}
                      </span>
                    </td>
                    <td style={{ fontSize: '0.84rem', color: 'var(--text-muted)' }}>
                      {t.created_at ? new Date(t.created_at).toLocaleDateString('id-ID', {
                        day: 'numeric',
                        month: 'short',
                        year: 'numeric'
                      }) : '-'}
                    </td>
                    <td style={{ textAlign: 'right' }}>
                      <button
                        type="button"
                        onClick={() => navigate(`${basePath}/travel/${t.id}`)}
                        className="btn btn-secondary btn-sm"
                      >
                        <Eye size={15} />
                        <span>Lihat Detail</span>
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}
