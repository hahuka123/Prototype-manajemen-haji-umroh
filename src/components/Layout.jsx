import React, { useEffect, useState } from 'react';
import { Outlet } from 'react-router-dom';
import Sidebar from './Sidebar';
import Navbar from './Navbar';
import AssistantPanel from './assistant/AssistantPanel';
import { useAuth } from '../hooks/useAuth';

export default function Layout() {
  const { role, user, isConfigured, isDemo } = useAuth();
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);

  useEffect(() => {
    if (!mobileMenuOpen) return undefined;

    function handleKeyDown(event) {
      if (event.key === 'Escape') {
        setMobileMenuOpen(false);
      }
    }

    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [mobileMenuOpen]);

  const portal = role === 'platform_admin'
    ? 'platform'
    : role === 'kemenhaj_verifier'
      ? 'verifier'
      : role === 'travel'
        ? 'travel'
        : 'jamaah';

  return (
    <div className={`app-layout portal-shell portal-${portal}`}>
      <Sidebar
        mobileOpen={mobileMenuOpen}
        onClose={() => setMobileMenuOpen(false)}
      />
      {mobileMenuOpen && (
        <button
          type="button"
          className="sidebar-backdrop"
          aria-label="Tutup menu navigasi"
          onClick={() => setMobileMenuOpen(false)}
        />
      )}
      <div className="main-content">
        <Navbar
          onMenuClick={() => setMobileMenuOpen(open => !open)}
          mobileMenuOpen={mobileMenuOpen}
        />
        <main className="page-container">
          <Outlet />
        </main>
      </div>
      <AssistantPanel
        role={role}
        userId={user?.id}
        enabled={isConfigured && !isDemo}
      />
    </div>
  );
}
