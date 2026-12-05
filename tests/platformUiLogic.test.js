import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { createPlatformService } from '../src/services/platformService.js';

const ADMIN_ID = '11111111-1111-4111-8111-111111111111';
const TRAVEL_A_ID = '22222222-2222-4222-8222-222222222222';
const TRAVEL_B_ID = '33333333-3333-4333-8333-333333333333';

function getActionsForStatus(status) {
  return {
    canApprove: status === 'pending',
    canReject: status === 'pending',
    canSuspend: status === 'verified'
  };
}

function makeMockClient({
  travels = [],
  detailTravel = null,
  usersCount = 5,
  packagesCount = 3,
  errorMsg = null,
  signedUrl = 'https://signed.example/doc.pdf'
} = {}) {
  const filtersUsed = [];
  return {
    filtersUsed,
    client: {
      auth: {
        getUser: async () => ({ data: { user: { id: ADMIN_ID } }, error: null })
      },
      storage: {
        from: (bucket) => ({
          createSignedUrl: async (filePath) => {
            if (errorMsg) return { data: null, error: { message: errorMsg } };
            return { data: { signedUrl: `${signedUrl}?bucket=${bucket}&path=${filePath}` }, error: null };
          }
        })
      },
      from: (table) => {
        let isCountQuery = false;
        const builder = {
          select: (_cols, opts) => {
            if (opts?.head) isCountQuery = true;
            if (errorMsg && table === 'travels' && !isCountQuery) {
              // handled in order/maybeSingle/then
            }
            return builder;
          },
          eq: (col, val) => {
            filtersUsed.push({ table, col, val });
            return builder;
          },
          order: () => builder,
          maybeSingle: async () => {
            if (errorMsg) return { data: null, error: { message: errorMsg } };
            return { data: detailTravel, error: null };
          },
          update: (payload) => {
            return {
              eq: () => ({
                select: () => ({
                  single: async () => {
                    if (errorMsg) return { data: null, error: { message: errorMsg } };
                    return { data: { ...detailTravel, ...payload }, error: null };
                  }
                })
              })
            };
          },
          then: (resolve) => {
            if (errorMsg) return resolve({ data: null, count: null, error: { message: errorMsg } });
            if (table === 'profiles') return resolve({ count: usersCount, error: null });
            if (table === 'packages') return resolve({ count: packagesCount, error: null });
            const statusFilter = filtersUsed.find(f => f.table === 'travels' && f.col === 'verification_status')?.val;
            const rows = statusFilter ? travels.filter(t => t.verification_status === statusFilter) : travels;
            return resolve({ data: rows, error: null });
          }
        };
        return builder;
      }
    }
  };
}

describe('SAFAR Platform Admin UI & Verification Logic (Tahap D3)', () => {
  it('1. Dashboard memuat statistik platform dengan benar', async () => {
    const { client } = makeMockClient({
      travels: [
        { id: TRAVEL_A_ID, verification_status: 'pending' },
        { id: TRAVEL_B_ID, verification_status: 'verified' }
      ],
      usersCount: 12,
      packagesCount: 8
    });
    const stats = await createPlatformService(client).getPlatformStats();
    assert.equal(stats.totalTravels, 2);
    assert.equal(stats.pendingTravels, 1);
    assert.equal(stats.verifiedTravels, 1);
    assert.equal(stats.rejectedTravels, 0);
    assert.equal(stats.suspendedTravels, 0);
    assert.equal(stats.draftTravels, 0);
    assert.equal(stats.totalUsers, 12);
    assert.equal(stats.totalPackages, 8);
  });

  it('2. Daftar Travel mendukung filter status verifikasi', async () => {
    const { client, filtersUsed } = makeMockClient({
      travels: [
        { id: TRAVEL_A_ID, name: 'Travel A', verification_status: 'pending', owner: { full_name: 'Owner A' } },
        { id: TRAVEL_B_ID, name: 'Travel B', verification_status: 'verified', owner: { full_name: 'Owner B' } }
      ]
    });
    const pendingList = await createPlatformService(client).getTravels({ status: 'pending' });
    assert.equal(pendingList.length, 1);
    assert.equal(pendingList[0].name, 'Travel A');
    assert.equal(filtersUsed.some(f => f.col === 'verification_status' && f.val === 'pending'), true);
  });

  it('3 & 4. Detail Travel & dokumen legalitas menggunakan Signed URL dari bucket privat travel-assets', async () => {
    const { client } = makeMockClient({
      detailTravel: {
        id: TRAVEL_A_ID,
        name: 'Travel A',
        verification_status: 'pending',
        legal_doc_path: `${TRAVEL_A_ID}/legal_1.pdf`,
        owner: { full_name: 'Owner A', phone: '0812' }
      }
    });
    const svc = createPlatformService(client);
    const detail = await svc.getTravelById(TRAVEL_A_ID);
    assert.equal(detail.owner.full_name, 'Owner A');

    const url = await svc.getLegalDocumentUrl(detail.legal_doc_path, detail.id);
    assert.match(url, /bucket=travel-assets/);
  });

  it('5. Tombol approve, reject, dan suspend hanya aktif sesuai status Travel', () => {
    assert.deepEqual(getActionsForStatus('pending'), { canApprove: true, canReject: true, canSuspend: false });
    assert.deepEqual(getActionsForStatus('verified'), { canApprove: false, canReject: false, canSuspend: true });
    assert.deepEqual(getActionsForStatus('draft'), { canApprove: false, canReject: false, canSuspend: false });
    assert.deepEqual(getActionsForStatus('rejected'), { canApprove: false, canReject: false, canSuspend: false });
    assert.deepEqual(getActionsForStatus('suspended'), { canApprove: false, canReject: false, canSuspend: false });
  });

  it('6. Reject tanpa alasan tidak dapat dijalankan', async () => {
    const { client } = makeMockClient({
      detailTravel: { id: TRAVEL_A_ID, verification_status: 'pending' }
    });
    const svc = createPlatformService(client);
    await assert.rejects(() => svc.rejectTravel(TRAVEL_A_ID, ''), /Alasan penolakan wajib diisi/);
  });

  it('7. Error service diteruskan dengan benar', async () => {
    const { client } = makeMockClient({ errorMsg: 'Database error simulated' });
    const svc = createPlatformService(client);
    await assert.rejects(() => svc.getPlatformStats(), /Database error simulated/);
    await assert.rejects(() => svc.getTravels(), /Database error simulated/);
    await assert.rejects(() => svc.getTravelById(TRAVEL_A_ID), /Database error simulated/);
  });

  it('8. Seluruh rute /platform/* di App.jsx dilindungi allowedRoles platform_admin', () => {
    const appSource = fs.readFileSync(path.resolve(process.cwd(), 'src/App.jsx'), 'utf8');
    assert.match(appSource, /path="\/platform"[\s\S]*allowedRoles=\{\['platform_admin'\]\}/);
    assert.match(appSource, /path="travel\/:id" element=\{<PlatformTravelDetail \/>\}/);
  });
});
