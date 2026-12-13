import { randomBytes, randomUUID, scrypt, timingSafeEqual } from 'node:crypto';
import { DatabaseSync } from 'node:sqlite';
import { promisify } from 'node:util';
import express from 'express';
import { hash, HttpError, parseNotice, resolveRecipients, validKey } from './notice-contract.js';

const deriveKey = promisify(scrypt);
const sessionLifetime = 7 * 24 * 60 * 60;
const db = new DatabaseSync(process.env.AVISO_DB ?? '/data/aviso.sqlite');
db.exec(`
  PRAGMA journal_mode = WAL;
  PRAGMA busy_timeout = 5000;
  PRAGMA foreign_keys = ON;
  CREATE TABLE IF NOT EXISTS accounts (
    uid TEXT PRIMARY KEY, email TEXT NOT NULL UNIQUE, password_hash TEXT NOT NULL,
    display_name TEXT NOT NULL, role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'admin'))
  ) STRICT;
  CREATE TABLE IF NOT EXISTS sessions (
    digest TEXT PRIMARY KEY, uid TEXT NOT NULL REFERENCES accounts(uid), expires_at INTEGER NOT NULL
  ) STRICT;
  CREATE INDEX IF NOT EXISTS sessions_expiration ON sessions (expires_at);
  CREATE TABLE IF NOT EXISTS notices (
    id TEXT PRIMARY KEY, author TEXT NOT NULL REFERENCES accounts(uid), digest TEXT NOT NULL,
    title TEXT NOT NULL, body TEXT NOT NULL, created_at TEXT NOT NULL
  ) STRICT;
  CREATE TABLE IF NOT EXISTS deliveries (
    uid TEXT NOT NULL REFERENCES accounts(uid), notice_id TEXT NOT NULL REFERENCES notices(id),
    status TEXT NOT NULL, PRIMARY KEY (uid, notice_id)
  ) STRICT;
  CREATE TABLE IF NOT EXISTS wear_acknowledgements (
    uid TEXT NOT NULL, notice_id TEXT NOT NULL, event_id TEXT NOT NULL,
    acknowledged_at TEXT NOT NULL, PRIMARY KEY (uid, notice_id),
    UNIQUE (uid, event_id), FOREIGN KEY (uid, notice_id) REFERENCES deliveries(uid, notice_id)
  ) STRICT;
`);

function accountEmail(value) {
  const email = typeof value === 'string' ? value.trim().toLowerCase() : '';
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw new HttpError(400, 'Revisa el formato del correo.');
  }
  return email;
}

function displayName(value) {
  const name = typeof value === 'string' ? value.trim() : '';
  if (!name || name.length > 60) throw new HttpError(400, 'Escribe un nombre de hasta 60 caracteres.');
  return name;
}

function transaction(work) {
  db.exec('BEGIN IMMEDIATE');
  try {
    const result = work();
    db.exec('COMMIT');
    return result;
  } catch (error) {
    db.exec('ROLLBACK');
    throw error;
  }
}

function sessionAccount(account) {
  return { uid: account.uid, email: account.email };
}

function sessionResponse(account) {
  const token = randomBytes(32).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  db.prepare('DELETE FROM sessions WHERE expires_at <= ?').run(now);
  const expiresAt = now + sessionLifetime;
  db.prepare('INSERT INTO sessions VALUES (?, ?, ?)').run(hash(token), account.uid, expiresAt);
  return { user: sessionAccount(account), token, expiresAt };
}

function requireAdmin(actor) {
  if (actor.role !== 'admin') throw new HttpError(403, 'Se requiere rol administrador.');
}

if (process.argv[2] === 'role') {
  const email = accountEmail(process.argv[3]);
  const role = process.argv[4];
  if (!['admin', 'user'].includes(role)) throw new Error('Uso: hosted.js role correo admin|user');
  if (db.prepare('UPDATE accounts SET role = ? WHERE email = ?').run(role, email).changes !== 1) {
    throw new Error('Esa cuenta aún no está registrada.');
  }
  console.log('Rol actualizado.');
  process.exit(0);
}

