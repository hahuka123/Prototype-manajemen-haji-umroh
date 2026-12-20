import React, { useState, useEffect, useLayoutEffect, useRef } from 'react';
import { useNavigate } from 'react-router-dom';
import { 
  Bell, 
  CheckCheck, 
  CheckCircle, 
  XCircle, 
  Clock, 
  AlertTriangle, 
  CreditCard,
  Banknote,
  FileText,
  X 
} from 'lucide-react';
import { notificationService } from '../services/notificationService';
import { useAuth } from '../hooks/useAuth';

export default function NotificationBell() {
  const navigate = useNavigate();
  const { profile, role } = useAuth();
  const profileId = profile?.id;

  const [isOpen, setIsOpen] = useState(false);
  const [unreadCount, setUnreadCount] = useState(0);
  const [notifications, setNotifications] = useState([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState(null);
  const [panelPosition, setPanelPosition] = useState(null);

  const dropdownRef = useRef(null);
  const buttonRef = useRef(null);
  const currentProfileIdRef = useRef(profileId);

  // Perbarui ref saat profileId berubah
  useEffect(() => {
    currentProfileIdRef.current = profileId;
  }, [profileId]);

  // Reset state dan ambil jumlah unread saat awal atau saat profileId berganti
  useEffect(() => {
    // 1. Reset seketika saat akun berganti
    setNotifications([]);
    setUnreadCount(0);
    setIsOpen(false);
    setError(null);
    setLoading(false);

    if (!profileId) return;

    let isMounted = true;
    const activeId = profileId;

    const fetchUnread = async () => {
      try {
        const count = await notificationService.getUnreadCount(activeId, role);
        // Pastikan akun belum berganti dan komponen masih mounted
        if (isMounted && currentProfileIdRef.current === activeId) {
          setUnreadCount(count);
        }
      } catch (e) {
        if (isMounted && currentProfileIdRef.current === activeId) {
          console.warn('Gagal memuat unread count notifikasi:', e);
        }
      }
    };

    const fetchList = async () => {
      try {
        const data = await notificationService.getNotifications(activeId, role);
        if (isMounted && currentProfileIdRef.current === activeId) {
          setNotifications(data || []);
        }
      } catch (e) {
        // Ignore
      }
    };

    fetchUnread();

    // Event listener untuk sinkronisasi real-time instan tanpa refresh
    const handleNotificationUpdate = () => {
      if (isMounted && currentProfileIdRef.current === activeId) {
        fetchUnread();
        fetchList();
      }
    };

    window.addEventListener('notification-updated', handleNotificationUpdate);
    window.addEventListener('storage', handleNotificationUpdate);

    // Polling background setiap 6 detik
    const interval = setInterval(fetchUnread, 6000);

    return () => {
      isMounted = false;
      clearInterval(interval);
      window.removeEventListener('notification-updated', handleNotificationUpdate);
      window.removeEventListener('storage', handleNotificationUpdate);
    };
  }, [profileId, role]);

  // Tutup dropdown saat klik di luar
  useEffect(() => {
    function handleClickOutside(event) {
      if (dropdownRef.current && !dropdownRef.current.contains(event.target)) {
        setIsOpen(false);
      }
    }
    if (isOpen) {
      document.addEventListener('mousedown', handleClickOutside);
    }
    return () => {
      document.removeEventListener('mousedown', handleClickOutside);
    };
  }, [isOpen]);

  // Hitung posisi panel secara dinamis agar tidak terpotong di layar kecil
  useLayoutEffect(() => {
    if (!isOpen) {
      setPanelPosition(null);
      return undefined;
    }

    const updatePanelPosition = () => {
      const button = buttonRef.current;
      if (!button) return;

      const rect = button.getBoundingClientRect();
      const viewportWidth = window.innerWidth || document.documentElement.clientWidth;
      const viewportHeight = window.innerHeight || document.documentElement.clientHeight;
      const margin = 12;
      const width = Math.min(360, viewportWidth - margin * 2);
      const right = Math.max(margin, viewportWidth - rect.right);
      const top = Math.max(margin, Math.min(rect.bottom + 8, viewportHeight - 200));
      const nextPosition = {
        top: `${top}px`,
        right: `${right}px`,
        width: `${width}px`,
        maxHeight: `${Math.max(200, viewportHeight - top - margin)}px`
      };

      setPanelPosition((prev) => (
        prev &&
        prev.top === nextPosition.top &&
        prev.right === nextPosition.right &&
        prev.width === nextPosition.width &&
        prev.maxHeight === nextPosition.maxHeight
          ? prev
          : nextPosition
      ));
    };

    updatePanelPosition();
    window.addEventListener('resize', updatePanelPosition);
    window.addEventListener('scroll', updatePanelPosition);

    return () => {
      window.removeEventListener('resize', updatePanelPosition);
      window.removeEventListener('scroll', updatePanelPosition);
    };
  }, [isOpen]);

  // Tutup panel dengan tombol Escape
  useEffect(() => {
    if (!isOpen) return undefined;

    const handleKeyDown = (event) => {
      if (event.key === 'Escape') setIsOpen(false);
    };

    document.addEventListener('keydown', handleKeyDown);
    return () => {
      document.removeEventListener('keydown', handleKeyDown);
    };
  }, [isOpen]);

  // Ambil daftar notifikasi lengkap saat dropdown dibuka
  const handleToggle = async () => {
    const nextState = !isOpen;
    setIsOpen(nextState);

    if (nextState && profileId) {
      const activeId = profileId;
      try {
        setLoading(true);
        setError(null);
        const data = await notificationService.getNotifications(activeId, role);
        // Cegah race condition jika akun berganti saat request berlangsung
        if (currentProfileIdRef.current === activeId) {
          setNotifications(data || []);
        }
      } catch (err) {
        if (currentProfileIdRef.current === activeId) {
          setError('Gagal memuat daftar notifikasi.');
        }
      } finally {
        if (currentProfileIdRef.current === activeId) {
          setLoading(false);
        }
      }
    }
  };

  const handleMarkAsRead = async (id, isRead) => {
    if (isRead) return;
    try {
      await notificationService.markAsRead(id, profileId);
      setNotifications(prev =>
        prev.map(n => (n.id === id ? { ...n, is_read: true, read_at: new Date().toISOString() } : n))
      );
      setUnreadCount(prev => Math.max(0, prev - 1));
    } catch (e) {
      console.warn('Gagal menandai notifikasi dibaca:', e);
    }
  };

  const handleMarkAllAsRead = async () => {
    if (unreadCount === 0) return;
    try {
      await notificationService.markAllAsRead(profileId);
      setNotifications(prev =>
        prev.map(n => ({ ...n, is_read: true, read_at: new Date().toISOString() }))
      );
      setUnreadCount(0);
    } catch (e) {
      console.warn('Gagal menandai semua dibaca:', e);
    }
  };

  const renderIcon = (type) => {
    switch (type) {
      case 'payment_verified':
      case 'document_verified':
        return <CheckCircle size={18} style={{ color: 'var(--success-color, #10b981)', flexShrink: 0 }} />;
      case 'payment_rejected':
      case 'document_rejected':
        return <XCircle size={18} style={{ color: 'var(--danger-color, #ef4444)', flexShrink: 0 }} />;
      case 'payment_submitted':
      case 'payment_cash':
        return <CreditCard size={18} style={{ color: 'var(--primary-color, #0284c7)', flexShrink: 0 }} />;
      case 'admin_new_payment':
        return <CreditCard size={18} style={{ color: '#0284c7', flexShrink: 0 }} />;
      case 'admin_new_document':
      case 'document_submitted':
        return <FileText size={18} style={{ color: '#d97706', flexShrink: 0 }} />;
      case 'due_h7':
      case 'due_h1':
        return <Clock size={18} style={{ color: 'var(--warning-color, #f59e0b)', flexShrink: 0 }} />;
      case 'overdue':
        return <AlertTriangle size={18} style={{ color: 'var(--danger-color, #ef4444)', flexShrink: 0 }} />;
      default:
        return <Bell size={18} style={{ color: 'var(--text-muted, #64748b)', flexShrink: 0 }} />;
    }
  };

  const handleItemClick = (item) => {
    handleMarkAsRead(item.id, item.is_read);
    setIsOpen(false);

    if (role === 'travel') {
      if (item.type === 'admin_new_payment' || item.type === 'payment_submitted') {
        navigate('/travel/pembayaran/verifikasi');
      } else if (item.type === 'admin_new_document' || item.type === 'document_submitted') {
        navigate('/travel/dokumen');
      }
    } else if (role === 'platform_admin') {
      navigate('/platform/dashboard');
    } else if (role === 'jamaah') {
      if (item.type?.startsWith('payment') || item.type?.startsWith('due') || item.type === 'overdue') {
        navigate('/jamaah/pembayaran');
      } else if (item.type?.startsWith('document')) {
        navigate('/jamaah/dokumen');
      }
    }
  };

  const formatTimeAgo = (dateStr) => {
    if (!dateStr) return '';
    try {
      const date = new Date(dateStr);
      const diffMs = Date.now() - date.getTime();
      const diffMin = Math.floor(diffMs / 60000);
      const diffHours = Math.floor(diffMs / 3600000);
      const diffDays = Math.floor(diffMs / 86400000);

      if (diffMin < 2) return 'Baru saja';
      if (diffMin < 60) return `${diffMin} mnt lalu`;
      if (diffHours < 24) return `${diffHours} jam lalu`;
      if (diffDays < 7) return `${diffDays} hari lalu`;
      return date.toLocaleDateString('id-ID', { day: 'numeric', month: 'short' });
    } catch (e) {
      return '';
    }
  };

  return (
    <div className="notification-bell-container" ref={dropdownRef}>
      {/* Tombol Lonceng */}
      <button
        ref={buttonRef}
        type="button"
        onClick={handleToggle}
        className={`notification-bell-button${isOpen ? ' is-open' : ''}`}
        title="Notifikasi"
        aria-label={unreadCount > 0 ? `Buka notifikasi, ${unreadCount} belum dibaca` : 'Buka notifikasi'}
        aria-expanded={isOpen}
        aria-haspopup="dialog"
      >
        <Bell size={18} />
        {unreadCount > 0 && (
          <span className="notification-badge" aria-hidden="true">
            {unreadCount > 99 ? '99+' : unreadCount}
          </span>
        )}
      </button>

      {/* Panel Notifikasi */}
      {isOpen && (
        <div
          className="notification-panel"
          style={panelPosition || { visibility: 'hidden' }}
          role="dialog"
          aria-label="Daftar notifikasi"
        >
          {/* Header Panel */}
          <div className="notification-panel-header">
            <div className="notification-panel-title">
              <span>Notifikasi</span>
              {unreadCount > 0 && (
                <span className="notification-unread-pill">{unreadCount} baru</span>
              )}
            </div>

            <div className="notification-panel-actions">
              {unreadCount > 0 && (
                <button
                  type="button"
                  onClick={handleMarkAllAsRead}
                  className="notification-action-btn"
                  title="Tandai semua telah dibaca"
                >
                  <CheckCheck size={15} />
                  <span>Semua dibaca</span>
                </button>
              )}
              <button
                type="button"
                onClick={() => setIsOpen(false)}
                className="notification-icon-btn"
                title="Tutup"
                aria-label="Tutup notifikasi"
              >
                <X size={18} />
              </button>
            </div>
          </div>

          {/* Body Daftar Notifikasi */}
          <div className="notification-panel-body">
            {loading ? (
              <div className="notification-state">Memuat notifikasi...</div>
            ) : error ? (
              <div className="notification-state error">{error}</div>
            ) : notifications.length === 0 ? (
              <div className="notification-empty">
                <Bell size={28} style={{ margin: '0 auto 8px', opacity: 0.4 }} />
                <p>Belum ada notifikasi.</p>
                <p>Pemberitahuan pembayaran dan jadwal akan muncul di sini.</p>
              </div>
            ) : (
              notifications.map((item) => (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => handleItemClick(item)}
                  className={`notification-item${item.is_read ? '' : ' unread'}`}
                >
                  <span className="notification-item-icon">{renderIcon(item.type)}</span>
                  <span className="notification-item-content">
                    <span className="notification-item-top">
                      <span className="notification-item-title">{item.title}</span>
                      <span className="notification-item-time">{formatTimeAgo(item.created_at)}</span>
                    </span>
                    <span className="notification-item-message">{item.message}</span>
                  </span>
                  {!item.is_read && (
                    <span className="notification-item-dot" title="Belum dibaca" aria-hidden="true" />
                  )}
                </button>
              ))
            )}
          </div>
        </div>
      )}
    </div>
  );
}
