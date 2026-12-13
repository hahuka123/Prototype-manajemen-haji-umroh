import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const authSource = fs.readFileSync(
  path.resolve(process.cwd(), 'src/hooks/useAuth.jsx'),
  'utf8',
);
const loginSource = fs.readFileSync(
  path.resolve(process.cwd(), 'src/pages/Login.jsx'),
  'utf8',
);

test('useAuth menyediakan login Google OAuth', () => {
  assert.match(authSource, /signInWithOAuth\(/);
  assert.match(authSource, /provider: 'google'/);
  assert.match(authSource, /prompt: 'select_account'/);
  assert.match(authSource, /loginWithGoogle/);
});

test('redirect Google hanya menerima path internal', () => {
  assert.match(authSource, /redirectPath\.startsWith\('\/'\)/);
  assert.match(authSource, /!redirectPath\.startsWith\('\/\/'\)/);
  assert.match(authSource, /window\.location\.origin/);
});

test('login Google tetap memakai role dari profiles, bukan metadata', () => {
  const googleMethod = authSource.slice(
    authSource.indexOf('async function loginWithGoogle'),
    authSource.indexOf('// Register riil via Supabase Auth'),
  );

  assert.doesNotMatch(googleMethod, /role\s*:/);
  assert.doesNotMatch(googleMethod, /raw_user_meta_data/);
});

test('halaman login menampilkan tombol Google', () => {
  assert.match(loginSource, /handleGoogleLogin/);
  assert.match(loginSource, /Masuk dengan Google/);
  assert.match(loginSource, /loginWithGoogle\(from \|\| '\/login'\)/);
});
