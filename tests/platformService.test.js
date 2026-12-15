import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  createPlatformService,
  validateUuid,
  validateTravelStatusTransition
} from '../src/services/platformService.js';

const VALID_ADMIN_ID = '11111111-1111-4111-8111-111111111111';
const VALID_TRAVEL_ID = '22222222-2222-4222-8222-222222222222';
const VALID_PKG_ID = '33333333-3333-4333-8333-333333333333';
const VALID_PROFILE_ID = '44444444-4444-4444-8444-444444444444';

function buildMockSupabase({
  travelRow = null,
  updateResult = null,
  queryError = null,
  rpcError = null,
  rpcData = null,
  signedUrlResult = { data: { signedUrl: 'https://signed.example/legal.pdf' }, error: null }
} = {}) {
  const calls = {
    updates: [],
    rpcs: [],
    storageBuckets: []
  };

  const client = {
    auth: {
      getUser: async () => ({ data: { user: { id: VALID_ADMIN_ID } }, error: null })
    },
    rpc: async (fnName, params) => {
      calls.rpcs.push({ fnName, params });
      if (rpcError) return { data: null, error: rpcError };
      return { data: rpcData, error: null };
    },
    storage: {
      from: (bucket) => {
        calls.storageBuckets.push(bucket);
        return {
          createSignedUrl: async (path, ttl) => {
            calls.signedUrlArgs = { path, ttl };
            return signedUrlResult;
          }
        };
      }
    },
    from: (table) => {
      const state = { table, op: 'select' };
      const builder = {
        select: () => builder,
        eq: () => builder,
        order: async () => {
          if (queryError) return { data: null, error: queryError };
          return { data: travelRow ? [travelRow] : [], error: null };
        },
        update: (payload) => {
          state.op = 'update';
          calls.updates.push({ table, payload });
          return builder;
        },
        maybeSingle: async () => {
          if (queryError) return { data: null, error: queryError };
          return { data: travelRow, error: null };
        },
        single: async () => {
          if (queryError) return { data: null, error: queryError };
          return { data: updateResult || { ...travelRow, ...calls.updates.at(-1)?.payload }, error: null };
        }
      };
      return builder;
    }
  };

  return { client, calls };
}

