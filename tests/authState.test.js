import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  createAuthRequestTracker,
  getProfileRecoveryState,
  PROFILE_STATUS,
  resolveAuthProfile,
  VALID_ROLES
} from '../src/hooks/authProfileResolver.js';

function createSupabaseMock(responses) {
  return {
    from(table) {
      const query = {
        select() {
          return this;
        },
        eq(column, value) {
          query.filter = { column, value };
          return this;
        },
        async maybeSingle() {
          const response = responses[table];
          if (typeof response === 'function') {
            return response(query.filter);
          }
          return response || { data: null, error: null };
        }
      };
      return query;
    }
  };
}

describe('Auth profile resolution and session race protection', () => {
  it('accepts each official SAFAR role from the profiles row', async () => {
    assert.deepEqual(VALID_ROLES, ['platform_admin', 'travel', 'jamaah', 'kemenhaj_verifier']);

    for (const role of VALID_ROLES) {
      const result = await resolveAuthProfile(
        createSupabaseMock({
          profiles: { data: { id: 'user-1', role }, error: null }
        }),
        'user-1'
      );
      assert.equal(result.status, PROFILE_STATUS.READY);
      assert.equal(result.profile.role, role);
    }
  });

  it('loads the Travel profile by owner UID without treating an absent Travel row as invalid Auth', async () => {
    const calls = [];
    const client = createSupabaseMock({
      profiles: { data: { id: 'travel-user', role: 'travel' }, error: null },
      travels: (filter) => {
        calls.push(filter);
        return { data: { id: 'travel-1' }, error: null };
      }
    });

    const result = await resolveAuthProfile(client, 'travel-user');

    assert.equal(result.status, PROFILE_STATUS.READY);
    assert.equal(result.travelProfile.id, 'travel-1');
    assert.deepEqual(calls, [{ column: 'owner_profile_id', value: 'travel-user' }]);
  });

  it('distinguishes a missing profile from an unrecognized role', async () => {
    const missing = await resolveAuthProfile(
      createSupabaseMock({ profiles: { data: null, error: null } }),
      'user-1'
    );
    const invalidRole = await resolveAuthProfile(
      createSupabaseMock({ profiles: { data: { id: 'user-1', role: 'admin' }, error: null } }),
      'user-1'
    );

    assert.equal(missing.status, PROFILE_STATUS.NOT_FOUND);
    assert.match(missing.error.message, /belum terhubung/i);
    assert.equal(invalidRole.status, PROFILE_STATUS.INVALID_ROLE);
    assert.match(invalidRole.error.message, /tidak dikenali/i);
    assert.equal(invalidRole.profile, null);
  });

  it('reports query failures separately and handles rejected profile requests', async () => {
    const queryError = await resolveAuthProfile(
      createSupabaseMock({ profiles: { data: null, error: { message: 'temporary failure' } } }),
      'user-1'
    );
    const rejectedRequest = await resolveAuthProfile(
      createSupabaseMock({ profiles: () => { throw new Error('network unavailable'); } }),
      'user-1'
    );

    assert.equal(queryError.status, PROFILE_STATUS.QUERY_ERROR);
    assert.match(queryError.error.message, /temporary failure/);
    assert.equal(rejectedRequest.status, PROFILE_STATUS.QUERY_ERROR);
    assert.match(rejectedRequest.error.message, /network unavailable/);
  });

  it('maps a temporary profile error and successful retry to recovery and ready states', async () => {
    let attempts = 0;
    const client = createSupabaseMock({
      profiles: () => {
        attempts += 1;
        return attempts === 1
          ? { data: null, error: { message: 'temporary failure' } }
          : { data: { id: 'jamaah-user', role: 'jamaah' }, error: null };
      }
    });
    const user = { id: 'jamaah-user' };
    const failedResult = await resolveAuthProfile(client, user.id);
    const failedView = getProfileRecoveryState({
      user,
      role: null,
      profileStatus: failedResult.status,
      profileError: failedResult.error.message
    });
    const retryResult = await resolveAuthProfile(client, user.id);
    const recoveredView = getProfileRecoveryState({
      user,
      role: retryResult.profile.role,
      profileStatus: retryResult.status,
      profileError: retryResult.error?.message
    });

    assert.equal(failedView.title, 'Profil gagal dimuat');
    assert.match(failedView.message, /gangguan sementara saat memuat profil/i);
    assert.equal(retryResult.status, PROFILE_STATUS.READY);
    assert.equal(recoveredView, null);
  });

  it('provides separate recovery messages for missing and invalid profiles and loading state', () => {
    const user = { id: 'profile-user' };
    const missing = getProfileRecoveryState({
      user,
      role: null,
      profileStatus: PROFILE_STATUS.NOT_FOUND
    });
    const invalidRole = getProfileRecoveryState({
      user,
      role: null,
      profileStatus: PROFILE_STATUS.INVALID_ROLE
    });
    const queryError = getProfileRecoveryState({
      user,
      role: null,
      profileStatus: PROFILE_STATUS.QUERY_ERROR,
      profileError: 'Gagal memuat data profil dari database: connection reset'
    });
    const loading = getProfileRecoveryState({
      user,
      role: null,
      profileStatus: PROFILE_STATUS.LOADING
    });

    assert.equal(missing.title, 'Profil belum ditemukan');
    assert.match(missing.message, /belum terhubung/i);
    assert.equal(invalidRole.title, 'Role akun tidak valid');
    assert.match(invalidRole.message, /tidak dikenali/i);
    assert.equal(queryError.title, 'Profil gagal dimuat');
    assert.match(queryError.message, /gangguan sementara saat memuat profil/i);
    assert.doesNotMatch(queryError.message, /connection reset/i);
    assert.equal(loading.isLoading, true);
    assert.equal(getProfileRecoveryState({
      user: null,
      role: null,
      profileStatus: PROFILE_STATUS.NOT_FOUND
    }), null);
  });

  it('does not commit a delayed profile request after the Auth UID changes', async () => {
    const tracker = createAuthRequestTracker();
    const committed = [];
    let resolveOldRequest;

    tracker.setUser('user-a');
    const oldRequest = tracker.beginRequest('user-a');
    const pending = new Promise((resolve) => {
      resolveOldRequest = resolve;
    });
    const oldCompletion = pending.then((result) => {
      if (tracker.isCurrentRequest(oldRequest)) {
        committed.push(result);
      }
    });

    tracker.setUser('user-b');
    const newRequest = tracker.beginRequest('user-b');
    assert.equal(tracker.isCurrentRequest(newRequest), true);

    resolveOldRequest({ profile: { id: 'user-a' } });
    await oldCompletion;

    assert.deepEqual(committed, []);
    assert.equal(tracker.isCurrentRequest(newRequest), true);
  });

  it('invalidates an in-flight profile request immediately on logout', async () => {
    const tracker = createAuthRequestTracker();
    tracker.setUser('user-a');
    const pendingRequest = tracker.beginRequest('user-a');

    tracker.clear();

    assert.equal(tracker.isCurrentRequest(pendingRequest), false);
    assert.equal(tracker.isActiveUser('user-a'), false);
  });

  it('keeps password login, Jamaah registration provisioning metadata, and all four guarded routes', () => {
    const authSource = fs.readFileSync(path.resolve(process.cwd(), 'src/hooks/useAuth.jsx'), 'utf8');
    const loginSource = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/Login.jsx'), 'utf8');
    const registerSource = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/Register.jsx'), 'utf8');
    const appSource = fs.readFileSync(path.resolve(process.cwd(), 'src/App.jsx'), 'utf8');
    const guardSource = fs.readFileSync(path.resolve(process.cwd(), 'src/components/ProtectedRoute.jsx'), 'utf8');
    const clearState = authSource.slice(
      authSource.indexOf('const clearAuthState'),
      authSource.indexOf('const activateAuthUser')
    );
    const loginMethod = authSource.slice(
      authSource.indexOf('async function login('),
      authSource.indexOf('// Register riil via Supabase Auth')
    );
    const logoutMethod = authSource.slice(
      authSource.indexOf('async function logout()'),
      authSource.indexOf('// Role resmi')
    );

    assert.match(loginMethod, /signInWithPassword/);
    assert.match(loginMethod, /fetchUserProfile\(data\.user\.id\)/);
    assert.doesNotMatch(loginMethod, /supabase\.auth\.signOut/);
    assert.match(loginSource, /getDestinationByRole\(userRole, from\)/);
    assert.match(loginSource, /getProfileRecoveryState/);
    assert.match(loginSource, /onClick=\{handleProfileRetry\}/);
    assert.match(loginSource, /await refreshProfile\(\)/);
    assert.match(loginSource, /onClick=\{logout\}/);
    assert.match(loginSource, /disabled=\{profileRecovery\.isLoading\}/);
    assert.match(logoutMethod, /clearAuthState\(\)/);
    assert.match(logoutMethod, /supabase\.auth\.signOut\(\{ scope: 'local' \}\)/);
    assert.match(registerSource, /await register\(cleanEmail, password, fullName, phone\)/);
    assert.match(authSource, /role: 'jamaah'/);
    assert.match(authSource, /signUp\(/);
    assert.match(authSource, /tracker\.isCurrentRequest\(request\)/);
    assert.match(clearState, /requestTrackerRef\.current\.clear\(\)/);
    assert.match(clearState, /setProfile\(null\)/);
    assert.match(clearState, /setTravelProfile\(null\)/);
    assert.match(clearState, /setProfileError\(null\)/);
    assert.match(clearState, /setLoading\(false\)/);
    assert.match(appSource, /allowedRoles=\{\['platform_admin'\]\}/);
    assert.match(appSource, /allowedRoles=\{\['travel'\]\}/);
    assert.match(appSource, /allowedRoles=\{\['jamaah'\]\}/);
    assert.match(appSource, /allowedRoles=\{\['kemenhaj_verifier'\]\}/);
    assert.match(guardSource, /if \(!role \|\| !validRoles\.includes\(role\)\)/);
    assert.match(guardSource, /getProfileRecoveryState/);
    assert.match(guardSource, /onClick=\{\(\) => refreshProfile\(\)\}/);
    assert.match(guardSource, /disabled=\{profileStatus === PROFILE_STATUS\.LOADING\}/);
    assert.match(guardSource, /Memeriksa profil\.\.\./);
  });
});
