import React, { useState, useEffect, useCallback, useMemo } from 'react';
import { AlertCircle, RefreshCw, Search, Users } from 'lucide-react';
import { platformService } from '../../services/platformService';

const USER_ROLES = [
  { value: 'platform_admin', label: 'Platform Admin' },
  { value: 'travel', label: 'Travel' },
  { value: 'jamaah', label: 'Jamaah' }
];

function formatDate(value) {
  if (!value) return '-';
  return new Date(value).toLocaleDateString('id-ID', {
    day: 'numeric',
    month: 'short',
    year: 'numeric'
  });
}

function roleLabel(role) {
  return USER_ROLES.find(item => item.value === role)?.label || role || 'Tidak tersedia';
}

export default function PlatformUserList({ service = platformService }) {
  const [users, setUsers] = useState([]);
  const [roleFilter, setRoleFilter] = useState('all');
  const [search, setSearch] = useState('');
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState('');

  const loadUsers = useCallback(async () => {
    try {
      setLoading(true);
      setLoadError('');
      setUsers(await service.getUsers({ role: roleFilter }));
    } catch (err) {
      setUsers([]);
      setLoadError(err.message || 'Gagal memuat daftar pengguna.');
    } finally {
      setLoading(false);
    }
  }, [service, roleFilter]);

  useEffect(() => {
    loadUsers();
  }, [loadUsers]);

  const filteredUsers = useMemo(() => {
    const query = search.trim().toLocaleLowerCase('id-ID');
    if (!query) return users;
    return users.filter(user => [
      user.full_name,
      user.phone,
      user.id,
      user.role
    ].some(value => String(value || '').toLocaleLowerCase('id-ID').includes(query)));
  }, [users, search]);

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
      <div className="page-header">
        <div className="page-header-title">
          <p style={{ color: 'var(--role-accent)', fontWeight: 700, fontSize: '0.78rem', letterSpacing: '0.08em', textTransform: 'uppercase' }}>
            Direktori Akun
          </p>
          <h1>Manajemen Pengguna</h1>
          <p>Pantau profil pengguna dan role yang tercatat di platform SAFAR.</p>
        </div>
        <button type="button" onClick={loadUsers} disabled={loading} className="btn btn-secondary btn-sm">
          <RefreshCw size={16} />
          <span>{loading ? 'Memuat...' : 'Muat Ulang'}</span>
        </button>
      </div>

      <div role="note" className="card" style={{ padding: '14px 16px', color: 'var(--text-secondary)', fontSize: '0.86rem' }}>
        Halaman ini bersifat hanya-baca. Platform Admin mengelola akun Travel, sedangkan pendaftaran dan pengelolaan data jamaah dilakukan oleh masing-masing Travel. Jumlah jamaah per Travel dapat dipantau di menu <strong>Manajemen Travel</strong>.
      </div>

      <section className="card" aria-label="Pencarian dan filter pengguna" style={{ padding: '16px' }}>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 240px), 1fr))', gap: '12px' }}>
          <label style={{ position: 'relative', display: 'block' }}>
            <Search size={17} aria-hidden="true" style={{ position: 'absolute', left: '12px', top: '50%', transform: 'translateY(-50%)', color: 'var(--text-muted)' }} />
            <input
              type="search"
              className="form-input"
              value={search}
              onChange={(event) => setSearch(event.target.value)}
              placeholder="Cari nama, telepon, atau ID profil"
              aria-label="Cari pengguna"
              style={{ width: '100%', paddingLeft: '38px' }}
            />
          </label>
          <label style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <Users size={17} aria-hidden="true" style={{ color: 'var(--text-muted)', flexShrink: 0 }} />
            <select
              className="form-input"
              value={roleFilter}
              onChange={(event) => setRoleFilter(event.target.value)}
              aria-label="Filter role pengguna"
              style={{ width: '100%' }}
            >
              <option value="all">Semua Role</option>
              {USER_ROLES.map(role => (
                <option key={role.value} value={role.value}>{role.label}</option>
              ))}
            </select>
          </label>
        </div>
      </section>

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
          <button type="button" onClick={loadUsers} className="btn btn-secondary btn-sm">Coba Lagi</button>
        </div>
      )}

      <div className="card" style={{ padding: 0, overflow: 'hidden' }}>
        {!loadError && loading ? (
          <div role="status" style={{ padding: '36px', textAlign: 'center', color: 'var(--text-muted)' }}>
            Memuat daftar pengguna...
          </div>
        ) : !loadError && filteredUsers.length === 0 ? (
          <div style={{ padding: '40px 24px', textAlign: 'center', color: 'var(--text-muted)' }}>
            <Users size={34} aria-hidden="true" style={{ margin: '0 auto 10px', opacity: 0.45 }} />
            <p style={{ fontWeight: 600, color: 'var(--text-main)' }}>
              {users.length === 0 ? 'Belum ada data pengguna' : 'Tidak ada pengguna yang cocok'}
            </p>
            <p style={{ fontSize: '0.86rem', marginTop: '4px' }}>
              {users.length === 0 ? 'Profil yang tersedia akan tampil di sini.' : 'Ubah kata kunci pencarian atau filter role.'}
            </p>
          </div>
        ) : !loadError && (
          <>
            <div style={{ padding: '14px 18px', borderBottom: '1px solid var(--border-color)', color: 'var(--text-muted)', fontSize: '0.84rem' }}>
              Menampilkan <strong style={{ color: 'var(--text-main)' }}>{filteredUsers.length}</strong> dari {users.length} pengguna
              <span style={{ display: 'block', marginTop: '3px', fontSize: '0.75rem' }}>Geser tabel secara horizontal pada layar kecil untuk melihat seluruh kolom.</span>
            </div>
            <div className="table-container" style={{ border: 0, borderRadius: 0 }}>
              <table className="data-table">
                <thead>
                  <tr>
                    <th>Nama Pengguna</th>
                    <th>Role</th>
                    <th>Telepon</th>
                    <th>Tanggal Terdaftar</th>
                    <th>ID Profil</th>
                  </tr>
                </thead>
                <tbody>
                  {filteredUsers.map((user) => (
                    <tr key={user.id}>
                      <td style={{ fontWeight: 600 }}>{user.full_name || 'Nama belum tersedia'}</td>
                      <td><span className="status-badge neutral">{roleLabel(user.role)}</span></td>
                      <td style={{ whiteSpace: 'nowrap' }}>{user.phone || '-'}</td>
                      <td style={{ whiteSpace: 'nowrap', color: 'var(--text-muted)', fontSize: '0.84rem' }}>{formatDate(user.created_at)}</td>
                      <td>
                        <code style={{ fontSize: '0.78rem', color: 'var(--text-secondary)' }}>{user.id || '-'}</code>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </>
        )}
      </div>
    </div>
  );
}