describe('SAFAR Platform Service (Tahap D2)', () => {
  it('1. Memvalidasi format ID Travel dan UUID lainnya', () => {
    assert.equal(validateUuid(VALID_TRAVEL_ID, 'ID Travel'), VALID_TRAVEL_ID);
    assert.throws(() => validateUuid('', 'ID Travel'), /tidak valid/);
    assert.throws(() => validateUuid('bukan-uuid', 'ID Travel'), /tidak valid/);
  });

  it('2. Memvalidasi alasan penolakan tidak boleh kosong', async () => {
    const { client } = buildMockSupabase({
      travelRow: { id: VALID_TRAVEL_ID, verification_status: 'pending' }
    });
    const svc = createPlatformService(client);
    await assert.rejects(() => svc.rejectTravel(VALID_TRAVEL_ID, '   '), /Alasan penolakan wajib diisi/);
  });

  it('3. Memvalidasi status Travel yang valid', () => {
    assert.equal(validateTravelStatusTransition('pending', 'verified'), true);
    assert.equal(validateTravelStatusTransition('pending', 'rejected'), true);
    assert.equal(validateTravelStatusTransition('verified', 'suspended'), true);
    assert.throws(() => validateTravelStatusTransition('unknown_status', 'verified'));
  });

  it('4. Approve hanya diizinkan pada status pending dan tidak mengirim verified_by/verified_at dari client', async () => {
    const { client: pendingClient, calls } = buildMockSupabase({
      travelRow: { id: VALID_TRAVEL_ID, verification_status: 'pending' }
    });
    const svcPending = createPlatformService(pendingClient);
    const approved = await svcPending.approveTravel(VALID_TRAVEL_ID);
    assert.equal(approved.verification_status, 'verified');
    assert.equal('verified_by' in calls.updates[0].payload, false);
    assert.equal('verified_at' in calls.updates[0].payload, false);

    const { client: draftClient } = buildMockSupabase({
      travelRow: { id: VALID_TRAVEL_ID, verification_status: 'draft' }
    });
    const svcDraft = createPlatformService(draftClient);
    await assert.rejects(() => svcDraft.approveTravel(VALID_TRAVEL_ID), /berstatus "pending"/);
  });

  it('5. Reject menyimpan status rejected + rejection_reason tanpa mengirim verified_by/verified_at dari client', async () => {
    const { client, calls } = buildMockSupabase({
      travelRow: { id: VALID_TRAVEL_ID, verification_status: 'pending' }
    });
    const svc = createPlatformService(client);
    const res = await svc.rejectTravel(VALID_TRAVEL_ID, 'Dokumen PPIU buram');
    assert.equal(res.verification_status, 'rejected');
    assert.equal(calls.updates[0].payload.rejection_reason, 'Dokumen PPIU buram');
    assert.equal('verified_by' in calls.updates[0].payload, false);
    assert.equal('verified_at' in calls.updates[0].payload, false);
  });

  it('6. Suspend hanya pada status verified dan wajib menyertakan alasan', async () => {
    const { client, calls } = buildMockSupabase({
      travelRow: { id: VALID_TRAVEL_ID, verification_status: 'verified' }
    });
    const svc = createPlatformService(client);
    const res = await svc.suspendTravel(VALID_TRAVEL_ID, 'Denda belum diselesaikan');
    assert.equal(res.verification_status, 'suspended');
    assert.equal(calls.updates[0].payload.rejection_reason, 'Denda belum diselesaikan');
    assert.equal('suspension_reason' in calls.updates[0].payload, false);

    await assert.rejects(() => svc.suspendTravel(VALID_TRAVEL_ID, '  '), /Alasan penangguhan wajib diisi/);

    const { client: pendingClient } = buildMockSupabase({
      travelRow: { id: VALID_TRAVEL_ID, verification_status: 'pending' }
    });
    await assert.rejects(
      () => createPlatformService(pendingClient).suspendTravel(VALID_TRAVEL_ID, 'Alasan uji'),
      /berstatus "verified"/
    );
  });

  it('7 & 8. Promosi Travel memakai RPC admin_grant_travel_role dengan kontrak void', async () => {
    const { client, calls } = buildMockSupabase();
    const svc = createPlatformService(client);
    const result = await svc.provisionTravelRole(VALID_PROFILE_ID);
    assert.equal(result, undefined);
    assert.equal(calls.rpcs.length, 1);
    assert.equal(calls.rpcs[0].fnName, 'admin_grant_travel_role');
    assert.deepEqual(calls.rpcs[0].params, { target_user_id: VALID_PROFILE_ID });
    assert.equal(calls.updates.length, 0);
  });

  it('menganggap respons void tanpa error sebagai RPC yang selesai', async () => {
    const { client, calls } = buildMockSupabase({ rpcData: null });
    const svc = createPlatformService(client);

    const result = await svc.provisionTravelRole(VALID_PROFILE_ID);

    assert.equal(result, undefined);
    assert.equal(calls.rpcs[0].fnName, 'admin_grant_travel_role');
  });

  it('meneruskan error RPC admin_grant_travel_role', async () => {
    const { client } = buildMockSupabase({
      rpcError: { message: 'permission denied for function admin_grant_travel_role' }
    });
    const svc = createPlatformService(client);

    await assert.rejects(
      () => svc.provisionTravelRole(VALID_PROFILE_ID),
      /permission denied for function admin_grant_travel_role/
    );
  });

  it('9. Moderasi publikasi paket tidak menyertakan atau mengubah travel_id', async () => {
    const { client, calls } = buildMockSupabase({
      updateResult: { id: VALID_PKG_ID, travel_id: VALID_TRAVEL_ID, is_published: false }
    });
    const svc = createPlatformService(client);
    await svc.updatePackagePublication(VALID_PKG_ID, false);
    assert.equal(calls.updates.length, 1);
    assert.deepEqual(calls.updates[0].payload, { is_published: false });
    assert.equal('travel_id' in calls.updates[0].payload, false);
  });

  it('10. Error Supabase diteruskan dan tidak disamarkan sebagai data kosong', async () => {
    const { client } = buildMockSupabase({
      queryError: { message: 'permission denied for table travels' }
    });
    const svc = createPlatformService(client);
    await assert.rejects(() => svc.getTravels(), /permission denied for table travels/);
    await assert.rejects(() => svc.getAllPackages(), /permission denied for table travels/);
    await assert.rejects(() => svc.getUsers(), /permission denied for table travels/);
  });

  it('11. Signed URL menggunakan bucket privat travel-assets dan memvalidasi path Travel', async () => {
    const { client, calls } = buildMockSupabase();
    const svc = createPlatformService(client);

    const url = await svc.getLegalDocumentUrl(`${VALID_TRAVEL_ID}/legal_123.pdf`, VALID_TRAVEL_ID);
    assert.equal(url, 'https://signed.example/legal.pdf');
    assert.equal(calls.storageBuckets[0], 'travel-assets');

    await assert.rejects(
      () => svc.getLegalDocumentUrl('other-travel/legal.pdf', VALID_TRAVEL_ID),
      /tidak sesuai dengan Travel terkait/
    );
    await assert.rejects(
      () => svc.getLegalDocumentUrl('https://public.example/legal.pdf', VALID_TRAVEL_ID),
      /tidak diizinkan/
    );
  });

  it('12. Trigger SQL protect_travels_verification_update menetapkan verified_by dan verified_at secara otoritatif di DB', () => {
    const sqlPath = path.resolve(process.cwd(), 'supabase/migrations/20261205120100_safar_triggers_functions.sql');
    const sql = fs.readFileSync(sqlPath, 'utf8');
    assert.match(sql, /NEW\.verified_by := auth\.uid\(\);/);
    assert.match(sql, /NEW\.verified_at := NOW\(\);/);
    assert.match(sql, /ELSIF NEW\.verification_status IN \('draft', 'pending', 'rejected'\) THEN[\s\S]*NEW\.verified_by := NULL;[\s\S]*NEW\.verified_at := NULL;/);
  });

  it('13. Daftar Travel menggabungkan agregat jamaah dan paket dari RPC monitoring', async () => {
    const { client, calls } = buildMockSupabase({
      travelRow: { id: VALID_TRAVEL_ID, name: 'Travel A' },
      rpcData: [{ travel_id: VALID_TRAVEL_ID, jamaah_count: 12, package_count: 3 }]
    });
    const rows = await createPlatformService(client).getTravels();

    assert.equal(calls.rpcs[0].fnName, 'get_travel_jamaah_counts');
    assert.equal(rows.length, 1);
    assert.equal(rows[0].jamaah_count, 12);
    assert.equal(rows[0].package_count, 3);
  });

  it('14. Daftar Travel tetap tampil dengan angka 0 bila RPC monitoring belum tersedia', async () => {
    const { client } = buildMockSupabase({
      travelRow: { id: VALID_TRAVEL_ID, name: 'Travel A' },
      rpcError: { message: 'function public.get_travel_jamaah_counts does not exist' }
    });
    const rows = await createPlatformService(client).getTravels();

    assert.equal(rows.length, 1);
    assert.equal(rows[0].jamaah_count, 0);
    assert.equal(rows[0].package_count, 0);
  });

  it('15. Detail Travel menyertakan agregat jamaah tanpa data pribadi', async () => {
    const { client } = buildMockSupabase({
      travelRow: { id: VALID_TRAVEL_ID, name: 'Travel A' },
      rpcData: [{ travel_id: VALID_TRAVEL_ID, jamaah_count: 7, package_count: 2 }]
    });
    const travel = await createPlatformService(client).getTravelById(VALID_TRAVEL_ID);

    assert.equal(travel.jamaah_count, 7);
    assert.equal(travel.package_count, 2);
    assert.equal('nik' in travel, false);
  });

  it('16. Migrasi monitoring hanya membuka agregat untuk Platform Admin', () => {
    const sqlPath = path.resolve(process.cwd(), 'supabase/migrations/20261215110000_platform_travel_monitoring.sql');
    const sql = fs.readFileSync(sqlPath, 'utf8');

    assert.match(sql, /SECURITY DEFINER/);
    assert.match(sql, /SET search_path = ''/);
    assert.match(sql, /WHERE public\.is_platform_admin\(\)/);
    assert.match(sql, /REVOKE ALL ON FUNCTION public\.get_travel_jamaah_counts\(\) FROM PUBLIC, anon;/);
    assert.match(sql, /GRANT EXECUTE ON FUNCTION public\.get_travel_jamaah_counts\(\) TO authenticated;/);
    assert.doesNotMatch(sql, /\bnik\b|\bpassport_number\b|\bfull_name\b/i);
  });

  it('17. Daftar jamaah Travel memakai RPC khusus Platform Admin', async () => {
    const { client, calls } = buildMockSupabase({
      rpcData: [{
        jamaah_id: '55555555-5555-4555-8555-555555555555',
        full_name: 'Jamaah Contoh',
        package_name: 'Umrah Reguler',
        jamaah_status: 'Pendaftaran',
        registered_at: '2026-12-15T08:00:00Z'
      }]
    });
    const rows = await createPlatformService(client).getTravelJamaah(VALID_TRAVEL_ID);

    assert.equal(calls.rpcs[0].fnName, 'get_platform_travel_jamaah');
    assert.deepEqual(calls.rpcs[0].params, { p_travel_id: VALID_TRAVEL_ID });
    assert.equal(rows.length, 1);
    assert.equal(rows[0].full_name, 'Jamaah Contoh');
  });

  it('18. Error daftar jamaah diteruskan dengan konteks yang jelas', async () => {
    const { client } = buildMockSupabase({
      rpcError: { message: 'permission denied for function get_platform_travel_jamaah' }
    });
    await assert.rejects(
      () => createPlatformService(client).getTravelJamaah(VALID_TRAVEL_ID),
      /Gagal memuat daftar jamaah Travel: permission denied/
    );
  });

  it('19. Migrasi direktori jamaah membatasi akses dan tidak membocorkan PII sensitif', () => {
    const sqlPath = path.resolve(process.cwd(), 'supabase/migrations/20261215120000_platform_travel_jamaah_directory.sql');
    const sql = fs.readFileSync(sqlPath, 'utf8');

    assert.match(sql, /SECURITY DEFINER/);
    assert.match(sql, /SET search_path = ''/);
    assert.match(sql, /AND public\.is_platform_admin\(\)/);
    assert.match(sql, /REVOKE ALL ON FUNCTION public\.get_platform_travel_jamaah\(UUID\) FROM PUBLIC, anon;/);
    assert.match(sql, /GRANT EXECUTE ON FUNCTION public\.get_platform_travel_jamaah\(UUID\) TO authenticated;/);
    assert.doesNotMatch(sql, /j\.(nik|passport_number|address|phone)\b/i);
  });
});