const api = express();
api.disable('x-powered-by');
api.use((_req, res, next) => {
  res.set('Cache-Control', 'no-store');
  next();
});
api.use(express.json({ limit: '12kb' }));
api.get('/health', (_req, res) => {
  db.prepare('SELECT 1').get();
  res.json({ status: 'ok', mode: 'self-hosted', push: false });
});

let passwordsInProgress = 0;
async function passwordKey(password, salt) {
  if (passwordsInProgress >= 4) throw new HttpError(429, 'Demasiadas solicitudes. Intenta más tarde.');
  passwordsInProgress += 1;
  try {
    return await deriveKey(password, salt, 64);
  } finally {
    passwordsInProgress -= 1;
  }
}

api.post('/v1/auth/register', async (req, res) => {
  const email = accountEmail(req.body?.email);
  const password = req.body?.password;
  const name = displayName(req.body?.displayName);
  if (Object.keys(req.body).some((key) => !['email', 'password', 'displayName'].includes(key))) {
    throw new HttpError(403, 'El servidor asigna el rol de la cuenta.');
  }
  if (typeof password !== 'string' || password.length < 8 || password.length > 128) {
    throw new HttpError(400, 'Usa una contraseña de 8 a 128 caracteres.');
  }
  const salt = randomBytes(16).toString('hex');
  const key = await passwordKey(password, salt);
  const uid = randomUUID();
  const created = db.prepare(`
    INSERT INTO accounts(uid, email, password_hash, display_name) VALUES (?, ?, ?, ?)
    ON CONFLICT(email) DO NOTHING
  `).run(uid, email, `${salt}:${key.toString('hex')}`, name);
  if (created.changes !== 1) throw new HttpError(409, 'Ya existe una cuenta con ese correo.');
  res.json(sessionResponse({ uid, email }));
});

api.post('/v1/auth/login', async (req, res) => {
  const email = accountEmail(req.body?.email);
  const password = req.body?.password;
  if (typeof password !== 'string' || password.length === 0 || password.length > 128) {
    throw new HttpError(401, 'Correo o contraseña incorrectos.');
  }
  const account = db.prepare('SELECT * FROM accounts WHERE email = ?').get(email);
  const [salt, expected] = account?.password_hash.split(':') ?? ['missing-account', '00'.repeat(64)];
  const key = await passwordKey(password, salt);
  if (!timingSafeEqual(key, Buffer.from(expected, 'hex')) || !account) {
    throw new HttpError(401, 'Correo o contraseña incorrectos.');
  }
  res.json(sessionResponse(account));
});

api.use('/v1', (req, _res, next) => {
  const token = /^Bearer ([A-Za-z0-9_-]{43})$/.exec(req.get('Authorization') ?? '')?.[1];
  if (!token) throw new HttpError(401, 'Inicia sesión para continuar.');
  req.sessionDigest = hash(token);
  req.actor = db.prepare(`
    SELECT a.uid, a.email, a.display_name, a.role FROM accounts a
    JOIN sessions s ON a.uid = s.uid WHERE s.digest = ? AND s.expires_at > unixepoch()
  `).get(req.sessionDigest);
  if (!req.actor) throw new HttpError(401, 'Sesión inválida o caducada.');
  next();
});

api.get('/v1/auth/session', (req, res) => res.json({ user: sessionAccount(req.actor) }));
api.post('/v1/auth/logout', (req, res) => {
  db.prepare('DELETE FROM sessions WHERE digest = ?').run(req.sessionDigest);
  res.status(204).end();
});

api.get('/v1/profile', (req, res) => {
  res.json({ displayName: req.actor.display_name, role: req.actor.role });
});
api.patch('/v1/profile', (req, res) => {
  if (!req.body || typeof req.body !== 'object') throw new HttpError(400, 'Envía un nombre.');
  if (Object.keys(req.body).some((key) => key !== 'displayName')) {
    throw new HttpError(403, 'Solo puedes modificar el nombre de tu perfil.');
  }
  const name = displayName(req.body.displayName);
  db.prepare('UPDATE accounts SET display_name = ? WHERE uid = ?').run(name, req.actor.uid);
  res.json({ displayName: name, role: req.actor.role });
});

api.get('/v1/recipients', (req, res) => {
  requireAdmin(req.actor);
  const recipients = db.prepare('SELECT uid, display_name AS displayName FROM accounts ORDER BY display_name, uid').all();
  res.json({ recipients });
});

