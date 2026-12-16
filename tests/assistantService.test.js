import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  ASSISTANT_MAX_MESSAGE_LENGTH,
  ASSISTANT_SUPPORTED_ROLES,
  createAssistantService,
  friendlyAssistantStatusMessage,
  validateAssistantMessage
} from '../src/services/assistantService.js';

function buildClient(invokeResult) {
  const calls = [];
  return {
    calls,
    client: {
      functions: {
        invoke: async (name, options) => {
          calls.push({ name, options });
          return invokeResult;
        }
      }
    }
  };
}

describe('SAFAR AI web service', () => {
  it('1. Memvalidasi pertanyaan kosong dan terlalu panjang', () => {
    assert.throws(() => validateAssistantMessage('   '), /wajib diisi/);
    assert.throws(() => validateAssistantMessage(null), /wajib diisi/);
    assert.throws(
      () => validateAssistantMessage('a'.repeat(ASSISTANT_MAX_MESSAGE_LENGTH + 1)),
      /terlalu panjang/
    );
    assert.equal(validateAssistantMessage('  halo  '), 'halo');
  });

  it('2. Hanya mengirim pesan ke Edge Function tanpa role atau konteks data', async () => {
    const { client, calls } = buildClient({
      data: {
        ok: true,
        mode: 'rules',
        model: 'faq-lokal',
        reply: 'Ringkasan aman.',
        disclaimer: 'Read-only.'
      },
      error: null
    });
    const service = createAssistantService(client);

    const result = await service.ask('  status order saya  ');

    assert.equal(result.reply, 'Ringkasan aman.');
    assert.equal(result.mode, 'rules');
    assert.equal(result.disclaimer, 'Read-only.');
    assert.equal(calls.length, 1);
    assert.equal(calls[0].name, 'safar-assistant');
    assert.deepEqual(calls[0].options, { body: { message: 'status order saya' } });
  });

  it('3. Menolak jawaban yang tidak valid', async () => {
    const invalidReply = createAssistantService(
      buildClient({ data: { ok: true, reply: '   ' }, error: null }).client
    );
    await assert.rejects(() => invalidReply.ask('halo'), /tidak mengembalikan jawaban/);

    const notObject = createAssistantService(
      buildClient({ data: 'teks', error: null }).client
    );
    await assert.rejects(() => notObject.ask('halo'), /tidak valid/);
  });

  it('4. Menampilkan pesan error dari function secara aman', async () => {
    const rpcError = createAssistantService(
      buildClient({
        data: null,
        error: { context: { error: 'Sesi login diperlukan.' } }
      }).client
    );
    await assert.rejects(() => rpcError.ask('halo'), /Sesi login diperlukan/);

    const handledError = createAssistantService(
      buildClient({ data: { ok: false, error: 'Terlalu banyak pertanyaan.' }, error: null }).client
    );
    await assert.rejects(() => handledError.ask('halo'), /Terlalu banyak pertanyaan/);
  });

  it('5. Cakupan role MVP konsisten dengan panel web', () => {
    assert.deepEqual(ASSISTANT_SUPPORTED_ROLES, ['jamaah', 'travel', 'platform_admin']);
    assert.equal(ASSISTANT_SUPPORTED_ROLES.includes('kemenhaj_verifier'), false);
  });

  it('6. Menampilkan pesan status HTTP yang dapat ditindaklanjuti', async () => {
    assert.match(friendlyAssistantStatusMessage(401), /login ulang/i);
    assert.match(friendlyAssistantStatusMessage(403), /belum tersedia/i);
    assert.match(friendlyAssistantStatusMessage(429), /Terlalu banyak/i);
    assert.match(friendlyAssistantStatusMessage(502), /HTTP 502/);

    const unauthorized = createAssistantService(
      buildClient({
        data: null,
        error: { context: { status: 401 } }
      }).client
    );
    await assert.rejects(() => unauthorized.ask('halo'), /login ulang/i);
  });

  it('7. Membaca pesan aman dari body Response Edge Function', async () => {
    const error = {
      context: {
        status: 403,
        clone: () => ({
          text: async () => JSON.stringify({ ok: false, error: 'SAFAR AI belum tersedia untuk role akun ini.' })
        })
      }
    };
    const service = createAssistantService(buildClient({ data: null, error }).client);
    await assert.rejects(() => service.ask('halo'), /belum tersedia untuk role/i);
  });

  it('8. Mencoba ulang sekali saat server 5xx lalu berhasil', async () => {
    const calls = [];
    const client = {
      functions: {
        invoke: async (_name, options) => {
          calls.push(options);
          if (calls.length === 1) {
            return { data: null, error: { context: { status: 503 } } };
          }
          return {
            data: { ok: true, mode: 'rules', reply: 'Pulih.', disclaimer: 'Read-only.' },
            error: null
          };
        }
      }
    };

    const result = await createAssistantService(client).ask('halo');
    assert.equal(result.reply, 'Pulih.');
    assert.equal(calls.length, 2);
  });

  it('9. Tidak mencoba ulang untuk 401 dan kegagalan jaringan tampil ramah', async () => {
    const calls = [];
    const client = {
      functions: {
        invoke: async () => {
          calls.push(1);
          return { data: null, error: { context: { status: 401 } } };
        }
      }
    };
    await assert.rejects(() => createAssistantService(client).ask('halo'), /login ulang/i);
    assert.equal(calls.length, 1);

    const offline = createAssistantService({
      functions: {
        invoke: async () => {
          throw new TypeError('Failed to fetch');
        }
      }
    });
    await assert.rejects(() => offline.ask('halo'), /Periksa koneksi Anda/);
  });
});
