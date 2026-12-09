import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { spawn, execFileSync } from 'node:child_process';
import { once } from 'node:events';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { setTimeout } from 'node:timers/promises';

const temp = await mkdtemp(join(tmpdir(), 'aviso-smoke-'));
const env = { ...process.env, AVISO_DB: join(temp, 'smoke.sqlite') };
const entry = '/app/hosted.js';
const base = 'http://127.0.0.1:8787';
let server;

async function api(path, { method = 'GET', token, body, key, status = 200 } = {}) {
  const response = await fetch(base + path, {
    method,
    headers: {
      ...(token && { Authorization: `Bearer ${token}` }),
      ...(body && { 'Content-Type': 'application/json' }),
      ...(key && { 'Idempotency-Key': key }),
    },
    body: body && JSON.stringify(body),
    signal: AbortSignal.timeout(4000),
  });
  assert.equal(response.status, status, `${method} ${path}`);
  if (status !== 204) return response.json();
}

async function start() {
  server = spawn(process.execPath, [entry], { env, stdio: 'inherit' });
  for (let attempt = 0; attempt < 40; attempt++) {
    try {
      const health = await api('/health');
      assert.equal(health.mode, 'self-hosted');
      assert.equal(health.push, false);
      return;
    } catch (error) {
      if (attempt === 39 || server.exitCode !== null) throw error;
      await setTimeout(100);
    }
  }
}

async function stop() {
  if (!server || server.exitCode !== null || server.signalCode !== null) return;
  const closed = once(server, 'exit');
  server.kill();
  await closed;
}

function post(path, opts) {
  return api(path, { ...opts, method: 'POST' });
}

try {
  await start();
  const password = randomBytes(16).toString('hex');
  const register = (name, extra = {}, status = 200) => post('/v1/auth/register', {
    body: { email: `${name.toLowerCase()}@example.test`, password, displayName: name, ...extra },
    status,
  });
  await register('Invalid', { role: 'admin' }, 403);
  const ana = await register('Ana');
  const bruno = await register('Bruno');
  const admin = await register('Admin');
  assert.ok(ana.expiresAt > Date.now() / 1000);
  await register('Ana', {}, 409);
  await post('/v1/auth/login', {
    body: { email: 'ana@example.test', password: 'incorrect' }, status: 401,
  });
  const loggedIn = await post('/v1/auth/login', {
    body: { email: 'ana@example.test', password },
  });
  assert.equal(loggedIn.user.uid, ana.user.uid);
  assert.equal((await api('/v1/auth/session', ana)).user.uid, ana.user.uid);

  await api('/v1/profile', { ...ana, method: 'PATCH', body: { role: 'admin' }, status: 403 });
  await api('/v1/profile', {
    ...ana, method: 'PATCH', body: { displayName: 'Ana Editada' },
  });
  assert.equal((await api('/v1/profile', ana)).displayName, 'Ana Editada');
  await api('/v1/recipients', { ...ana, status: 403 });
  await api(`/v1/profile/${bruno.user.uid}`, { ...ana, status: 404 });
  await post('/v1/notifications', { ...ana, status: 403 });
  execFileSync(process.execPath, [entry, 'role', admin.user.email, 'admin'], { env, stdio: 'pipe' });

  const key = () => randomBytes(16).toString('hex');
  const singleKey = key();
  const single = { title: 'Individual', body: 'Test', audience: 'selected', recipients: [ana.user.uid] };
  const send = (body, idempotencyKey, status = 200) => post('/v1/notifications', {
    ...admin, body, key: idempotencyKey, status,
  });
  const [one, same] = await Promise.all([send(single, singleKey), send(single, singleKey)]);
  assert.deepEqual(one, same);
  assert.deepEqual(Object.keys(one.results), [ana.user.uid]);
  assert.equal(one.results[ana.user.uid], 'hosted_inbox_only');
  await send({ ...single, title: 'Different' }, singleKey, 409);
  const several = await send({ ...single, title: 'Varios', recipients: [ana.user.uid, bruno.user.uid] }, key());
  assert.equal(Object.keys(several.results).length, 2);
  const all = await send({ ...single, title: 'Todos', audience: 'all', recipients: [] }, key());
  assert.equal(Object.keys(all.results).length, 3);
  await api(`/v1/inbox/${one.id}`, { ...bruno, status: 404 });
  assert.equal((await api('/v1/inbox', ana)).notices.length, 3);
  assert.equal((await api('/v1/inbox', bruno)).notices.length, 2);

  await post('/v1/auth/logout', { ...loggedIn, status: 204 });
  await api('/v1/inbox', { ...loggedIn, status: 401 });
  await stop();
  await start();
  assert.equal((await api(`/v1/inbox/${one.id}`, ana)).title, single.title);
  assert.equal((await api('/v1/inbox', bruno)).notices.length, 2);
  console.log('PASS registro, sesión, roles y perfil; envíos 1/2/3, deduplicación, aislamiento y persistencia tras reiniciar.');
} finally {
  await stop();
  await rm(temp, { recursive: true, force: true });
}
