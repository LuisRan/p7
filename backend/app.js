import express from 'express';
import { dispatchNotice, HttpError, parseNotice, validKey } from './dispatch.js';
import { linkDevice, unlinkDevice } from './devices.js';

export function createApi({ auth, db, sendPush }) {
  const api = express();
  api.disable('x-powered-by');
  api.use(express.json({ limit: '12kb' }));
  api.get('/health', (_, res) => res.json({ status: 'ok', push: Boolean(sendPush) }));
  api.use('/v1', async (req, res, next) => {
    res.set('Cache-Control', 'no-store');
    const token = /^Bearer (\S+)$/.exec(req.get('Authorization') ?? '')?.[1];
    if (!token) throw new HttpError(401, 'Inicia sesión para continuar.');
    try {
      req.actor = (await auth.verifyIdToken(token, true)).uid;
    } catch {
      throw new HttpError(401, 'Sesión inválida o revocada.');
    }
    next();
  });

  api.get('/v1/recipients', async (req, res) => {
    const profiles = db.collection('profiles');
    const recipients = await db.runTransaction(async (tx) => {
      const admin = await tx.get(profiles.doc(req.actor));
      if (admin.data()?.role !== 'admin') throw new HttpError(403, 'Se requiere rol administrador.');
      const snapshot = await tx.get(profiles.select('displayName', 'role').limit(101));
      return snapshot.docs
        .filter((doc) => ['admin', 'user'].includes(doc.get('role')))
        .map((doc) => ({ uid: doc.id, displayName: doc.get('displayName') }));
    });
    res.json({ recipients });
  });

  api.post('/v1/notifications', async (req, res) => {
    const key = req.get('Idempotency-Key');
    if (!validKey(key)) throw new HttpError(400, 'Falta una clave de envío válida.');
    res.json(await dispatchNotice(db, sendPush, req.actor, key, parseNotice(req.body)));
  });

  api.put('/v1/devices/:installation', async (req, res) => {
    const { installation } = req.params;
    const { token, platform } = req.body ?? {};
    if (!validKey(installation) || typeof token !== 'string' ||
        !/^[A-Za-z0-9_:-]{20,4096}$/.test(token) || !['android', 'ios'].includes(platform)) {
      throw new HttpError(400, 'Registro del dispositivo inválido.');
    }
    const profile = await db.collection('profiles').doc(req.actor).get();
    if (!profile.exists) throw new HttpError(403, 'Completa tu perfil primero.');
    await linkDevice(db, installation, req.actor, token, platform);
    res.status(204).end();
  });

  api.delete('/v1/devices/:installation', async (req, res) => {
    if (!validKey(req.params.installation)) throw new HttpError(400, 'Dispositivo inválido.');
    await unlinkDevice(db, req.params.installation, req.actor);
    res.status(204).end();
  });

  api.use((_req, res) => res.status(404).json({ error: 'Recurso no disponible.' }));
  api.use((error, _req, res, _next) => {
    const status = error instanceof HttpError ? error.status :
      [400, 413, 415].includes(error.status) ? error.status : 500;
    if (status === 500) console.error('Backend request failed:', error.code ?? error.name);
    const message = error instanceof HttpError ? error.message :
      status === 500 ? 'Servicio temporalmente no disponible.' : 'Solicitud inválida.';
    res.status(status).json({ error: message });
  });
  return api;
}
