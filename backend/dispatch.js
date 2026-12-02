import { createHash } from 'node:crypto';
import { FieldValue } from 'firebase-admin/firestore';

export const hash = (value) => createHash('sha256').update(value).digest('hex');
export const validKey = (value) =>
  typeof value === 'string' && /^[a-f0-9]{32}$/.test(value);
const validUid = (value) =>
  typeof value === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(value);

export class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

export function parseNotice(input) {
  const { title, body, audience, recipients } = input ?? {};
  if (typeof title !== 'string' || !title.trim() || title.trim().length > 80 ||
      typeof body !== 'string' || !body.trim() || body.trim().length > 500 ||
      !['selected', 'all'].includes(audience) ||
      !Array.isArray(recipients) || recipients.length > 100 ||
      !recipients.every(validUid) ||
      (audience === 'selected' ? recipients.length === 0 : recipients.length !== 0)) {
    throw new HttpError(400, 'Aviso o destinatarios inválidos.');
  }
  return {
    title: title.trim(),
    body: body.trim(),
    audience,
    recipients: [...new Set(recipients)].sort(),
  };
}

export function resolveRecipients(notice, profiles) {
  const eligible = new Set(profiles.filter(({ role }) =>
    role === 'user' || role === 'admin').map(({ uid }) => uid));
  if (notice.audience === 'selected' && notice.recipients.some((uid) => !eligible.has(uid))) {
    throw new HttpError(400, 'Hay destinatarios fuera del entorno autorizado.');
  }
  const selected = notice.audience === 'all' ? [...eligible].sort() : notice.recipients;
  if (!selected.length || selected.length > 100) {
    throw new HttpError(400, 'El envío debe incluir entre 1 y 100 cuentas.');
  }
  return selected;
}

function pushMessage(token, id) {
  return {
    token,
    notification: { title: 'Aviso Campus', body: 'Tienes un aviso disponible.' },
    data: { noticeId: id },
    android: {
      priority: 'normal',
      ttl: 3600000,
      notification: { tag: id },
    },
    apns: {
      headers: {
        'apns-collapse-id': id,
        'apns-expiration': String(Math.floor(Date.now() / 1000) + 3600),
      },
    },
  };
}

async function deliver(db, sendPush, uid, id) {
  if (!sendPush) return { status: 'demo_history_only' };
  const devices = await db.collection('devices').where('uid', '==', uid).get();
  const results = [];
  for (const device of devices.docs) {
    const { token } = device.data();
    const ownership = db.collection('tokenOwners').doc(hash(token));
    const matches = (snap) => snap.data()?.installation === device.id && snap.data()?.uid === uid;
    if (!matches(await ownership.get())) continue;
    try {
      const messageId = await sendPush(pushMessage(token, id));
      results.push({ status: 'fcm_accepted', messageId });
    } catch (error) {
      const code = error.code ?? 'unknown';
      const invalid = ['messaging/registration-token-not-registered',
        'messaging/invalid-registration-token'].includes(code);
      results.push({ status: invalid ? 'invalid_token' : 'fcm_error', code });
      if (invalid) {
        await db.runTransaction(async (tx) => {
          const [owner, current] = await tx.getAll(ownership, device.ref);
          if (matches(owner) && current.data()?.token === token) {
            tx.delete(ownership);
            tx.delete(device.ref);
          }
        });
      }
    }
  }
  return {
    status: results.length === 0 ? 'no_device' :
      results.every(({ status }) => status === 'fcm_accepted') ? 'fcm_accepted' :
      results.some(({ status }) => status === 'fcm_accepted') ? 'partial' : 'fcm_error',
    devices: results,
  };
}

export async function dispatchNotice(db, sendPush, actor, key, notice) {
  const profiles = db.collection('profiles');
  const sender = profiles.doc(actor);
  const id = hash(JSON.stringify([actor, key]));
  const digest = hash(JSON.stringify(notice));
  const dispatch = db.collection('dispatches').doc(id);
  await db.runTransaction(async (tx) => {
    const [admin, current] = await tx.getAll(sender, dispatch);
    if (admin.data()?.role !== 'admin') throw new HttpError(403, 'Se requiere rol administrador.');
    if (current.exists) {
      if (current.data().digest !== digest) {
        throw new HttpError(409, 'La clave ya pertenece a otro aviso.');
      }
      return;
    }
    const snapshots = notice.audience === 'all'
      ? (await tx.get(profiles.limit(101))).docs
      : await tx.getAll(...notice.recipients.map((uid) => profiles.doc(uid)));
    const eligible = snapshots.map((profile) => ({ uid: profile.id, role: profile.data()?.role }));
    const recipients = resolveRecipients(notice, eligible);
    const createdAt = FieldValue.serverTimestamp();
    tx.create(dispatch, { digest, actor, recipients, createdAt });
    for (const uid of recipients) {
      tx.create(profiles.doc(uid).collection('inbox').doc(id), {
        title: notice.title, body: notice.body, createdAt,
      });
      tx.create(dispatch.collection('results').doc(uid), { status: 'queued' });
    }
  });

  const jobs = (await dispatch.collection('results').get()).docs;
  const results = Object.create(null);
  for (let offset = 0; offset < jobs.length; offset += 8) {
    const group = jobs.slice(offset, offset + 8);
    await Promise.all(group.map(async ({ id: uid, ref }) => {
      const result = await db.runTransaction(async (tx) => {
        const current = (await tx.get(ref)).data();
        if (current.status !== 'queued') return current;
        tx.update(ref, { status: 'processing', startedAt: FieldValue.serverTimestamp() });
        return null;
      });
      if (!result) {
        let completed;
        try {
          completed = await deliver(db, sendPush, uid, id);
        } catch {
          completed = { status: 'outcome_unknown' };
        }
        await ref.set(completed, { merge: true });
        results[uid] = completed.status;
      } else {
        const expired = result.status === 'processing' &&
          Date.now() - result.startedAt.toMillis() > 120000;
        results[uid] = expired ? 'outcome_unknown' : result.status;
      }
    }));
  }
  return { id, results };
}
