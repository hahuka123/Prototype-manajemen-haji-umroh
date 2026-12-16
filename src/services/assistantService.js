import { supabase } from './supabase.js';

// SAFAR AI hanya tersedia untuk portal yang sudah disetujui pada MVP.
export const ASSISTANT_SUPPORTED_ROLES = ['jamaah', 'travel', 'platform_admin'];
export const ASSISTANT_MAX_MESSAGE_LENGTH = 1000;
export const ASSISTANT_TIMEOUT_MS = 30000;
export const ASSISTANT_RETRY_DELAY_MS = 700;
export const ASSISTANT_DISCLAIMER =
  'SAFAR AI bersifat read-only. Jawaban bukan tindakan administratif dan tidak mengubah data, pembayaran, dokumen, atau status verifikasi.';

const FRIENDLY_UNAVAILABLE =
  'SAFAR AI belum dapat dihubungi. Periksa koneksi Anda lalu coba lagi.';

function delay(ms) {
  return new Promise((resolve) => {
    setTimeout(resolve, ms);
  });
}

function withTimeout(promise, timeoutMs) {
  let timer;
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => {
      const error = new Error(
        'SAFAR AI membutuhkan waktu terlalu lama untuk menjawab. Coba lagi sebentar lagi.'
      );
      error.code = 'ASSISTANT_TIMEOUT';
      reject(error);
    }, timeoutMs);
  });

  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer));
}

export function validateAssistantMessage(rawMessage) {
  const message = typeof rawMessage === 'string' ? rawMessage.trim() : '';
  if (!message) {
    throw new Error('Pertanyaan wajib diisi.');
  }
  if (message.length > ASSISTANT_MAX_MESSAGE_LENGTH) {
    throw new Error(
      `Pertanyaan terlalu panjang. Maksimal ${ASSISTANT_MAX_MESSAGE_LENGTH} karakter.`
    );
  }
  return message;
}

export function friendlyAssistantStatusMessage(status) {
  if (status === 401) {
    return 'Sesi login Anda sudah berakhir. Silakan login ulang lalu buka SAFAR AI kembali.';
  }
  if (status === 403) {
    return 'SAFAR AI belum tersedia untuk akun ini.';
  }
  if (status === 429) {
    return 'Terlalu banyak pertanyaan. Tunggu sebentar lalu coba lagi.';
  }
  if (status >= 500) {
    return `Server SAFAR AI sedang sibuk (HTTP ${status}). Silakan coba lagi.`;
  }
  if (status) {
    return `SAFAR AI belum dapat dihubungi (HTTP ${status}). Periksa koneksi Anda lalu coba lagi.`;
  }
  return FRIENDLY_UNAVAILABLE;
}

export const ASSISTANT_SESSION_EXPIRED =
  'Sesi login Anda sudah berakhir. Silakan login ulang untuk melanjutkan.';

// JWT bisa ditolak bila sesi di perangkat lain sudah logout (revoked) atau
// token kedaluwarsa. Deteksi ini dipakai untuk mencoba refresh sekali sebelum
// memaksa pengguna login ulang.
export function isAssistantSessionError(error) {
  if (!error) return false;
  if (error.status === 401) return true;
  const message = typeof error.message === 'string' ? error.message.toLowerCase() : '';
  return (
    message.includes('sesi') &&
    (message.includes('berakhir') || message.includes('tidak valid') || message.includes('login kembali'))
  );
}

async function refreshAssistantSession(client) {
  const auth = client?.auth;
  if (!auth || typeof auth.refreshSession !== 'function') return false;
  try {
    const { data, error } = await auth.refreshSession();
    return !error && Boolean(data?.session?.access_token);
  } catch {
    return false;
  }
}

async function signOutAssistantSession(client) {
  const auth = client?.auth;
  if (!auth || typeof auth.signOut !== 'function') return;
  try {
    // `local` hanya membersihkan sesi perangkat ini; sesi tab/perangkat lain
    // milik pengguna tidak ikut dicabut.
    await auth.signOut({ scope: 'local' });
  } catch {
    // Abaikan: pemanggil tetap menampilkan pesan login ulang.
  }
}


