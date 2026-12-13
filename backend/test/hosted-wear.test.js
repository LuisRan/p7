import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawn } from 'node:child_process';
import { createServer } from 'node:net';
import assert from 'node:assert/strict';
import { test } from 'node:test';

test('Wear acknowledgement requires a delivery and retries preserve its timestamp', async (t) => {
  const directory = await mkdtemp(join(tmpdir(), 'p7-wear-'));
  t.after(() => rm(directory, { recursive: true, force: true }));
  const socket = createServer().listen(0, '127.0.0.1');
  await once(socket, 'listening');
  const port = socket.address().port;
  await new Promise(resolve => socket.close(resolve));
  const env = { ...process.env, PORT: String(port), AVISO_DB: join(directory, 'test.sqlite') };
  const script = new URL('../hosted.js', import.meta.url).pathname;
  const server = spawn(process.execPath, [script], { env, stdio: 'ignore' });
  try {
    async function request(path, method = 'GET', body, token, headers = {}) {
      const response = await fetch(`http://127.0.0.1:${port}${path}`, {
        method, headers: { 'Content-Type': 'application/json',
          ...(token ? { Authorization: `Bearer ${token}` } : {}), ...headers },
        body: body && JSON.stringify(body),
      });
      return { status: response.status, data: await response.json() };
    }
    for (let attempt = 0; attempt < 60; attempt++) {
      try { await request('/health'); break; } catch (error) {
        if (server.exitCode !== null || attempt === 59) throw error;
        await new Promise(resolve => setTimeout(resolve, 50));
      }
    }
    async function register(name) {
      const result = await request('/v1/auth/register', 'POST', {
        email: `${name}@example.test`, password: 'TestOnly-2026', displayName: name,
      });
      assert.equal(result.status, 200);
      return result.data;
    }
    const admin = await register('admin');
    const ana = await register('ana');
    const bruno = await register('bruno');
    const role = spawn(process.execPath, [script, 'role', 'admin@example.test', 'admin'], { env, stdio: 'ignore' });
    assert.deepEqual(await once(role, 'exit'), [0, null]);
    const payload = { title: 'Biblioteca', body: 'Horario de exámenes', audience: 'selected', recipients: [ana.user.uid] };
    const notice = await request('/v1/notifications', 'POST', payload, admin.token, {
      'Idempotency-Key': '0123456789abcdef0123456789abcdef',
    });
    assert.equal(notice.status, 200);
    const path = `/v1/inbox/${notice.data.id}/wear-ack`;
    const ack = { eventId: randomUUID(), version: 1 };
    assert.equal((await request(path, 'PUT', ack)).status, 401);
    assert.equal((await request(path, 'PUT', ack, bruno.token)).status, 404);
    assert.equal((await request(path, 'PUT', { ...ack, version: 2 }, ana.token)).status, 400);
    const first = await request(path, 'PUT', ack, ana.token);
    assert.equal(first.status, 200);
    assert.equal(first.data.eventId, ack.eventId);
    assert.ok(Date.parse(first.data.wearAcknowledgedAt));
    assert.deepEqual(await request(path, 'PUT', ack, ana.token), first);
    const inbox = await request('/v1/inbox', 'GET', undefined, ana.token);
    assert.equal(inbox.data.notices[0].wearAcknowledgedAt, first.data.wearAcknowledgedAt);
  } finally {
    if (server.exitCode === null) {
      server.kill();
      await once(server, 'exit');
    }
  }
});
