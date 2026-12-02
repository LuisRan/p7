import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { createApi } from '../app.js';
import { parseNotice, resolveRecipients } from '../dispatch.js';
import { openFirebase } from '../firebase.js';

const config = openFirebase();
let server;
let base;
const accounts = {};
const pushes = [];
const sendPush = async (message) => {
  pushes.push(message);
  if (message.token.startsWith('invalid_')) {
    throw Object.assign(new Error('invalid'), { code: 'messaging/registration-token-not-registered' });
  }
  await new Promise((resolve) => setTimeout(resolve, 35));
  return 'projects/demo-aviso-campus/messages/test-double';
};
const key = () => randomUUID().replaceAll('-', '');
const notice = (recipients = [], audience = 'selected') => ({
  title: 'Título privado', body: 'Contenido privado', audience, recipients,
});

before(async () => {
  server = createApi({ ...config, sendPush }).listen(0, '127.0.0.1');
  await once(server, 'listening');
  base = `http://127.0.0.1:${server.address().port}`;
  for (const name of ['ana', 'bruno', 'admin']) {
    const uid = `api-${name}`;
    const email = `${name}@api.example.test`;
    const password = 'TestPassword2026!';
    await config.auth.createUser({ uid, email, password });
    await config.db.doc(`profiles/${uid}`).set({ displayName: name, role: name === 'admin' ? 'admin' : 'user' });
    const address = process.env.FIREBASE_AUTH_EMULATOR_HOST;
    const reply = await fetch(`http://${address}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake`, {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    });
    assert.equal(reply.status, 200);
    accounts[name] = (await reply.json()).idToken;
  }
});
after(async () => {
  if (server) await new Promise((resolve) => server.close(resolve));
  await config.db.terminate();
});

function api(path, { actor, method = 'GET', body, idempotency } = {}) {
  return fetch(`${base}/v1${path}`, {
    method,
    headers: {
      ...(actor && { Authorization: `Bearer ${accounts[actor] ?? actor}` }),
      ...(body && { 'Content-Type': 'application/json' }),
      ...(idempotency && { 'Idempotency-Key': idempotency }),
    },
    body: body && JSON.stringify(body),
  });
}

const submit = (actor, body, idempotency = key()) =>
  api('/notifications', { actor, body, method: 'POST', idempotency });

test('recipient resolution handles one, several, all and unknown accounts', () => {
  const eligible = [
    { uid: 'aa', role: 'user' }, { uid: 'bb', role: 'admin' },
    { uid: 'cc', role: 'disabled' },
  ];
  assert.deepEqual(resolveRecipients(parseNotice(notice(['aa'])), eligible), ['aa']);
  assert.deepEqual(resolveRecipients(parseNotice(notice(['bb', 'aa', 'aa'])), eligible), ['aa', 'bb']);
  assert.deepEqual(resolveRecipients(parseNotice(notice([], 'all')), eligible), ['aa', 'bb']);
  assert.throws(() => resolveRecipients(parseNotice(notice(['cc'])), eligible), { status: 400 });
  assert.throws(() => parseNotice(notice(['aa'], 'all')), { status: 400 });
});

test('API authenticates real emulator tokens, checks roles and minimizes directory fields', async () => {
  assert.equal((await api('/recipients')).status, 401);
  assert.equal((await api('/recipients', { actor: 'invalid' })).status, 401);
  assert.equal((await api('/recipients', { actor: 'ana' })).status, 403);
  assert.equal((await submit('ana', notice(['api-bruno']))).status, 403);
  assert.equal((await submit('admin', notice(['unknown']))).status, 400);
  const response = await api('/recipients', { actor: 'admin' });
  assert.equal(response.status, 200);
  const { recipients } = await response.json();
  assert.ok(recipients.some(({ uid }) => uid === 'api-ana'));
  assert.ok(recipients.every((entry) => Object.keys(entry).sort().join(',') === 'displayName,uid'));
  await config.db.doc('profiles/api-admin').update({ role: 'user' });
  assert.equal((await submit('admin', notice(['api-bruno']))).status, 403);
  await config.db.doc('profiles/api-admin').update({ role: 'admin' });
});

test('push double verifies private payload, idempotency, device renewal and account change', async () => {
  const installation = key();
  const second = key();
  const token = `registered_${key()}`;
  const token2 = `refreshed_${key()}`;
  const invalid = `invalid_${key()}`;
  const register = (actor, id, value) => api(`/devices/${id}`, {
    actor, method: 'PUT', body: { token: value, platform: 'android' },
  });
  const unlink = (actor, id) => api(`/devices/${id}`, { actor, method: 'DELETE' });
  assert.equal((await register('ana', installation, token)).status, 204);
  const onceKey = key();
  const replies = await Promise.all([
    submit('admin', notice(['api-ana']), onceKey),
    submit('admin', notice(['api-ana']), onceKey),
  ]);
  assert.ok(replies.every((res) => res.status === 200));
  const [first, replay] = await Promise.all(replies.map((res) => res.json()));
  assert.equal(first.id, replay.id);
  assert.equal(pushes.filter((entry) => entry.token === token).length, 1);
  assert.deepEqual(pushes.at(-1).data, { noticeId: first.id });
  assert.ok(!JSON.stringify(pushes.at(-1)).includes('privado'));
  const historical = await config.db.doc(`profiles/api-ana/inbox/${first.id}`).get();
  assert.equal(historical.get('body'), 'Contenido privado');
  assert.equal((await config.db.doc(`profiles/api-bruno/inbox/${first.id}`).get()).exists, false);
  assert.equal((await submit('admin', notice(['api-bruno']), onceKey)).status, 409);

  assert.equal((await register('ana', installation, token2)).status, 204);
  assert.equal((await register('ana', second, invalid)).status, 204);
  const renewed = await (await submit('admin', notice(['api-ana', 'api-bruno']))).json();
  assert.deepEqual(renewed.results, { 'api-ana': 'partial', 'api-bruno': 'no_device' });
  assert.equal((await config.db.doc(`devices/${second}`).get()).exists, false);
  assert.ok(pushes.some((entry) => entry.token === token2));

  assert.equal((await register('bruno', installation, token2)).status, 204);
  assert.equal((await unlink('ana', installation)).status, 204);
  const grouped = await (await submit('admin', notice([], 'all'))).json();
  assert.equal(grouped.results['api-ana'], 'no_device');
  assert.equal(grouped.results['api-admin'], 'no_device');
  assert.equal(grouped.results['api-bruno'], 'fcm_accepted');
  assert.equal((await unlink('bruno', installation)).status, 204);
  const signedOut = await (await submit('admin', notice(['api-bruno']))).json();
  assert.equal(signedOut.results['api-bruno'], 'no_device');
});
