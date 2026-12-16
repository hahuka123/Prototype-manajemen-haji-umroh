import { supabase } from './supabase.js';

// SAFAR AI hanya tersedia untuk portal yang sudah disetujui pada MVP.
export const ASSISTANT_SUPPORTED_ROLES = ['jamaah', 'travel', 'platform_admin'];
export const ASSISTANT_MAX_MESSAGE_LENGTH = 1000;
export const ASSISTANT_DISCLAIMER =
  'SAFAR AI bersifat read-only. Jawaban bukan tindakan administratif dan tidak mengubah data, pembayaran, dokumen, atau status verifikasi.';

const FRIENDLY_UNAVAILABLE =
  'SAFAR AI belum dapat dihubungi. Periksa koneksi Anda lalu coba lagi.';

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

function extractFunctionErrorMessage(error) {
  const details = error?.context?.error ?? error?.context ?? error?.details;
  if (details && typeof details === 'object' && typeof details.error === 'string') {
    return details.error;
  }
  if (typeof details === 'string' && details.trim()) {
    return details.trim();
  }
  return FRIENDLY_UNAVAILABLE;
}

export function createAssistantService(client = supabase) {
  return {
    /**
     * Mengirim pertanyaan ke Edge Function `safar-assistant`.
     *
     * Kontrak keamanan:
     * - Klien hanya mengirim teks pertanyaan. Role, travel_id, dan konteks data
     *   selalu diturunkan server dari JWT/RLS.
     * - Tidak ada API key provider di bundle web.
     */
    async ask(rawMessage) {
      const message = validateAssistantMessage(rawMessage);
      const { data, error } = await client.functions.invoke('safar-assistant', {
        body: { message }
      });

      if (error) {
        throw new Error(extractFunctionErrorMessage(error));
      }

      if (!data || typeof data !== 'object') {
        throw new Error('SAFAR AI mengembalikan jawaban yang tidak valid.');
      }

      if (data.ok !== true) {
        throw new Error(
          typeof data.error === 'string' && data.error.trim()
            ? data.error.trim()
            : 'SAFAR AI belum dapat menjawab pertanyaan Anda.'
        );
      }

      if (typeof data.reply !== 'string' || !data.reply.trim()) {
        throw new Error('SAFAR AI tidak mengembalikan jawaban.');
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
  };
}

export const assistantService = createAssistantService();
