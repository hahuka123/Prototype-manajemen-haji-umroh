import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const loginSource = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/Login.jsx'), 'utf8');
const registerSource = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/Register.jsx'), 'utf8');

for (const [name, source, inputId] of [
  ['Login', loginSource, 'login-password'],
  ['Register', registerSource, 'reg-password'],
]) {
  test(`${name} memiliki tombol mata untuk menampilkan/menyembunyikan kata sandi`, () => {
    assert.match(source, /showPassword/);
    assert.match(source, /type=\{showPassword \? 'text' : 'password'\}/);
    assert.match(source, /aria-label=\{showPassword \? 'Sembunyikan kata sandi' : 'Tampilkan kata sandi'\}/);
    assert.match(source, /<EyeOff size=\{18\}/);
    assert.match(source, /<Eye size=\{18\}/);
    assert.ok(source.includes(`id="${inputId}"`));
  });
}