api.post('/v1/notifications', (req, res) => {
  requireAdmin(req.actor);
  const key = req.get('Idempotency-Key');
  if (!validKey(key)) throw new HttpError(400, 'Falta una clave de envío válida.');
  const notice = parseNotice(req.body);
  const id = hash(JSON.stringify([req.actor.uid, key]));
  const digest = hash(JSON.stringify(notice));
  const results = transaction(() => {
    const existing = db.prepare('SELECT digest FROM notices WHERE id = ?').get(id);
    if (existing && existing.digest !== digest) throw new HttpError(409, 'La clave ya pertenece a otro aviso.');
    if (!existing) {
      const recipients = resolveRecipients(notice, db.prepare('SELECT uid, role FROM accounts').all());
      db.prepare('INSERT INTO notices VALUES (?, ?, ?, ?, ?, ?)').run(
        id, req.actor.uid, digest, notice.title, notice.body, new Date().toISOString(),
      );
      const insert = db.prepare("INSERT INTO deliveries VALUES (?, ?, 'hosted_inbox_only')");
      for (const uid of recipients) insert.run(uid, id);
    }
    const deliveries = db.prepare('SELECT uid, status FROM deliveries WHERE notice_id = ?').all(id);
    return Object.fromEntries(deliveries.map(({ uid, status }) => [uid, status]));
  });
  res.json({ id, results });
});

const inboxQuery = `
  SELECT n.id, n.title, n.body, n.created_at AS createdAt,
    a.acknowledged_at AS wearAcknowledgedAt FROM notices n
  JOIN deliveries d ON d.notice_id = n.id
  LEFT JOIN wear_acknowledgements a ON a.uid = d.uid AND a.notice_id = n.id
  WHERE d.uid = ?
`;
api.get('/v1/inbox', (req, res) => {
  res.json({ notices: db.prepare(`${inboxQuery} ORDER BY n.created_at DESC, n.id DESC LIMIT 100`).all(req.actor.uid) });
});
api.get('/v1/inbox/:id', (req, res) => {
  const notice = db.prepare(`${inboxQuery} AND n.id = ?`).get(req.actor.uid, req.params.id);
  if (!notice) throw new HttpError(404, 'El aviso no está disponible para esta cuenta.');
  res.json(notice);
});

api.put('/v1/inbox/:id/wear-ack', (req, res) => {
  const uid = req.actor.uid;
  const id = req.params.id;
  const eventId = req.body?.eventId;
  if (req.body?.version !== 1 ||
      typeof eventId !== 'string' || !/^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/.test(eventId)) {
    throw new HttpError(400, 'Confirmación del reloj inválida.');
  }
  const acknowledgement = transaction(() => {
    if (!db.prepare('SELECT 1 FROM deliveries WHERE uid = ? AND notice_id = ?').get(uid, id)) {
      throw new HttpError(404, 'El aviso no está disponible para esta cuenta.');
    }
    const priorEvent = db.prepare('SELECT notice_id FROM wear_acknowledgements WHERE uid = ? AND event_id = ?').get(uid, eventId);
    if (priorEvent && priorEvent.notice_id !== id) {
      throw new HttpError(409, 'La confirmación pertenece a otro aviso.');
    }
    db.prepare(`
      INSERT INTO wear_acknowledgements VALUES (?, ?, ?, ?) ON CONFLICT(uid, notice_id) DO NOTHING
    `).run(uid, id, eventId, new Date().toISOString());
    return db.prepare(`
      SELECT event_id AS eventId, acknowledged_at AS wearAcknowledgedAt
      FROM wear_acknowledgements WHERE uid = ? AND notice_id = ?
    `).get(uid, id);
  });
  res.json(acknowledgement);
});

api.use((_req, res) => res.status(404).json({ error: 'Recurso no disponible.' }));
api.use((error, _req, res, _next) => {
  const status = error instanceof HttpError ? error.status :
    [400, 413, 415].includes(error.status) ? error.status : 500;
  if (status === 500) console.error('Request failed:', error.code ?? error.name);
  res.status(status).json({
    error: error instanceof HttpError ? error.message : 'No se pudo completar la solicitud.',
  });
});
api.listen(Number(process.env.PORT ?? 8787), '0.0.0.0');