async function extractFunctionError(error) {
  const context = error?.context;
  let status = typeof context?.status === 'number' ? context.status : null;

  // Supabase FunctionsHttpError menyimpan Response di `context`; body-nya berisi
  // pesan aman dari Edge Function (mis. sesi berakhir atau role tidak didukung).
  if (context && typeof context.clone === 'function') {
    try {
      const body = await context.clone().text();
      if (body) {
        try {
          const parsed = JSON.parse(body);
          if (parsed && typeof parsed.error === 'string' && parsed.error.trim()) {
            return { status, message: parsed.error.trim() };
          }
        } catch {
          // Body bukan JSON; lanjut ke fallback.
        }
      }
    } catch {
      // Response tidak dapat dibaca ulang (mis. sudah dipakai); lanjut ke fallback.
    }
  }

  // Dukungan bentuk error lama/uji: { context: { error: '...' } }.
  if (context && typeof context === 'object') {
    const direct = context.error ?? context.message;
    if (typeof direct === 'string' && direct.trim()) {
      return { status, message: direct.trim() };
    }
  }

  const details = error?.details;
  if (typeof details === 'string' && details.trim()) {
    return { status, message: details.trim() };
  }

  return { status, message: null };
}

export function createAssistantService(client = supabase) {
  async function request(message) {
    const { data, error } = await withTimeout(
      client.functions.invoke('safar-assistant', { body: { message } }),
      ASSISTANT_TIMEOUT_MS
    );

    if (error) {
      const { status, message: detail } = await extractFunctionError(error);
      const failure = new Error(detail || friendlyAssistantStatusMessage(status));
      failure.status = status;
      throw failure;
    }

    if (!data || typeof data !== 'object') {
      const invalid = new Error('SAFAR AI mengembalikan jawaban yang tidak valid.');
      invalid.retryable = false;
      throw invalid;
    }

    if (data.ok !== true) {
      const rejected = new Error(
        typeof data.error === 'string' && data.error.trim()
          ? data.error.trim()
          : 'SAFAR AI belum dapat menjawab pertanyaan Anda.'
      );
      rejected.retryable = false;
      throw rejected;
    }

    if (typeof data.reply !== 'string' || !data.reply.trim()) {
      const empty = new Error('SAFAR AI tidak mengembalikan jawaban.');
      empty.retryable = false;
      throw empty;
    }

    return {
      reply: data.reply.trim(),
      mode: data.mode === 'provider' ? 'provider' : 'rules',
      model: typeof data.model === 'string' ? data.model : null,
      disclaimer:
        typeof data.disclaimer === 'string' && data.disclaimer.trim()
          ? data.disclaimer.trim()
          : ASSISTANT_DISCLAIMER
    };
  }

  function isRetryable(error) {
    if (!error) return false;
    if (error.retryable === false) return false;
    if (error.code === 'ASSISTANT_TIMEOUT') return true;
    if (typeof error.status === 'number') {
      return error.status === 429 || error.status >= 500;
    }
    // Kegagalan jaringan (TypeError: Failed to fetch) aman untuk dicoba ulang sekali.
    return true;
  }

  function normalizeFailure(error) {
    if (error instanceof TypeError) {
      // `fetch` melempar TypeError dengan pesan bahasa Inggris saat koneksi gagal.
      return new Error(FRIENDLY_UNAVAILABLE);
    }
    return error;
  }

  return {
    /**
     * Mengirim pertanyaan ke Edge Function `safar-assistant`.
     *
     * Kontrak keamanan:
     * - Klien hanya mengirim teks pertanyaan. Role, travel_id, dan konteks data
     *   selalu diturunkan server dari JWT/RLS.
     * - Tidak ada API key provider di bundle web.
     * - Percobaan ulang hanya untuk gangguan jaringan, timeout, 429, dan 5xx.
     */
    async ask(rawMessage) {
      const message = validateAssistantMessage(rawMessage);

      let lastError = null;
      let sessionRetried = false;
      for (let attempt = 0; attempt < 3; attempt += 1) {
        try {
          return await request(message);
        } catch (error) {
          const failure = normalizeFailure(error);

          if (isAssistantSessionError(failure)) {
            if (!sessionRetried) {
              sessionRetried = true;
              if (await refreshAssistantSession(client)) {
                continue;
              }
            }
            await signOutAssistantSession(client);
            const expired = new Error(ASSISTANT_SESSION_EXPIRED);
            expired.status = 401;
            expired.sessionExpired = true;
            throw expired;
          }

          lastError = failure;
          if (!isRetryable(failure) || attempt === 2) break;
          await delay(ASSISTANT_RETRY_DELAY_MS);
        }
      }

      throw lastError || new Error(FRIENDLY_UNAVAILABLE);
    }
  };
}

export const assistantService = createAssistantService();
