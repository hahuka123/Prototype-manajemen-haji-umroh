import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  ASSISTANT_MAX_MESSAGE_LENGTH,
  ASSISTANT_SUPPORTED_ROLES,
  createAssistantService,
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
});
