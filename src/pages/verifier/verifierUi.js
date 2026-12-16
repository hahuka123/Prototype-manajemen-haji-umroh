export const LICENSE_STATUS_META = {
  pending: { label: 'Menunggu Verifikasi', className: 'pending' },
  verified: { label: 'Terverifikasi', className: 'verified' },
  rejected: { label: 'Ditolak', className: 'rejected' },
  expired: { label: 'Kedaluwarsa', className: 'neutral' },
  suspended: { label: 'Ditangguhkan', className: 'rejected' }
};

export const DECISION_META = {
  approved: { label: 'Disetujui', className: 'verified' },
  rejected: { label: 'Ditolak', className: 'rejected' },
  suspended: { label: 'Ditangguhkan', className: 'rejected' }
};

export const TRAVEL_STATUS_META = {
  draft: { label: 'Draft', className: 'neutral' },
  pending: { label: 'Menunggu Verifikasi', className: 'pending' },
  verified: { label: 'Terverifikasi', className: 'verified' },
  rejected: { label: 'Ditolak', className: 'rejected' },
  suspended: { label: 'Ditangguhkan', className: 'rejected' }
};

export function licenseStatusMeta(status) {
  return LICENSE_STATUS_META[status] || { label: status || '-', className: 'neutral' };
}

export function decisionMeta(decision) {
  return DECISION_META[decision] || { label: decision || '-', className: 'neutral' };
}

export function travelStatusMeta(status) {
  return TRAVEL_STATUS_META[status] || { label: status || '-', className: 'neutral' };
}

export function formatDate(value) {
  if (!value) return '-';
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '-';
  return date.toLocaleDateString('id-ID', {
    day: 'numeric',
    month: 'short',
    year: 'numeric'
  });
}

export function formatDateTime(value) {
  if (!value) return '-';
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '-';
  return date.toLocaleString('id-ID', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit'
  });
}

export function waitingLabel(days) {
  const value = Number(days || 0);
  if (value <= 0) return 'Hari ini';
  return `${value} hari`;
}
