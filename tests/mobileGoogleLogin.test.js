import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const manifest = fs.readFileSync(
  path.resolve(process.cwd(), 'mobile/android/app/src/main/AndroidManifest.xml'),
  'utf8',
);
const loginPage = fs.readFileSync(
  path.resolve(process.cwd(), 'mobile/lib/pages/login_page.dart'),
  'utf8',
);
const authController = fs.readFileSync(
  path.resolve(process.cwd(), 'mobile/lib/auth/auth_controller.dart'),
  'utf8',
);
const config = fs.readFileSync(
  path.resolve(process.cwd(), 'mobile/lib/core/config/supabase_config.dart'),
  'utf8',
);

test('Android menerima deep link callback OAuth safar://login-callback', () => {
  assert.match(manifest, /android:scheme="safar"/);
  assert.match(manifest, /android:host="login-callback"/);
  assert.match(manifest, /android\.intent\.action\.VIEW/);
  assert.match(manifest, /android\.intent\.category\.BROWSABLE/);
});

test('mobile menyediakan login Google lewat Supabase OAuth', () => {
  assert.match(config, /oauthRedirectUrl = 'safar:\/\/login-callback'/);
  assert.match(authController, /signInWithGoogle/);
  assert.match(authController, /OAuthProvider\.google/);
  assert.match(authController, /redirectTo: SupabaseConfig\.oauthRedirectUrl/);
  assert.match(authController, /prompt': 'select_account/);
});

test('halaman login mobile menampilkan tombol Google dan toggle kata sandi', () => {
  assert.match(loginPage, /Masuk dengan Google/);
  assert.match(loginPage, /signInWithGoogle/);
  assert.match(loginPage, /visibility_outlined/);
  assert.match(loginPage, /visibility_off_outlined/);
  assert.match(loginPage, /obscureText: _obscurePassword/);
});
